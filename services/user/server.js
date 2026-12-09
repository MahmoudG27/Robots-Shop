'use strict';

const express = require('express');
const pino = require('pino');
const pinoHttp = require('pino-http');
const redis = require('redis');
const { MongoClient } = require('mongodb');
const client = require('prom-client');
const crypto = require('crypto');
const { promisify } = require('util');

const scryptAsync = promisify(crypto.scrypt);

/* =========================
   Logger
========================= */
const logger = pino({ level: 'info' });
const expLogger = pinoHttp({ logger });

/* =========================
   Prometheus
========================= */
const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total HTTP requests',
  labelNames: ['service', 'method', 'route', 'status'],
  registers: [register]
});

const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration',
  labelNames: ['service', 'method', 'route', 'status'],
  buckets: [0.1, 0.3, 0.5, 1, 2, 5],
  registers: [register]
});

// ---------- App ----------
const app = express();
app.use(expLogger);

app.use(express.urlencoded({ extended: true }));
app.use(express.json());

// No CORS headers: the browser reaches this API same-origin through web nginx.

// ---------- Metrics ----------
// Label by the matched route pattern (/product/:sku), never the raw path —
// raw paths contain ids/search text and would explode label cardinality.
function routeLabel(req) {
  return req.route ? (req.baseUrl || '') + req.route.path : 'unmatched';
}

app.use((req, res, next) => {
  const end = httpRequestDuration.startTimer();

  res.on('finish', () => {
    const labels = {
      service: 'user',
      method: req.method,
      route: routeLabel(req),
      status: res.statusCode
    };
    httpRequestsTotal.inc(labels);
    end(labels);
  });

  next();
});

/* =========================
   Redis
========================= */
const redisClient = redis.createClient({
  url: `redis://${process.env.REDIS_HOST || 'redis'}:6379`
});

let redisReady = false;

redisClient.on('error', (err) => logger.error(err, 'Redis error'));

redisClient.on('ready', () => {
  redisReady = true;
  logger.info('Redis connected');
});

redisClient.on('end', () => {
  redisReady = false;
  logger.warn('Redis disconnected');
});

redisClient.on('reconnecting', () => {
  redisReady = false;
  logger.info('Redis reconnecting...');
});

(async () => {
  try {
    await redisClient.connect();
  } catch (err) {
    logger.error(err, 'Redis connection failed');
  }
})();

/* =========================
   MongoDB
========================= */
const mongoUrl = process.env.MONGO_URL || 'mongodb://mongodb:27017';

const mongoClient = new MongoClient(mongoUrl);

let db;
let usersCollection;
let ordersCollection;

let mongoConnected = false;
let mongoReady = false;

async function connectMongo() {
  try {
    await mongoClient.connect();
    db = mongoClient.db('users');
    usersCollection = db.collection('users');
    ordersCollection = db.collection('orders');

    // register relies on this to reject duplicate names atomically
    await usersCollection.createIndex(
      { name: 1 },
      { unique: true, name: 'user_unique_index' }
    );

    mongoConnected = true;
    mongoReady = true;

    logger.info('MongoDB connected');
  } catch (err) {
    mongoConnected = false;
    mongoReady = false;

    logger.error(err, 'MongoDB connection failed, retrying...');
    setTimeout(connectMongo, 2000);
  }
}

connectMongo();

/* =========================
   Health endpoints
========================= */

// Liveness
app.get('/health/live', (req, res) => {
  res.send('OK');
});

// Readiness
app.get('/health/ready', (req, res) => {
  if (mongoReady && redisReady) {
    return res.send('Ready');
  }

  return res.status(500).json({
    mongo: mongoReady ? 'up' : 'down',
    redis: redisReady ? 'up' : 'down'
  });
});

// Debug health
app.get('/health', (req, res) => {
  res.json({
    live: true,
    mongo: mongoConnected,
    redis: redisReady
  });
});

/* =========================
   Metrics
========================= */
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

/* =========================
   Routes
========================= */

// unique id
app.get('/uniqueid', async (req, res) => {
  try {
    const value = await redisClient.incr('anonymous-counter');
    res.json({ uuid: `anonymous-${value}` });
  } catch (err) {
    logger.error(err);
    res.status(500).send('Redis error');
  }
});

