// READY TO NAVIGATE – ADMIN CONTROL CENTER
// Standalone Production-Ready Admin Platform & REST API Server
const express = require('express');
const cors = require('cors');
const path = require('node:path');
const { initDatabase, db } = require('./config/database');
const { ensureFirestoreHydrated } = require('./config/firestore');
const { PORT } = require('./config/constants');

// Route imports
const authRoutes = require('./routes/auth.routes');
const dashboardRoutes = require('./routes/dashboard.routes');
const usersRoutes = require('./routes/users.routes');
const telemetryRoutes = require('./routes/telemetry.routes');
const errorsRoutes = require('./routes/errors.routes');
const diagnosticsRoutes = require('./routes/diagnostics.routes');
const supportRoutes = require('./routes/support.routes');
const compatibilityRoutes = require('./routes/compatibility.routes');
const mapsRoutes = require('./routes/maps.routes');
const voiceRoutes = require('./routes/voice.routes');
const versionsRoutes = require('./routes/versions.routes');
const notificationsRoutes = require('./routes/notifications.routes');
const systemRoutes = require('./routes/system.routes');

// Initialize database & schema
initDatabase();

const app = express();

// Restore original URL path when invoked via Vercel rewrite (?__path=...)
app.use((req, res, next) => {
  const qIndex = req.url.indexOf('?');
  if (qIndex !== -1) {
    const params = new URLSearchParams(req.url.slice(qIndex + 1));
    const forwardedPath = params.get('__path');
    if (forwardedPath !== null) {
      params.delete('__path');
      const normalizedPath = forwardedPath.startsWith('/') ? forwardedPath : `/${forwardedPath}`;
      const remainingQs = params.toString();
      req.url = remainingQs ? `${normalizedPath}?${remainingQs}` : normalizedPath;
    }
  }
  next();
});

// Security & Parsing Middleware
app.use(cors({
  origin: '*',
  methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization']
}));
app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true, limit: '10mb' }));

// Request timestamp & header logger
app.use((req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('X-XSS-Protection', '1; mode=block');
  next();
});

// Hydrate SQLite from Firebase Firestore on cold start if configured
app.use('/api/v1', async (req, res, next) => {
  try {
    await ensureFirestoreHydrated(db);
  } catch (_) {}
  next();
});

// REST API Endpoints (/api/v1/...)
app.use('/api/v1/auth', authRoutes);
app.use('/api/v1/dashboard', dashboardRoutes);
app.use('/api/v1/users', usersRoutes);
app.use('/api/v1/telemetry', telemetryRoutes);
app.use('/api/v1/errors', errorsRoutes);
app.use('/api/v1/diagnostics', diagnosticsRoutes);
app.use('/api/v1/support', supportRoutes);
app.use('/api/v1/compatibility', compatibilityRoutes);
app.use('/api/v1/maps', mapsRoutes);
app.use('/api/v1/voice', voiceRoutes);
app.use('/api/v1/versions', versionsRoutes);
app.use('/api/v1/notifications', notificationsRoutes);
app.use('/api/v1/system', systemRoutes);

// Health check shorthand
app.get('/api/v1/health', (req, res) => res.redirect('/api/v1/system/health'));

// Serve Admin Dashboard Static Frontend
const publicDir = path.join(__dirname, 'public');
app.use(express.static(publicDir));

// Fallback to index.html for SPA client-side routing
app.use((req, res) => {
  if (req.path.startsWith('/api/')) {
    return res.status(404).json({ error: 'Endpoint not found' });
  }
  res.sendFile(path.join(publicDir, 'index.html'));
});

// Start local HTTP server only when executed directly (not when imported by Vercel serverless)
if (require.main === module && !process.env.VERCEL) {
  const server = app.listen(PORT, '0.0.0.0', () => {
    console.log(`======================================================`);
    console.log(`  READY TO NAVIGATE – ADMIN CONTROL CENTER`);
    console.log(`  Server running at: http://localhost:${PORT}/`);
    console.log(`  API Base:         http://localhost:${PORT}/api/v1/`);
    console.log(`  Health Check:     http://localhost:${PORT}/api/v1/health`);
    console.log(`======================================================`);
  });

  // Graceful termination
  process.on('SIGTERM', () => {
    console.log('[Server] SIGTERM received. Shutting down gracefully...');
    server.close(() => process.exit(0));
  });
}

module.exports = app;
