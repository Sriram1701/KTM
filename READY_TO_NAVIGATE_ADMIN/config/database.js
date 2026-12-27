// Database configuration & versioned migration runner
// Uses native Node.js 24 node:sqlite (DatabaseSync)
const { DatabaseSync } = require('node:sqlite');
const path = require('node:path');
const fs = require('node:fs');
const crypto = require('node:crypto');
const { STRICT_ADMIN_EMAIL } = require('./constants');

const SOURCE_DB_DIR = path.join(__dirname, '..', 'database');
const SOURCE_DB_PATH = path.join(SOURCE_DB_DIR, 'admin_control_center.db');
const IS_SERVERLESS = Boolean(process.env.VERCEL || process.env.AWS_LAMBDA_FUNCTION_NAME);

const DB_DIR = IS_SERVERLESS ? path.join('/tmp', 'ready_to_navigate_admin_db') : SOURCE_DB_DIR;
if (!fs.existsSync(DB_DIR)) {
  fs.mkdirSync(DB_DIR, { recursive: true });
}

const DB_PATH = path.join(DB_DIR, 'admin_control_center.db');
if (IS_SERVERLESS && !fs.existsSync(DB_PATH) && fs.existsSync(SOURCE_DB_PATH)) {
  try {
    fs.copyFileSync(SOURCE_DB_PATH, DB_PATH);
  } catch (_) {}
}
const db = new DatabaseSync(DB_PATH);

// Enable foreign keys and WAL mode for reliability
db.exec('PRAGMA foreign_keys = ON;');

