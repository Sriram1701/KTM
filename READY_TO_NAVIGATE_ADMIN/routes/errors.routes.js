// Bug Tracking & Crash Analytics Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { sanitizeText } = require('../middleware/sanitize');
const { rateLimiter } = require('../middleware/rateLimit');

// POST /api/v1/errors/report (Ingestion from Flutter App)
router.post('/report', rateLimiter({ windowMs: 60000, maxRequests: 60, keyPrefix: 'errors_report' }), async (req, res) => {
  const {
    category = 'unknown',
    errorMessage,
    stackTrace,
    affectedModule = 'general',
    appVersion = 'v1.0.0',
    deviceModel = 'Smartphone',
    osVersion = 'Android',
    severity = 'medium'
  } = req.body;

  if (!errorMessage || errorMessage.trim().length === 0) {
    return res.status(400).json({ error: 'errorMessage is required' });
  }

  // 1. Sanitize error message and stack trace (strip tokens, keys, MAC addresses, phones)
  const cleanMessage = sanitizeText(errorMessage.trim());
  const cleanStackTrace = stackTrace ? sanitizeText(stackTrace) : null;

  // 2. Generate a fingerprint based on module + clean message structure to group duplicates
  const fingerprint = crypto.createHash('md5').update(`${affectedModule}:${cleanMessage.substring(0, 100)}`).digest('hex');
  const now = new Date().toISOString();

  // 3. Deduplicate / group
  const existing = db.prepare("SELECT error_id, occurrences FROM error_crash_reports WHERE fingerprint = ? AND status != 'closed'").get(fingerprint);

  if (existing) {
    db.prepare(`
      UPDATE error_crash_reports
      SET occurrences = occurrences + 1, last_seen_at = ?, app_version = ?, device_model = ?, os_version = ?
      WHERE error_id = ?
    `).run(now, appVersion, deviceModel, osVersion, existing.error_id);

    await syncRowToFirestore(db, 'error_crash_reports', existing.error_id);

    return res.status(200).json({
      status: 'grouped',
      errorId: existing.error_id,
      occurrences: existing.occurrences + 1
    });
  }

  const errorId = `bug-${Date.now().toString().slice(-6)}-${crypto.randomBytes(2).toString('hex')}`;
  const validSeverities = ['critical', 'high', 'medium', 'low'];
  const finalSeverity = validSeverities.includes(severity) ? severity : 'medium';

  db.prepare(`
    INSERT INTO error_crash_reports (error_id, fingerprint, category, error_message, sanitized_stack_trace, severity, affected_module, app_version, device_model, os_version, occurrences, status, first_seen_at, last_seen_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 'new', ?, ?)
  `).run(errorId, fingerprint, category, cleanMessage, cleanStackTrace, finalSeverity, affectedModule, appVersion, deviceModel, osVersion, now, now);

  await syncRowToFirestore(db, 'error_crash_reports', errorId);

  res.status(201).json({
    status: 'recorded',
    errorId,
    severity: finalSeverity,
    recordedAt: now
  });
});

// GET /api/v1/errors (Admin list with filtering)
router.get('/', requireAuth, requirePermission('view_bugs'), (req, res) => {
  const { category, severity, status, search = '', limit = 25, offset = 0 } = req.query;

  let query = 'SELECT * FROM error_crash_reports WHERE 1=1';
  const params = [];

  if (category && category !== 'all') {
    query += ' AND category = ?';
    params.push(category);
  }

  if (severity && severity !== 'all') {
    query += ' AND severity = ?';
    params.push(severity);
  }

  if (status && status !== 'all') {
    query += ' AND status = ?';
    params.push(status);
  }

  if (search.trim()) {
    query += ' AND (error_message LIKE ? OR affected_module LIKE ? OR error_id LIKE ?)';
    const term = `%${search.trim()}%`;
    params.push(term, term, term);
  }

  const countQuery = query.replace('SELECT *', 'SELECT count(*) as count');
  const total = db.prepare(countQuery).get(...params).count;

  query += ' ORDER BY last_seen_at DESC LIMIT ? OFFSET ?';
  params.push(parseInt(limit), parseInt(offset));

  const bugs = db.prepare(query).all(...params);

  res.json({
    bugs,
    pagination: {
      total,
      limit: parseInt(limit),
      offset: parseInt(offset)
    }
  });
});

// GET /api/v1/errors/:id (Detail page)
router.get('/:id', requireAuth, requirePermission('view_bugs'), (req, res) => {
  const bug = db.prepare('SELECT * FROM error_crash_reports WHERE error_id = ?').get(req.params.id);
  if (!bug) {
    return res.status(404).json({ error: 'Bug report not found' });
  }
  res.json({ bug });
});

// PATCH /api/v1/errors/:id (Status update, assignment, internal notes)
router.patch('/:id', requireAuth, requirePermission('manage_bugs'), async (req, res) => {
  const { status, assigned_to, resolution_notes, severity } = req.body;
  const bug = db.prepare('SELECT * FROM error_crash_reports WHERE error_id = ?').get(req.params.id);
  if (!bug) {
    return res.status(404).json({ error: 'Bug report not found' });
  }

  const newStatus = status || bug.status;
  const newAssigned = assigned_to !== undefined ? assigned_to : bug.assigned_to;
  const newNotes = resolution_notes !== undefined ? resolution_notes : bug.resolution_notes;
  const newSeverity = severity || bug.severity;

  db.prepare(`
    UPDATE error_crash_reports
    SET status = ?, assigned_to = ?, resolution_notes = ?, severity = ?
    WHERE error_id = ?
  `).run(newStatus, newAssigned, newNotes, newSeverity, bug.error_id);

  await syncRowToFirestore(db, 'error_crash_reports', bug.error_id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'UPDATE_BUG_REPORT',
    entityType: 'error_crash_reports',
    entityId: bug.error_id,
    details: `Updated status to ${newStatus}, assigned: ${newAssigned || 'unassigned'}`
  });

  res.json({ message: 'Bug report updated successfully', bugId: bug.error_id, status: newStatus });
});

module.exports = router;
