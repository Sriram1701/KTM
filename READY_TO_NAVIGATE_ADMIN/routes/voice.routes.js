// Voice Assistant Health & Telemetry Routes
const express = require('express');
const router = express.Router();
const { db } = require('../config/database');
const { requireAuth } = require('../middleware/auth');

// GET /api/v1/voice/health
router.get('/health', requireAuth, (req, res) => {
  // Aggregate voice errors from error_crash_reports
  const voiceErrors = db.prepare(`
    SELECT error_id, error_message, occurrences, app_version, device_model, last_seen_at
    FROM error_crash_reports
    WHERE category = 'voice' OR affected_module LIKE '%voice%' OR affected_module LIKE '%mic%' OR affected_module LIKE '%speech%'
    ORDER BY last_seen_at DESC
    LIMIT 20
  `).all();

  const totalVoiceErrors = voiceErrors.reduce((sum, e) => sum + e.occurrences, 0);

  res.json({
    voiceHealth: {
      engineStatus: 'OPERATIONAL',
      privacyCompliance: 'DPDP Act Compliant (Zero raw audio recordings or conversations stored)',
      supportedLanguages: [
        { code: 'ta-IN', name: 'Tamil (தமிழ்)', default: true },
        { code: 'en-IN', name: 'English (India)', default: false }
      ],
      ttsStatus: 'Native Android TTS Engine (speech_to_text + flutter_tts)',
      totalReportedIncidents: totalVoiceErrors,
      microphonePermissionDenials: voiceErrors.filter(e => e.error_message.toLowerCase().includes('permission')).length
    },
    recentIncidents: voiceErrors
  });
});

module.exports = router;
