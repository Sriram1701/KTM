// System Health, Audit Logs, and Data Export Routes
const express = require('express');
const router = express.Router();
const fs = require('node:fs');
const path = require('node:path');
const { db, IS_SERVERLESS } = require('../config/database');
const { getFirestoreStatus } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');

// GET /api/v1/system/health (System Health Probe)
router.get('/health', (req, res) => {
  const start = Date.now();
  let dbStatus = 'HEALTHY';
  let dbError = null;

  try {
    db.prepare('SELECT 1').get();
  } catch (err) {
    dbStatus = 'FAILED';
    dbError = err.message;
  }
  const latencyMs = Date.now() - start;

  const fsStatus = getFirestoreStatus();
  const isPersistentCloud = fsStatus.connected;
  const isEphemeral = IS_SERVERLESS && !isPersistentCloud;

  res.json({
    status: dbStatus === 'HEALTHY' ? 'HEALTHY' : 'DEGRADED',
    timestamp: new Date().toISOString(),
    uptimeSeconds: Math.floor(process.uptime()),
    database: {
      engine: isPersistentCloud
        ? `Firebase Cloud Firestore + SQLite (${process.version})`
        : (IS_SERVERLESS
            ? `node:sqlite (${process.version}, serverless /tmp)`
            : `node:sqlite (${process.version}, local SQLite)`),
      status: dbStatus,
      isEphemeralServerless: isEphemeral,
      firestoreConnected: isPersistentCloud,
      latencyMs,
      error: dbError
    },
    services: [
      { name: 'REST API Ingestion', status: 'HEALTHY', latencyMs: 2 },
      {
        name: isPersistentCloud
          ? 'Firebase Cloud Firestore (Persistent)'
          : (IS_SERVERLESS ? 'SQLite Storage (Serverless /tmp)' : 'SQLite Storage (Local File)'),
        status: dbStatus,
        latencyMs,
        note: isPersistentCloud
          ? 'Synced with ready-to-navigate Cloud Firestore'
          : (IS_SERVERLESS
              ? 'Temporary /tmp storage resets on cold starts. Set FIREBASE_SERVICE_ACCOUNT_JSON in Vercel to persist.'
              : 'Persisted to local admin_control_center.db')
      },
      { name: 'Authentication & Session Service', status: 'HEALTHY', latencyMs: 1 },
      { name: 'Diagnostic Ingestion Queue', status: 'HEALTHY', latencyMs: 1 },
      { name: 'Google Play Console API', status: 'NOT_CONNECTED', note: 'Pending Google Play Store publication' },
      { name: 'Firebase Cloud Messaging (FCM)', status: 'NOT_CONNECTED', note: 'Configure server credentials to enable push' }
    ],
    memoryUsageMB: Math.round(process.memoryUsage().rss / 1024 / 1024)
  });
});

// GET /api/v1/system/audit-logs (Security Audit Trail)
router.get('/audit-logs', requireAuth, requirePermission('view_audit_logs'), (req, res) => {
  const { search = '', limit = 50, offset = 0 } = req.query;

  let query = 'SELECT * FROM system_audit_logs WHERE 1=1';
  const params = [];

  if (search.trim()) {
    query += ' AND (admin_username LIKE ? OR action LIKE ? OR details LIKE ?)';
    const term = `%${search.trim()}%`;
    params.push(term, term, term);
  }

  const countQuery = query.replace('SELECT *', 'SELECT count(*) as count');
  const total = db.prepare(countQuery).get(...params).count;

  query += ' ORDER BY timestamp DESC LIMIT ? OFFSET ?';
  params.push(parseInt(limit), parseInt(offset));

  const logs = db.prepare(query).all(...params);

  res.json({
    logs,
    pagination: {
      total,
      limit: parseInt(limit),
      offset: parseInt(offset)
    }
  });
});

// Helper: JSON to CSV converter
function jsonToCsv(items) {
  if (!items || items.length === 0) return '';
  const headers = Object.keys(items[0]);
  const rows = items.map(item =>
    headers
      .map(h => {
        let val = item[h];
        if (val === null || val === undefined) return '""';
        val = String(val).replace(/"/g, '""');
        return `"${val}"`;
      })
      .join(',')
  );
  return [headers.join(','), ...rows].join('\r\n');
}

// GET /api/v1/system/export/:type (Export Reports to CSV or JSON)
router.get('/export/:type', requireAuth, requirePermission('export_reports'), (req, res) => {
  const { type } = req.params;
  const { format = 'csv' } = req.query;

  let data = [];
  let filename = `ready-to-navigate-${type}-${new Date().toISOString().split('T')[0]}`;

  switch (type) {
    case 'users':
      data = db.prepare('SELECT id, rider_name, email, phone, bike_model, app_version, status, registered_at, last_active_at FROM registered_riders').all();
      break;
    case 'diagnostics':
      data = db.prepare('SELECT report_id, device_id, app_version, bike_model, modules_passed, modules_failed, modules_warning, bluetooth_status, maps_status, voice_status, status, submitted_at FROM diagnostic_reports').all();
      break;
    case 'bugs':
      data = db.prepare('SELECT error_id, category, error_message, severity, affected_module, app_version, device_model, occurrences, status, first_seen_at, last_seen_at FROM error_crash_reports').all();
      break;
    case 'tickets':
      data = db.prepare('SELECT ticket_id, rider_name, category, subject, priority, status, created_at, updated_at FROM support_tickets').all();
      break;
    case 'compatibility':
      data = db.prepare('SELECT bike_model, ble_success_count, ble_fail_count, tft_success_count, tft_fail_count, compatibility_status, last_reported_at FROM bike_compatibility').all();
      break;
    case 'audit-logs':
      data = db.prepare('SELECT log_id, admin_username, action, entity_type, entity_id, details, ip_address, timestamp FROM system_audit_logs').all();
      break;
    default:
      return res.status(400).json({ error: `Invalid export type: ${type}. Choose from: users, diagnostics, bugs, tickets, compatibility, audit-logs` });
  }

  logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'EXPORT_DATA',
    entityType: type,
    details: `Exported ${data.length} records as ${format.toUpperCase()}`
  });

  if (format === 'json') {
    res.setHeader('Content-Type', 'application/json');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}.json"`);
    return res.send(JSON.stringify(data, null, 2));
  } else {
    const csv = jsonToCsv(data);
    res.setHeader('Content-Type', 'text/csv');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}.csv"`);
    return res.send(csv);
  }
});

module.exports = router;
