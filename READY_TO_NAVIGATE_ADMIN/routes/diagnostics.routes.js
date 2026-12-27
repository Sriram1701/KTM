// READY TO NAVIGATE – Diagnostic Report Center Routes
const express = require('express');
const router = express.Router();
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');
const { sanitizeObject } = require('../middleware/sanitize');
const { rateLimiter } = require('../middleware/rateLimit');

// Status Normalizer: ensures New / Reviewing / Resolved for API consumers
function normalizeStatus(s) {
  if (!s) return 'New';
  const lower = s.toLowerCase();
  if (lower === 'new' || lower === 'received') return 'New';
  if (lower === 'reviewing' || lower === 'underreview' || lower === 'troubleshootingsuggested') return 'Reviewing';
  if (lower === 'resolved' || lower === 'closed') return 'Resolved';
  return s;
}

// Map user-facing status to DB check constraint ('received', 'underReview', 'resolved')
function dbStatus(s) {
  if (!s) return 'received';
  const lower = s.toLowerCase();
  if (lower === 'new' || lower === 'received') return 'received';
  if (lower === 'reviewing' || lower === 'underreview' || lower === 'troubleshootingsuggested') return 'underReview';
  if (lower === 'resolved' || lower === 'closed') return 'resolved';
  return 'received';
}

