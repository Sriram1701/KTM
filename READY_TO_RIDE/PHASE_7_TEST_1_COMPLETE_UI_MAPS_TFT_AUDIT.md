# READY TO NAVIGATE — PHASE 7 TEST 1
## COMPLETE UI, MAPS & TFT NAVIGATION AUDIT REPORT

**Workspace:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Execution Mode:** STRICTLY READ-ONLY AUDIT & FORENSIC ANALYSIS  
**Hardware Verified In Phase 6:** KTM Duke 250 (Gen-3 TFT), Samsung Galaxy A33 5G (`RFCT40CWR2R`, Android 16 / API 36)  
**Deliverable:** Phase 7 Architecture & UI/Maps/TFT Full Diagnostic Audit  
**Date:** November 16, 2026  

---

## 1. EXECUTIVE SUMMARY

During Phase 6 (Tests 11A–13B), the critical Bluetooth Low Energy (BLE) foundation was solved and hardware-verified on a live motorcycle:
- **Zero-Prompt Reconnection Verified:** The application successfully authenticated with the Gen-3 TFT dashboard via pre-shared AES-128 Session Key Index 15 without triggering pairing dialogs.
- **TFT Text Packet Delivery Confirmed:** Road text (`Salt Office Rd`), remaining distance (`7.9 km`), and ETA (`7:01 pm`) were physically transmitted over LE GATT and legibly rendered on the motorcycle display.
- **Direct GATT Auto-Reconnect Deployed:** In Phase 6 Test 13A/13B, direct GATT auto-connection upon `ACTION_ACL_CONNECTED` was compiled and installed in-place.

However, a thorough audit of the user experience, search pipeline, location handling, and navigation packet synthesis reveals **8 distinct architectural friction points**:
1. **Login & Auth Clutter:** The Google Sign-In screen contains unnecessary administrative text ("AUTHENTICATION REQUIRED", feature bullet rows, Firebase backend branding).
2. **Enterprise Support Artifacts in Rider App:** The codebase contains 3,900+ lines of enterprise call-center UI (`SupportDashboardScreen`, "Support Specialist #318", fake support tickets, SLA tracking, fleet analytics) that clutter the rider's interface.
3. **Inconsistent Sign-Out & Notification Styling:** Sign-out uses standard material rounded dialogs with red buttons instead of KTM angular styling; notification channels must remain silent during turn-by-turn updates.
4. **Google Maps Search Engine Blind Spots:** The search engine relies on OpenStreetMap Nominatim and Photon rather than Google Places API. Queries like `Stewarts Coddon` return 0 results because OSM has no fuzzy text indexing for unmapped local landmarks, while `Kannarapettai` succeeds because it is an administrative village node.
5. **Silent Chennai Location Fallback:** If GPS is off, `navigation_screen.dart` silently substitutes Chennai Central (`13.0827, 80.2707`), causing the app to calculate absurd 180+ km routes from Chennai to local destinations.
6. **Bypassable Bike Registration Gate:** Users can sign in and immediately access Bluetooth scanning, connection, and navigation without registering a bike profile, causing `_activeBike.id` to fall back to `'unregistered'`, which risks corrupting session key indexing in native storage.
7. **TFT Turn Arrow UNKNOWN & Distance Blank (`dist=''`) Root Cause:** In `logcat_184519.txt`, Google Maps posted `"towards Salt Office Rd"`. `KtmNavListenerService.kt` failed to recognize `"towards"` as a straight maneuver, causing `maneuver='towards Salt Off'`, `icon=UNKNOWN`, and `dist=''`. Furthermore, Indian left-hand traffic requires U-turns to default to `UTURN_RIGHT` across medians, whereas the code defaults to `UTURN_LEFT`.
8. **Design & Visual Hierarchy Inconsistencies:** Multiple dialogs and screens mix rounded corners (`BorderRadius.circular(16)`) with the KTM sharp angular design system (`KtmAngularShapeBorder`).

---

## 2. AUDIT 1: LOGIN & AUTHENTICATION UI

### Current Implementation Trace
- File: [google_login_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/google_login_screen.dart)
- File: [auth_gate.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/auth_gate.dart)
- File: [auth_service.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/services/auth_service.dart)

