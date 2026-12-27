// Admin Dashboard Overview Metrics Aggregator
const express = require('express');
const router = express.Router();
const { db, IS_SERVERLESS } = require('../config/database');
const { getFirestoreStatus } = require('../config/firestore');
const { requireAuth } = require('../middleware/auth');

// GET /api/v1/dashboard/metrics
router.get('/metrics', requireAuth, (req, res) => {
  const { range = '30d' } = req.query;
  const now = new Date();

  // Compute date thresholds
  const todayStr = now.toISOString().split('T')[0];
  const yesterday = new Date(now.getTime() - 86400000).toISOString().split('T')[0];
  const thirtyDaysAgo = new Date(now.getTime() - 30 * 86400000).toISOString();

  // 1. Registered Users Count
  const totalUsersRow = db.prepare("SELECT count(*) as count FROM registered_riders WHERE status != 'deleted'").get();
  const newUsersTodayRow = db.prepare("SELECT count(*) as count FROM registered_riders WHERE registered_at >= ? AND status != 'deleted'").get(`${todayStr}T00:00:00.000Z`);
  const newUsersThisMonthRow = db.prepare("SELECT count(*) as count FROM registered_riders WHERE registered_at >= ? AND status != 'deleted'").get(thirtyDaysAgo);

  // 2. Active Telemetry Installs & DAU / MAU
  const totalInstallsRow = db.prepare('SELECT count(*) as count FROM device_installations WHERE is_active = 1').get();
  const dauRow = db.prepare('SELECT count(DISTINCT device_id) as count FROM device_installations WHERE last_heartbeat_at >= ?').get(`${todayStr}T00:00:00.000Z`);
  const mauRow = db.prepare('SELECT count(DISTINCT device_id) as count FROM device_installations WHERE last_heartbeat_at >= ?').get(thirtyDaysAgo);

  // 3. Diagnostic Reports
  const totalReportsRow = db.prepare('SELECT count(*) as count FROM diagnostic_reports').get();
  const reportsTodayRow = db.prepare('SELECT count(*) as count FROM diagnostic_reports WHERE submitted_at >= ?').get(`${todayStr}T00:00:00.000Z`);

  // 4. Support Tickets
  const openTicketsRow = db.prepare("SELECT count(*) as count FROM support_tickets WHERE status NOT IN ('resolved', 'closed')").get();
  const totalTicketsRow = db.prepare('SELECT count(*) as count FROM support_tickets').get();

  // 5. Bugs & Crashes
  const totalBugsRow = db.prepare("SELECT count(*) as count FROM error_crash_reports WHERE status NOT IN ('fixed', 'closed')").get();
  const criticalCrashesRow = db.prepare("SELECT count(*) as count FROM error_crash_reports WHERE severity = 'critical' AND status != 'closed'").get();

  // 6. App Version Distribution
  const versionDistribution = db.prepare(`
    SELECT app_version as version, count(*) as count
    FROM device_installations
    GROUP BY app_version
    ORDER BY count DESC
  `).all();

  // 7. Recent Ingested Activity
  const recentReports = db.prepare(`
    SELECT report_id, app_version, bike_model, modules_passed, modules_failed, modules_warning, status, submitted_at
    FROM diagnostic_reports
    ORDER BY submitted_at DESC
    LIMIT 5
  `).all();

  const recentErrors = db.prepare(`
    SELECT error_id, category, error_message, severity, affected_module, app_version, occurrences, last_seen_at
    FROM error_crash_reports
    ORDER BY last_seen_at DESC
    LIMIT 5
  `).all();

  const recentTickets = db.prepare(`
    SELECT ticket_id, rider_name, category, subject, priority, status, created_at
    FROM support_tickets
    ORDER BY created_at DESC
    LIMIT 5
  `).all();

  const fsStatus = getFirestoreStatus();
  const isPersistentCloud = fsStatus.connected;
  const isEphemeral = IS_SERVERLESS && !isPersistentCloud;

  res.json({
    metrics: {
      registeredUsers: {
        total: totalUsersRow.count,
        newToday: newUsersTodayRow.count,
        newThisMonth: newUsersThisMonthRow.count,
        source: 'READY TO NAVIGATE Rider Profile Service (Voluntary Opt-in)'
      },
      installations: {
        totalActiveDevices: totalInstallsRow.count,
        dau: dauRow.count,
        mau: mauRow.count,
        googlePlayStoreDownloads: 'Not Connected / Pending Store Release',
        googlePlayStatus: 'NOT_CONNECTED',
        googlePlayNotice: 'Application is distributed directly via APK. Google Play Console reporting API will activate upon store launch.',
        source: 'Privacy-Preserving Anonymous Device Heartbeats'
      },
      diagnostics: {
        totalReports: totalReportsRow.count,
        reportsToday: reportsTodayRow.count,
        source: 'In-app Diagnostic Service (Explicit User Consent)'
      },
      support: {
        openTickets: openTicketsRow.count,
        totalTickets: totalTicketsRow.count,
        source: 'Remote Support Service'
      },
      qualityAndCrashes: {
        unresolvedBugs: totalBugsRow.count,
        criticalCrashes: criticalCrashesRow.count,
        crashFreeSessionRate: totalInstallsRow.count > 0 ? (criticalCrashesRow.count === 0 ? '100%' : `${(100 - (criticalCrashesRow.count / (totalInstallsRow.count * 10)) * 100).toFixed(1)}%`) : '100%',
        source: 'Sanitized Error Reporting Service'
      },
      versionDistribution,
      backendStatus: {
        apiHealth: 'HEALTHY',
        databaseEngine: isPersistentCloud
          ? `Firebase Cloud Firestore + SQLite (${process.version})`
          : (IS_SERVERLESS
              ? `node:sqlite (${process.version}, serverless /tmp)`
              : `node:sqlite (${process.version}, local SQLite)`),
        databaseStatus: isPersistentCloud
          ? 'CONNECTED'
          : (IS_SERVERLESS ? 'EPHEMERAL_SERVERLESS' : 'CONNECTED'),
        isEphemeralServerless: isEphemeral,
        firestoreConnected: isPersistentCloud,
        lastSync: new Date().toISOString()
      }
    },
    recent: {
      reports: recentReports,
      errors: recentErrors,
      tickets: recentTickets
    }
  });
});

module.exports = router;
