// Bike and Device Hardware Compatibility Routes
const express = require('express');
const router = express.Router();
const { db } = require('../config/database');
const { syncRowToFirestore } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');

// GET /api/v1/compatibility/models (Compatibility Table & Rates)
router.get('/models', requireAuth, requirePermission('view_compatibility'), (req, res) => {
  const models = db.prepare('SELECT * FROM bike_compatibility ORDER BY ble_success_count DESC').all();

  // Android device telemetry distribution
  const deviceStats = db.prepare(`
    SELECT device_model, manufacturer, count(*) as active_count,
           min(first_installed_at) as earliest_seen, max(last_heartbeat_at) as latest_seen
    FROM device_installations
    GROUP BY device_model, manufacturer
    ORDER BY active_count DESC
    LIMIT 20
  `).all();

  // Android OS version breakdown
  const osStats = db.prepare(`
    SELECT os_version, count(*) as count
    FROM device_installations
    GROUP BY os_version
    ORDER BY count DESC
  `).all();

  res.json({
    bikeModels: models.map(m => {
      const totalBle = m.ble_success_count + m.ble_fail_count;
      const totalTft = m.tft_success_count + m.tft_fail_count;
      return {
        ...m,
        bleSuccessRate: totalBle > 0 ? `${((m.ble_success_count / totalBle) * 100).toFixed(1)}%` : '100%',
        tftSuccessRate: totalTft > 0 ? `${((m.tft_success_count / totalTft) * 100).toFixed(1)}%` : (m.hud_mode_count > 0 ? 'N/A (Uses Phone HUD)' : '100%')
      };
    }),
    topDevices: deviceStats,
    osVersions: osStats
  });
});

// PATCH /api/v1/compatibility/models/:id (Admin Update Status)
router.patch('/models/:id', requireAuth, requirePermission('view_compatibility'), async (req, res) => {
  const { compatibility_status } = req.body;
  const valid = ['Verified', 'Conditional', 'Testing Required', 'Unsupported'];

  if (!valid.includes(compatibility_status)) {
    return res.status(400).json({ error: `Invalid status. Must be one of: ${valid.join(', ')}` });
  }

  db.prepare('UPDATE bike_compatibility SET compatibility_status = ?, last_reported_at = ? WHERE id = ?')
    .run(compatibility_status, new Date().toISOString(), req.params.id);

  await syncRowToFirestore(db, 'bike_compatibility', req.params.id);

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'UPDATE_BIKE_COMPATIBILITY_STATUS',
    entityType: 'bike_compatibility',
    entityId: req.params.id,
    details: `Updated compatibility status to ${compatibility_status}`
  });

  res.json({ message: 'Compatibility status updated successfully' });
});

module.exports = router;
