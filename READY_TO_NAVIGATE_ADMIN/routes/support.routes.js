// Support Ticket Management Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { sanitizeText } = require('../middleware/sanitize');
const { rateLimiter } = require('../middleware/rateLimit');

// POST /api/v1/support/tickets (User submission from mobile app)
router.post('/tickets', rateLimiter({ windowMs: 60000, maxRequests: 10, keyPrefix: 'support_submit' }), async (req, res) => {
  const {
    riderName,
    contactEmail,
    bikeModel,
    appVersion = 'v1.0.0',
    category = 'Other',
    subject,
    description,
    priority = 'medium'
  } = req.body;

  if (!riderName || !subject || !description) {
    return res.status(400).json({ error: 'riderName, subject, and description are required' });
  }

  const validCategories = [
    'App Installation', 'Google Maps', 'Places Search', 'Bluetooth',
    'TFT Display', 'Voice Assistant', 'Bike Compatibility', 'Expenses',
    'Maintenance', 'Backup and Restore', 'Account and Profile', 'Other'
  ];
  const finalCategory = validCategories.includes(category) ? category : 'Other';

  const ticketId = `TCK-${Date.now().toString().slice(-6)}-${crypto.randomBytes(2).toString('hex').toUpperCase()}`;
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO support_tickets (ticket_id, rider_name, contact_email, bike_model, app_version, category, subject, description, priority, status, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'received', ?, ?)
  `).run(
    ticketId,
    riderName.trim(),
    contactEmail ? contactEmail.trim() : null,
    bikeModel ? bikeModel.trim() : null,
    appVersion,
    finalCategory,
    sanitizeText(subject.trim()),
    sanitizeText(description.trim()),
    priority,
    now,
    now
  );

  await syncRowToFirestore(db, 'support_tickets', ticketId);

  res.status(201).json({
    status: 'created',
    ticketId,
    createdAt: now,
    message: 'Support ticket successfully created and logged.'
  });
});

// GET /api/v1/support/tickets (Admin listing)
router.get('/tickets', requireAuth, requirePermission('view_support'), (req, res) => {
  const { category, status, priority, search = '', limit = 25, offset = 0 } = req.query;

  let query = 'SELECT * FROM support_tickets WHERE 1=1';
  const params = [];

  if (category && category !== 'all') {
    query += ' AND category = ?';
    params.push(category);
  }

  if (status && status !== 'all') {
    query += ' AND status = ?';
    params.push(status);
  }

  if (priority && priority !== 'all') {
    query += ' AND priority = ?';
    params.push(priority);
  }

  if (search.trim()) {
    query += ' AND (ticket_id LIKE ? OR subject LIKE ? OR rider_name LIKE ? OR bike_model LIKE ?)';
    const term = `%${search.trim()}%`;
    params.push(term, term, term, term);
  }

  const countQuery = query.replace('SELECT *', 'SELECT count(*) as count');
  const total = db.prepare(countQuery).get(...params).count;

  query += ' ORDER BY created_at DESC LIMIT ? OFFSET ?';
  params.push(parseInt(limit), parseInt(offset));

  const tickets = db.prepare(query).all(...params);

  res.json({
    tickets,
    pagination: {
      total,
      limit: parseInt(limit),
      offset: parseInt(offset)
    }
  });
});

// GET /api/v1/support/tickets/:id (Ticket Details & Real Replies History)
router.get('/tickets/:id', requireAuth, requirePermission('view_support'), (req, res) => {
  const ticket = db.prepare('SELECT * FROM support_tickets WHERE ticket_id = ?').get(req.params.id);
  if (!ticket) {
    return res.status(404).json({ error: 'Support ticket not found' });
  }

  const replies = db.prepare('SELECT * FROM ticket_replies WHERE ticket_id = ? ORDER BY created_at ASC').all(ticket.ticket_id);

  res.json({ ticket, replies });
});

// POST /api/v1/support/tickets/:id/replies (Add Real Reply / Internal Note)
router.post('/tickets/:id/replies', requireAuth, requirePermission('manage_support'), async (req, res) => {
  const { message, is_internal_note = 0 } = req.body;
  if (!message || message.trim().length === 0) {
    return res.status(400).json({ error: 'Reply message cannot be empty' });
  }

  const ticket = db.prepare('SELECT * FROM support_tickets WHERE ticket_id = ?').get(req.params.id);
  if (!ticket) {
    return res.status(404).json({ error: 'Support ticket not found' });
  }

  const replyId = `rep-${Date.now().toString().slice(-6)}-${crypto.randomBytes(2).toString('hex')}`;
  const now = new Date().toISOString();

  db.prepare(`
    INSERT INTO ticket_replies (reply_id, ticket_id, author_name, author_role, message, is_internal_note, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `).run(
    replyId,
    ticket.ticket_id,
    req.user.full_name || req.user.username,
    req.user.role,
    sanitizeText(message.trim()),
    is_internal_note ? 1 : 0,
    now
  );

  // Update ticket timestamp & status if appropriate
  let newStatus = ticket.status;
  if (!is_internal_note && ticket.status === 'received') {
    newStatus = 'underReview';
  }

  db.prepare('UPDATE support_tickets SET updated_at = ?, status = ? WHERE ticket_id = ?').run(now, newStatus, ticket.ticket_id);

  await syncRowToFirestore(db, 'ticket_replies', replyId);
  await syncRowToFirestore(db, 'support_tickets', ticket.ticket_id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: is_internal_note ? 'ADD_TICKET_INTERNAL_NOTE' : 'REPLY_TO_TICKET',
    entityType: 'support_tickets',
    entityId: ticket.ticket_id,
    details: is_internal_note ? 'Added internal support note' : 'Sent response to rider'
  });

  res.status(201).json({
    message: is_internal_note ? 'Internal note added' : 'Reply posted successfully',
    replyId,
    ticketStatus: newStatus
  });
});

// PATCH /api/v1/support/tickets/:id (Status / Assignment / Priority)
router.patch('/tickets/:id', requireAuth, requirePermission('manage_support'), async (req, res) => {
  const { status, assigned_to, priority, internal_notes } = req.body;
  const ticket = db.prepare('SELECT * FROM support_tickets WHERE ticket_id = ?').get(req.params.id);
  if (!ticket) {
    return res.status(404).json({ error: 'Support ticket not found' });
  }

  const now = new Date().toISOString();
  const newStatus = status || ticket.status;
  const newAssigned = assigned_to !== undefined ? assigned_to : ticket.assigned_to;
  const newPriority = priority || ticket.priority;
  const newNotes = internal_notes !== undefined ? internal_notes : ticket.internal_notes;

  db.prepare(`
    UPDATE support_tickets
    SET status = ?, assigned_to = ?, priority = ?, internal_notes = ?, updated_at = ?
    WHERE ticket_id = ?
  `).run(newStatus, newAssigned, newPriority, newNotes, now, ticket.ticket_id);

  await syncRowToFirestore(db, 'support_tickets', ticket.ticket_id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'UPDATE_TICKET_STATUS',
    entityType: 'support_tickets',
    entityId: ticket.ticket_id,
    details: `Updated ticket ${ticket.ticket_id} to status: ${newStatus}, priority: ${newPriority}`
  });

  res.json({ message: 'Ticket updated successfully', ticketId: ticket.ticket_id, status: newStatus });
});

module.exports = router;
