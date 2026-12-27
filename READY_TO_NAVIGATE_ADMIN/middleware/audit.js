// Audit Logger Helper
const crypto = require('node:crypto');
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');

function logAudit({ adminId = null, adminUsername = 'anonymous', action, entityType, entityId = null, details = null, ip = '127.0.0.1' }) {
  try {
    const logId = `audit-${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
    const timestamp = new Date().toISOString();

    db.prepare(`
      INSERT INTO system_audit_logs (log_id, admin_id, admin_username, action, entity_type, entity_id, details, ip_address, timestamp)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(logId, adminId, adminUsername, action, entityType, entityId, details, ip, timestamp);

    return syncRowToFirestore(db, 'system_audit_logs', logId);
  } catch (err) {
    console.error('[Audit Logger Error]', err);
    return Promise.resolve(false);
  }
}

module.exports = {
  logAudit
};
