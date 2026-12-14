'use strict';

const express = require('express');
const redis = require('redis');
const axios = require('axios');
const pino = require('pino');
const pinoHttp = require('pino-http');
const promClient = require('prom-client');
const logger = pino({ level: 'info' });

// ---------- Prometheus ----------
const register = new promClient.Registry();
promClient.collectDefaultMetrics({ register });

const itemsAddedCounter = new promClient.Counter({
  name: 'cart_items_added_total',
  help: 'Total number of items added to cart',
  labelNames: ['service'],
  registers: [register]
});

const httpRequestsTotal = new promClient.Counter({
  name: 'http_requests_total',
  help: 'Total HTTP requests',
  labelNames: ['service', 'method', 'route', 'status'],
  registers: [register]
});

const httpRequestDuration = new promClient.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration',
  labelNames: ['service', 'method', 'route', 'status'],
  buckets: [0.1, 0.3, 0.5, 1, 2, 5],
  registers: [register]
});

// ---------- Config ----------
function validateEnv() {
  if (!process.env.REDIS_HOST) {
    logger.warn('REDIS_HOST not set, using default');
  }
  if (!process.env.CATALOGUE_HOST) {
    logger.warn('CATALOGUE_HOST not set, using default');
  }
}

validateEnv();

const redisHost = process.env.REDIS_HOST || 'redis';
const catalogueHost = process.env.CATALOGUE_HOST || 'catalogue';

let redisConnected = false;

// ---------- App ----------
const app = express();

// Requests reach cart through web nginx (and ingress in k8s), so the socket IP
// is always the proxy's. Trust private-network hops so req.ip resolves to the
// first public address in X-Forwarded-For — otherwise every client shares one
// rate-limit bucket.
app.set('trust proxy', process.env.TRUST_PROXY || 'loopback, linklocal, uniquelocal');

// ---------- Metrics ----------
// Label by the matched route pattern (/cart/:id), never the raw path —
// raw paths contain cart ids and SKUs and would explode label cardinality.
function routeLabel(req) {
  return req.route ? (req.baseUrl || '') + req.route.path : 'unmatched';
}

app.use((req, res, next) => {
  const end = httpRequestDuration.startTimer();

  res.on('finish', () => {
    const labels = {
      service: 'cart',
      method: req.method,
      route: routeLabel(req),
      status: res.statusCode
    };
    httpRequestsTotal.inc(labels);
    end(labels);
  });

  next();
});

// ---------- Security ----------

app.use((req, res, next) => {
  res.set('X-Content-Type-Options', 'nosniff');
  res.set('X-Frame-Options', 'DENY');
  next();
});

// ---------- Request ID ----------

const { randomUUID } = require('crypto');

app.use((req, res, next) => {
  const requestId = randomUUID();
  req.id = requestId;
  res.set('X-Request-ID', requestId);
  next();
});

// ---------- Logger ----------

app.use(pinoHttp({
  logger,
  genReqId: (req) => req.id
}));

// ---------- Body parsing ----------

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// ---------- Timeout ----------

app.use((req, res, next) => {
  res.setTimeout(5000, () => {
    if (!res.headersSent) {
      logger.warn('Request timeout');
      res.status(408).send('Request Timeout');
    }
  });
  next();
});

// No CORS headers: the browser reaches this API same-origin through web
// nginx (/api/cart/...), so cross-origin access is neither needed nor allowed.

// ---------- Rate limit ----------

const rateLimit = require('express-rate-limit');

const rateLimitMax = Number(process.env.RATE_LIMIT_MAX || 100);

if (rateLimitMax > 0) {
  const limiter = rateLimit({
    windowMs: 60 * 1000,
    max: rateLimitMax
  });

  app.use('/cart', limiter);
  app.use('/add', limiter);
  app.use('/update', limiter);
  app.use('/shipping', limiter);
}

// Backstop: log instead of letting a stray rejection kill every pod at once.
process.on('unhandledRejection', (err) => {
  logger.error(err, 'unhandled promise rejection');
});

// ---------- Redis ----------
const redisClient = redis.createClient({
  url: `redis://${redisHost}:6379`
});

