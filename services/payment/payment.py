import atexit
import os
import sys
import time
import logging
import uuid
import json
import requests
import signal
import socket

from urllib.parse import quote

from flask import Flask, Response, g, request, jsonify
from werkzeug.exceptions import HTTPException

from rabbitmq import Publisher

from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST

# =========================
# App setup
# =========================
app = Flask(__name__)
app.logger.setLevel(logging.INFO)

# =========================
# Config (env-based)
# =========================
CART = os.getenv('CART_HOST', 'cart')
USER = os.getenv('USER_HOST', 'user')
# Set to "none" to skip the external gateway call (e.g. under load testing,
# so a load test does not send traffic to a real third-party site).
PAYMENT_GATEWAY = os.getenv('PAYMENT_GATEWAY', 'https://paypal.com/')

PAYMENT_DELAY_MS = int(os.getenv('PAYMENT_DELAY_MS', '0'))
PORT = int(os.getenv("SHOP_PAYMENT_PORT", "8080"))

# =========================
# Prometheus Metrics
# =========================

# HTTP metrics
REQUEST_COUNT = Counter(
    'payment_requests_total',
    'Total HTTP requests',
    ['method', 'endpoint', 'status']
)

REQUEST_LATENCY = Histogram(
    'payment_request_latency_seconds',
    'Request latency in seconds',
    ['endpoint']
)

# Business metrics
SOLD_COUNTER = Counter(
    'payment_items_sold_total',
    'Total number of items sold'
)

UNITS_SOLD = Histogram(
    'payment_units_sold',
    'Units sold per order',
    buckets=(1, 2, 5, 10, 100)
)

CART_VALUE = Histogram(
    'payment_cart_value',
    'Cart total value',
    buckets=(100, 200, 500, 1000, 2000, 5000, 10000)
)

# =========================
# Middleware (metrics)
# =========================
@app.before_request
def before_request():
    g.start_time = time.time()


def endpoint_label():
    # route pattern (/pay/<id>), never the raw path: raw paths contain user
    # ids and would explode Prometheus label cardinality
    return request.url_rule.rule if request.url_rule else 'unmatched'


@app.after_request
def after_request(response):
    endpoint = endpoint_label()

    REQUEST_COUNT.labels(
        request.method,
        endpoint,
        response.status_code
    ).inc()

    start = g.get('start_time')
    if start is not None:
        REQUEST_LATENCY.labels(endpoint).observe(time.time() - start)

    return response


# =========================
# HTTP helper with retry
# =========================
def http_get(url, retries=3, timeout=2):
    last_err = None
    for _ in range(retries):
        try:
            return requests.get(url, timeout=timeout)
        except Exception as err:
            last_err = err
            time.sleep(0.3)
    raise last_err


def http_post(url, data, headers=None, retries=3, timeout=2):
    last_err = None
    for _ in range(retries):
        try:
            return requests.post(url, data=data, headers=headers, timeout=timeout)
        except Exception as err:
            last_err = err
            time.sleep(0.3)
    raise last_err


def http_delete(url, retries=3, timeout=2):
    last_err = None
    for _ in range(retries):
        try:
            return requests.delete(url, timeout=timeout)
        except Exception as err:
            last_err = err
            time.sleep(0.3)
    raise last_err


# =========================
# RabbitMQ
# =========================
publisher = Publisher(app.logger)


# =========================
# Error handler
# =========================
@app.errorhandler(Exception)
def exception_handler(err):
    # let Flask/werkzeug HTTP errors (404, 405, ...) keep their status
    if isinstance(err, HTTPException):
        return err
    app.logger.exception(err)
    return 'internal error', 500


# =========================
# Health endpoints
# =========================
@app.route('/health/live', methods=['GET'])
def live():
    return 'OK', 200


# Readiness checks only payment's own dependency, the broker. cart and user are
# deliberately not checked: their outage would otherwise pull every payment pod
# out of the Service as well (cascading failure), and /pay already reports
# their errors itself.
@app.route('/health/ready', methods=['GET'])
def ready():
    try:
        with socket.create_connection((Publisher.HOST, 5672), timeout=1):
            pass
        return 'Ready', 200
    except OSError as err:
        app.logger.error(f"Readiness failed: broker unreachable: {err}")
        return 'Not Ready', 503


# =========================
# Metrics endpoint
# =========================
@app.route('/metrics', methods=['GET'])
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