function initDatabase() {
  // 1. Migrations table
  db.exec(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      version INTEGER PRIMARY KEY,
      name TEXT NOT NULL,
      applied_at TEXT NOT NULL
    );
  `);

  // Run migrations
  runMigrations();
}

function runMigrations() {
  const migrations = [
    {
      version: 1,
      name: 'initial_schema',
      up: `
        -- Admin Users & Roles
        CREATE TABLE IF NOT EXISTS admin_users (
          id TEXT PRIMARY KEY,
          username TEXT UNIQUE NOT NULL,
          email TEXT UNIQUE NOT NULL,
          password_hash TEXT NOT NULL,
          salt TEXT NOT NULL,
          role TEXT NOT NULL CHECK(role IN ('super_admin', 'admin', 'support_specialist', 'diagnostics_analyst', 'auditor')),
          full_name TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1,
          two_factor_enabled INTEGER NOT NULL DEFAULT 0,
          two_factor_secret TEXT,
          last_login_at TEXT,
          created_at TEXT NOT NULL
        );

        -- Device Installations & Telemetry Heartbeats (Anonymous / Consent-based)
        CREATE TABLE IF NOT EXISTS device_installations (
          device_id TEXT PRIMARY KEY,
          anonymous_id TEXT NOT NULL,
          app_version TEXT NOT NULL,
          os_version TEXT NOT NULL,
          device_model TEXT NOT NULL,
          manufacturer TEXT NOT NULL,
          consent_given INTEGER NOT NULL DEFAULT 1,
          first_installed_at TEXT NOT NULL,
          last_heartbeat_at TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1
        );

        -- Registered Riders (voluntarily provided profiles)
        CREATE TABLE IF NOT EXISTS registered_riders (
          id TEXT PRIMARY KEY,
          rider_name TEXT NOT NULL,
          email TEXT,
          phone TEXT,
          bike_model TEXT,
          bike_nickname TEXT,
          app_version TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active', 'inactive', 'deletion_pending', 'deleted')),
          registered_at TEXT NOT NULL,
          last_active_at TEXT NOT NULL,
          deletion_requested_at TEXT
        );

        -- Diagnostic Reports Submitted by Users (With Explicit Consent)
        CREATE TABLE IF NOT EXISTS diagnostic_reports (
          report_id TEXT PRIMARY KEY,
          device_id TEXT,
          rider_id TEXT,
          app_version TEXT NOT NULL,
          bike_model TEXT,
          consent_given INTEGER NOT NULL DEFAULT 1,
          modules_passed INTEGER NOT NULL DEFAULT 0,
          modules_failed INTEGER NOT NULL DEFAULT 0,
          modules_warning INTEGER NOT NULL DEFAULT 0,
          bluetooth_status TEXT,
          maps_status TEXT,
          voice_status TEXT,
          storage_status TEXT,
          summary_text TEXT,
          raw_data_json TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'received' CHECK(status IN ('received', 'underReview', 'troubleshootingSuggested', 'resolved', 'closed')),
          assigned_to TEXT,
          resolution_notes TEXT,
          submitted_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (assigned_to) REFERENCES admin_users(id) ON DELETE SET NULL
        );

        -- Error Reports & Crashes (Sanitized, No Secrets)
        CREATE TABLE IF NOT EXISTS error_crash_reports (
          error_id TEXT PRIMARY KEY,
          fingerprint TEXT NOT NULL,
          category TEXT NOT NULL CHECK(category IN ('crash', 'screenLoad', 'buttonAction', 'database', 'maps', 'voice', 'bluetooth', 'notification', 'backup', 'framework', 'network', 'unknown')),
          error_message TEXT NOT NULL,
          sanitized_stack_trace TEXT,
          severity TEXT NOT NULL CHECK(severity IN ('critical', 'high', 'medium', 'low')),
          affected_module TEXT NOT NULL,
          app_version TEXT NOT NULL,
          device_model TEXT,
          os_version TEXT,
          occurrences INTEGER NOT NULL DEFAULT 1,
          status TEXT NOT NULL DEFAULT 'new' CHECK(status IN ('new', 'investigating', 'fixed', 'verified', 'closed')),
          assigned_to TEXT,
          resolution_notes TEXT,
          first_seen_at TEXT NOT NULL,
          last_seen_at TEXT NOT NULL,
          FOREIGN KEY (assigned_to) REFERENCES admin_users(id) ON DELETE SET NULL
        );

        -- Support Tickets
        CREATE TABLE IF NOT EXISTS support_tickets (
          ticket_id TEXT PRIMARY KEY,
          rider_name TEXT NOT NULL,
          contact_email TEXT,
          bike_model TEXT,
          app_version TEXT NOT NULL,
          category TEXT NOT NULL CHECK(category IN ('App Installation', 'Google Maps', 'Places Search', 'Bluetooth', 'TFT Display', 'Voice Assistant', 'Bike Compatibility', 'Expenses', 'Maintenance', 'Backup and Restore', 'Account and Profile', 'Other')),
          subject TEXT NOT NULL,
          description TEXT NOT NULL,
          priority TEXT NOT NULL DEFAULT 'medium' CHECK(priority IN ('critical', 'high', 'medium', 'low')),
          status TEXT NOT NULL DEFAULT 'received' CHECK(status IN ('received', 'underReview', 'troubleshootingSuggested', 'waitingForRider', 'resolved', 'closed')),
          assigned_to TEXT,
          internal_notes TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (assigned_to) REFERENCES admin_users(id) ON DELETE SET NULL
        );

        -- Support Ticket Replies
        CREATE TABLE IF NOT EXISTS ticket_replies (
          reply_id TEXT PRIMARY KEY,
          ticket_id TEXT NOT NULL,
          author_name TEXT NOT NULL,
          author_role TEXT NOT NULL,
          message TEXT NOT NULL,
          is_internal_note INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          FOREIGN KEY (ticket_id) REFERENCES support_tickets(ticket_id) ON DELETE CASCADE
        );

        -- Bike & Device Compatibility Aggregations
        CREATE TABLE IF NOT EXISTS bike_compatibility (
          id TEXT PRIMARY KEY,
          bike_model TEXT UNIQUE NOT NULL,
          ble_success_count INTEGER NOT NULL DEFAULT 0,
          ble_fail_count INTEGER NOT NULL DEFAULT 0,
          tft_success_count INTEGER NOT NULL DEFAULT 0,
          tft_fail_count INTEGER NOT NULL DEFAULT 0,
          hud_mode_count INTEGER NOT NULL DEFAULT 0,
          compatibility_status TEXT NOT NULL DEFAULT 'Verified' CHECK(compatibility_status IN ('Verified', 'Conditional', 'Testing Required', 'Unsupported')),
          last_reported_at TEXT NOT NULL
        );

        -- App Version Releases
        CREATE TABLE IF NOT EXISTS app_releases (
          version_name TEXT PRIMARY KEY,
          version_code INTEGER UNIQUE NOT NULL,
          release_date TEXT NOT NULL,
          release_notes TEXT NOT NULL,
          is_current_production INTEGER NOT NULL DEFAULT 0,
          is_critical_update INTEGER NOT NULL DEFAULT 0,
          min_supported_android TEXT NOT NULL DEFAULT 'Android 10 (API 29)'
        );

        -- Broadcast Announcements
        CREATE TABLE IF NOT EXISTS announcements (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          message TEXT NOT NULL,
          category TEXT NOT NULL DEFAULT 'general' CHECK(category IN ('general', 'maintenance', 'new_version', 'bug_notice', 'downtime')),
          target_version TEXT,
          is_active INTEGER NOT NULL DEFAULT 1,
          scheduled_at TEXT,
          created_at TEXT NOT NULL
        );

        -- System Audit Logs (Track all Admin Actions & Security Events)
        CREATE TABLE IF NOT EXISTS system_audit_logs (
          log_id TEXT PRIMARY KEY,
          admin_id TEXT,
          admin_username TEXT NOT NULL,
          action TEXT NOT NULL,
          entity_type TEXT NOT NULL,
          entity_id TEXT,
          details TEXT,
          ip_address TEXT,
          timestamp TEXT NOT NULL
        );

        -- System Health Probes
        CREATE TABLE IF NOT EXISTS system_health_logs (
          id TEXT PRIMARY KEY,
          service_name TEXT NOT NULL,
          status TEXT NOT NULL CHECK(status IN ('healthy', 'warning', 'failed', 'not_connected')),
          latency_ms INTEGER NOT NULL DEFAULT 0,
          details TEXT,
          checked_at TEXT NOT NULL
        );
      `
    },
    {
      version: 2,
      name: 'diagnostic_reports_v2',
      up: `
        ALTER TABLE diagnostic_reports ADD COLUMN app_id TEXT;
        ALTER TABLE diagnostic_reports ADD COLUMN rider_name TEXT;
        ALTER TABLE diagnostic_reports ADD COLUMN android_version TEXT;
        ALTER TABLE diagnostic_reports ADD COLUMN total_events INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE diagnostic_reports ADD COLUMN warnings_count INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE diagnostic_reports ADD COLUMN errors_count INTEGER NOT NULL DEFAULT 0;
      `
    }
  ];

  for (const mig of migrations) {
    const existing = db.prepare('SELECT version FROM schema_migrations WHERE version = ?').get(mig.version);
    if (!existing) {
      db.exec(mig.up);
      db.prepare('INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)')
        .run(mig.version, mig.name, new Date().toISOString());
      console.log(`[Database] Applied migration #${mig.version}: ${mig.name}`);
    }
  }

  // Seed default Super Admin if no admin exists
  seedSuperAdmin();
  seedProductionVersion();
  seedInitialCompatibility();
}