redisClient.on('error', (err) => {
  logger.error(err, 'Redis error');
});

redisClient.on('ready', () => {
  logger.info('Redis connected');
  redisConnected = true;
});

redisClient.on('end', () => {
  logger.warn('Redis disconnected');
  redisConnected = false;
});

redisClient.on('reconnecting', () => {
  logger.info('Redis reconnecting...');
});

(async () => {
  try {
    await redisClient.connect();
  } catch (err) {
    logger.error(err, 'Redis initial connection failed');
  }
})();

// ---------- Routes ----------
// The timeout middleware may already have answered 408 while a handler was
// still waiting on Redis/catalogue. Any later res.send() then throws
// ERR_HTTP_HEADERS_SENT into the catch block; answering again from there would
// throw out of the async handler and (Node >= 15) crash the process.
function fail(req, res, err) {
  if (res.headersSent) {
    req.log.warn({ err }, 'handler finished after the response was sent (timeout)');
    return;
  }
  req.log.error(err);
  res.status(500).send('internal error');
}

app.get('/rename/:from/:to', async (req, res) => {
  try {
    // RENAME is atomic and keeps the TTL; a missing source cart is not an error
    await redisClient.rename(req.params.from, req.params.to);
    res.send('OK');
  } catch (err) {
    if (err && /no such key/i.test(err.message)) {
      return res.send('OK');
    }
    fail(req, res, err);
  }
});

app.get('/cart/:id', async (req, res) => {
  try {
    const data = await redisClient.get(req.params.id);
    if (!data) return res.status(404).send('cart not found');
    res.json(JSON.parse(data));
  } catch (err) {
    fail(req, res, err);
  }
});

app.delete('/cart/:id', async (req, res) => {
  try {
    const result = await redisClient.del(req.params.id);
    if (result === 0) return res.status(404).send('cart not found');
    res.send('OK');
  } catch (err) {
    fail(req, res, err);
  }
});

app.get('/add/:id/:sku/:qty', async (req, res) => {
  const qty = Number(req.params.qty);
  if (!Number.isInteger(qty) || qty < 1) {
    return res.status(400).send('quantity must be a positive number');
  }

  try {
    let product;
    try {
      product = await getProduct(req.params.sku);
    } catch (err) {
      req.log.error(err, 'catalogue unavailable');
      return res.status(503).send('catalogue unavailable');
    }
    if (!product) return res.status(404).send('product not found');
    if (product.instock === 0) return res.status(404).send('out of stock');

    const data = await redisClient.get(req.params.id);
    const cart = data
      ? JSON.parse(data)
      : { total: 0, tax: 0, items: [] };

    const item = {
      qty,
      sku: req.params.sku,
      name: product.name,
      price: product.price,
      subtotal: qty * product.price
    };

    cart.items = mergeList(cart.items, item, qty);
    cart.total = calcTotal(cart.items);
    cart.tax = calcTax(cart.total);

    await saveCart(req.params.id, cart);
    itemsAddedCounter.labels('cart').inc(qty);

    res.json(cart);
  } catch (err) {
    fail(req, res, err);
  }
});

// set the quantity of an item already in the cart; qty 0 removes it
app.get('/update/:id/:sku/:qty', async (req, res) => {
  const qty = Number(req.params.qty);
  if (!Number.isInteger(qty) || qty < 0) {
    return res.status(400).send('quantity must be zero or a positive number');
  }

  try {
    const data = await redisClient.get(req.params.id);
    if (!data) return res.status(404).send('cart not found');

    const cart = JSON.parse(data);
    cart.items = cart.items || [];

    const item = cart.items.find(i => i.sku === req.params.sku);
    if (!item) return res.status(404).send('not in cart');

    if (qty === 0) {
      cart.items = cart.items.filter(i => i.sku !== req.params.sku);
    } else {
      item.qty = qty;
      item.subtotal = item.price * qty;
    }

    cart.total = calcTotal(cart.items);
    cart.tax = calcTax(cart.total);

    await saveCart(req.params.id, cart);
    res.json(cart);
  } catch (err) {
    fail(req, res, err);
  }
});