### Identified Issues
1. **Unwanted Security Warning Badge (Lines 184–191):**
   ```dart
   Container(
     child: Row(
       children: [
         Icon(Icons.lock_outline_rounded, color: primaryAccent, size: 14),
         Text('AUTHENTICATION REQUIRED', style: TextStyle(letterSpacing: 1.2)),
       ],
     ),
   )
   ```
   *Impact:* Reads like a security lockout or error state to the rider rather than a welcoming sign-in screen.
2. **Redundant Feature Explanations (Lines 195–210):**
   Lines 195–210 display descriptive marketing text: `"Sign in to link your motorcycle telemetry, sync offline routes..."` followed by three bullet rows:
   - `_buildFeatureRow(Icons.bluetooth_connected_rounded, 'Real-Time TFT Dashboard Sync')`
   - `_buildFeatureRow(Icons.cloud_done_rounded, 'Cloud Garage & Multi-Bike Storage')`
   - `_buildFeatureRow(Icons.security_rounded, 'Encrypted BLE Session Key Persistence')`
   *Impact:* Excessive visual weight that pushes the primary call-to-action (Google Sign-In) below the first fold on smaller devices.
3. **Backend Infrastructure Branding (Lines 320–328):**
   ```dart
   Text(
     'Protected by Firebase Authentication.\nYour motorcycle data and personal records remain private.',
     textAlign: TextAlign.center,
   )
   ```
   *Impact:* End riders do not need to know which Google Cloud / Firebase service handles authentication; it detracts from the pure KTM motorsport cockpit identity.
