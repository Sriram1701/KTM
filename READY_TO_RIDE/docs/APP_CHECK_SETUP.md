# Firebase App Check / Play Integrity Readiness — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Firebase Project:** `ready-to-navigate` (`25725645349`)  
**Firebase Android App ID:** `1:25725645349:android:e58e584bd6e2e94b94c5cc`  
**Android Application ID:** `com.readytonavigate.app`  
**Status:** Local code & `google-services.json` verified; **Play Integrity Console registration and physical-device token verification pending; `ENFORCE_APP_CHECK` remains disabled.**

---

## 1. Verified Client & Backend Implementation

### `lib/services/app_check_service.dart`
- `AppCheckService` singleton with safe initialization (never throws, never prints secrets/tokens).
- `shouldUsePlayIntegrityForMode()`: returns `true` for release/profile (`kReleaseMode` / `kProfileMode`), `false` for debug.
- `initialize()`:
  - Uses `AndroidPlayIntegrityProvider()` in release/profile.
  - Uses `AndroidDebugProvider()` in debug.
  - Returns `false` safely on web, non-Android platforms, or when `Firebase.apps.isEmpty`.
  - Records only `e.runtimeType.toString()` in `lastError` (never leaks tokens or PII).

### `lib/main.dart`
- Calls `await AppCheckService.instance.initialize();` immediately after `Firebase.initializeApp(...)` and before `TelemetryService`, `EntitlementService`, and callable operations.

### `functions/src/index.ts`
- `enforceAppCheck: process.env.ENFORCE_APP_CHECK === 'true'` on:
  - `verifyPlaySubscription` (`asia-south1`)
  - `restoreEntitlement` (`asia-south1`)
  - `deleteUserAccount` (`asia-south1`)
- `playRtdnWebhook` (Pub/Sub trigger `play-billing-rtdn`) intentionally does not use App Check.

### `android/app/google-services.json`
- Updated in Step 3I.1 to match Firebase Console (`project_id: ready-to-navigate`, `mobilesdk_app_id: 1:25725645349:android:e58e584bd6e2e94b94c5cc`, `package_name: com.readytonavigate.app`, 3 OAuth clients covering both Debug and Release upload certificates).

---

## 2. SHA-256 Certificates: Upload Key vs. Play App Signing Key

| Certificate | SHA-256 Fingerprint | Where Used |
|-------------|---------------------|------------|
| **Debug Keystore** (`AndroidDebugKey`) | `26:D5:22:2C:67:0D:D5:4F:05:A6:57:B8:FA:5C:F6:2E:E6:4F:71:43:F6:E2:9D:3D:CF:1A:63:ED:85:8C:9F:F8` | Local debug builds (`AndroidDebugProvider` + debug token) |
| **Release Upload Keystore** (`ready-to-navigate-upload`) | `D7:18:E4:30:A6:26:F3:25:82:2F:D2:89:B3:77:49:67:17:AC:5A:57:3C:A3:92:F2:DE:D2:52:68:A8:FA:D5:FA` | Locally signed release/internal APK/AAB builds **before** Play Store re-signing; already registered in Firebase Console |
| **Google Play App Signing Key** | *Obtained from Play Console after Play App Signing enrollment* | Production Play Store / Internal Testing track installs re-signed by Google Play. **Must also be added** to Firebase Console & Play Integrity once available |

---

## 3. External Prerequisites Before Firebase Console Registration

1. **Google Cloud Project (`ready-to-navigate`):** Ensure the **Play Integrity API** is enabled in Google Cloud Console (`APIs & Services → Library → Google Play Integrity API`).
2. **Google Play Console App Availability & Linking:**
   - Create the app (`com.readytonavigate.app`) in Google Play Console if not yet created.
   - Link the Play Console app to Google Cloud project **`ready-to-navigate` (`25725645349`)** under **Play Console → Setup → App integrity → Integrity API**.
   - Enroll in **Google Play App Signing** so Play App Signing certificate SHA-256 is available.

---

## 4. Manual Firebase Console Setup Guide (User Action)

1. Open **Firebase Console** (`https://console.firebase.google.com/`) → select **`ready-to-navigate`**.
2. Go to **Build → App Check** (or **Project Settings → App Check**).
3. Under **Apps**, locate **`READY TO NAVIGATE`** (`com.readytonavigate.app`, App ID `1:25725645349:android:e58e584bd6e2e94b94c5cc`).
4. Click **Register** → choose **Play Integrity**.
5. Confirm the **SHA-256 certificate fingerprint** matches your **Release Upload Key** (`D7:18:E4:30:A6:26:F3:25:82:2F:D2:89:B3:77:49:67:17:AC:5A:57:3C:A3:92:F2:DE:D2:52:68:A8:FA:D5:FA`).
   - Once **Google Play App Signing** is enrolled, also add the **Play App Signing SHA-256** here.
6. Set **Token TTL** (default 1 hour is recommended) and click **Save**.
7. **Leave enforcement OFF** (`Unenforced`) for Cloud Functions and Firestore during initial testing.

---

## 5. Real-Device Token Verification Procedure (After Registration)

1. **Debug build (local developer device):**
   - Run a debug build on a physical Android device with Google Play Services.
   - Note that `AndroidDebugProvider` generates a local debug secret in logcat (`DebugAppCheckProvider: Enter this debug secret...`). Register that debug secret privately in **Firebase Console → App Check → Apps → Manage debug tokens** (never commit or share it).
2. **Release-signed build (physical device with Play Services):**
   - Install a release-signed build (or Play Internal Testing build once uploaded).
   - Trigger a backend callable (e.g., `restoreEntitlement` or `verifyPlaySubscription` flow).
   - Check **Firebase Console → App Check → Metrics** for `READY TO NAVIGATE` to confirm **Verified requests** increment (valid Play Integrity tokens received) and **Unverified/Invalid** requests remain zero.

---

## 6. Safe Future Enforcement Rollout Plan (`ENFORCE_APP_CHECK`)

1. **Do NOT enable `ENFORCE_APP_CHECK=true` yet.**
2. **Gate 1 (Registration):** Play Integrity registered in Firebase Console with both Release Upload SHA-256 and Play App Signing SHA-256.
3. **Gate 2 (Telemetry):** Confirm real-device Play Integrity tokens succeed in **App Check → Metrics** (verified requests > 0, invalid requests = 0) across physical test devices.
4. **Gate 3 (Deploy Enforcement):** Set `ENFORCE_APP_CHECK=true` in Cloud Functions environment config and redeploy `verifyPlaySubscription`, `restoreEntitlement`, and `deleteUserAccount` (`asia-south1`).
5. **Gate 4 (Verify & Rollback):** Test callables from a valid release build (expect success) and from an unattested/tampered build (expect `unauthenticated` / `failed-precondition`). If any legitimate Play Store user is blocked, set `ENFORCE_APP_CHECK=false` and redeploy immediately to restore access while investigating.