// Internal: called by the shipping service, which computes the cost server-side.
// Blocked from the public internet in web nginx (/api/cart/shipping/).
app.post('/shipping/:id', async (req, res) => {
  const body = req.body || {};
  const cost = Number(body.cost);
  if (!Number.isFinite(cost) || cost < 0) {
    return res.status(400).send('invalid shipping cost');
  }

  try {
    const data = await redisClient.get(req.params.id);
    if (!data) return res.status(404).send('cart not found');

    const cart = JSON.parse(data);
    cart.items = cart.items || [];

    // store only known fields
    cart.shipping = {
      cityId: body.cityId,
      distance: Number(body.distance) || 0,
      cost,
      location: typeof body.location === 'string' ? body.location.slice(0, 200) : ''
    };

    const existing = cart.items.find(i => i.sku === 'SHIP');
    if (existing) {
      existing.qty = 1;
      existing.price = cost;
      existing.subtotal = cost;
    } else {
      cart.items.push({
        qty: 1,
        sku: 'SHIP',
        name: 'Shipping',
        price: cost,
        subtotal: cost
      });
    }

    cart.total = calcTotal(cart.items);
    cart.tax = calcTax(cart.total);

    await saveCart(req.params.id, cart);
    res.json(cart);
  } catch (err) {
    fail(req, res, err);
  }
});

// ---------- Catalogue client ----------

const axiosInstance = axios.create({
  timeout: 5000
});

// ---------- Health ----------

app.get('/health/live', (req, res) => {
  res.send('OK');
});

// Readiness checks only Redis. Catalogue is deliberately not checked: if it
// were, a catalogue outage would pull every cart pod out of the Service too
// (cascading failure), and /add already reports catalogue errors as 503.
app.get('/health/ready', async (req, res) => {
  // fail fast: while disconnected the client queues commands, so ping() would
  // hang until the request timeout instead of answering the probe
  if (!redisClient.isReady) {
    return res.status(503).json({ redis: 'down' });
  }

  try {
    await redisClient.ping();
    res.send('Ready');
  } catch (err) {
    logger.error(err, 'Readiness check failed');
    res.status(503).json({ redis: redisConnected ? 'ok' : 'down' });
  }
});

// ---------- Metrics ----------
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

// ---------- Helpers ----------
function mergeList(list, product, qty) {
  const existing = list.find(i => i.sku === product.sku);
  if (existing) {
    existing.qty += qty;
    existing.subtotal = existing.qty * existing.price;
  } else {
    list.push(product);
  }
  return list;
}

function calcTotal(list) {
  return list.reduce((sum, i) => sum + i.subtotal, 0);
}

function calcTax(total) {
  return total - total / 1.2;
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

// Returns the product, or null if catalogue says it does not exist.
// Throws if catalogue is unreachable / erroring after retries.
async function getProduct(sku, retries = 3) {
  try {
    const res = await axiosInstance.get(
      `http://${catalogueHost}:8080/product/${encodeURIComponent(sku)}`
    );
    return res.data;
  } catch (err) {
    const status = err.response && err.response.status;

    // 4xx is a definitive answer - retrying will not change it
    if (status && status >= 400 && status < 500) {
      return null;
    }

    if (retries > 0) {
      await sleep(300);
      return getProduct(sku, retries - 1);
    }
    logger.error(err, 'Catalogue failed after retries');
    throw err;
  }
}

async function saveCart(id, cart) {
  await redisClient.setEx(id, 3600, JSON.stringify(cart));
}

// ---------- Start ----------
const port = process.env.CART_SERVER_PORT || 8080;

const server = app.listen(port, () => {
  logger.info(`Cart service started on port ${port}`);
});

let shuttingDown = false;

function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info(`${signal} received. Shutting down...`);

  // force exit if in-flight requests do not finish in time
  setTimeout(() => process.exit(1), 10000).unref();

  server.close(async () => {
    try {
      await redisClient.quit();
      process.exit(0);
    } catch (err) {
      logger.error(err);
      process.exit(1);
    }
  });
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
