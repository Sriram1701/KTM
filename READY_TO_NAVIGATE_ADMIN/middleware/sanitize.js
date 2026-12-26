// Sanitization middleware to scrub sensitive credentials, MAC addresses, and PII
const { SENSITIVE_PATTERNS } = require('../config/constants');

function sanitizeText(input) {
  if (typeof input !== 'string') return input;
  let clean = input;

  // Redact Bluetooth MAC addresses: [REDACTED_MAC]
  clean = clean.replace(/([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})/g, '[REDACTED_MAC]');

  // Redact Bearer tokens: Bearer [REDACTED_TOKEN]
  clean = clean.replace(/bearer\s+[a-zA-Z0-9_\-\.]+/gi, 'Bearer [REDACTED_TOKEN]');

  // Redact API Keys: api_key=[REDACTED_KEY]
  clean = clean.replace(/(api[_\-]?key|secret|password|auth_token)\s*[:=]\s*['"]?[a-zA-Z0-9_\-]+['"]?/gi, '$1=[REDACTED_CREDENTIAL]');

  // Redact Indian phone numbers
  clean = clean.replace(/(?:\+91|0)?[6-9]\d{9}/g, '[REDACTED_PHONE]');

  return clean;
}

function sanitizeObject(obj) {
  if (!obj || typeof obj !== 'object') return obj;
  if (Array.isArray(obj)) return obj.map(sanitizeObject);

  const sanitized = {};
  for (const [key, value] of Object.entries(obj)) {
    const lowerKey = key.toLowerCase();
    if (lowerKey.includes('password') || lowerKey.includes('secret') || lowerKey.includes('token')) {
      sanitized[key] = '[REDACTED]';
    } else if (typeof value === 'string') {
      sanitized[key] = sanitizeText(value);
    } else if (typeof value === 'object' && value !== null) {
      sanitized[key] = sanitizeObject(value);
    } else {
      sanitized[key] = value;
    }
  }
  return sanitized;
}

function sanitizeMiddleware(req, res, next) {
  if (req.body) {
    if (req.body.stackTrace || req.body.stack_trace) {
      req.body.sanitizedStackTrace = sanitizeText(req.body.stackTrace || req.body.stack_trace);
    }
    if (req.body.message || req.body.errorMessage) {
      req.body.sanitizedMessage = sanitizeText(req.body.message || req.body.errorMessage);
    }
  }
  next();
}

module.exports = {
  sanitizeText,
  sanitizeObject,
  sanitizeMiddleware
};
