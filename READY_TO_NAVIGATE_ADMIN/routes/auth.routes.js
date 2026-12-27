// Authentication & Strict Single-Gmail Google Access Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db, hashPassword } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { STRICT_ADMIN_EMAIL, GOOGLE_CLIENT_ID } = require('../config/constants');
const { createToken, requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { rateLimiter } = require('../middleware/rateLimit');

const GOOGLE_CERTS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
let cachedCerts = null;
let cachedCertsExpiresAt = 0;
let customCertsFetcher = null;

function setGoogleCertsFetcherForTesting(fetcher) {
  customCertsFetcher = fetcher;
  cachedCerts = null;
  cachedCertsExpiresAt = 0;
}

async function fetchGoogleJwks(forceRefresh = false) {
  if (customCertsFetcher) {
    return customCertsFetcher();
  }
  const now = Date.now();
  if (!forceRefresh && cachedCerts && now < cachedCertsExpiresAt) {
    return cachedCerts;
  }
  const res = await fetch(GOOGLE_CERTS_URL);
  if (!res.ok) {
    throw new Error(`Unable to fetch Google public keys (HTTP ${res.status})`);
  }
  const data = await res.json();
  cachedCerts = data;
  cachedCertsExpiresAt = now + 3600 * 1000;
  return data;
}

async function verifyGoogleIdToken(idToken) {
  if (!idToken || typeof idToken !== 'string') {
    throw new Error('Missing Google ID token');
  }
  const parts = idToken.split('.');
  if (parts.length !== 3) {
    throw new Error('Malformed Google ID token');
  }

  const [b64Header, b64Payload, b64Sig] = parts;
  const header = JSON.parse(Buffer.from(b64Header, 'base64url').toString('utf8'));
  const payload = JSON.parse(Buffer.from(b64Payload, 'base64url').toString('utf8'));

  if (header.alg !== 'RS256' || !header.kid) {
    throw new Error('Unsupported Google ID token signature algorithm');
  }

  let jwks = await fetchGoogleJwks(false);
  let jwk = (jwks.keys || []).find((k) => k.kid === header.kid);
  if (!jwk) {
    jwks = await fetchGoogleJwks(true);
    jwk = (jwks.keys || []).find((k) => k.kid === header.kid);
  }
  if (!jwk) {
    throw new Error('Google signing key not found');
  }

  const publicKey = crypto.createPublicKey({ key: jwk, format: 'jwk' });
  const verifier = crypto.createVerify('RSA-SHA256');
  verifier.update(`${b64Header}.${b64Payload}`);
  verifier.end();

  const signatureValid = verifier.verify(publicKey, Buffer.from(b64Sig, 'base64url'));
  if (!signatureValid) {
    throw new Error('Invalid Google ID token signature');
  }

  const validIssuers = ['accounts.google.com', 'https://accounts.google.com'];
  if (!validIssuers.includes(payload.iss)) {
    throw new Error('Invalid Google token issuer');
  }

  if (payload.aud !== GOOGLE_CLIENT_ID) {
    throw new Error('Google token audience mismatch');
  }

  const nowSeconds = Math.floor(Date.now() / 1000);
  if (!payload.exp || payload.exp < nowSeconds) {
    throw new Error('Google ID token has expired');
  }

  if (payload.email_verified !== true) {
    throw new Error('Google email address is not verified');
  }

  return payload;
}

// GET /api/v1/auth/google-config (Public config for Admin Google Sign-In UI)
router.get('/google-config', (req, res) => {
  res.json({
    clientId: GOOGLE_CLIENT_ID,
    allowedEmail: STRICT_ADMIN_EMAIL
  });
});

// POST /api/v1/auth/google (Direct passwordless Google Sign-In — STRICTLY lovelysriram1712@gmail.com only)
router.post('/google', rateLimiter({ windowMs: 60000, maxRequests: 15, keyPrefix: 'auth_google' }), async (req, res) => {
  const { credential } = req.body || {};
  const ip = req.ip || req.connection?.remoteAddress || '127.0.0.1';

  let payload;
  try {
    payload = await verifyGoogleIdToken(credential);
  } catch (err) {
    logAudit({
      adminUsername: 'unverified_google_attempt',
      action: 'GOOGLE_TOKEN_INVALID',
      entityType: 'auth',
      details: err.message,
      ip
    });
    return res.status(401).json({ error: `Google authentication failed: ${err.message}` });
  }

  const email = (payload.email || '').trim().toLowerCase();

  // STRICT SINGLE-GMAIL ACCESS RULE
  if (email !== STRICT_ADMIN_EMAIL) {
    logAudit({
      adminUsername: email || 'unknown',
      action: 'LOGIN_DENIED_UNAUTHORIZED_EMAIL',
      entityType: 'auth',
      details: `Blocked admin login attempt from unauthorized Gmail: ${email}`,
      ip
    });
    return res.status(403).json({
      error: `Access denied: ${email || 'This account'} is not authorized. Only ${STRICT_ADMIN_EMAIL} can access this admin panel.`
    });
  }

  const now = new Date().toISOString();
  let user = db.prepare('SELECT * FROM admin_users WHERE LOWER(email) = ?').get(STRICT_ADMIN_EMAIL);

  if (!user) {
    const salt = crypto.randomBytes(16).toString('hex');
    const passwordHash = hashPassword(crypto.randomBytes(32).toString('hex'), salt);
    const id = 'admin-super-primary';
    const fullName = payload.name || 'Primary Admin';
    db.prepare(`
      INSERT INTO admin_users (id, username, email, password_hash, salt, role, full_name, is_active, created_at, last_login_at)
      VALUES (?, ?, ?, ?, ?, 'super_admin', ?, 1, ?, ?)
    `).run(id, STRICT_ADMIN_EMAIL, STRICT_ADMIN_EMAIL, passwordHash, salt, fullName, now, now);
    user = db.prepare('SELECT * FROM admin_users WHERE id = ?').get(id);
  } else {
    const fullName = payload.name || user.full_name || 'Primary Admin';
    db.prepare("UPDATE admin_users SET is_active = 1, role = 'super_admin', full_name = ?, last_login_at = ? WHERE id = ?")
      .run(fullName, now, user.id);
    user = db.prepare('SELECT * FROM admin_users WHERE id = ?').get(user.id);
  }

  const token = createToken({
    id: user.id,
    username: user.username,
    email: user.email,
    role: user.role,
    full_name: user.full_name
  });

  await syncRowToFirestore(db, 'admin_users', user.id);

  await logAudit({
    adminId: user.id,
    adminUsername: user.email,
    action: 'LOGIN_SUCCESS_GOOGLE',
    entityType: 'auth',
    details: `Passwordless Google Sign-In succeeded for ${user.email}`,
    ip
  });

  res.json({
    message: 'Google authentication successful',
    token,
    user: {
      id: user.id,
      username: user.username,
      email: user.email,
      role: user.role,
      full_name: user.full_name,
      last_login_at: now
    }
  });
});

// POST /api/v1/auth/login (Strictly disabled under passwordless single-Gmail rule)
router.post('/login', rateLimiter({ windowMs: 60000, maxRequests: 10, keyPrefix: 'auth_login' }), (req, res) => {
  const ip = req.ip || req.connection?.remoteAddress || '127.0.0.1';
  const attempted = req.body?.username || 'unknown';
  logAudit({
    adminUsername: attempted,
    action: 'PASSWORD_LOGIN_BLOCKED',
    entityType: 'auth',
    details: 'Password login blocked by strict single-Gmail Google policy',
    ip
  });
  return res.status(403).json({
    error: `Password login is disabled. Only ${STRICT_ADMIN_EMAIL} can sign in directly via Google.`
  });
});

// GET /api/v1/auth/me (Current Authenticated Admin Profile)
router.get('/me', requireAuth, (req, res) => {
  const user = db.prepare('SELECT id, username, email, role, full_name, is_active, last_login_at, created_at FROM admin_users WHERE id = ?').get(req.user.id);
  if (!user) {
    return res.status(404).json({ error: 'User not found' });
  }
  res.json({ user });
});

// GET /api/v1/auth/admins (List All Admins - Super Admin only)
router.get('/admins', requireAuth, requirePermission('manage_admin_users'), (req, res) => {
  const admins = db.prepare('SELECT id, username, email, role, full_name, is_active, last_login_at, created_at FROM admin_users ORDER BY created_at DESC').all();
  res.json({ admins });
});

// POST /api/v1/auth/admins (Strictly blocks provisioning any other Gmail account)
router.post('/admins', requireAuth, requirePermission('manage_admin_users'), (req, res) => {
  const { email } = req.body || {};
  const normalizedEmail = (email || '').trim().toLowerCase();
  if (normalizedEmail !== STRICT_ADMIN_EMAIL) {
    return res.status(403).json({
      error: `Strict policy: Only ${STRICT_ADMIN_EMAIL} is permitted as an administrator.`
    });
  }
  return res.status(409).json({
    error: `${STRICT_ADMIN_EMAIL} is already provisioned as the sole Super Admin.`
  });
});

// PATCH /api/v1/auth/admins/:id/status (Activate / Deactivate Admin)
router.patch('/admins/:id/status', requireAuth, requirePermission('manage_admin_users'), (req, res) => {
  const { id } = req.params;
  if (id === req.user.id) {
    return res.status(400).json({ error: 'You cannot deactivate your own account' });
  }
  return res.status(403).json({
    error: `Strict policy: Only ${STRICT_ADMIN_EMAIL} may remain active.`
  });
});

router.setGoogleCertsFetcherForTesting = setGoogleCertsFetcherForTesting;
module.exports = router;