4. **Guest Mode Leaks in Unused Screens:**
   In [onboarding_flow_screens.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/onboarding_flow_screens.dart#L101-L116), a legacy `LoginScreen` contains `"Continue as Guest Rider"`. Although currently unused, it represents dead code that contradicts the mandatory authentication model.

### Recommended Clean Design
- Center the approved motorsport logo (`assets/images/ready_to_navigate_logo.png`) with ambient orange radial glow.
- Display clean typography: `READY TO` (Orange Barlow Condensed) / `NAVIGATE` (Bold White).
- Subtitle: `"Sign in to access your cockpit and motorcycle garage"`.
- Clean, prominent Google Sign-In Button (`AuthService.instance.signInWithGoogle()`).
- Subtle footer links: `"Terms of Service • Privacy Policy"`.

---

## 3. AUDIT 2: TFT NAVIGATION SYNC & SUPPORT UI

### Current Implementation Trace
- File: [support_dashboard_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/support_dashboard_screen.dart) (475 lines)
- File: [diagnostics_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/diagnostics_screen.dart) (3,474 lines)
- File: [settings_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/settings_screen.dart) (3,532 lines)

### Identified Issues
1. **Enterprise Support Simulator in a Motorcycle App:**
   `support_dashboard_screen.dart` is literally titled `"SUPPORT SPECIALIST DASHBOARD"` and contains:
   - Dummy ticket lists (`KTM-SUP-712845`, `KTM-SUP-639120`)
   - Simulated agents (`"Support Specialist #318"`, `"Lead Support Specialist #012"`)
   - Triage action buttons, hardware inspection flags, and SLA tracking
   *Impact:* Confusing to the motorcycle owner; simulates a B2B helpdesk ticketing system inside a consumer rider app.
2. **Duplicate Diagnostics Navigation Tiles in Settings:**
   In `settings_screen.dart` lines 236–259:
   - Tile 1: `"Diagnostics & Logs"` -> opens `DiagnosticsScreen(initialTab: 2)`
   - Tile 2: `"Diagnostics & Support"` -> opens `DiagnosticsScreen(initialTab: 0)`
   - Tile 3 (Line 180): `"Permissions"` -> opens `PermissionHealthScreen()`
   *Impact:* Redundant, cluttered menu items leading to the same monolithic 3,474-line diagnostics screen.
3. **Telemetry & Sensor Noise in Rider Cockpit:**
   `DiagnosticsScreen` contains tabs for "AI Support Assistant", "Weekly Report", and "7 Log Categories".
   
### Recommended Remediation
- Consolidate all technical tools into a single, clean **"App & Motorcycle Diagnostics"** screen tucked under Settings.
- Remove `SupportDashboardScreen` and the simulated ticketing backend entirely from user navigation.
- Keep the rider settings menu streamlined:
  1. Profile & Account
  2. Motorcycle Garage
  3. App Permissions & Bluetooth Status
  4. App Updates & About

---

## 4. AUDIT 3: SIGN-IN/OUT & NOTIFICATIONS

### Current Implementation Trace
- File: [settings_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/settings_screen.dart#L266-L315)
- File: [KtmForegroundService.kt](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmForegroundService.kt)
- File: [notification_panel.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/notification_panel.dart)

### Identified Issues
1. **Unstyled Sign-Out Dialog ([settings_screen.dart:266](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/settings_screen.dart#L266)):**
   - Uses a default rounded `AlertDialog` (`borderRadius: BorderRadius.circular(16)`) with `Colors.redAccent`.
   - Clashes with the angular motorsport theme (`KtmAngularDialog`, `cutLength: 12`, orange accent).
2. **Foreground Service Notification Alerting:**
   - In `KtmForegroundService.kt` lines 700–714, the ongoing notification is correctly set to `PRIORITY_LOW` and `setOnlyAlertOnce(true)`.
   - However, during active navigation, `updateNotification(...)` is called frequently. On certain Samsung One UI builds, repeated calls to `notify(1601, ...)` can cause status-bar flickering or vibration if importance is misconfigured in Android settings.
   - Channel configuration (`ktm_vibe_nav_channel`) uses `NotificationManager.IMPORTANCE_LOW` with `setShowBadge(false)`, which is compliant with Android 14/15/16 foreground service standards.

### Recommended Remediation
- Replace `showSignOutConfirmationDialog` with `KtmAngularDialog`:
  - Title: `"SIGN OUT"` with motorsport icon
  - Message: `"Are you sure you want to sign out? Your motorcycle profile, stored session keys, and offline logs will remain safe on this phone."`
  - Action: Orange `"SIGN OUT"` button, subtle outline `"CANCEL"` button.
- Ensure foreground service notification updates only when distance or turn changes significantly (e.g. >= 50m change) to prevent notification shade redraw churn.

---

## 5. AUDIT 4: GOOGLE MAPS SEARCH ENGINE

### Current Implementation Trace
- File: [places_service.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/services/places_service.dart)
- File: [routing_service.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/services/routing_service.dart)
- File: [navigation_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/navigation_screen.dart)

### Deep Technical Analysis: Why Search Queries Behave Inconsistently
The app does **not** query Google Places API. Instead, `places_service.dart` uses a 3-tier hybrid engine:
- **Tier 1:** OpenStreetMap Nominatim (`https://nominatim.openstreetmap.org/search?q=...`)
- **Tier 2:** Photon Geocoding (`https://photon.komoot.io/api/?q=...`)
- **Tier 3:** Offline Hardcoded List (`_getOfflineRiderFallback`)

#### 1. Why `Stewarts Coddon` Fails (0 Results)
- **Root Cause:** In OpenStreetMap, local institutions are indexed by their formal registered names (e.g., `"St. Joseph's..."`, `"Stewart..."`).
- Nominatim performs token-exact SQL matching in the OSM database. If the query contains colloquial or phonetic spelling (such as `"Stewarts Coddon"` instead of `"Cuddalore"` or the exact institution name), Nominatim's strict parser returns empty `[]`.
- Photon fallback also returns empty `[]`.
- Tier 3 offline database does not have `"Stewarts Coddon"`.
- As a result, line 480 triggers: `_lastSearchError = 'No matching places found for "Stewarts Coddon"'.`

#### 2. Why `Kannarapettai` Succeeds
- **Root Cause:** `Kannarapettai` is an official, recognized revenue village and census node in Cuddalore district (`place=village` in OSM tags).
- Nominatim immediately resolves `Kannarapettai` to coordinate `(11.7291, 79.7423)` with high OSM importance score (`> 0.4`).
- It parses cleanly into a `MapPlace` and appears as the top search result.

#### 3. How `Kallur` Behaves
- **Root Cause:** "Kallur" is a ubiquitous name across South India (villages in Tamil Nadu, Andhra Pradesh, Karnataka, and Telangana).
- When GPS is **ON**, `rankPlaces` calculates Haversine distance from the rider's coordinate and ranks the closest `Kallur` first.
- When GPS is **OFF**, `userLat` and `userLon` are `null`. In `rankPlaces` ([places_service.dart:254](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/services/places_service.dart#L254)), because match scores are identical (`scoreA == scoreB == 100`), it returns the raw arbitrary order from Nominatim, often showing a Kallur hundreds of kilometers away in Andhra Pradesh or Karnataka.

### Recommended Remediation
- Pre-process user queries: strip common noise words, expand regional abbreviations (e.g., `St.` <-> `Saint`, `Cudd` <-> `Cuddalore`).
- Add fuzzy Levenshtein / soundex tolerance to the offline search index.
- If online geocoding returns 0 results, fall back to regional boundary bounding box query rather than a hard failure.

---

## 6. AUDIT 5: LOCATION OFF / CHENNAI FALLBACK

### Current Implementation Trace
- File: [navigation_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/navigation_screen.dart#L56-L113)
- Lines: 56, 107–113, 426–460

### Critical Finding: Silent Origin Substitution
Look at lines 107–113 in `navigation_screen.dart`:
```dart
LatLng _getRiderOrigin() {
  final state = context.read<AppStateProvider>();
  if (state.hasValidGpsLocation) {
    return LatLng(state.currentLatitude!, state.currentLongitude!);
  }
  return _defaultLocation; // LatLng(13.0827, 80.2707) -> Chennai Central!
}
```
And lines 453–455:
```dart
final route = await _routingService.calculateRoute(originLatLng, destLatLng);
```

### The Bug Mechanism
1. A rider in Cuddalore or Neyveli opens the app with phone Location / GPS turned OFF.
2. The map camera initializes at Chennai Central (`13.0827, 80.2707`).
3. The rider searches for a local destination (e.g. `Silver Beach` or `Kannarapettai`).
4. The rider taps the destination.
5. Because `state.hasValidGpsLocation` is `false`, `_getRiderOrigin()` **silently returns Chennai**.
6. The routing engine calculates a driving route from **Chennai Central to Cuddalore (185 km, 4 hours)**!
7. The rider sees a 185 km route polyline originating in Chennai, completely invalid navigation steps, and incorrect ETA on the dashboard.

### Recommended Remediation
- **Never silently substitute Chennai for route calculation.**
- If GPS is disabled or permission is missing:
  1. Show a prominent top banner: `"Location Service Disabled • Tap to enable GPS"`.
  2. If the user searches and taps a destination while GPS is OFF, do **not** calculate route from Chennai. Instead, show an alert: `"Current Location Unavailable: Turn on GPS to calculate route to [Destination]"`.
  3. Camera should center on the user's last saved bike location or last known coordinate, never a hardcoded Chennai default.

---

## 7. AUDIT 6: USER PROFILE & BIKE REGISTRATION GATE

### Current Implementation Trace
- File: [auth_gate.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/auth_gate.dart#L63-L72)
- File: [main_shell.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/main_shell.dart)
- File: [dashboard_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/dashboard_screen.dart#L217-L245)
- File: [bluetooth_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/bluetooth_screen.dart#L76-L93)
- File: [app_state.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L980)

### Critical Finding: The Registration Bypass Mechanism
Currently, `AuthGate` only checks if `FirebaseAuth.currentUser != null`:
```dart
// auth_gate.dart:63
final user = snapshot.data ?? auth.currentUser;
if (user != null) {
  return widget.child; // -> MainShell()
}
```
Once inside `MainShell`:
1. `state.hasRegisteredBike` evaluates to `false` if `_bikes.isEmpty` or `_activeBike.id == 'unregistered'`.
2. However, the user can still tap the **Bluetooth icon** on the Dashboard AppBar ([dashboard_screen.dart:217](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/dashboard_screen.dart#L217)).
3. `BluetoothScreen` opens and allows scanning and connecting to KTM3331!
4. In `bluetooth_screen.dart` line 86, it calls:
   `await state.connectDevice(device.bleDevice!);`
5. In `app_state.dart` line 2773:
   `await navigationService.connectBccu(device.remoteId.str, devName, _activeBike.id);`
   **`_activeBike.id` is `'unregistered'`!**
6. In `KtmBccuBleManager.kt`, session keys are stored in Android `SharedPreferences` keyed by `bike_session_keys_<bikeId>`.
7. Because `bikeId` is `'unregistered'`, the session keys are saved under `bike_session_keys_unregistered`!
8. When the rider later registers their bike as `bike-1794732940301`, the app looks for `bike_session_keys_bike-1794732940301`, **cannot find the session keys**, and reconnection fails with pairing prompts!

### The Required Mandatory Gating Flow
```
[App Launch]
    │
    ▼
[Google Sign-In] ──── (Not Authenticated) ───► [GoogleLoginScreen]
    │
    ▼ (Authenticated)
[Rider Profile Check] ── (Profile Incomplete: Name/Phone) ──► [RiderProfileSetupScreen]
    │
    ▼ (Profile Complete)
[Bike Registration Check] ── (!hasRegisteredBike) ──► [SelectOrAddBikeScreen]
    │
    ▼ (Bike Confirmed: e.g. bike-1794732940301)
[Main Application Shell]
    ├── Dashboard (Active Motorcycle Cockpit)
    ├── Bluetooth Screen (Gated: only connects for active registered bikeId)
    └── Navigation Screen (Gated: requires GPS & active bike)
```
- **Bypass Closure:** In `BluetoothScreen`, if `!state.hasRegisteredBike`, disable connect actions and show `"Register motorcycle before connecting to TFT"`.
- In `dashboard_screen.dart`, AppBar Bluetooth button should prompt bike registration if garage is empty.
- In background auto-reconnect, if `activeBikeId == 'unregistered'`, abort auto-connect to prevent key corruption.

---

## 8. AUDIT 7: TFT NAVIGATION DATA & DISPLAY

### Forensic Evidence from Live Test (18:45:19 Logcat Trace)
From [logcat_184519.txt](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/investigation_videos/logcat_184519.txt#L2702):
```
11-15 18:45:19.655 I KtmBccuBleManager: Dispatched Turn Seq #0 (6 GATT writes queued in 1ms): 
    icon=UNKNOWN, dist='', road='Salt Office Rd', eta='7:01 pm', remDist='7.9 km'

11-15 18:45:24.670 D KtmNavListenerService: Seq #23 parsed in 2ms: 
    dist='', maneuver='towards Salt Off', road='Salt Office Rd', ETA='7:03 pm', RemDist='7.9 km'
```

### Detailed Problem Breakdown

#### 1. Why `icon=UNKNOWN` and `dist=''` Occurred
- When Google Maps started navigation, it posted a notification:
  - Title: `"towards Salt Office Rd"`
  - SubText: `"7:01 pm • 7.9 km"`
  - Text: `""` (no distance-lead token like `"In 200 m"`)
- In `KtmNavListenerService.kt` lines 355–375:
  ```kotlin
  private fun simplifyInstruction(raw: String): String {
      val lower = raw.lowercase()
      return when {
          ...
          lower.contains("straight") || lower.contains("continue") || lower.contains("head ") -> "Continue"
          raw.length <= 16 -> raw
          else -> raw.take(16).trim()
      }
  }
  ```
  - `"towards Salt Office Rd"` does not contain `"head "` (with space), `"straight"`, or `"continue"`.
  - It fell through to `raw.take(16).trim()`, yielding `maneuver = 'towards Salt Off'`!
- In `KtmBccuBleManager.kt` lines 1675–1735 (`parseTurnIcon`):
  - Does `'towards Salt Off'` match any turn pattern? **No.**
  - Does it match `'straight'`? **No.**
  - It fell through to default: `BccuProtocol.TurnIcon.UNKNOWN (0)`.
- In `sendTurnInternal` ([KtmBccuBleManager.kt:1341](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L1341)):
  ```kotlin
  val payload = if (distanceText.isNotBlank()) {
      BccuProtocol.buildTurnDistancePayload(distanceText, BccuProtocol.Visibility.FULL)
  } else {
      BccuProtocol.buildTurnDistancePayload("", BccuProtocol.Visibility.OFF)
  }
  ```
  - Because `distanceText` was empty (`""`), it sent `Visibility.OFF` for Characteristic `0705`!
  - For `0704` (Turn Icon), it sent `TurnIcon.UNKNOWN (0)` with `Visibility.FULL`.
  - **Result on Physical TFT:** No arrow, no distance number, but street name `"Salt Office Rd"` rendered correctly!

#### 2. Why U-Turns Are Inverted
- In `KtmBccuBleManager.kt` lines 1682–1688:
  ```kotlin
  if (Regex("""\b(u-?turn|make a u)\b""").containsMatchIn(t) || t.contains("uturn")) {
      return if (Regex("""\bright\b""").containsMatchIn(t) || t.contains("right")) {
          BccuProtocol.TurnIcon.UTURN_RIGHT
      } else {
          BccuProtocol.TurnIcon.UTURN_LEFT
      }
  }
  ```
- In Google Maps in India, voice and notifications say: `"Make a U-turn on [Road]"`. The text does **not** contain the word `"right"`.
- In India (driving on the left), median U-turns are made across the central reservation to the **RIGHT**.
- Because the word `"right"` is not in the text, the code defaulted to `UTURN_LEFT (4)`.
- On the motorcycle TFT, the rider is shown a left U-turn arrow pointing towards the sidewalk or ditch!

#### 3. ETA & Remaining Distance Single-Line Packing
- In `KtmBccuBleManager.kt` lines 1291–1297:
  ```kotlin
  val destCombined = when {
      destinationEta.isNotBlank() && destinationDistance.isNotBlank() -> "$destinationEta $destinationDistance"
      destinationDistance.isNotBlank() -> destinationDistance
      destinationEta.isNotBlank() -> destinationEta
      else -> ""
  }.take(16).trim()
  ```
  - Packed into Characteristic `0709` (`REMAINING_DISTANCE`) beside the checkered flag: `"7:01 pm 7.9 km"` (14 chars).
  - Characteristic `0708` (`ETA`) and `0706` (`TURN_INFO`) are intentionally set to `Visibility.OFF`.
  - This design was intentionally engineered in Phase 6 to prevent duplicate stacked text on the Gen-3 TFT screen. This single-line checkered flag format was verified working cleanly on the motorcycle.

### Recommended Remediation for TFT Navigation
1. **Fix Route Start / Straight Maneuver Parsing in `KtmNavListenerService.kt`:**
   Expand the regex to recognize initial guidance phrases:
   ```kotlin
   val isStraightOrProceed = Regex("""(?i)\b(towards?|head\b|proceed|continue|follow|drive|stay\s+on)\b""").containsMatchIn(lower)
   ```
   If no pending turn is present and the user is following a road, map to `BccuProtocol.TurnIcon.GO_STRAIGHT (2)` and instruction `"Continue"`.
2. **Correct Indian Traffic U-Turn Default:**
   Default to `UTURN_RIGHT (3)` when the direction is unspecified in drive-on-left regions:
   ```kotlin
   if (Regex("""\b(u-?turn|make a u)\b""").containsMatchIn(t)) {
       return if (Regex("""\bleft\b""").containsMatchIn(t)) {
           BccuProtocol.TurnIcon.UTURN_LEFT
       } else {
           BccuProtocol.TurnIcon.UTURN_RIGHT // Default for India left-hand drive
       }
   }
   ```
3. **Notification Large Icon Inspection:**
   Inspect `sbn.notification.getLargeIcon()` or `extras.getParcelable(Notification.EXTRA_LARGE_ICON)` for Google Maps navigation icon bitmaps if text instructions are ambiguous.

---

## 9. AUDIT 8: DESIGN CONSISTENCY

### Current Implementation Trace
- File: [ktm_theme.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/theme/ktm_theme.dart)
- File: [ktm_angular_dialog.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/ktm_angular_dialog.dart)
- File: [ktm_angular_card.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/ktm_angular_card.dart)

### Inconsistencies Identified Across Screens
| Screen / Component | Current Design | Intended KTM Motorsport Design | Severity |
| :--- | :--- | :--- | :--- |
| **Sign-Out Dialog** (`settings_screen.dart:269`) | Rounded corners (`16px`), Red button | Sharp angular cut (`cutLength: 12`), KTM Orange primary action | Medium |
| **Authentication Badge** (`google_login_screen.dart:184`) | Generic lock icon, "AUTHENTICATION REQUIRED" badge | Clean high-performance logo with orange glow | High |
| **Empty Garage Card** (`dashboard_screen.dart:931`) | Gradient rounded container | `KtmAngularCard` with cut corners and left orange racing stripe | Low |
| **Add Bike Dialog** (`settings_screen.dart:2180`) | Standard bottom sheet / dialog | Angular motorsport modal with model icon selection | Medium |
| **Search Error SnackBar** (`navigation_screen.dart`) | Standard dark grey snackbar | Angular floating toast with orange border and icon | Low |

### Design Standards Checklist
- **Primary Accent:** KTM Brand Orange `#FF6600` (`KtmTheme.brandOrange`).
- **Background:** Pure OLED Dark `#090A0D` (`KtmTheme.background`).
- **Cards & Panels:** Carbon Surface `#14161F` with 45° bevel cuts on top-right and bottom-left (`KtmAngularCard`, `KtmAngularPanel`).
- **Typography:** Barlow Condensed / Rajdhani bold italic headers, clean sans-serif body.
- **Dialogs:** All dialogs must use `KtmAngularDialog` or `DialogThemeData` with `KtmAngularShapeBorder`.

---

## 10. ARCHITECTURAL RECOMMENDATIONS & IMPLEMENTATION PLAN

To safely implement these fixes without risking the Phase 6 Test 13A auto-reconnect engine or BLE session keys:

### Phase 7 Execution Roadmap

#### Stage 1: Auth & Login Cleanup (Low Risk)
- Clean [google_login_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/google_login_screen.dart): strip "AUTHENTICATION REQUIRED", remove marketing feature rows, remove Firebase branding.
- Retain existing `AuthService.instance.signInWithGoogle()`.
- Standardize sign-out confirmation dialog to `KtmAngularDialog`.

#### Stage 2: Profile & Bike Registration Gate (Medium Risk — High Priority)
- Update [auth_gate.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/widgets/auth_gate.dart):
  - After Google authentication, verify rider profile (`riderDisplayName`, `riderPhone`).
  - If empty, route to `RiderProfileSetupScreen`.
  - Next, verify `state.hasRegisteredBike`.
  - If false, route to `SelectOrAddBikeScreen`.
  - Only route to `MainShell` once an active bike profile exists.
- In [bluetooth_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/bluetooth_screen.dart), gate connect buttons so `_activeBike.id` is guaranteed never to be `'unregistered'`.

#### Stage 3: Location OFF & GPS Fallback Remediation (Low Risk)
- In [navigation_screen.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/navigation_screen.dart), eliminate silent Chennai coordinate fallback (`_getRiderOrigin()`).
- Add GPS disabled warning banner.
- Prevent route calculation when GPS is unavailable.

#### Stage 4: TFT Turn Arrow & Maneuver Parsing Fix (Medium Risk — Native Android)
- In `KtmNavListenerService.kt`:
  - Add `"towards"`, `"toward"`, `"proceed"`, `"continue"`, `"follow"`, `"drive"` to straight/continue recognition.
- In `KtmBccuBleManager.kt`:
  - Map initial/continuation maneuvers to `TurnIcon.GO_STRAIGHT`.
  - Set default U-turn to `TurnIcon.UTURN_RIGHT` for Indian road traffic.
- Maintain existing 6-characteristic GATT packet queue timing and Phase 6 Test 13A direct GATT auto-reconnect handler.

---
*Report compiled strictly in READ-ONLY mode. No source code modifications, builds, or git commands were executed.*
