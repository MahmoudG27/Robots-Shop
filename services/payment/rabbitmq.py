import json
import os
import threading

import pika


class Publisher:
    HOST = os.getenv('AMQP_HOST', 'rabbitmq')
    VIRTUAL_HOST = '/'
    EXCHANGE = 'robot-shop'
    TYPE = 'direct'
    QUEUE = 'orders'
    ROUTING_KEY = 'orders'

    def __init__(self, logger):
        self._logger = logger
        self._params = pika.ConnectionParameters(
            host=self.HOST,
            virtual_host=self.VIRTUAL_HOST,
            heartbeat=30,
            blocked_connection_timeout=30,
            credentials=pika.credentials.PlainCredentials(
                os.getenv('RABBITMQ_USER', 'guest'),
                os.getenv('RABBITMQ_PASS', 'guest')
            )
        )
        self._conn = None
        self._channel = None
        # pika's BlockingConnection is not thread-safe and uWSGI runs threads
        self._lock = threading.Lock()

    def _is_open(self):
        return (self._conn is not None and self._conn.is_open
                and self._channel is not None and self._channel.is_open)

    def _connect(self):
        self._conn = pika.BlockingConnection(self._params)
        self._channel = self._conn.channel()
        self._channel.exchange_declare(exchange=self.EXCHANGE, exchange_type=self.TYPE, durable=True)
        # Declare and bind the queue here too, with the same arguments as
        # dispatch, so orders published before dispatch starts are not dropped.
        self._channel.queue_declare(queue=self.QUEUE, durable=True)
        self._channel.queue_bind(queue=self.QUEUE, exchange=self.EXCHANGE, routing_key=self.ROUTING_KEY)
        self._logger.info('connected to broker')

    def _publish(self, msg, headers):
        self._channel.basic_publish(
            exchange=self.EXCHANGE,
            routing_key=self.ROUTING_KEY,
            properties=pika.BasicProperties(
                headers=headers,
                content_type='application/json',
                delivery_mode=pika.DeliveryMode.Persistent,  # survive broker restart
            ),
            body=json.dumps(msg).encode())
        self._logger.info('message sent')

    # Publish msg, reconnecting if necessary.
    def publish(self, msg, headers):
        with self._lock:
            if not self._is_open():
                self._connect()
            try:
                self._publish(msg, headers)
            except (pika.exceptions.AMQPConnectionError,
                    pika.exceptions.AMQPChannelError,
                    pika.exceptions.StreamLostError):
                # idle connections are dropped by the broker after missed
                # heartbeats; reconnect once and retry
                self._logger.info('reconnecting to queue')
                self._connect()
                self._publish(msg, headers)

    def close(self):
        with self._lock:
            if self._conn and self._conn.is_open:
                self._logger.info('closing queue connection')
                self._conn.close()
