// Authentication & Admin User Management Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db, hashPassword } = require('../config/database');
const { createToken, requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { rateLimiter } = require('../middleware/rateLimit');

// POST /api/v1/auth/login
router.post('/login', rateLimiter({ windowMs: 60000, maxRequests: 10, keyPrefix: 'auth_login' }), (req, res) => {
  const { username, password } = req.body;
  const ip = req.ip || req.connection.remoteAddress || '127.0.0.1';

  if (!username || !password) {
    return res.status(400).json({ error: 'Username and password are required' });
  }

  const user = db.prepare('SELECT * FROM admin_users WHERE username = ? OR email = ?').get(username, username);
  if (!user) {
    logAudit({ adminUsername: username, action: 'LOGIN_FAILED_USER_NOT_FOUND', entityType: 'auth', ip });
    return res.status(401).json({ error: 'Invalid username or password' });
  }

  if (user.is_active !== 1) {
    logAudit({ adminId: user.id, adminUsername: user.username, action: 'LOGIN_ATTEMPT_DEACTIVATED', entityType: 'auth', ip });
    return res.status(403).json({ error: 'This admin account has been deactivated' });
  }

  const inputHash = hashPassword(password, user.salt);
  if (inputHash !== user.password_hash) {
    logAudit({ adminId: user.id, adminUsername: user.username, action: 'LOGIN_FAILED_INVALID_PASSWORD', entityType: 'auth', ip });
    return res.status(401).json({ error: 'Invalid username or password' });
  }

  // Update last login timestamp
  const now = new Date().toISOString();
  db.prepare('UPDATE admin_users SET last_login_at = ? WHERE id = ?').run(now, user.id);

  // Generate 8-hour JWT token
  const token = createToken({
    id: user.id,
    username: user.username,
    role: user.role,
    full_name: user.full_name
  });

  logAudit({ adminId: user.id, adminUsername: user.username, action: 'LOGIN_SUCCESS', entityType: 'auth', ip });

  res.json({
    message: 'Authentication successful',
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

// POST /api/v1/auth/admins (Create New Admin - Super Admin only)
router.post('/admins', requireAuth, requirePermission('manage_admin_users'), (req, res) => {
  const { username, email, password, role, full_name } = req.body;

  if (!username || !email || !password || !role || !full_name) {
    return res.status(400).json({ error: 'All fields (username, email, password, role, full_name) are required' });
  }

  const validRoles = ['super_admin', 'admin', 'support_specialist', 'diagnostics_analyst', 'auditor'];
  if (!validRoles.includes(role)) {
    return res.status(400).json({ error: `Invalid role. Must be one of: ${validRoles.join(', ')}` });
  }

  const existing = db.prepare('SELECT id FROM admin_users WHERE username = ? OR email = ?').get(username, email);
  if (existing) {
    return res.status(409).json({ error: 'Username or email already exists' });
  }

  const salt = crypto.randomBytes(16).toString('hex');
  const passwordHash = hashPassword(password, salt);
  const id = `admin-${Date.now()}-${crypto.randomBytes(3).toString('hex')}`;
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO admin_users (id, username, email, password_hash, salt, role, full_name, is_active, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
  `).run(id, username, email, passwordHash, salt, role, full_name, now);

  logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'CREATE_ADMIN_USER',
    entityType: 'admin_users',
    entityId: id,
    details: `Created admin user ${username} with role ${role}`
  });

  res.status(201).json({
    message: 'Admin user created successfully',
    admin: { id, username, email, role, full_name, is_active: 1, created_at: now }
  });
});

// PATCH /api/v1/auth/admins/:id/status (Activate / Deactivate Admin)
router.patch('/admins/:id/status', requireAuth, requirePermission('manage_admin_users'), (req, res) => {
  const { id } = req.params;
  const { is_active } = req.body;

  if (id === req.user.id) {
    return res.status(400).json({ error: 'You cannot deactivate your own account' });
  }

  const target = db.prepare('SELECT * FROM admin_users WHERE id = ?').get(id);
  if (!target) {
    return res.status(404).json({ error: 'Admin user not found' });
  }

  db.prepare('UPDATE admin_users SET is_active = ? WHERE id = ?').run(is_active ? 1 : 0, id);

  logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: is_active ? 'ACTIVATE_ADMIN_USER' : 'DEACTIVATE_ADMIN_USER',
    entityType: 'admin_users',
    entityId: id,
    details: `Updated status for ${target.username} to ${is_active ? 'active' : 'inactive'}`
  });

  res.json({ message: `Admin ${target.username} ${is_active ? 'activated' : 'deactivated'} successfully` });
});

module.exports = router;
