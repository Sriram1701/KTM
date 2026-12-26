// Automated Test Suite for READY TO NAVIGATE – Admin Control Center
// Verifies Authentication, RBAC, Ingestion, Sanitization, Deletion, and Health Endpoints
const http = require('node:http');
const app = require('../server');

const TEST_PORT = 5001;
let server;

function makeRequest(path, { method = 'GET', headers = {}, body = null } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({
      hostname: '127.0.0.1',
      port: TEST_PORT,
      path,
      method,
      headers: {
        'Content-Type': 'application/json',
        ...headers
      }
    }, res => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        try {
          resolve({ status: res.statusCode, headers: res.headers, body: JSON.parse(data) });
        } catch {
          resolve({ status: res.statusCode, headers: res.headers, body: data });
        }
      });
    });

    req.on('error', reject);
    if (body) {
      req.write(typeof body === 'string' ? body : JSON.stringify(body));
    }
    req.end();
  });
}

let passed = 0;
let failed = 0;

function assert(condition, message) {
  if (condition) {
    console.log(`  ✓ ${message}`);
    passed++;
  } else {
    console.error(`  ✗ FAIL: ${message}`);
    failed++;
  }
}

async function runTests() {
  console.log('======================================================');
  console.log('  RUNNING ADMIN CONTROL CENTER TEST SUITE');
  console.log('======================================================');

  server = app.listen(TEST_PORT, '127.0.0.1');
  await new Promise(r => setTimeout(r, 400));

  let superAdminToken = '';
  let supportSpecialistToken = '';

  try {
    // 1. Health Probe Test
    console.log('\n[1. System Health Endpoint]');
    const health = await makeRequest('/api/v1/system/health');
    assert(health.status === 200, 'Health endpoint responds with HTTP 200');
    assert(health.body.status === 'HEALTHY', 'System reports HEALTHY overall status');
    assert(health.body.database.status === 'HEALTHY', 'SQLite database reports HEALTHY');

    // 2. Authentication: Failed Login
    console.log('\n[2. Authentication & Credential Protection]');
    const failLogin = await makeRequest('/api/v1/auth/login', {
      method: 'POST',
      body: { username: 'superadmin', password: 'WrongPassword123' }
    });
    assert(failLogin.status === 401, 'Invalid password rejected with HTTP 401');

    // 3. Authentication: Valid Super Admin Login
    const validLogin = await makeRequest('/api/v1/auth/login', {
      method: 'POST',
      body: { username: 'superadmin', password: 'Admin@Ready2Nav!2026' }
    });
    assert(validLogin.status === 200, 'Super admin login successful with HTTP 200');
    assert(validLogin.body.token !== undefined, 'Returns valid JWT token');
    assert(validLogin.body.user.role === 'super_admin', 'User role is super_admin');
    superAdminToken = validLogin.body.token;

    // 4. Provision Support Specialist Account & RBAC Verification
    console.log('\n[3. RBAC & Admin User Provisioning]');
    const createSupport = await makeRequest('/api/v1/auth/admins', {
      method: 'POST',
      headers: { Authorization: `Bearer ${superAdminToken}` },
      body: {
        username: 'support_test_user',
        email: 'support_test@readytonavigate.com',
        password: 'Password@Support123',
        role: 'support_specialist',
        full_name: 'Support Specialist Tester'
      }
    });
    assert(createSupport.status === 201 || createSupport.status === 409, 'Support specialist created or exists');

    // Login as Support Specialist
    const supportLogin = await makeRequest('/api/v1/auth/login', {
      method: 'POST',
      body: { username: 'support_test_user', password: 'Password@Support123' }
    });
    supportSpecialistToken = supportLogin.body.token;

    // Verify RBAC: Support Specialist should be FORBIDDEN from managing admin users
    const forbiddenAdmins = await makeRequest('/api/v1/auth/admins', {
      headers: { Authorization: `Bearer ${supportSpecialistToken}` }
    });
    assert(forbiddenAdmins.status === 403, 'Support Specialist correctly denied access to admin management (HTTP 403)');

    // 5. Telemetry Heartbeat Ingestion
    console.log('\n[4. Telemetry Heartbeat Ingestion & Consent Verification]');
    const noConsentHeartbeat = await makeRequest('/api/v1/telemetry/heartbeat', {
      method: 'POST',
      body: { appVersion: 'v1.0.0', consentGiven: false }
    });
    assert(noConsentHeartbeat.body.status === 'ignored', 'Discarded telemetry when consentGiven = false');

    const validHeartbeat = await makeRequest('/api/v1/telemetry/heartbeat', {
      method: 'POST',
      body: {
        deviceId: 'device-test-12345',
        appVersion: 'v1.0.0',
        osVersion: 'Android 14 (API 34)',
        deviceModel: 'Pixel 8 Pro',
        manufacturer: 'Google',
        consentGiven: true
      }
    });
    assert(validHeartbeat.status === 200, 'Consent-verified heartbeat recorded (HTTP 200)');
    assert(validHeartbeat.body.status === 'recorded', 'Heartbeat status is recorded');

    // 6. Sanitized Error & Crash Ingestion
    console.log('\n[5. Error Sanitization & Fingerprint Grouping]');
    const rawErrorWithSecrets = 'Bluetooth error connecting to 00:1A:7D:DA:71:13 with auth_token=secret_jwt_xyz999 at +919876543210';
    const reportError = await makeRequest('/api/v1/errors/report', {
      method: 'POST',
      body: {
        category: 'bluetooth',
        errorMessage: rawErrorWithSecrets,
        affectedModule: 'BCCU_BLE',
        appVersion: 'v1.0.0',
        severity: 'high'
      }
    });
    assert(reportError.status === 201, 'Error report ingested successfully (HTTP 201)');

    // Verify error was sanitized in the database
    const bugList = await makeRequest('/api/v1/errors', {
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    const savedBug = bugList.body.bugs.find(b => b.error_id === reportError.body.errorId);
    assert(savedBug !== undefined, 'Saved bug retrieved from database');
    assert(!savedBug.error_message.includes('00:1A:7D:DA:71:13'), 'Bluetooth MAC address successfully sanitized');
    assert(!savedBug.error_message.includes('secret_jwt_xyz999'), 'Auth token successfully redacted');

    // 7. Diagnostic Report Ingestion (With User Consent)
    console.log('\n[6. Diagnostic Report Ingestion & Module Checklist]');
    const diagReport = await makeRequest('/api/v1/diagnostics/submit', {
      method: 'POST',
      body: {
        appVersion: 'v1.0.0',
        bikeModel: 'KTM 390 Duke',
        consentGiven: true,
        modulesPassed: 8,
        modulesFailed: 1,
        modulesWarning: 0,
        bluetoothStatus: 'CONNECTED_OK',
        mapsStatus: 'MAPS_OPERATIONAL',
        voiceStatus: 'NATIVE_OK',
        storageStatus: 'HEALTHY',
        summaryText: 'Routine system diagnostic check',
        reportData: {
          gattStatus: 'CONNECTED',
          batteryLevel: 94
        }
      }
    });
    assert(diagReport.status === 201, 'Diagnostic report securely accepted (HTTP 201)');
    assert(diagReport.body.reportId !== undefined, 'Assigned unique reportId');

    // 8. Support Ticket Flow: Creation, Reply & Internal Notes
    console.log('\n[7. Customer Support Tickets & Conversation History]');
    const ticketRes = await makeRequest('/api/v1/support/tickets', {
      method: 'POST',
      body: {
        riderName: 'Test Rider Sriram',
        contactEmail: 'rider@example.com',
        bikeModel: 'KTM 390 Duke (2024)',
        category: 'Bluetooth',
        subject: 'Bluetooth reconnect question',
        description: 'Does the TFT auto-reconnect when cycling ignition key?'
      }
    });
    assert(ticketRes.status === 201, 'Support ticket created (HTTP 201)');
    const ticketId = ticketRes.body.ticketId;

    // Support specialist replies to ticket
    const replyRes = await makeRequest(`/api/v1/support/tickets/${ticketId}/replies`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${supportSpecialistToken}` },
      body: {
        message: 'Yes! The background BLE service monitors reconnection with backoff retry.',
        is_internal_note: 0
      }
    });
    assert(replyRes.status === 201, 'Support specialist reply posted successfully');

    // 9. Data Privacy & DPDP Deletion Workflow
    console.log('\n[8. User Management & DPDP Deletion]');
    const registerUser = await makeRequest('/api/v1/users/register', {
      method: 'POST',
      body: {
        riderName: 'Temporary User To Delete',
        email: 'temp@test.com',
        bikeModel: 'KTM 250 Duke'
      }
    });
    assert(registerUser.status === 201, 'Rider registered');
    const riderId = registerUser.body.riderId;

    const requestDel = await makeRequest(`/api/v1/users/${riderId}/request-deletion`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(requestDel.status === 200, 'User marked as deletion_pending');

    const purgeUser = await makeRequest(`/api/v1/users/${riderId}/purge`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(purgeUser.status === 200, 'User records permanently purged');

    // 10. Reports & Exports
    console.log('\n[9. Data Export & CSV Generation]');
    const exportCsv = await makeRequest('/api/v1/system/export/diagnostics?format=csv', {
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(exportCsv.status === 200, 'Export diagnostics as CSV returned HTTP 200');
    assert(typeof exportCsv.body === 'string' && exportCsv.body.includes('report_id'), 'CSV contains header columns');

    console.log('\n======================================================');
    console.log(`  TEST RESULTS: ${passed} PASSED / ${failed} FAILED`);
    console.log('======================================================');

  } catch (err) {
    console.error('Fatal test execution error:', err);
    failed++;
  } finally {
    server.close();
    process.exit(failed > 0 ? 1 : 0);
  }
}

runTests();
