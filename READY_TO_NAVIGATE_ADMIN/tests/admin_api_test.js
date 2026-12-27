// Automated Test Suite for READY TO NAVIGATE – Admin Control Center
// Verifies Strict Single-Gmail Passwordless Google Auth, RBAC, Sanitization, User CRUD, and Health Endpoints
const http = require('node:http');
const crypto = require('node:crypto');
const app = require('../server');
const authRoutes = require('../routes/auth.routes');
const firestoreBridge = require('../config/firestore');
const { STRICT_ADMIN_EMAIL, GOOGLE_CLIENT_ID } = require('../config/constants');
const { createToken } = require('../middleware/auth');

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

function signMockGoogleIdToken(claims, privateKey, kid = 'test-kid-1') {
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT', kid })).toString('base64url');
  const payload = Buffer.from(JSON.stringify(claims)).toString('base64url');
  const signer = crypto.createSign('RSA-SHA256');
  signer.update(`${header}.${payload}`);
  signer.end();
  const signature = signer.sign(privateKey).toString('base64url');
  return `${header}.${payload}.${signature}`;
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

  // Generate ephemeral RSA keypair to verify real RS256 Google ID token verification
  const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const publicJwk = publicKey.export({ format: 'jwk' });
  publicJwk.kid = 'test-kid-1';
  publicJwk.alg = 'RS256';
  publicJwk.use = 'sig';
  authRoutes.setGoogleCertsFetcherForTesting(async () => ({ keys: [publicJwk] }));

  server = app.listen(TEST_PORT, '127.0.0.1');
  await new Promise(r => setTimeout(r, 400));

  let superAdminToken = '';

  try {
    // 1. Health Probe Test
    console.log('\n[1. System Health Endpoint]');
    const health = await makeRequest('/api/v1/system/health');
    assert(health.status === 200, 'Health endpoint responds with HTTP 200');
    assert(health.body.status === 'HEALTHY', 'System reports HEALTHY overall status');
    assert(health.body.database.status === 'HEALTHY', 'SQLite database reports HEALTHY');

    // 2. Strict Single-Gmail Passwordless Google Auth Tests
    console.log('\n[2. Strict Single-Gmail Google Auth Rules]');
    const googleCfg = await makeRequest('/api/v1/auth/google-config');
    assert(googleCfg.status === 200, 'Google config endpoint returns HTTP 200');
    assert(googleCfg.body.allowedEmail === STRICT_ADMIN_EMAIL, `Allowed admin email is ${STRICT_ADMIN_EMAIL}`);

    const rewrittenCfg = await makeRequest('/api/index?__path=/api/v1/auth/google-config');
    assert(rewrittenCfg.status === 200 && rewrittenCfg.body.allowedEmail === STRICT_ADMIN_EMAIL, 'Vercel __path rewrite resolves API endpoint cleanly');

    // Legacy password login must be blocked
    const passwordAttempt = await makeRequest('/api/v1/auth/login', {
      method: 'POST',
      body: { username: 'superadmin', password: 'Admin@Ready2Nav!2026' }
    });
    assert(passwordAttempt.status === 403, 'Legacy password login strictly blocked with HTTP 403');

    // Valid Google ID token for ANOTHER Gmail must be strictly blocked
    const nowSec = Math.floor(Date.now() / 1000);
    const otherGmailToken = signMockGoogleIdToken({
      iss: 'https://accounts.google.com',
      aud: GOOGLE_CLIENT_ID,
      sub: 'google-uid-other',
      email: 'someone.else@gmail.com',
      email_verified: true,
      name: 'Other Gmail',
      exp: nowSec + 3600
    }, privateKey);

    const deniedRes = await makeRequest('/api/v1/auth/google', {
      method: 'POST',
      body: { credential: otherGmailToken }
    });
    assert(deniedRes.status === 403, 'Other Gmail account strictly denied with HTTP 403');

    // Valid Google ID token for lovelysriram1712@gmail.com succeeds without password
    const allowedGmailToken = signMockGoogleIdToken({
      iss: 'https://accounts.google.com',
      aud: GOOGLE_CLIENT_ID,
      sub: 'google-uid-primary',
      email: STRICT_ADMIN_EMAIL,
      email_verified: true,
      name: 'Sriram Admin',
      exp: nowSec + 3600
    }, privateKey);

    const allowedRes = await makeRequest('/api/v1/auth/google', {
      method: 'POST',
      body: { credential: allowedGmailToken }
    });
    assert(allowedRes.status === 200, `Authorized Gmail (${STRICT_ADMIN_EMAIL}) logs in directly (HTTP 200)`);
    assert(allowedRes.body.token !== undefined, 'Returns valid admin JWT token');
    assert(allowedRes.body.user.email === STRICT_ADMIN_EMAIL, 'User email matches strict admin Gmail');
    superAdminToken = allowedRes.body.token;

    // Provisioning any other admin Gmail must be blocked
    const createOtherAdmin = await makeRequest('/api/v1/auth/admins', {
      method: 'POST',
      headers: { Authorization: `Bearer ${superAdminToken}` },
      body: {
        username: 'attacker',
        email: 'attacker@gmail.com',
        password: 'Password@123',
        role: 'admin',
        full_name: 'Attacker'
      }
    });
    assert(createOtherAdmin.status === 403, 'Creating another admin Gmail strictly blocked (HTTP 403)');

    // Forged JWT for non-authorized email rejected by requireAuth middleware
    const forgedToken = createToken({
      id: 'admin-super-primary',
      username: 'other@gmail.com',
      email: 'other@gmail.com',
      role: 'super_admin'
    });
    const forgedMe = await makeRequest('/api/v1/auth/me', {
      headers: { Authorization: `Bearer ${forgedToken}` }
    });
    assert(forgedMe.status === 403, 'Middleware strictly rejects non-authorized email token (HTTP 403)');

    // 3. Telemetry Heartbeat Ingestion
    console.log('\n[3. Telemetry Heartbeat Ingestion & Consent Verification]');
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

    // 4. Sanitized Error & Crash Ingestion
    console.log('\n[4. Error Sanitization & Fingerprint Grouping]');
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
    assert(reportError.status === 201 || reportError.status === 200, 'Error report ingested successfully (HTTP 200/201)');

    const bugList = await makeRequest('/api/v1/errors', {
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    const savedBug = bugList.body.bugs.find(b => b.error_id === reportError.body.errorId);
    assert(savedBug !== undefined, 'Saved bug retrieved from database');
    assert(!savedBug.error_message.includes('00:1A:7D:DA:71:13'), 'Bluetooth MAC address successfully sanitized');

    // 5. User Management CRUD, Status Toggle & DPDP Deletion Workflow
    console.log('\n[5. User Management CRUD, Upsert & DPDP Deletion]');
    const registerUser = await makeRequest('/api/v1/users/register', {
      method: 'POST',
      body: {
        id: 'uid-rider-test-1',
        riderName: 'Sriram Rider',
        email: 'rider1@gmail.com',
        bikeModel: 'KTM 390 Duke',
        bikeNickname: 'Duke 390'
      }
    });
    assert(registerUser.status === 201, 'Rider registered (HTTP 201)');
    const riderId = registerUser.body.riderId;

    // Upsert on second sync updates instead of creating duplicate
    const upsertUser = await makeRequest('/api/v1/users/register', {
      method: 'POST',
      body: {
        id: 'uid-rider-test-1',
        riderName: 'Sriram Rider Updated',
        email: 'rider1@gmail.com',
        bikeModel: 'KTM 390 Duke'
      }
    });
    assert(upsertUser.status === 200 && upsertUser.body.riderId === riderId, 'Rider upsert updates existing record');

    // Admin suspends and edits rider
    const patchUser = await makeRequest(`/api/v1/users/${riderId}`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${superAdminToken}` },
      body: {
        riderName: 'Sriram Edited',
        status: 'inactive'
      }
    });
    assert(patchUser.status === 200 && patchUser.body.user.status === 'inactive', 'Admin can edit and suspend rider');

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

    // 6. Reports & Exports
    console.log('\n[6. Data Export & CSV Generation]');
    const exportCsv = await makeRequest('/api/v1/system/export/users?format=csv', {
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(exportCsv.status === 200, 'Export users as CSV returned HTTP 200');

    // 7. Firebase Cloud Firestore Persistence Bridge
    console.log('\n[7. Firebase Cloud Firestore Hydration & Write-Through Sync]');
    const mockFirestoreStore = new Map();
    const getColMap = (name) => {
      if (!mockFirestoreStore.has(name)) mockFirestoreStore.set(name, new Map());
      return mockFirestoreStore.get(name);
    };
    const mockFirestore = {
      collection(name) {
        const colMap = getColMap(name);
        return {
          async get() {
            const docs = [];
            for (const [id, data] of colMap.entries()) {
              docs.push({ id, data: () => ({ ...data }) });
            }
            return { docs };
          },
          doc(id) {
            return {
              async set(data) { colMap.set(id, { ...data }); },
              async delete() { colMap.delete(id); }
            };
          }
        };
      }
    };
    // Seed a cloud rider in mock Firestore before hydration
    getColMap('admin_registered_riders').set('cloud-rider-1', {
      id: 'cloud-rider-1',
      rider_name: 'Cloud Synced Rider',
      email: 'cloudrider@gmail.com',
      phone: null,
      bike_model: 'KTM 390 Duke',
      bike_nickname: 'Cloud Duke',
      app_version: 'v1.0.0',
      status: 'active',
      registered_at: new Date().toISOString(),
      last_active_at: new Date().toISOString(),
      deletion_requested_at: null
    });

    firestoreBridge.setFirestoreForTesting(mockFirestore);

    const fsHealth = await makeRequest('/api/v1/system/health');
    assert(fsHealth.status === 200 && fsHealth.body.database.firestoreConnected === true, 'Health reports Firestore connected');

    const fsUsers = await makeRequest('/api/v1/users?search=Cloud%20Synced%20Rider', {
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(fsUsers.status === 200 && fsUsers.body.users.some(u => u.id === 'cloud-rider-1'), 'Cold-start hydration loaded Firestore rider into SQLite');

    // Write-through sync + purge sync
    const fsReg = await makeRequest('/api/v1/users/register', {
      method: 'POST',
      body: { id: 'cloud-rider-2', riderName: 'Synced Rider 2', email: 'synced2@gmail.com' }
    });
    assert(fsReg.status === 201 && getColMap('admin_registered_riders').has('cloud-rider-2'), 'New rider mirrored to Firestore');

    await makeRequest('/api/v1/users/cloud-rider-1/purge', {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    await makeRequest('/api/v1/users/cloud-rider-2/purge', {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${superAdminToken}` }
    });
    assert(!getColMap('admin_registered_riders').has('cloud-rider-2'), 'Purged rider deleted from Firestore');

    firestoreBridge.setFirestoreForTesting(null);

    console.log('\n======================================================');
    console.log(`  TEST RESULTS: ${passed} PASSED / ${failed} FAILED`);
    console.log('======================================================');

  } catch (err) {
    console.error('Fatal test execution error:', err);
    failed++;
  } finally {
    authRoutes.setGoogleCertsFetcherForTesting(null);
    server.close();
    process.exit(failed > 0 ? 1 : 0);
  }
}

runTests();
