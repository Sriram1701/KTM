// System Constants & RBAC Configuration
const path = require('node:path');

module.exports = {
  PORT: process.env.PORT || 5000,
  JWT_SECRET: process.env.JWT_SECRET || 'ready-to-navigate-secret-key-2026-audit-center-secure',
  JWT_EXPIRES_IN_HOURS: 8,
  STRICT_ADMIN_EMAIL: (process.env.ALLOWED_ADMIN_EMAIL || 'lovelysriram1712@gmail.com').trim().toLowerCase(),
  GOOGLE_CLIENT_ID: process.env.GOOGLE_CLIENT_ID || '728626901155-vnc5lvkk1rnoobdq9ggduploheu303ff.apps.googleusercontent.com',
  
  // 5 Canonical Roles
  ROLES: {
    SUPER_ADMIN: 'super_admin',
    ADMIN: 'admin',
    SUPPORT_SPECIALIST: 'support_specialist',
    DIAGNOSTICS_ANALYST: 'diagnostics_analyst',
    AUDITOR: 'auditor'
  },

  // Permissions Matrix
  ROLE_PERMISSIONS: {
    super_admin: [
      'view_dashboard',
      'view_users',
      'manage_users',
      'delete_users',
      'view_analytics',
      'view_bugs',
      'manage_bugs',
      'view_diagnostics',
      'manage_diagnostics',
      'view_support',
      'manage_support',
      'view_compatibility',
      'manage_versions',
      'manage_announcements',
      'view_system_health',
      'manage_admin_users',
      'view_audit_logs',
      'export_reports'
    ],
    admin: [
      'view_dashboard',
      'view_users',
      'manage_users',
      'view_analytics',
      'view_bugs',
      'manage_bugs',
      'view_diagnostics',
      'manage_diagnostics',
      'view_support',
      'manage_support',
      'view_compatibility',
      'manage_versions',
      'manage_announcements',
      'view_system_health',
      'view_audit_logs',
      'export_reports'
    ],
    support_specialist: [
      'view_dashboard',
      'view_users',
      'view_support',
      'manage_support',
      'view_diagnostics',
      'view_bugs',
      'manage_bugs'
    ],
    diagnostics_analyst: [
      'view_dashboard',
      'view_diagnostics',
      'manage_diagnostics',
      'view_bugs',
      'manage_bugs',
      'view_compatibility',
      'export_reports'
    ],
    auditor: [
      'view_dashboard',
      'view_users',
      'view_analytics',
      'view_bugs',
      'view_diagnostics',
      'view_support',
      'view_compatibility',
      'view_system_health',
      'view_audit_logs',
      'export_reports'
    ]
  },

  // Sanitization Redaction Regex Patterns
  SENSITIVE_PATTERNS: [
    /bearer\s+[a-zA-Z0-9_\-\.]+/gi,
    /api[_\-]?key\s*[:=]\s*['"]?[a-zA-Z0-9_\-]+['"]?/gi,
    /([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})/g, // Bluetooth MAC addresses
    /\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,7}\b/g, // Personal emails in raw stack traces
    /(?:\+91|0)?[6-9]\d{9}/g // Indian Phone Numbers
  ]
};
