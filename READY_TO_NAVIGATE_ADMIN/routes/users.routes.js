// User Management & DPDP Act Data Privacy Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore, deleteFirestoreDoc } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { rateLimiter } = require('../middleware/rateLimit');

// POST /api/v1/users/register (From mobile app with rider consent, or manual admin add)
router.post('/register', rateLimiter({ windowMs: 60000, maxRequests: 30, keyPrefix: 'user_register' }), async (req, res) => {
  const { id: providedId, riderName, email, phone, bikeModel, bikeNickname, appVersion = 'v1.0.0' } = req.body;

  if (!riderName || riderName.trim().length === 0) {
    return res.status(400).json({ error: 'Rider name is required' });
  }

  const now = new Date().toISOString();
  const normalizedEmail = email && email.trim() ? email.trim().toLowerCase() : null;

  // Upsert if rider already exists by ID or email so app launches update rather than duplicate
  let existing = null;
  if (providedId && providedId.trim()) {
    existing = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(providedId.trim());
  }
  if (!existing && normalizedEmail) {
    existing = db.prepare('SELECT * FROM registered_riders WHERE LOWER(email) = ?').get(normalizedEmail);
  }

  if (existing) {
    db.prepare(`
      UPDATE registered_riders
      SET rider_name = ?,
          email = COALESCE(?, email),
          phone = COALESCE(?, phone),
          bike_model = COALESCE(?, bike_model),
          bike_nickname = COALESCE(?, bike_nickname),
          app_version = ?,
          last_active_at = ?
      WHERE id = ?
    `).run(
      riderName.trim(),
      normalizedEmail,
      phone ? phone.trim() : null,
      bikeModel ? bikeModel.trim() : null,
      bikeNickname ? bikeNickname.trim() : null,
      appVersion,
      now,
      existing.id
    );

    await syncRowToFirestore(db, 'registered_riders', existing.id);

    return res.status(200).json({
      message: 'Rider profile synchronized successfully',
      riderId: existing.id
    });
  }

  const id = (providedId && providedId.trim())
    ? providedId.trim()
    : `rider-${Date.now()}-${crypto.randomBytes(3).toString('hex')}`;

  db.prepare(`
    INSERT INTO registered_riders (id, rider_name, email, phone, bike_model, bike_nickname, app_version, status, registered_at, last_active_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, 'active', ?, ?)
  `).run(
    id,
    riderName.trim(),
    normalizedEmail,
    phone ? phone.trim() : null,
    bikeModel ? bikeModel.trim() : null,
    bikeNickname ? bikeNickname.trim() : null,
    appVersion,
    now,
    now
  );

  await syncRowToFirestore(db, 'registered_riders', id);

  res.status(201).json({
    message: 'Rider profile registered successfully',
    riderId: id
  });
});

// PATCH /api/v1/users/:id (Edit Rider Profile / Toggle Active or Inactive Status)
router.patch('/:id', requireAuth, requirePermission('manage_users'), async (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  const { riderName, email, phone, bikeModel, bikeNickname, status } = req.body || {};
  const validStatuses = ['active', 'inactive', 'deletion_pending'];
  if (status !== undefined && !validStatuses.includes(status)) {
    return res.status(400).json({ error: `Invalid status. Must be one of: ${validStatuses.join(', ')}` });
  }

  const nextName = riderName !== undefined ? riderName.trim() : user.rider_name;
  if (!nextName) {
    return res.status(400).json({ error: 'Rider name cannot be empty' });
  }

  const now = new Date().toISOString();
  db.prepare(`
    UPDATE registered_riders
    SET rider_name = ?,
        email = ?,
        phone = ?,
        bike_model = ?,
        bike_nickname = ?,
        status = ?,
        last_active_at = ?
    WHERE id = ?
  `).run(
    nextName,
    email !== undefined ? (email.trim() || null) : user.email,
    phone !== undefined ? (phone.trim() || null) : user.phone,
    bikeModel !== undefined ? (bikeModel.trim() || null) : user.bike_model,
    bikeNickname !== undefined ? (bikeNickname.trim() || null) : user.bike_nickname,
    status !== undefined ? status : user.status,
    now,
    user.id
  );

  await syncRowToFirestore(db, 'registered_riders', user.id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'USER_UPDATED',
    entityType: 'registered_riders',
    entityId: user.id,
    details: `Updated rider ${nextName} (${user.id}), status=${status !== undefined ? status : user.status}`
  });

  const updated = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(user.id);
  res.json({ message: 'Rider profile updated successfully', user: updated });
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
router.post('/:id/request-deletion', requireAuth, requirePermission('delete_users'), async (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  const now = new Date().toISOString();
  db.prepare("UPDATE registered_riders SET status = 'deletion_pending', deletion_requested_at = ? WHERE id = ?").run(now, user.id);

  await syncRowToFirestore(db, 'registered_riders', user.id);

  await logAudit({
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
router.delete('/:id/purge', requireAuth, requirePermission('delete_users'), async (req, res) => {
  const user = db.prepare('SELECT * FROM registered_riders WHERE id = ?').get(req.params.id);
  if (!user) {
    return res.status(404).json({ error: 'Rider account not found' });
  }

  db.prepare('DELETE FROM registered_riders WHERE id = ?').run(user.id);

  await deleteFirestoreDoc('registered_riders', user.id);

  await logAudit({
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
