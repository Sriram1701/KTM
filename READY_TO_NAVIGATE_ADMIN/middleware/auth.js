// Authentication & Role-Based Access Control Middleware
const crypto = require('node:crypto');
const { JWT_SECRET, ROLE_PERMISSIONS, STRICT_ADMIN_EMAIL } = require('../config/constants');
const { db } = require('../config/database');

// Lightweight JWT sign/verify using node:crypto without external native deps
function createToken(payload, expiresInHours = 8) {
  const header = { alg: 'HS256', typ: 'JWT' };
  const exp = Math.floor(Date.now() / 1000) + (expiresInHours * 3600);
  const fullPayload = { ...payload, exp };

  const b64Header = Buffer.from(JSON.stringify(header)).toString('base64url');
  const b64Payload = Buffer.from(JSON.stringify(fullPayload)).toString('base64url');
  const signature = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(`${b64Header}.${b64Payload}`)
    .digest('base64url');

  return `${b64Header}.${b64Payload}.${signature}`;
}

function verifyToken(token) {
  try {
    const [b64Header, b64Payload, signature] = token.split('.');
    if (!b64Header || !b64Payload || !signature) return null;

    const expectedSignature = crypto
      .createHmac('sha256', JWT_SECRET)
      .update(`${b64Header}.${b64Payload}`)
      .digest('base64url');

    if (signature !== expectedSignature) return null;

    const payload = JSON.parse(Buffer.from(b64Payload, 'base64url').toString('utf8'));
    if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) {
      return null; // Expired
    }
    return payload;
  } catch (err) {
    return null;
  }
}

// Middleware: Require Valid Token
function requireAuth(req, res, next) {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Unauthorized: Missing or malformed authentication token' });
  }

  const token = authHeader.substring(7);
  const decoded = verifyToken(token);
  if (!decoded) {
    return res.status(401).json({ error: 'Unauthorized: Token is invalid or has expired' });
  }

  // Ensure user still exists, is active, and strictly matches STRICT_ADMIN_EMAIL
  const user = db.prepare('SELECT id, username, email, role, is_active FROM admin_users WHERE id = ?').get(decoded.id);
  if (!user || user.is_active !== 1) {
    return res.status(401).json({ error: 'Unauthorized: Account deactivated or does not exist' });
  }

  const tokenEmail = (decoded.email || '').trim().toLowerCase();
  const dbEmail = (user.email || '').trim().toLowerCase();
  if (tokenEmail !== STRICT_ADMIN_EMAIL || dbEmail !== STRICT_ADMIN_EMAIL) {
    return res.status(403).json({
      error: `Forbidden: Admin access is strictly restricted to ${STRICT_ADMIN_EMAIL}`
    });
  }

  req.user = { ...decoded, email: user.email, role: user.role };
  next();
}

// Middleware: Require Specific Permission
function requirePermission(permissionName) {
  return (req, res, next) => {
    if (!req.user) {
      return res.status(401).json({ error: 'Unauthorized: Authentication required' });
    }

    const permissions = ROLE_PERMISSIONS[req.user.role] || [];
    if (!permissions.includes(permissionName)) {
      return res.status(403).json({
        error: `Forbidden: Role '${req.user.role}' lacks permission '${permissionName}'`
      });
    }

    next();
  };
}

module.exports = {
  createToken,
  verifyToken,
  requireAuth,
  requirePermission
};
