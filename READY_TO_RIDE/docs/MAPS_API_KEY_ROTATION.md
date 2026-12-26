# Maps API Key Rotation Procedure — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Android Package:** `com.readytonavigate.app`  
**Firebase Project:** `ready-to-navigate`  
**Rotation Status:** **PENDING USER ACTION** — Replacement key not yet created/installed in Google Cloud Console. Do **not** revoke the existing key until the replacement is verified.

---

## 1. Why the Previous Key Must Be Considered Exposed

During the Step 3B audit, the Maps API key stored in `android/local.properties` was inadvertently included in a shared audit report. Because the key value was visible in that report, it must be treated as potentially compromised. Rotating the key prevents unauthorized usage and billing exposure.

---

## 2. Verified Google Maps API Usage in Source Code

Source audit of `pubspec.yaml`, `lib/`, and `android/` confirms:

| Component | Service Used | Google API Key Required? |
|-----------|--------------|--------------------------|
| Map rendering (`google_maps_flutter: ^2.10.0`) | **Maps SDK for Android** | **Yes** (`com.google.android.geo.API_KEY`) |
| Place search (`lib/services/places_service.dart`) | OSM Nominatim, Photon, Open-Meteo, local saved places | No |
| Route calculation (`lib/services/routing_service.dart`) | OSRM (`router.project-osrm.org`) + Haversine fallback | No |
| External navigation (`url_launcher`) | `google.navigation:` / `https://maps.google.com` intents | No |

**Conclusion:** Only **Maps SDK for Android** is required. Do **not** enable Places API, Directions API, or Geocoding API.

---

## 3. How to Create and Restrict the Replacement Key (Google Cloud Console)

1. Open **Google Cloud Console** (`https://console.cloud.google.com/`).
2. Select project **`ready-to-navigate`**.
3. Go to **APIs & Services → Credentials**.
4. Click **+ Create Credentials → API key**.
5. Click **Edit API key** immediately to apply both **Application** and **API** restrictions:

### A. Application Restrictions (Android apps)
Select **Android apps** and add **both** package + SHA-1 pairs below:

- **Package name:** `com.readytonavigate.app`
  - **Debug certificate SHA-1:** `FC:7F:FA:87:A7:70:4B:D4:C4:D9:2E:DA:E3:F2:3C:77:1F:CA:1B:D7`
- **Package name:** `com.readytonavigate.app`
  - **Release upload certificate SHA-1:** `F8:6F:24:42:0E:92:A0:84:33:65:93:84:B6:2B:EA:60:59:42:BA:98`

> **Important (Play App Signing):** Once you enroll in **Google Play App Signing** on Play Console, Google will generate a **Play App Signing certificate**. You **must** also add that Play App Signing certificate **SHA-1** (for `com.readytonavigate.app`) to this API key restriction in Google Cloud Console before publishing to production; otherwise Play Store builds will fail to load map tiles.

### B. API Restrictions
Select **Restrict key** and enable **only**:
- **Maps SDK for Android**

6. Click **Save**.

---

## 4. Safe Local Installation (Never Paste Keys in Chat)

1. Open `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE\android\local.properties` locally in your editor.
2. Replace only the value on the `MAPS_API_KEY=` line with your new restricted key:
   ```properties
   MAPS_API_KEY=<your-new-restricted-key>
   ```
   - `android/local.properties` is excluded by both root `.gitignore` and `android/.gitignore`.
   - Alternatively, you can set `$env:GOOGLE_MAPS_API_KEY` in CI/CD environments.
3. **Never** paste the old or new API key into chat, logs, commits, or documentation.

---

## 5. Verification Before Revoking the Old Key

1. Ask Antigravity (or check locally) to verify `MAPS_API_KEY` is present, non-placeholder, and passes Gradle validation without printing the key.
2. Run a **debug build** (`flutter run --debug`) on a test device and confirm Google Map tiles load cleanly without authorization errors.
3. Verify release build tile loading on a signed release/internal-test build once ready.
4. Check **Google Cloud Console → APIs & Services → Credentials → [New Key] → Metrics** to confirm authorized traffic is flowing.

---

## 6. Manual Revocation Checklist (Only After Replacement Is Verified)

Do **not** delete or revoke the old key until every item above is confirmed:

- [ ] Replacement key created in Google Cloud Console (`ready-to-navigate`).
- [ ] Restricted to Android package `com.readytonavigate.app` with Debug SHA-1 and Release SHA-1.
- [ ] Restricted to **Maps SDK for Android** only.
- [ ] `android/local.properties` updated locally with the replacement key.
- [ ] Replacement key verified working on device (map tiles render cleanly).
- [ ] New app build using the replacement key is active on any distributed testing track.
- [ ] In **Google Cloud Console → APIs & Services → Credentials**, select the **old exposed key** and click **Delete** (or **Restrict/Disable** first, then delete).
- [ ] Confirm old key traffic metrics drop to zero.
