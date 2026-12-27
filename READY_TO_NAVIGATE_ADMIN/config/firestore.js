// Firebase Cloud Firestore Persistence Bridge for READY TO NAVIGATE Admin Control Center
// Hydrates local/serverless SQLite from Firestore on cold start and mirrors mutations to Firestore.
const admin = require('firebase-admin');

const TABLE_CONFIG = {
  admin_users: {
    pk: 'id',
    cols: ['id', 'username', 'email', 'password_hash', 'salt', 'role', 'full_name', 'is_active', 'two_factor_enabled', 'two_factor_secret', 'last_login_at', 'created_at']
  },
  device_installations: {
    pk: 'device_id',
    cols: ['device_id', 'anonymous_id', 'app_version', 'os_version', 'device_model', 'manufacturer', 'consent_given', 'first_installed_at', 'last_heartbeat_at', 'is_active']
  },
  registered_riders: {
    pk: 'id',
    cols: ['id', 'rider_name', 'email', 'phone', 'bike_model', 'bike_nickname', 'app_version', 'status', 'registered_at', 'last_active_at', 'deletion_requested_at']
  },
  diagnostic_reports: {
    pk: 'report_id',
    cols: ['report_id', 'app_id', 'rider_name', 'device_id', 'rider_id', 'app_version', 'android_version', 'bike_model', 'consent_given', 'total_events', 'warnings_count', 'errors_count', 'modules_passed', 'modules_failed', 'modules_warning', 'bluetooth_status', 'maps_status', 'voice_status', 'storage_status', 'summary_text', 'raw_data_json', 'status', 'assigned_to', 'resolution_notes', 'submitted_at', 'updated_at']
  },
  error_crash_reports: {
    pk: 'error_id',
    cols: ['error_id', 'fingerprint', 'category', 'error_message', 'sanitized_stack_trace', 'severity', 'affected_module', 'app_version', 'device_model', 'os_version', 'occurrences', 'status', 'assigned_to', 'resolution_notes', 'first_seen_at', 'last_seen_at']
  },
  support_tickets: {
    pk: 'ticket_id',
    cols: ['ticket_id', 'rider_name', 'contact_email', 'bike_model', 'app_version', 'category', 'subject', 'description', 'priority', 'status', 'assigned_to', 'internal_notes', 'created_at', 'updated_at']
  },
  ticket_replies: {
    pk: 'reply_id',
    cols: ['reply_id', 'ticket_id', 'author_name', 'author_role', 'message', 'is_internal_note', 'created_at']
  },
  bike_compatibility: {
    pk: 'id',
    cols: ['id', 'bike_model', 'ble_success_count', 'ble_fail_count', 'tft_success_count', 'tft_fail_count', 'hud_mode_count', 'compatibility_status', 'last_reported_at']
  },
  app_releases: {
    pk: 'version_name',
    cols: ['version_name', 'version_code', 'release_date', 'release_notes', 'is_current_production', 'is_critical_update', 'min_supported_android']
  },
  announcements: {
    pk: 'id',
    cols: ['id', 'title', 'message', 'category', 'target_version', 'is_active', 'scheduled_at', 'created_at']
  },
  system_audit_logs: {
    pk: 'log_id',
    cols: ['log_id', 'admin_id', 'admin_username', 'action', 'entity_type', 'entity_id', 'details', 'ip_address', 'timestamp']
  }
};

let firestoreInstance = null;
let testFirestoreOverride = null;
let initError = null;
let lastHydratedAt = 0;
let hydrationInFlight = null;

function parseServiceAccount() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  const b64 = process.env.FIREBASE_SERVICE_ACCOUNT_BASE64;
  if (raw && raw.trim()) {
    return JSON.parse(raw.trim());
  }
  if (b64 && b64.trim()) {
    return JSON.parse(Buffer.from(b64.trim(), 'base64').toString('utf8'));
  }
  return null;
}

function getFirestore() {
  if (testFirestoreOverride) return testFirestoreOverride;
  if (firestoreInstance) return firestoreInstance;
  if (initError) return null;

  const serviceAccount = parseServiceAccount();
  if (!serviceAccount) return null;

  try {
    if (!admin.apps.length) {
      admin.initializeApp({
        credential: admin.credential.cert(serviceAccount),
        projectId: serviceAccount.project_id || 'ready-to-navigate'
      });
    }
    firestoreInstance = admin.firestore();
    return firestoreInstance;
  } catch (err) {
    initError = err.message;
    console.error('[Firestore] Initialization error:', err.message);
    return null;
  }
}

function isFirestoreConfigured() {
  return Boolean(testFirestoreOverride || parseServiceAccount());
}

