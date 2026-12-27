// Broadcast Notifications & Maintenance Announcements Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore, deleteFirestoreDoc } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');

// GET /api/v1/notifications
router.get('/', requireAuth, (req, res) => {
  const announcements = db.prepare('SELECT * FROM announcements ORDER BY created_at DESC').all();
  res.json({ announcements });
});

// POST /api/v1/notifications (Admin publish announcement)
router.post('/', requireAuth, requirePermission('manage_announcements'), async (req, res) => {
  const { title, message, category = 'general', targetVersion, scheduledAt } = req.body;

  if (!title || !message) {
    return res.status(400).json({ error: 'Title and message are required' });
  }

  const id = `ann-${Date.now().toString().slice(-6)}-${crypto.randomBytes(2).toString('hex')}`;
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO announcements (id, title, message, category, target_version, is_active, scheduled_at, created_at)
    VALUES (?, ?, ?, ?, ?, 1, ?, ?)
  `).run(id, title.trim(), message.trim(), category, targetVersion || null, scheduledAt || null, now);

  await syncRowToFirestore(db, 'announcements', id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'CREATE_ANNOUNCEMENT',
    entityType: 'announcements',
    entityId: id,
    details: `Created announcement: ${title} (${category})`
  });

  res.status(201).json({ message: 'Announcement created successfully', announcementId: id });
});

// DELETE /api/v1/notifications/:id
router.delete('/:id', requireAuth, requirePermission('manage_announcements'), async (req, res) => {
  db.prepare('DELETE FROM announcements WHERE id = ?').run(req.params.id);

  await deleteFirestoreDoc('announcements', req.params.id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'DELETE_ANNOUNCEMENT',
    entityType: 'announcements',
    entityId: req.params.id,
    details: 'Removed broadcast announcement'
  });

  res.json({ message: 'Announcement deleted' });
});

module.exports = router;
