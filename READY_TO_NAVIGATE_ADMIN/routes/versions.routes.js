// App Releases & Version Management Routes
const express = require('express');
const router = express.Router();
const { db } = require('../config/database');
const { syncAllRowsToFirestore } = require('../config/firestore');
const { requireAuth, requirePermission } = require('../middleware/auth');
const { logAudit } = require('../middleware/audit');

// GET /api/v1/versions (All Releases & Adoption Stats)
router.get('/', requireAuth, (req, res) => {
  const releases = db.prepare('SELECT * FROM app_releases ORDER BY version_code DESC').all();

  // Compute active adoption per version
  const adoption = db.prepare(`
    SELECT app_version, count(*) as active_devices
    FROM device_installations
    WHERE is_active = 1
    GROUP BY app_version
  `).all();

  const totalActive = db.prepare('SELECT count(*) as count FROM device_installations WHERE is_active = 1').get().count;

  const versionStats = releases.map(r => {
    const found = adoption.find(a => a.app_version === r.version_name);
    const count = found ? found.active_devices : 0;
    return {
      ...r,
      activeDevices: count,
      adoptionRate: totalActive > 0 ? `${((count / totalActive) * 100).toFixed(1)}%` : '0%'
    };
  });

  res.json({
    releases: versionStats,
    currentProduction: releases.find(r => r.is_current_production === 1) || null
  });
});

// POST /api/v1/versions (Publish New Release Notes - Admin only)
router.post('/', requireAuth, requirePermission('manage_versions'), async (req, res) => {
  const { versionName, versionCode, releaseDate, releaseNotes, isCurrentProduction = 0, isCriticalUpdate = 0 } = req.body;

  if (!versionName || !versionCode || !releaseNotes) {
    return res.status(400).json({ error: 'versionName, versionCode, and releaseNotes are required' });
  }

  if (isCurrentProduction) {
    // Unset current production on previous versions
    db.prepare('UPDATE app_releases SET is_current_production = 0').run();
  }

  db.prepare(`
    INSERT OR REPLACE INTO app_releases (version_name, version_code, release_date, release_notes, is_current_production, is_critical_update)
    VALUES (?, ?, ?, ?, ?, ?)
  `).run(
    versionName,
    parseInt(versionCode),
    releaseDate || new Date().toISOString().split('T')[0],
    releaseNotes.trim(),
    isCurrentProduction ? 1 : 0,
    isCriticalUpdate ? 1 : 0
  );

  await syncAllRowsToFirestore(db, 'app_releases');

  await logAudit({
    adminId: req.user.id,
    adminUsername: req.user.username,
    action: 'PUBLISH_APP_RELEASE',
    entityType: 'app_releases',
    entityId: versionName,
    details: `Published version ${versionName} (${versionCode}). Production: ${isCurrentProduction ? 'YES' : 'NO'}`
  });

  res.status(201).json({ message: 'Release published successfully', versionName });
});

module.exports = router;
