// Add comment for testing cicd
 
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"math/rand"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"strconv"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
	amqp "github.com/rabbitmq/amqp091-go"
)

type HealthResponse struct {
	Status string `json:"status"`
}

const (
	Service    = "dispatch"
	exchange   = "robot-shop"
	queueName  = "orders"
	routingKey = "orders"

	// Max unacknowledged messages in flight; also bounds concurrent goroutines.
	prefetch = 20
)

var (
	errorPercent int

	// true only while a consumer is attached to the orders queue
	consuming atomic.Bool

	ordersProcessed = prometheus.NewCounter(
		prometheus.CounterOpts{
			Name: "dispatch_orders_total",
			Help: "Total number of orders processed",
		},
	)

	// Failures here are simulated via DISPATCH_ERROR_PERCENT.
	orderProcessingErrors = prometheus.NewCounter(
		prometheus.CounterOpts{
			Name: "dispatch_orders_errors_total",
			Help: "Total number of orders failed to process (simulated via DISPATCH_ERROR_PERCENT)",
		},
	)
)

func init() {
	prometheus.MustRegister(ordersProcessed)
	prometheus.MustRegister(orderProcessingErrors)
}

// connectToRabbitMQ retries until connected or ctx is cancelled.
func connectToRabbitMQ(ctx context.Context, uri string) (*amqp.Connection, error) {
	for {
		conn, err := amqp.Dial(uri)
		if err == nil {
			return conn, nil
		}
		log.Printf("RabbitMQ connection failed, retrying: %v", err)

		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(2 * time.Second):
		}
	}
}

// setupChannel opens a channel and declares the exchange, queue and binding.
func setupChannel(conn *amqp.Connection) (*amqp.Channel, error) {
	ch, err := conn.Channel()
	if err != nil {
		return nil, fmt.Errorf("channel: %w", err)
	}

	if err := ch.ExchangeDeclare(exchange, "direct", true, false, false, false, nil); err != nil {
		ch.Close()
		return nil, fmt.Errorf("exchange declare: %w", err)
	}

	queue, err := ch.QueueDeclare(queueName, true, false, false, false, nil)
	if err != nil {
		ch.Close()
		return nil, fmt.Errorf("queue declare: %w", err)
	}

	if err := ch.QueueBind(queue.Name, routingKey, exchange, false, nil); err != nil {
		ch.Close()
		return nil, fmt.Errorf("queue bind: %w", err)
	}

	if err := ch.Qos(prefetch, 0, false); err != nil {
		ch.Close()
		return nil, fmt.Errorf("qos: %w", err)
	}

	return ch, nil
}

// consumeOnce connects and consumes until the connection drops or ctx is
// cancelled. The deliveries channel is closed by the client library when the
// underlying channel or connection closes, which ends the loop.
func consumeOnce(ctx context.Context, uri string) {
	log.Printf("Connecting to RabbitMQ")
	conn, err := connectToRabbitMQ(ctx, uri)
	if err != nil {
		return
	}
	defer conn.Close()

	ch, err := setupChannel(conn)
	if err != nil {
		log.Printf("RabbitMQ setup failed: %v", err)
		return
	}
	defer ch.Close()

	// manual ack: a message is only removed once processing finished, so
	// orders in flight are redelivered if the pod dies
	msgs, err := ch.Consume(queueName, "", false, false, false, false, nil)
	if err != nil {
		log.Printf("Consume error: %v", err)
		return
	}

	log.Println("Connected to RabbitMQ, consuming orders")
	consuming.Store(true)
	defer consuming.Store(false)

	var inflight sync.WaitGroup
	defer inflight.Wait()

	for {
		select {
		case <-ctx.Done():
			log.Println("Shutdown requested, waiting for in-flight orders")
			return
		case msg, ok := <-msgs:
			if !ok {
				log.Println("RabbitMQ delivery channel closed, reconnecting")
				return
			}
			inflight.Add(1)
			go func(d amqp.Delivery) {
				defer inflight.Done()
				processOrder(getOrderId(d.Body))
				// simulated failures are acked too: requeueing them would loop forever
				if err := d.Ack(false); err != nil {
					log.Printf("Ack failed: %v", err)
				}
			}(msg)
		}
	}
}

func consumeForever(ctx context.Context, uri string) {
	for ctx.Err() == nil {
		consumeOnce(ctx, uri)

		select {
		case <-ctx.Done():
		case <-time.After(2 * time.Second):
		}
	}
}

func getOrderId(order []byte) string {
	id := "unknown"

	var data map[string]interface{}
	err := json.Unmarshal(order, &data)
	if err != nil {
		return id
	}

	if val, ok := data["orderid"].(string); ok {
		id = val
	}

	return id
}

func processOrder(orderId string) {
	time.Sleep(time.Duration(40+rand.Int63n(60)) * time.Millisecond)

	if rand.Intn(100) < errorPercent {
		orderProcessingErrors.Inc()
		log.Printf("Order FAILED: %s", orderId)
	} else {
		ordersProcessed.Inc()
		log.Printf("Order OK: %s", orderId)
	}
}

func liveHandler(w http.ResponseWriter, r *http.Request) {
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(HealthResponse{Status: "alive"})
}

func readyHandler(w http.ResponseWriter, r *http.Request) {
	if !consuming.Load() {
		w.WriteHeader(http.StatusServiceUnavailable)
		json.NewEncoder(w).Encode(HealthResponse{Status: "not consuming"})
		return
	}
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(HealthResponse{Status: "ready"})
}

func getenvDefault(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func main() {
	amqpHost := getenvDefault("AMQP_HOST", "rabbitmq")

	// Same variables as the payment service; url.URL escapes special
	// characters in the password (e.g. '@', '!').
	amqpUri := (&url.URL{
		Scheme: "amqp",
		User:   url.UserPassword(getenvDefault("RABBITMQ_USER", "guest"), getenvDefault("RABBITMQ_PASS", "guest")),
		Host:   amqpHost + ":5672",
		Path:   "/",
	}).String()

	if ep := os.Getenv("DISPATCH_ERROR_PERCENT"); ep != "" {
		if v, err := strconv.Atoi(ep); err == nil {
			if v < 0 {
				v = 0
			}
			if v > 100 {
				v = 100
			}
			errorPercent = v
		}
	}

	log.Printf("Dispatch error percent: %d", errorPercent)

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	mux := http.NewServeMux()
	mux.Handle("/metrics", promhttp.Handler())
	mux.HandleFunc("/health/live", liveHandler)
	mux.HandleFunc("/health/ready", readyHandler)

	srv := &http.Server{
		Addr:              ":8080",
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
	}

	go func() {
		log.Println("HTTP server on :8080")
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatal(err)
		}
	}()

	log.Println("Dispatch service running...")
	consumeForever(ctx, amqpUri) // returns after SIGTERM once in-flight orders are acked

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Printf("HTTP shutdown: %v", err)
	}
	log.Println("Dispatch stopped")
}