// check user
app.get('/check/:id', async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  try {
    const user = await usersCollection.findOne({ name: req.params.id });
    return user ? res.send('OK') : res.status(404).send('user not found');
  } catch (err) {
    logger.error(err);
    res.status(500).send('internal error');
  }
});

// ---------- Password hashing (scrypt, built into Node) ----------
// Stored format: scrypt$<salt hex>$<hash hex>
const SCRYPT_KEYLEN = 64;

async function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = await scryptAsync(password, salt, SCRYPT_KEYLEN);
  return `scrypt$${salt.toString('hex')}$${hash.toString('hex')}`;
}

async function verifyPassword(password, stored) {
  if (typeof stored !== 'string') return false;

  if (!stored.startsWith('scrypt$')) {
    // legacy plaintext record (e.g. seed data) - compare in constant time
    const a = Buffer.from(password);
    const b = Buffer.from(stored);
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  }

  const [, saltHex, hashHex] = stored.split('$');
  const expected = Buffer.from(hashHex, 'hex');
  const actual = await scryptAsync(password, Buffer.from(saltHex, 'hex'), expected.length);
  return crypto.timingSafeEqual(actual, expected);
}

function isNonEmptyString(v, max = 100) {
  return typeof v === 'string' && v.trim().length > 0 && v.length <= max;
}

// never send the password hash back to clients
function publicUser(user) {
  return { name: user.name, email: user.email };
}

// login
app.post('/login', async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  const { name, password } = req.body || {};
  if (!isNonEmptyString(name) || !isNonEmptyString(password, 200)) {
    return res.status(400).send('name and password are required');
  }

  try {
    const user = await usersCollection.findOne({ name });

    if (!user || !(await verifyPassword(password, user.password))) {
      return res.status(401).send('incorrect name or password');
    }

    // upgrade legacy plaintext passwords on successful login
    if (!String(user.password).startsWith('scrypt$')) {
      await usersCollection.updateOne(
        { _id: user._id },
        { $set: { password: await hashPassword(password) } }
      );
    }

    return res.json(publicUser(user));
  } catch (err) {
    logger.error(err);
    res.status(500).send('login failed');
  }
});

// register
app.post('/register', async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  const { name, email, password } = req.body || {};
  if (!isNonEmptyString(name) || !isNonEmptyString(email, 200) || !isNonEmptyString(password, 200)) {
    return res.status(400).send('name, email and password are required');
  }

  try {
    // only whitelisted fields are stored; the unique index on name guards races
    await usersCollection.insertOne({
      name: name.trim(),
      email: email.trim(),
      password: await hashPassword(password)
    });
    res.send('OK');
  } catch (err) {
    if (err && err.code === 11000) {
      return res.status(400).send('name already exists');
    }
    logger.error(err);
    res.status(500).send('registration failed');
  }
});

// record an order in the user's history (called by payment)
app.post('/order/:id', async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  if (!req.body || typeof req.body.orderid !== 'string') {
    return res.status(400).send('orderid is required');
  }

  try {
    const user = await usersCollection.findOne({ name: req.params.id });
    if (!user) return res.status(404).send('user not found');

    await ordersCollection.updateOne(
      { name: req.params.id },
      { $push: { history: req.body } },
      { upsert: true }
    );
    res.send('OK');
  } catch (err) {
    logger.error(err);
    res.status(500).send('failed to save order');
  }
});

// order history for a user
app.get('/history/:id', async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  try {
    const doc = await ordersCollection.findOne(
      { name: req.params.id },
      { projection: { _id: 0 } }
    );
    res.json(doc || { name: req.params.id, history: [] });
  } catch (err) {
    logger.error(err);
    res.status(500).send('failed to load history');
  }
});

/* =========================
   Start server
========================= */
const port = process.env.USER_SERVER_PORT || 8080;

const server = app.listen(port, () => {
  logger.info(`User service started on port ${port}`);
});

/* =========================
   Graceful shutdown
========================= */
let shuttingDown = false;

function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info(`${signal} received, shutting down...`);

  // force exit if in-flight requests do not finish in time
  setTimeout(() => process.exit(1), 10000).unref();

  // stop accepting connections, let in-flight requests finish, then close clients
  server.close(async () => {
    try {
      await mongoClient.close();
      if (redisClient.isOpen) await redisClient.quit();
      process.exit(0);
    } catch (err) {
      logger.error(err);
      process.exit(1);
    }
  });
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
