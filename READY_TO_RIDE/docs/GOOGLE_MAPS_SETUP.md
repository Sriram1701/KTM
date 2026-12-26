# Google Maps API Key Readiness — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Android Application ID:** `com.readytonavigate.app`  
**Status:** Local configuration verified; **key rotation pending user action in Google Cloud Console.**

---

## 1. Verified Maps usage in code

### `android/app/build.gradle.kts` (lines 39–55)

- Reads `MAPS_API_KEY` from `android/local.properties`, else env `GOOGLE_MAPS_API_KEY`.
- Placeholder constant: `AIzaSyD_PLACEHOLDER_RESTRICTED_KEY_HERE`.
- Release tasks fail fast if key is missing or equals the placeholder.
- Injects into manifest via `manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey`.

### `android/app/src/main/AndroidManifest.xml` (lines 93–94)

```xml
<meta-data
    android:name="com.google.android.geo.API_KEY"
    android:value="${GOOGLE_MAPS_API_KEY}" />
```

### `pubspec.yaml`

- `google_maps_flutter: ^2.10.0`
- `url_launcher: ^6.3.3` (used for external Google Maps navigation intents)

### Routing (`lib/services/routing_service.dart`)

- Primary: OSRM public server `router.project-osrm.org` (route/v1, driving profile, 7s timeout, `User-Agent: ReadyToNavigate/1.0.0`).
- Fallback: geodesic Haversine direct GPS guidance (never cached).
- Bounded in-memory route cache (15 min TTL, max 50 entries, single-flight dedup).

### Place search (`lib/services/places_service.dart`)

- OSM Nominatim with shared 1 req/sec rate limiter, `User-Agent: ReadyToNavigateMotorcycleCompanion/1.0.0 (contact: readytonavigatesupport@gmail.com)`.
- Photon + Open-Meteo tiers; offline + saved places fallback.
- Coordinate validation (rejects NaN, out-of-range, Null Island).

### External navigation (`lib/screens/saved_places_screen.dart` / `lib/services/navigation_service.dart`)

- Launches `google.navigation:q=<lat>,<lon>&mode=d` or Google Maps web directions URI via `url_launcher`.

---

## 2. Required Google APIs

Enable in the Google Cloud project **`ready-to-navigate`**:

- **Maps SDK for Android** (the **only** Google Maps Platform API used by the app)

Do **not** enable Places API, Directions API, or Geocoding API unless future features explicitly call them. Enable billing on the Google Cloud project and monitor quota.

---

## 3. API key restriction strategy

1. Create an API key in Google Cloud Console → **APIs & Services → Credentials**.
2. **Application restriction:** Select **Android apps**.
3. **Add package & SHA-1 pairs:**
   - Package: `com.readytonavigate.app` | Debug SHA-1: `FC:7F:FA:87:A7:70:4B:D4:C4:D9:2E:DA:E3:F2:3C:77:1F:CA:1B:D7`
   - Package: `com.readytonavigate.app` | Release Upload SHA-1: `F8:6F:24:42:0E:92:A0:84:33:65:93:84:B6:2B:EA:60:59:42:BA:98`
   - Also add the **Google Play App Signing certificate SHA-1** once enrolled in Play Console App Signing.
4. **API restriction:** Select **Maps SDK for Android** only.
5. **Do not** use an unrestricted key. Do not embed the key in Dart source or commit it.

---

## 4. Secure local configuration

**Option A — `android/local.properties` (recommended):**

```properties
MAPS_API_KEY=<your-restricted-key>
```

**Option B — Environment variable:**

```powershell
$env:GOOGLE_MAPS_API_KEY='<your-restricted-key>'
```

The key is injected at Gradle build time into `AndroidManifest.xml`; it never appears in Dart source.

---

## 5. Fingerprint requirements

| Build type | SHA-1 Fingerprint | Source |
|------------|-------------------|--------|
| Debug | `FC:7F:FA:87:A7:70:4B:D4:C4:D9:2E:DA:E3:F2:3C:77:1F:CA:1B:D7` | `C:\Users\lovel\.android\debug.keystore` (`AndroidDebugKey`) |
| Release (Upload Key) | `F8:6F:24:42:0E:92:A0:84:33:65:93:84:B6:2B:EA:60:59:42:BA:98` | `C:\Users\lovel\Keystores\ready-to-navigate-upload-keystore.jks` (`ready-to-navigate-upload`) |
| Production (Play App Signing) | Pending Play Console enrollment | Google Play Console → App Integrity |

---

## 6. Restrictions respected

- No API key created or exposed.
- No dummy production key hardcoded.
- No production Google Cloud settings changed.
