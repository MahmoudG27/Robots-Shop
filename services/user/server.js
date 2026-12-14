'use strict';

const express = require('express');
const pino = require('pino');
const pinoHttp = require('pino-http');
const redis = require('redis');
const { MongoClient } = require('mongodb');
const client = require('prom-client');
const crypto = require('crypto');
const { promisify } = require('util');
const jwt = require('jsonwebtoken');
const rateLimit = require('express-rate-limit');

const scryptAsync = promisify(crypto.scrypt);

/* =========================
   Auth config
========================= */
// HS256 signing key shared by every user replica. Anyone who has it can mint
// tokens for any user, so it must come from a secret, never from the repo.
const JWT_SECRET = process.env.JWT_SECRET || '';
if (Buffer.byteLength(JWT_SECRET) < 32) {
  // eslint-disable-next-line no-console
  console.error('JWT_SECRET must be set and at least 32 bytes long');
  process.exit(1);
}

const JWT_ISSUER = 'robotshop-user';
const JWT_AUDIENCE = 'robotshop';
const ACCESS_TTL_SECONDS = Number(process.env.ACCESS_TOKEN_TTL_SECONDS || 15 * 60);
const REFRESH_TTL_SECONDS = Number(process.env.REFRESH_TOKEN_TTL_SECONDS || 7 * 24 * 3600);

// Secure cookies are only sent over HTTPS. Keep the default (true) once TLS
// is enabled; set COOKIE_SECURE=false while the site is served over plain HTTP.
const COOKIE_SECURE = process.env.COOKIE_SECURE !== 'false';

// The browser reaches this service under /api/user/ (web nginx strips it).
// The access cookie must reach every API (nginx checks it on cart, payment,
// shipping); the refresh cookie only needs the user API.
const ACCESS_COOKIE = 'rs_access';
const REFRESH_COOKIE = 'rs_refresh';
const ACCESS_COOKIE_PATH = '/api/';
const REFRESH_COOKIE_PATH = '/api/user/';

const GUEST_PREFIX = 'anonymous-';
const CART_HOST = process.env.CART_HOST || 'cart';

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

// Behind web nginx (and the ingress): take the client IP from
// X-Forwarded-For, but only trust in-cluster/private hops to set it.
app.set('trust proxy', process.env.TRUST_PROXY || 'loopback, linklocal, uniquelocal');

app.use(express.json({ limit: '10kb' }));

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

/* =========================
   Tokens & session cookies
========================= */
// Access token: short-lived JWT checked by web nginx (auth_request ->
// /auth/verify) on every route that carries a user id.
// Refresh token: random opaque value, stored (hashed) in Redis so it can be
// rotated on every use and revoked on logout.

function parseCookies(req) {
  const out = {};
  const header = req.headers.cookie;
  if (!header) return out;
  for (const part of header.split(';')) {
    const idx = part.indexOf('=');
    if (idx < 0) continue;
    const key = part.slice(0, idx).trim();
    if (!key || key in out) continue;
    try {
      out[key] = decodeURIComponent(part.slice(idx + 1).trim());
    } catch {
      // malformed value: ignore the cookie
    }
  }
  return out;
}

function signAccessToken(sub, guest) {
  return jwt.sign({ guest }, JWT_SECRET, {
    algorithm: 'HS256',
    subject: sub,
    issuer: JWT_ISSUER,
    audience: JWT_AUDIENCE,
    expiresIn: ACCESS_TTL_SECONDS
  });
}

// returns { sub, guest } or null (missing, expired, forged...)
function readAccessToken(req) {
  const token = parseCookies(req)[ACCESS_COOKIE];
  if (!token) return null;
  try {
    const claims = jwt.verify(token, JWT_SECRET, {
      algorithms: ['HS256'],
      issuer: JWT_ISSUER,
      audience: JWT_AUDIENCE,
      clockTolerance: 5
    });
    if (typeof claims.sub !== 'string' || !claims.sub) return null;
    return { sub: claims.sub, guest: claims.guest === true };
  } catch {
    return null;
  }
}

const refreshKey = (token) =>
  'refresh:' + crypto.createHash('sha256').update(token).digest('hex');