# =========================
# Payment endpoint
# =========================
@app.route('/pay/<id>', methods=['POST'])
def pay(id):
    app.logger.info(f'payment for {id}')
    safe_id = quote(id, safe='')

    # Load the cart from the cart service. The request body is ignored: the
    # client must not be able to choose its own items or total.
    try:
        req = http_get(f'http://{CART}:8080/cart/{safe_id}')
    except Exception as err:
        app.logger.error(f'cart lookup failed: {err}')
        return 'cart service unavailable', 500

    if req.status_code == 404:
        return 'cart not found', 404
    if req.status_code != 200:
        app.logger.error(f'cart lookup returned {req.status_code}')
        return 'cart service error', 500

    cart = req.json()

    # validate cart: at least one product (not just the SHIP line) and a
    # confirmed shipping address
    items = cart.get('items', [])
    has_shipping = any(item.get('sku') == 'SHIP' for item in items)

    if cart.get('total', 0) == 0 or not has_shipping or countItems(items) <= 0:
        return 'cart not valid', 400

    # registered user or guest? Only a definite 404 means guest: any other
    # answer (e.g. 500 while user's DB is down) must not silently drop the
    # order from a registered user's history.
    try:
        req = http_get(f'http://{USER}:8080/check/{safe_id}')
    except Exception as err:
        app.logger.error(f'user check failed: {err}')
        return 'user service unavailable', 500

    if req.status_code == 200:
        anonymous_user = False
    elif req.status_code == 404:
        anonymous_user = True
    else:
        app.logger.error(f'user check returned {req.status_code}')
        return 'user service error', 500

    # payment gateway call
    if PAYMENT_GATEWAY.lower() != 'none':
        try:
            req = http_get(PAYMENT_GATEWAY)
        except Exception as err:
            app.logger.error(f'payment gateway failed: {err}')
            return 'payment gateway unavailable', 500

        if req.status_code != 200:
            app.logger.error(f'payment gateway returned {req.status_code}')
            return 'payment error', 502

    # order id
    orderid = str(uuid.uuid4())

    queueOrder({
        'orderid': orderid,
        'user': id,
        'cart': cart
    })

    # metrics (only once the order is actually queued)
    item_count = countItems(cart.get('items', []))
    SOLD_COUNTER.inc(item_count)
    UNITS_SOLD.observe(item_count)
    CART_VALUE.observe(cart.get('total', 0))

    # order history
    if not anonymous_user:
        try:
            req = http_post(
                f'http://{USER}:8080/order/{safe_id}',
                data=json.dumps({'orderid': orderid, 'cart': cart}),
                headers={'Content-Type': 'application/json'}
            )
        except Exception as err:
            app.logger.error(f'order history failed: {err}')
            return 'user service unavailable', 500

        if req.status_code != 200:
            app.logger.error(f'order history update failed: {req.status_code} {req.text}')
            return 'order history error', 500

    # delete cart. The order is already placed at this point, so a failure here
    # must not be reported as a failed payment (the client might pay again);
    # the leftover cart expires on its own in cart's Redis TTL.
    try:
        req = http_delete(f'http://{CART}:8080/cart/{safe_id}')
        if req.status_code != 200:
            app.logger.warning(f'cart delete returned {req.status_code} for order {orderid}')
    except Exception as err:
        app.logger.warning(f'cart delete failed for order {orderid}: {err}')

    return jsonify({'orderid': orderid})


# =========================
# Queue order
# =========================
def queueOrder(order):
    app.logger.info('queue order')

    time.sleep(PAYMENT_DELAY_MS / 1000)

    publisher.publish(order, {})


# =========================
# Helpers
# =========================
def countItems(items):
    return sum(
        item.get('qty', 0)
        for item in items
        if item.get('sku') != 'SHIP'
    )


# =========================
# Graceful shutdown
# =========================
# Under uWSGI the master owns signal handling (die-on-term in payment.ini), so
# we only hook process exit. Signal handlers are installed only for the
# `python payment.py` dev server.
def close_publisher():
    app.logger.info("Shutting down payment service...")
    publisher.close()


try:
    import uwsgi  # noqa: F401  (only importable inside uWSGI)
    RUNNING_UNDER_UWSGI = True
except ImportError:
    RUNNING_UNDER_UWSGI = False

atexit.register(close_publisher)

if not RUNNING_UNDER_UWSGI:
    def shutdown_handler(signum, frame):
        sys.exit(0)  # triggers atexit

    signal.signal(signal.SIGTERM, shutdown_handler)
    signal.signal(signal.SIGINT, shutdown_handler)


# =========================
# Start server
# =========================
if __name__ == "__main__":
    app.logger.info(f'Payment gateway {PAYMENT_GATEWAY}')
    app.logger.info(f'Starting on port {PORT}')

    app.run(host='0.0.0.0', port=PORT)