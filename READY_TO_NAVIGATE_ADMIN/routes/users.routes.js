// User Management & DPDP Act Data Privacy Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { rateLimiter } = require('../middleware/rateLimit');

// POST /api/v1/users/register (From mobile app with rider consent)
router.post('/register', rateLimiter({ windowMs: 60000, maxRequests: 20, keyPrefix: 'user_register' }), (req, res) => {
  const { riderName, email, phone, bikeModel, bikeNickname, appVersion = 'v1.0.0' } = req.body;

  if (!riderName || riderName.trim().length === 0) {
    return res.status(400).json({ error: 'Rider name is required' });
  }

  const now = new Date().toISOString();
  const id = `rider-${Date.now()}-${crypto.randomBytes(3).toString('hex')}`;

  db.prepare(`
    INSERT INTO registered_riders (id, rider_name, email, phone, bike_model, bike_nickname, app_version, status, registered_at, last_active_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, 'active', ?, ?)
  `).run(id, riderName.trim(), email || null, phone || null, bikeModel || null, bikeNickname || null, appVersion, now, now);

  res.status(201).json({
    message: 'Rider profile registered successfully',
    riderId: id
  });
});

// GET /api/v1/users (Admin Listing with Search, Filters & Pagination)
router.get('/', requireAuth, requirePermission('view_users'), (req, res) => {
  const { search = '', status = 'all', limit = 25, offset = 0 } = req.query;

  let query = 'SELECT * FROM registered_riders WHERE 1=1';
  const params = [];

  if (status !== 'all') {
    query += ' AND status = ?';
    params.push(status);
  }

  if (search.trim()) {
    query += ' AND (rider_name LIKE ? OR email LIKE ? OR bike_model LIKE ?)';
    const term = `%${search.trim()}%`;
    params.push(term, term, term);
  }

  const countQuery = query.replace('SELECT *', 'SELECT count(*) as count');
  const total = db.prepare(countQuery).get(...params).count;

  query += ' ORDER BY registered_at DESC LIMIT ? OFFSET ?';
  params.push(parseInt(limit), parseInt(offset));

  const users = db.prepare(query).all(...params);

  res.json({
    users,
    pagination: {
      total,
      limit: parseInt(limit),
      offset: parseInt(offset)
    }
  });
});

// GET /api/v1/users/:id (User Detail Page)
router.get('/:id', requireAuth, requirePermission('view_users'), (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  // Get associated diagnostic reports and support tickets
  const reports = db.prepare('SELECT report_id, app_version, bike_model, modules_passed, modules_failed, status, submitted_at FROM diagnostic_reports WHERE rider_id = ? ORDER BY submitted_at DESC LIMIT 10').all(user.id);
  const tickets = db.prepare('SELECT ticket_id, category, subject, priority, status, created_at FROM support_tickets WHERE rider_name = ? ORDER BY created_at DESC LIMIT 10').all(user.rider_name);

  res.json({
    user,
    reports,
    tickets
  });
});

// POST /api/v1/users/:id/request-deletion (DPDP Act Deletion Workflow)
router.post('/:id/request-deletion', requireAuth, requirePermission('delete_users'), (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  const now = new Date().toISOString();
  db.prepare("UPDATE registered_riders SET status = 'deletion_pending', deletion_requested_at = ? WHERE id = ?").run(now, user.id);

  logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'USER_DELETION_REQUESTED',
    entityType: 'registered_riders',
    entityId: user.id,
    details: `Initiated DPDP Act deletion workflow for rider ${user.rider_name} (${user.id})`
  });

  res.json({ message: 'User marked for deletion pending audit verification', riderId: user.id, requestedAt: now });
});

// DELETE /api/v1/users/:id/purge (Permanent Deletion)
router.delete('/:id/purge', requireAuth, requirePermission('delete_users'), (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  db.prepare('DELETE FROM registered_riders WHERE id = ?').run(user.id);

  logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'USER_PERMANENTLY_PURGED',
    entityType: 'registered_riders',
    entityId: user.id,
    details: `Permanently deleted user records for rider ${user.rider_name}`
  });

  res.json({ message: `Rider account ${user.id} has been permanently deleted in compliance with privacy regulations.` });
});

module.exports = router;