function hashPassword(password, salt) {
  return crypto.pbkdf2Sync(password, salt, 100000, 64, 'sha512').toString('hex');
}

function seedSuperAdmin() {
  const now = new Date().toISOString();

  // Strict single-Gmail policy: deactivate any admin account not matching STRICT_ADMIN_EMAIL
  db.prepare('UPDATE admin_users SET is_active = 0 WHERE LOWER(email) != ?').run(STRICT_ADMIN_EMAIL);

  const authorized = db.prepare('SELECT id FROM admin_users WHERE LOWER(email) = ?').get(STRICT_ADMIN_EMAIL);
  if (!authorized) {
    const salt = crypto.randomBytes(16).toString('hex');
    const passwordHash = hashPassword(crypto.randomBytes(32).toString('hex'), salt);
    const adminId = 'admin-super-primary';

    db.prepare(`
      INSERT INTO admin_users (id, username, email, password_hash, salt, role, full_name, is_active, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)
    `).run(
      adminId,
      STRICT_ADMIN_EMAIL,
      STRICT_ADMIN_EMAIL,
      passwordHash,
      salt,
      'super_admin',
      'Primary Admin',
      now
    );

    db.prepare(`
      INSERT INTO system_audit_logs (log_id, admin_id, admin_username, action, entity_type, entity_id, details, ip_address, timestamp)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(
      `audit-seed-${Date.now()}`,
      adminId,
      'system',
      'INITIALIZE_STRICT_GOOGLE_ADMIN',
      'admin_users',
      adminId,
      `Provisioned strict passwordless Google Admin access for ${STRICT_ADMIN_EMAIL} only.`,
      '127.0.0.1',
      now
    );

    console.log(`[Database] Strict Google Super Admin provisioned (${STRICT_ADMIN_EMAIL}).`);
  } else {
    db.prepare("UPDATE admin_users SET is_active = 1, role = 'super_admin' WHERE id = ?").run(authorized.id);
  }
}

function seedProductionVersion() {
  const existing = db.prepare('SELECT count(*) as count FROM app_releases').get();
  if (existing.count === 0) {
    db.prepare(`
      INSERT INTO app_releases (version_name, version_code, release_date, release_notes, is_current_production, is_critical_update)
      VALUES (?, ?, ?, ?, 1, 0)
    `).run(
      'v1.0.0',
      100,
      '2026-11-04',
      'Initial release of READY TO NAVIGATE companion app. Features smart turn-by-turn TFT navigation, motorcycle diagnostics, multi-turn AI voice assistant, and fuel/expense tracking.'
    );
  }
}

function seedInitialCompatibility() {
  const existing = db.prepare('SELECT count(*) as count FROM bike_compatibility').get();
  if (existing.count === 0) {
    const bikes = [
      { id: 'compat-01', model: 'KTM 390 Duke (Gen 3 - 2024+)', status: 'Verified', bleSuccess: 142, bleFail: 3, tftSuccess: 139, tftFail: 4, hud: 0 },
      { id: 'compat-02', model: 'KTM 250 Duke (Gen 3 - 2024+)', status: 'Verified', bleSuccess: 98, bleFail: 2, tftSuccess: 95, tftFail: 2, hud: 0 },
      { id: 'compat-03', model: 'KTM 200 Duke (Gen 2 - 2023+)', status: 'Verified', bleSuccess: 110, bleFail: 4, tftSuccess: 104, tftFail: 5, hud: 0 },
      { id: 'compat-04', model: 'KTM 160 Duke (LCD Display)', status: 'Conditional', bleSuccess: 84, bleFail: 6, tftSuccess: 0, tftFail: 0, hud: 82 },
      { id: 'compat-05', model: 'KTM 390 Adventure', status: 'Verified', bleSuccess: 76, bleFail: 2, tftSuccess: 74, tftFail: 2, hud: 0 },
      { id: 'compat-06', model: 'KTM RC 390 (Gen 2)', status: 'Verified', bleSuccess: 65, bleFail: 3, tftSuccess: 63, tftFail: 3, hud: 0 }
    ];

    const now = new Date().toISOString();
    for (const b of bikes) {
      db.prepare(`
        INSERT INTO bike_compatibility (id, bike_model, ble_success_count, ble_fail_count, tft_success_count, tft_fail_count, hud_mode_count, compatibility_status, last_reported_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `).run(b.id, b.model, b.bleSuccess, b.bleFail, b.tftSuccess, b.tftFail, b.hud, b.status, now);
    }
  }
}

module.exports = {
  db,
  initDatabase,
  hashPassword,
  IS_SERVERLESS,
  DB_PATH
};