// Automatic Problem Identification Engine
function detectRecurringProblems(report, rawData) {
  const problems = [];
  const appId = report.app_id || report.device_id || 'RTR-USER-UNKNOWN';
  const raw = rawData || {};
  const logs = raw.categorizedLogs || raw.categoryLogs || {};

  // 1. Bluetooth Connection Failures
  const bleLogs = logs.bluetooth || logs.bluetoothLogs || [];
  const bleErrors = bleLogs.filter(e => e.severity === 'error' || (e.eventType && e.eventType.toLowerCase().includes('fail')) || (e.eventType && e.eventType.toLowerCase().includes('disconnect')));
  if (bleErrors.length > 0 || (report.bluetooth_status && report.bluetooth_status.toLowerCase().includes('fail'))) {
    problems.push({
      category: 'Bluetooth',
      title: 'Bluetooth BLE Connection Failure',
      severity: bleErrors.length > 1 ? 'critical' : 'warning',
      timestamp: bleErrors[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: `${bleErrors.length > 0 ? bleErrors.length : 1} BLE GATT failure(s) or dropped connection during motorcycle pairing.`
    });
  }

  // 2. GPS & Location Failures
  const gpsLogs = logs.gps || logs.gpsLogs || [];
  const gpsErrors = gpsLogs.filter(e => e.severity === 'error' || (e.eventType && (e.eventType.toLowerCase().includes('denied') || e.eventType.toLowerCase().includes('disabled'))));
  if (gpsErrors.length > 0 || (raw.permissionsStatus && raw.permissionsStatus.locationServices === false)) {
    problems.push({
      category: 'GPS & Location',
      title: 'GPS Service / Location Permission Failure',
      severity: 'high',
      timestamp: gpsErrors[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: 'Location service switched off or fine location permission unavailable during navigation.'
    });
  }

  // 3. Navigation Synchronization Failures
  const navLogs = logs.navigation || logs.navigationLogs || [];
  const navErrors = navLogs.filter(e => e.severity === 'error' || (e.eventType && (e.eventType.toLowerCase().includes('fail') || e.eventType.toLowerCase().includes('sync'))));
  if (navErrors.length > 0) {
    problems.push({
      category: 'Navigation',
      title: 'Navigation Route Synchronization Interrupted',
      severity: 'high',
      timestamp: navErrors[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: `${navErrors.length} navigation route sync failure(s) detected between Google Maps & dashboard.`
    });
  }

  // 4. TFT / GATT Communication Errors
  const tftLogs = logs.tftGatt || logs.tftLogs || [];
  const tftErrors = tftLogs.filter(e => e.severity === 'error' || (e.eventType && (e.eventType.toLowerCase().includes('gatt') || e.eventType.toLowerCase().includes('crc') || e.eventType.toLowerCase().includes('bccu'))));
  if (tftErrors.length > 0) {
    problems.push({
      category: 'TFT / GATT',
      title: 'TFT Dashboard Communication Error',
      severity: 'critical',
      timestamp: tftErrors[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: `${tftErrors.length} TFT/BCCU packet transmission error(s) or CRC mismatch recorded.`
    });
  }

  // 5. Ride Recording Interruptions
  const rideLogs = logs.rideRecording || logs.rideLogs || [];
  const rideErrors = rideLogs.filter(e => e.severity === 'error' || (e.eventType && e.eventType.toLowerCase().includes('interrupt')));
  if (rideErrors.length > 0) {
    problems.push({
      category: 'Ride Recording',
      title: 'Ride Recording Background Interruption',
      severity: 'warning',
      timestamp: rideErrors[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: 'Ride recording background worker was unexpectedly stopped by battery optimizer or OS constraint.'
    });
  }

  // 6. Application Crashes & Exceptions
  const crashLogs = logs.applicationErrors || logs.crashLogs || raw.recentStabilityNotices || [];
  if (crashLogs.length > 0) {
    problems.push({
      category: 'Application Crash',
      title: 'Application Exception / Stability Alert',
      severity: 'critical',
      timestamp: crashLogs[0]?.timestamp || report.submitted_at,
      affectedAppId: appId,
      details: `${crashLogs.length} stability notice(s) or error event(s) captured by framework error handler.`
    });
  }

  return problems;
}

// POST /api/v1/diagnostics/submit (Ingestion from Flutter App with Explicit Consent)
router.post('/submit', rateLimiter({ windowMs: 60000, maxRequests: 30, keyPrefix: 'diag_submit' }), async (req, res) => {
  const {
    appId,
    deviceId,
    riderName,
    riderId,
    appVersion = '2.4.0',
    androidVersion = 'Android Native',
    bikeModel,
    consentGiven = true,
    totalEvents = 0,
    warningsCount = 0,
    errorsCount = 0,
    modulesPassed = 0,
    modulesFailed = 0,
    modulesWarning = 0,
    bluetoothStatus = 'UNKNOWN',
    mapsStatus = 'UNKNOWN',
    voiceStatus = 'UNKNOWN',
    storageStatus = 'UNKNOWN',
    summaryText,
    categorizedLogs = {},
    reportData = {}
  } = req.body;

  // Strict User Consent Verification
  if (!consentGiven) {
    return res.status(400).json({ error: 'ConsentRequired: User has not given explicit approval to share diagnostic information' });
  }

  const effectiveAppId = (appId || deviceId || 'RTR-USER-' + crypto.randomBytes(4).toString('hex').toUpperCase()).trim();
  const effectiveRiderName = (riderName || 'Rider').trim();
  const effectiveBike = (bikeModel || 'No Motorcycle Registered').trim();

  // Generate Unique Diagnostic Report ID (e.g. RTR-DIAG-LN3XYZ-9A4B)
  const timestampPart = Date.now().toString(36).toUpperCase();
  const randomPart = crypto.randomBytes(2).toString('hex').toUpperCase();
  const reportId = `RTR-DIAG-${timestampPart}-${randomPart}`;
  const now = new Date().toISOString();

  // Combine report payload with categorized logs
  const payloadToStore = {
    ...reportData,
    categorizedLogs: categorizedLogs && Object.keys(categorizedLogs).length > 0 ? categorizedLogs : reportData.categorizedLogs || {},
    appId: effectiveAppId,
    riderName: effectiveRiderName,
    bikeModel: effectiveBike,
    appVersion,
    androidVersion,
    submittedAt: now
  };

  const cleanPayload = sanitizeObject(payloadToStore);
  const rawJson = JSON.stringify(cleanPayload);

  // Compute calculated events if totalEvents is 0
  let calculatedEvents = parseInt(totalEvents, 10) || 0;
  let calculatedWarnings = parseInt(warningsCount, 10) || 0;
  let calculatedErrors = parseInt(errorsCount, 10) || 0;

  if (calculatedEvents === 0 && cleanPayload.categorizedLogs) {
    for (const key of Object.keys(cleanPayload.categorizedLogs)) {
      const arr = cleanPayload.categorizedLogs[key];
      if (Array.isArray(arr)) {
        calculatedEvents += arr.length;
        for (const item of arr) {
          if (item.severity === 'error') calculatedErrors++;
          else if (item.severity === 'warning') calculatedWarnings++;
        }
      }
    }
  }

  db.prepare(`
    INSERT INTO diagnostic_reports (
      report_id, app_id, rider_name, device_id, rider_id, app_version, android_version,
      bike_model, consent_given, total_events, warnings_count, errors_count,
      modules_passed, modules_failed, modules_warning, bluetooth_status, maps_status,
      voice_status, storage_status, summary_text, raw_data_json, status, submitted_at, updated_at
    )
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'received', ?, ?)
  `).run(
    reportId,
    effectiveAppId,
    effectiveRiderName,
    deviceId || effectiveAppId,
    riderId || null,
    appVersion,
    androidVersion,
    effectiveBike,
    calculatedEvents,
    calculatedWarnings,
    calculatedErrors,
    modulesPassed,
    modulesFailed,
    modulesWarning,
    bluetoothStatus,
    mapsStatus,
    voiceStatus,
    storageStatus,
    summaryText || `Diagnostic snapshot from ${effectiveRiderName} (${effectiveBike})`,
    rawJson,
    now,
    now
  );

  // Also update registered_riders record if matching or register user
  try {
    const existingRider = db.prepare('SELECT id FROM registered_riders WHERE id = ?').get(effectiveAppId);
    if (!existingRider) {
      db.prepare(`
        INSERT INTO registered_riders (id, rider_name, bike_model, app_version, status, registered_at, last_active_at)
        VALUES (?, ?, ?, ?, 'active', ?, ?)
      `).run(effectiveAppId, effectiveRiderName, effectiveBike, appVersion, now, now);
    } else {
      db.prepare(`
        UPDATE registered_riders
        SET rider_name = ?, bike_model = ?, app_version = ?, last_active_at = ?
        WHERE id = ?
      `).run(effectiveRiderName, effectiveBike, appVersion, now, effectiveAppId);
    }
  } catch (err) {
    // Rider tracking fallback
  }

  await syncRowToFirestore(db, 'diagnostic_reports', reportId);
  await syncRowToFirestore(db, 'registered_riders', effectiveAppId);

  res.status(201).json({
    status: 'Submitted Successfully',
    reportId,
    appId: effectiveAppId,
    riderName: effectiveRiderName,
    bikeModel: effectiveBike,
    submittedAt: now,
    message: 'Diagnostic report securely accepted and stored in Admin Dashboard database.'
  });
});

// GET /api/v1/diagnostics (Admin List & Filter)
router.get('/', requireAuth, requirePermission('view_diagnostics'), (req, res) => {
  const { status, bikeModel, appVersion, search = '', limit = 50, offset = 0 } = req.query;

  let query = `
    SELECT
      report_id,
      COALESCE(app_id, device_id, 'RTR-USER-UNKNOWN') AS app_id,
      COALESCE(rider_name, 'Rider') AS rider_name,
      bike_model,
      app_version,
      COALESCE(android_version, 'Android Native') AS android_version,
      COALESCE(total_events, modules_passed + modules_failed + modules_warning) AS total_events,
      COALESCE(warnings_count, modules_warning) AS warnings_count,
      COALESCE(errors_count, modules_failed) AS errors_count,
      status,
      assigned_to,
      submitted_at
    FROM diagnostic_reports
    WHERE 1=1
  `;
  const params = [];

  if (status && status !== 'all') {
    if (status.toLowerCase() === 'new') {
      query += ` AND (LOWER(status) = 'new' OR LOWER(status) = 'received')`;
    } else if (status.toLowerCase() === 'reviewing') {
      query += ` AND (LOWER(status) = 'reviewing' OR LOWER(status) = 'underreview' OR LOWER(status) = 'troubleshootingsuggested')`;
    } else if (status.toLowerCase() === 'resolved') {
      query += ` AND (LOWER(status) = 'resolved' OR LOWER(status) = 'closed')`;
    } else {
      query += ` AND status = ?`;
      params.push(status);
    }
  }

  if (bikeModel && bikeModel !== 'all') {
    query += ' AND bike_model LIKE ?';
    params.push(`%${bikeModel}%`);
  }

  if (appVersion && appVersion !== 'all') {
    query += ' AND app_version = ?';
    params.push(appVersion);
  }

  if (search.trim()) {
    query += ` AND (
      report_id LIKE ? OR
      app_id LIKE ? OR
      rider_name LIKE ? OR
      bike_model LIKE ? OR
      summary_text LIKE ?
    )`;
    const term = `%${search.trim()}%`;
    params.push(term, term, term, term, term);
  }

  const countQuery = `SELECT count(*) as count FROM (` + query + `)`;
  const total = db.prepare(countQuery).get(...params).count;

  query += ' ORDER BY submitted_at DESC LIMIT ? OFFSET ?';
  params.push(parseInt(limit, 10), parseInt(offset, 10));

  const rawReports = db.prepare(query).all(...params);
  const reports = rawReports.map(r => ({
    ...r,
    status: normalizeStatus(r.status)
  }));

  res.json({
    reports,
    pagination: {
      total,
      limit: parseInt(limit, 10),
      offset: parseInt(offset, 10)
    }
  });
});

// GET /api/v1/diagnostics/:id (Full Report Inspector with Separate Categorized Logs & Automatic Problem Detection)
router.get('/:id', requireAuth, requirePermission('view_diagnostics'), (req, res) => {
  const report = db.prepare('SELECT * FROM diagnostic_reports WHERE report_id = ?').get(req.params.id);
  if (!report) {
    return res.status(404).json({ error: 'Diagnostic report not found' });
  }

  let rawData = {};
  try {
    rawData = JSON.parse(report.raw_data_json);
  } catch (err) {
    rawData = {};
  }
  delete report.raw_data_json;

  report.status = normalizeStatus(report.status);

  // Extract separate log categories
  const catLogs = rawData.categorizedLogs || rawData.categoryLogs || {};
  const categorized = {
    bluetooth: Array.isArray(catLogs.bluetooth) ? catLogs.bluetooth : (Array.isArray(catLogs.bluetoothLogs) ? catLogs.bluetoothLogs : []),
    gps: Array.isArray(catLogs.gps) ? catLogs.gps : (Array.isArray(catLogs.gpsLogs) ? catLogs.gpsLogs : []),
    navigation: Array.isArray(catLogs.navigation) ? catLogs.navigation : (Array.isArray(catLogs.navigationLogs) ? catLogs.navigationLogs : []),
    rideRecording: Array.isArray(catLogs.rideRecording) ? catLogs.rideRecording : (Array.isArray(catLogs.rideLogs) ? catLogs.rideLogs : []),
    tftGatt: Array.isArray(catLogs.tftGatt) ? catLogs.tftGatt : (Array.isArray(catLogs.tftLogs) ? catLogs.tftLogs : []),
    fuelExpenses: Array.isArray(catLogs.fuelExpenses) ? catLogs.fuelExpenses : (Array.isArray(catLogs.expenseLogs) ? catLogs.expenseLogs : []),
    applicationErrors: Array.isArray(catLogs.applicationErrors) ? catLogs.applicationErrors : (Array.isArray(catLogs.crashLogs) ? catLogs.crashLogs : (Array.isArray(rawData.recentStabilityNotices) ? rawData.recentStabilityNotices : []))
  };

  // Run automatic problem identification engine
  const detectedProblems = detectRecurringProblems(report, rawData);

  res.json({
    report: {
      ...report,
      app_id: report.app_id || report.device_id || 'RTR-USER-UNKNOWN',
      rider_name: report.rider_name || 'Rider',
      android_version: report.android_version || 'Android Native',
      total_events: report.total_events || (report.modules_passed + report.modules_failed + report.modules_warning),
      warnings_count: report.warnings_count || report.modules_warning,
      errors_count: report.errors_count || report.modules_failed
    },
    raw_data: rawData,
    categorized_logs: categorized,
    detected_problems: detectedProblems
  });
});

// PATCH /api/v1/diagnostics/:id (Update Status / Resolution Notes)
router.patch('/:id', requireAuth, requirePermission('manage_diagnostics'), async (req, res) => {
  const { status, assigned_to, resolution_notes } = req.body;
  const report = db.prepare('SELECT * FROM diagnostic_reports WHERE report_id = ?').get(req.params.id);
  if (!report) {
    return res.status(404).json({ error: 'Diagnostic report not found' });
  }

  const now = new Date().toISOString();
  const newDbStatus = status ? dbStatus(status) : report.status;
  const newAssigned = assigned_to !== undefined ? assigned_to : report.assigned_to;
  const newNotes = resolution_notes !== undefined ? resolution_notes : report.resolution_notes;

  db.prepare(`
    UPDATE diagnostic_reports
    SET status = ?, assigned_to = ?, resolution_notes = ?, updated_at = ?
    WHERE report_id = ?
  `).run(newDbStatus, newAssigned, newNotes, now, report.report_id);

  await syncRowToFirestore(db, 'diagnostic_reports', report.report_id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'UPDATE_DIAGNOSTIC_REPORT',
    entityType: 'diagnostic_reports',
    entityId: report.report_id,
    details: `Updated status to ${normalizeStatus(newDbStatus)}, notes: ${newNotes ? newNotes.slice(0, 40) : 'none'}`
  });

  res.json({ message: 'Diagnostic report updated', reportId: report.report_id, status: normalizeStatus(newDbStatus) });
});

// GET /api/v1/diagnostics/:id/export (Export Individual Diagnostic Report)
router.get('/:id/export', requireAuth, requirePermission('view_diagnostics'), (req, res) => {
  const report = db.prepare('SELECT * FROM diagnostic_reports WHERE report_id = ?').get(req.params.id);
  if (!report) {
    return res.status(404).json({ error: 'Diagnostic report not found' });
  }

  let rawData = {};
  try {
    rawData = JSON.parse(report.raw_data_json);
  } catch (err) {
    rawData = {};
  }

  const exportObj = {
    reportId: report.report_id,
    appId: report.app_id || report.device_id || 'RTR-USER-UNKNOWN',
    riderName: report.rider_name || 'Rider',
    motorcycle: report.bike_model,
    appVersion: report.app_version,
    androidVersion: report.android_version,
    submittedAt: report.submitted_at,
    status: normalizeStatus(report.status),
    resolutionNotes: report.resolution_notes,
    summary: {
      totalEvents: report.total_events || (report.modules_passed + report.modules_failed + report.modules_warning),
      warnings: report.warnings_count || report.modules_warning,
      errors: report.errors_count || report.modules_failed
    },
    diagnosticData: rawData
  };

  res.setHeader('Content-Type', 'application/json');
  res.setHeader('Content-Disposition', `attachment; filename="${report.report_id}.json"`);
  res.send(JSON.stringify(exportObj, null, 2));
});

module.exports = router;
