// Sliding-window in-memory rate limiter for ingestion & API protection
const requestLogs = new Map();

function rateLimiter({ windowMs = 60000, maxRequests = 100, keyPrefix = 'ip' }) {
  return (req, res, next) => {
    const ip = req.ip || req.connection.remoteAddress || '127.0.0.1';
    const key = `${keyPrefix}:${ip}`;
    const now = Date.now();

    if (!requestLogs.has(key)) {
      requestLogs.set(key, []);
    }

    const timestamps = requestLogs.get(key);
    // Filter timestamps within the current sliding window
    const recent = timestamps.filter(t => now - t < windowMs);
    recent.push(now);
    requestLogs.set(key, recent);

    if (recent.length > maxRequests) {
      return res.status(429).json({
        error: 'Too Many Requests',
        message: `Rate limit exceeded. Try again in ${Math.ceil((windowMs - (now - recent[0])) / 1000)} seconds.`,
        retryAfter: Math.ceil(windowMs / 1000)
      });
    }

    res.setHeader('X-RateLimit-Limit', maxRequests);
    res.setHeader('X-RateLimit-Remaining', Math.max(0, maxRequests - recent.length));
    next();
  };
}

// Garbage collection for stale keys every 5 minutes
setInterval(() => {
  const now = Date.now();
  for (const [key, timestamps] of requestLogs.entries()) {
    const valid = timestamps.filter(t => now - t < 300000);
    if (valid.length === 0) {
      requestLogs.delete(key);
    } else {
      requestLogs.set(key, valid);
    }
  }
}, 300000).unref();

module.exports = {
  rateLimiter
};