async function issueSession(res, sub, guest) {
  const refreshToken = crypto.randomBytes(32).toString('base64url');
  await redisClient.set(refreshKey(refreshToken), JSON.stringify({ sub, guest }), {
    EX: REFRESH_TTL_SECONDS
  });

  const base = { httpOnly: true, secure: COOKIE_SECURE, sameSite: 'strict' };
  res.cookie(ACCESS_COOKIE, signAccessToken(sub, guest), {
    ...base,
    path: ACCESS_COOKIE_PATH,
    maxAge: ACCESS_TTL_SECONDS * 1000
  });
  res.cookie(REFRESH_COOKIE, refreshToken, {
    ...base,
    path: REFRESH_COOKIE_PATH,
    maxAge: REFRESH_TTL_SECONDS * 1000
  });
}

function clearSessionCookies(res) {
  const base = { httpOnly: true, secure: COOKIE_SECURE, sameSite: 'strict' };
  res.clearCookie(ACCESS_COOKIE, { ...base, path: ACCESS_COOKIE_PATH });
  res.clearCookie(REFRESH_COOKIE, { ...base, path: REFRESH_COOKIE_PATH });
}

// Single use: GETDEL makes a refresh token unusable the moment it is redeemed,
// so a replayed (stolen) token fails. Returns { sub, guest } or null.
async function consumeRefreshToken(req) {
  const token = parseCookies(req)[REFRESH_COOKIE];
  if (!token) return null;
  const data = await redisClient.getDel(refreshKey(token));
  if (!data) return null;
  try {
    return JSON.parse(data);
  } catch {
    return null;
  }
}

async function newGuestSession(res) {
  const value = await redisClient.incr('anonymous-counter');
  const sub = `${GUEST_PREFIX}${value}`;
  await issueSession(res, sub, true);
  return sub;
}

// What the frontend needs to render the session
async function sessionView(sub, guest) {
  if (guest) return { uuid: sub, user: null };
  const user = mongoReady ? await usersCollection.findOne({ name: sub }) : null;
  return { uuid: sub, user: user ? publicUser(user) : { name: sub } };
}

// Move a guest's cart to the account that just logged in / registered.
// Runs server-side (cart /rename is not reachable from the browser), so a
// client can never rename somebody else's cart.
async function adoptGuestCart(req, previous, name) {
  if (!previous || !previous.guest) return;
  try {
    const r = await fetch(
      `http://${CART_HOST}:8080/rename/${encodeURIComponent(previous.sub)}/${encodeURIComponent(name)}`,
      { signal: AbortSignal.timeout(2000) }
    );
    if (!r.ok) req.log.warn({ status: r.status }, 'cart rename failed');
  } catch (err) {
    // the login itself still succeeds; the guest cart is just not carried over
    req.log.warn(err, 'cart rename failed');
  }
}

// Auth endpoints that change state accept JSON only. A cross-site HTML form
// cannot send application/json, so this blocks login/logout CSRF on top of
// the SameSite=Strict cookies.
function requireJson(req, res, next) {
  if (!req.is('application/json')) {
    return res.status(415).send('Content-Type must be application/json');
  }
  next();
}

// Slow down password guessing: only failed attempts count, per client IP.
const loginLimitMax = Number(process.env.LOGIN_RATE_LIMIT_MAX || 10);
const loginLimiter = loginLimitMax > 0
  ? rateLimit({
    windowMs: 15 * 60 * 1000,
    max: loginLimitMax,
    skipSuccessfulRequests: true,
    standardHeaders: true,
    legacyHeaders: false,
    message: 'too many failed attempts, try again later'
  })
  : (req, res, next) => next();

// Current session for the browser: reuses a valid access token, otherwise
// redeems the refresh token, otherwise starts a new guest session.
// (Kept at /uniqueid, the path the frontend and load-gen already call.)
app.get('/uniqueid', async (req, res) => {
  try {
    const current = readAccessToken(req);
    if (current) {
      return res.json(await sessionView(current.sub, current.guest));
    }

    const refreshed = await consumeRefreshToken(req);
    if (refreshed) {
      await issueSession(res, refreshed.sub, refreshed.guest);
      return res.json(await sessionView(refreshed.sub, refreshed.guest));
    }

    const sub = await newGuestSession(res);
    res.json({ uuid: sub, user: null });
  } catch (err) {
    req.log.error(err);
    res.status(500).send('session error');
  }
});