function getFirestoreStatus() {
  if (initError) return { connected: false, error: initError };
  const fs = getFirestore();
  return { connected: Boolean(fs), error: null };
}

function safeDocId(id) {
  return String(id).replace(/[\/\\]/g, '_');
}

function setFirestoreForTesting(mockFs) {
  testFirestoreOverride = mockFs;
  lastHydratedAt = 0;
  hydrationInFlight = null;
}

async function ensureFirestoreHydrated(sqliteDb, { force = false, ttlMs = 15000 } = {}) {
  const fs = getFirestore();
  if (!fs) return false;

  const now = Date.now();
  if (!force && lastHydratedAt > 0 && now - lastHydratedAt < ttlMs) {
    return true;
  }
  if (hydrationInFlight) {
    return hydrationInFlight;
  }

  hydrationInFlight = (async () => {
    try {
      const tableNames = Object.keys(TABLE_CONFIG);
      const snapshots = await Promise.all(
        tableNames.map(async (table) => {
          const snap = await fs.collection(`admin_${table}`).get();
          return { table, docs: snap.docs };
        })
      );

      sqliteDb.exec('BEGIN;');
      try {
        for (const { table, docs } of snapshots) {
          const { cols } = TABLE_CONFIG[table];
          if (!docs || docs.length === 0) continue;

          const placeholders = cols.map(() => '?').join(', ');
          const stmt = sqliteDb.prepare(
            `INSERT OR REPLACE INTO ${table} (${cols.join(', ')}) VALUES (${placeholders})`
          );

          for (const doc of docs) {
            const data = typeof doc.data === 'function' ? doc.data() : doc.data;
            if (!data) continue;
            const values = cols.map((c) => (data[c] === undefined ? null : data[c]));
            stmt.run(...values);
          }
        }
        sqliteDb.exec('COMMIT;');
      } catch (err) {
        sqliteDb.exec('ROLLBACK;');
        throw err;
      }

      // Seed baseline tables up to Firestore if they were empty in Firestore
      const seedTables = ['admin_users', 'app_releases', 'bike_compatibility'];
      for (const { table, docs } of snapshots) {
        if (seedTables.includes(table) && (!docs || docs.length === 0)) {
          const { pk } = TABLE_CONFIG[table];
          const rows = sqliteDb.prepare(`SELECT * FROM ${table}`).all();
          for (const row of rows) {
            await fs.collection(`admin_${table}`).doc(safeDocId(row[pk])).set(row);
          }
        }
      }

      lastHydratedAt = Date.now();
      return true;
    } catch (err) {
      console.error('[Firestore] Hydration error:', err.message);
      return false;
    } finally {
      hydrationInFlight = null;
    }
  })();

  return hydrationInFlight;
}

async function syncRowToFirestore(sqliteDb, tableName, pkValue) {
  const fs = getFirestore();
  const cfg = TABLE_CONFIG[tableName];
  if (!fs || !cfg || pkValue === undefined || pkValue === null) return false;

  try {
    const row = sqliteDb
      .prepare(`SELECT * FROM ${tableName} WHERE ${cfg.pk} = ?`)
      .get(pkValue);
    if (!row) return false;
    await fs.collection(`admin_${tableName}`).doc(safeDocId(pkValue)).set(row);
    return true;
  } catch (err) {
    console.error(`[Firestore] Failed to sync ${tableName}/${pkValue}:`, err.message);
    return false;
  }
}

async function syncAllRowsToFirestore(sqliteDb, tableName) {
  const fs = getFirestore();
  const cfg = TABLE_CONFIG[tableName];
  if (!fs || !cfg) return false;

  try {
    const rows = sqliteDb.prepare(`SELECT * FROM ${tableName}`).all();
    await Promise.all(
      rows.map((row) => fs.collection(`admin_${tableName}`).doc(safeDocId(row[cfg.pk])).set(row))
    );
    return true;
  } catch (err) {
    console.error(`[Firestore] Failed to sync table ${tableName}:`, err.message);
    return false;
  }
}

async function deleteFirestoreDoc(tableName, pkValue) {
  const fs = getFirestore();
  if (!fs || pkValue === undefined || pkValue === null) return false;

  try {
    await fs.collection(`admin_${tableName}`).doc(safeDocId(pkValue)).delete();
    return true;
  } catch (err) {
    console.error(`[Firestore] Failed to delete ${tableName}/${pkValue}:`, err.message);
    return false;
  }
}

module.exports = {
  TABLE_CONFIG,
  isFirestoreConfigured,
  getFirestoreStatus,
  ensureFirestoreHydrated,
  syncRowToFirestore,
  syncAllRowsToFirestore,
  deleteFirestoreDoc,
  setFirestoreForTesting
};
