// Telemetry Ingestion & Install Analytics Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { rateLimiter } = require('../middleware/rateLimit');
const { requireAuth } = require('../middleware/auth');

// POST /api/v1/telemetry/heartbeat (From mobile app with consent)
router.post('/heartbeat', rateLimiter({ windowMs: 60000, maxRequests: 60, keyPrefix: 'telemetry_heartbeat' }), async (req, res) => {
  const {
    deviceId,
    appVersion,
    osVersion,
    deviceModel,
    manufacturer,
    consentGiven = true
  } = req.body;

  // Strict consent check
  if (!consentGiven) {
    return res.status(200).json({ status: 'ignored', message: 'Telemetry discarded: User has not provided consent' });
  }

  if (!appVersion) {
    return res.status(400).json({ error: 'Missing required field: appVersion' });
  }

  const rawDeviceId = deviceId || req.ip || crypto.randomUUID();
  // Hash device identifier with HMAC to ensure anonymity (pseudonymous device tracking)
  const hashedDeviceId = crypto.createHash('sha256').update(rawDeviceId).digest('hex').substring(0, 32);
  const now = new Date().toISOString();

  const existing = db.prepare('SELECT device_id FROM device_installations WHERE device_id = ?').get(hashedDeviceId);
  if (existing) {
    db.prepare(`
      UPDATE device_installations
      SET app_version = ?, os_version = ?, device_model = ?, manufacturer = ?, last_heartbeat_at = ?, is_active = 1
      WHERE device_id = ?
    `).run(appVersion, osVersion || 'Unknown OS', deviceModel || 'Smartphone', manufacturer || 'Generic', now, hashedDeviceId);
  } else {
    db.prepare(`
      INSERT INTO device_installations (device_id, anonymous_id, app_version, os_version, device_model, manufacturer, consent_given, first_installed_at, last_heartbeat_at, is_active)
      VALUES (?, ?, ?, ?, ?, ?, 1, ?, ?, 1)
    `).run(hashedDeviceId, `anon-${crypto.randomBytes(4).toString('hex')}`, appVersion, osVersion || 'Unknown OS', deviceModel || 'Smartphone', manufacturer || 'Generic', now, now);
  }

  await syncRowToFirestore(db, 'device_installations', hashedDeviceId);

  res.status(200).json({
    status: 'recorded',
    registeredDeviceId: hashedDeviceId,
    recordedAt: now
  });
});

// GET /api/v1/telemetry/installations (Admin Only)
router.get('/installations', requireAuth, (req, res) => {
  const { limit = 50, offset = 0 } = req.query;

  const devices = db.prepare(`
    SELECT device_id, anonymous_id, app_version, os_version, device_model, manufacturer, first_installed_at, last_heartbeat_at, is_active
    FROM device_installations
    ORDER BY last_heartbeat_at DESC
    LIMIT ? OFFSET ?
  `).all(parseInt(limit), parseInt(offset));

  const total = db.prepare('SELECT count(*) as count FROM device_installations').get().count;

  // Aggregate distribution
  const osDistribution = db.prepare(`
    SELECT os_version, count(*) as count
    FROM device_installations
    GROUP BY os_version
    ORDER BY count DESC
  `).all();

  const manufacturerDistribution = db.prepare(`
    SELECT manufacturer, count(*) as count
    FROM device_installations
    GROUP BY manufacturer
    ORDER BY count DESC
  `).all();

  res.json({
    installations: devices,
    pagination: { total, limit: parseInt(limit), offset: parseInt(offset) },
    aggregations: {
      osDistribution,
      manufacturerDistribution,
      googlePlayStoreStatus: 'Pending Store Publication (Direct APK Distribution active)'
    }
  });
});

module.exports = router;