// Rotate the session: old refresh token out, new access + refresh token in.
app.post('/auth/refresh', requireJson, async (req, res) => {
  try {
    const refreshed = await consumeRefreshToken(req);
    if (!refreshed) {
      clearSessionCookies(res);
      return res.status(401).send('session expired');
    }
    await issueSession(res, refreshed.sub, refreshed.guest);
    res.json(await sessionView(refreshed.sub, refreshed.guest));
  } catch (err) {
    req.log.error(err);
    res.status(500).send('session error');
  }
});

app.post('/logout', requireJson, async (req, res) => {
  try {
    await consumeRefreshToken(req); // revoke it
  } catch (err) {
    req.log.error(err);
  }
  clearSessionCookies(res);
  res.status(204).end();
});

// Called by web nginx (auth_request) before every route that carries a user
// id: /api/cart/{cart,add,update}/:id, /api/payment/pay/:id,
// /api/shipping/confirm/:id, /api/user/history/:id.
// nginx sends the id from the URL in X-Owner-Id; it must be the token's
// subject. 401 = no valid token (frontend refreshes), 403 = someone else's id.
app.all('/auth/verify', (req, res) => {
  const session = readAccessToken(req);
  if (!session) return res.status(401).end();

  const ownerHeader = req.get('X-Owner-Id');
  // header bytes arrive as latin1; names are UTF-8
  const owner = ownerHeader ? Buffer.from(ownerHeader, 'latin1').toString('utf8') : '';
  if (!owner || owner !== session.sub) return res.status(403).end();

  res.set('X-User-Id', session.sub);
  res.status(204).end();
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

// Names end up in URLs, Redis keys and token subjects, so keep them simple.
// The guest prefix is reserved: registering "anonymous-12" would otherwise
// take over that guest's cart.
const NAME_RE = /^[A-Za-z0-9._-]{3,32}$/;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PASSWORD_MIN = 8;

// never send the password hash back to clients
function publicUser(user) {
  return { name: user.name, email: user.email };
}

// What the session was before this login/register (to carry a guest cart)
async function previousSession(req) {
  const current = readAccessToken(req);
  // the old refresh token is revoked either way: the new session replaces it
  const refreshed = await consumeRefreshToken(req);
  return current || refreshed;
}

// login
app.post('/login', loginLimiter, requireJson, async (req, res) => {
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

    const previous = await previousSession(req);
    await issueSession(res, user.name, false);
    await adoptGuestCart(req, previous, user.name);

    return res.json(publicUser(user));
  } catch (err) {
    req.log.error(err);
    res.status(500).send('login failed');
  }
});

// register (and log in)
app.post('/register', loginLimiter, requireJson, async (req, res) => {
  if (!mongoReady) return res.status(500).send('database not available');

  const body = req.body || {};
  const name = typeof body.name === 'string' ? body.name.trim() : '';
  const email = typeof body.email === 'string' ? body.email.trim() : '';
  const { password } = body;

  if (!NAME_RE.test(name) || name.toLowerCase().startsWith(GUEST_PREFIX)) {
    return res.status(400).send('name must be 3-32 letters, digits, . _ or -');
  }
  if (email.length > 200 || !EMAIL_RE.test(email)) {
    return res.status(400).send('a valid email is required');
  }
  if (typeof password !== 'string' || password.length < PASSWORD_MIN || password.length > 200) {
    return res.status(400).send(`password must be at least ${PASSWORD_MIN} characters`);
  }

  try {
    // only whitelisted fields are stored; the unique index on name guards races
    await usersCollection.insertOne({
      name,
      email,
      password: await hashPassword(password)
    });
  } catch (err) {
    if (err && err.code === 11000) {
      return res.status(409).send('name already exists');
    }
    req.log.error(err);
    return res.status(500).send('registration failed');
  }

  try {
    const previous = await previousSession(req);
    await issueSession(res, name, false);
    await adoptGuestCart(req, previous, name);
    res.status(201).json({ name, email });
  } catch (err) {
    req.log.error(err);
    // the account exists; the user can still log in normally
    res.status(500).send('registered, but login failed');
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
