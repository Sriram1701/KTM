# READY TO NAVIGATE — PHASE 7 TEST 3
## PROFILE & BIKE REGISTRATION FLOW — READ-ONLY AUDIT REPORT

**Workspace:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Execution Mode:** STRICTLY READ-ONLY INSPECTION  
**Target Device:** Samsung Galaxy A33 5G (`RFCT40CWR2R`, Android 16 / API 36)  
**Motorcycle Identity:** KTM Duke 250 Gen-3 TFT (`KTM3331`, Active Bike ID: `bike-1794732940301`)  
**Date:** November 16, 2026  
**Status:** AUDIT COMPLETE — AWAITING USER APPROVAL PRIOR TO IMPLEMENTATION  

---

## 1. CURRENT LOGIN-TO-BIKE USER JOURNEY

When a rider installs or opens the app today, the application executes the following sequence:

```
[Cold Boot / App Launch]
           │
           ▼
[main.dart:64]
MaterialApp -> AppUpdateGate -> AuthGate -> MainShell
           │
           ▼
[auth_gate.dart:45-72]
StreamBuilder<User?>(stream: auth.authStateChanges)
   ├── Unauthenticated ──► Shows GoogleLoginScreen
   │                             │ (User completes Google Sign-In)
   │                             ▼
   └── Authenticated   ──► Directly returns MainShell() [INDEX 2: DashboardScreen]
                                 │
                                 ├── (Bypasses Rider Profile Setup)
                                 ├── (Bypasses Bike Selection / Registration)
                                 ▼
                     [MainShell / DashboardScreen]
                        - Dashboard displays "UNREGISTERED" pill
                        - Bluetooth icon on AppBar is ACTIVE & CLICKABLE
                        - Navigation tab is ACTIVE & CLICKABLE
                        - Background auto-connect triggers with bikeId = 'unregistered'
```

### Critical Architectural Finding
`AuthGate` currently enforces **only Google authentication**. Once Firebase reports an authenticated user, it immediately mounts `MainShell`. It conducts **zero checks** on whether the rider has configured their profile (Name & Phone) or whether a motorcycle exists in the garage.

---

## 2. EXISTING PROFILE FIELDS & STORAGE LOCATIONS

### A. Existing Profile Model & State
In [app_state.dart](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L109-L112):
```dart
// Rider Profile State
String _riderName = '';
String _riderPhone = '';

String get riderDisplayName => _riderName.trim().isNotEmpty ? _riderName.trim() : 'Rider';
String get riderPhone => _riderPhone;
```

### B. Storage Mechanisms & Keys
1. **Rider Name:**
   - SharedPreferences key: `'ktm_rider_name'` (String)
   - Function: `setRiderName(String name)` ([app_state.dart:1163](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L1163))
2. **Rider Phone Number:**
   - SharedPreferences key: `'ktm_rider_phone'` (String)
   - Function: `setRiderPhone(String phone)` ([app_state.dart:1177](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L1177))
3. **Google Account Identifier:**
   - Managed securely by Firebase Auth:
     - `FirebaseAuth.instance.currentUser?.uid` (Unique user identifier)
     - `FirebaseAuth.instance.currentUser?.email` (Rider Google email)
     - `FirebaseAuth.instance.currentUser?.displayName` (Google account name)

### C. Evaluation of Necessary vs. Unnecessary Fields
| Field | Status | Justification / Role |
| :--- | :--- | :--- |
| **Rider Name** | **Mandatory** | Displayed on Dashboard ("Welcome, [Name]!"), voice greetings, and TFT personalized welcome packets. Can default to Google display name. |
| **Phone Number** | **Required** | Used by `EmergencySosScreen`, crash detection contact, and local motorcycle rider identity. |
| **Google User ID / Email** | **Automatic** | Provided by `AuthService` via Google Sign-In; no manual entry needed. |
| **Unnecessary Fields** | **Excluded** | Address, date of birth, license scans, or payment information are strictly **not** collected. |

### D. Persistence Across Restart & Login
- During app initialization ([app_state.dart:439-443](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L439-L443)):
  ```dart
  final rName = prefs.getString('ktm_rider_name');
  if (rName != null) _riderName = rName;
  final rPhone = prefs.getString('ktm_rider_phone');
  if (rPhone != null) _riderPhone = rPhone;
  ```
- Profile data is also safely bundled in local backup files under the `'profile'` key ([app_state.dart:2541](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L2541)).

---

## 3. EXISTING BIKE REGISTRATION & SELECTION BEHAVIOR

### A. Bike Model Definition
Defined in [app_models.dart:3-104](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/models/app_models.dart#L3-L104):
```dart
class BikeProfile {
  final String id;              // Unique ID, e.g. "bike-1794732940301"
  final String model;           // e.g. "KTM Duke 250 (Electronic Orange)"
  final String year;            // e.g. "2025" or "2026"
  final String nickname;        // e.g. "Urban Rebel"
  final double odometer;
  final int fuelLevel;
  final double batteryVoltage;
  final String tftStatus;
  final bool tftVerified;
  final String deviceName;      // e.g. "KTM3331"
}
```

### B. Add Bike Flow
- Located in `GarageScreen._showAddBikeDialog` ([garage_screen.dart:323-695](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/garage_screen.dart#L323-L695)) and `SettingsScreen._showAddBikeDialog` ([settings_screen.dart:2180](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/settings_screen.dart#L2180)).
- **KTM Duke 250 Support:**
  - `selectedModelKey = '250'` is the **default model** in the dialog!
  - `fullName = 'KTM Duke 250'`, `defaultNick = 'Urban Rebel'`.
  - Base asset: `assets/images/duke_250_orange.webp`.
  - Supported colorways: *Electronic Orange*, *Ceramic White*, *Dark Galvano*.
  - Full BS6 / OBD2 telemetry compatibility flag (`tftVerified: true`).

### C. Selection & Active Bike Persistence
- **Storage Keys:**
  - `'ktm_garage_bikes_v1'`: JSON array of all registered bikes in the garage.
  - `'ktm_active_bike_id_v1'`: String identifier of the selected active bike.
- **Selection Action (`setActiveBike` in [app_state.dart:1904-1918](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L1904-L1918)):**
  1. Sets `_activeBike = bike;`
  2. Saves both SharedPreferences keys via `_saveBikes()`.
  3. Invokes `navigationService.setActiveBike(bike.id)`.
  4. Disconnects any active BLE session if switching between different bikes to guarantee per-bike key isolation.
- **Unregistered State:**
  When `_bikes.isEmpty`, `_activeBike` defaults to `BikeProfile.empty()` where `id = 'unregistered'`.
  `bool get hasRegisteredBike => _bikes.isNotEmpty && _activeBike.id != 'unregistered';`

---

## 4. ALL BLUETOOTH CONNECTION ENTRY POINTS & CURRENT GATING

Antigravity audited every single BLE connection path across Dart and native Kotlin code:

| # | Entry Point | Source File & Function | Current Registration Check | Unregistered ID Vulnerability? |
| :- | :--- | :--- | :--- | :--- |
| **1** | **Startup Auto-Connect** | [app_state.dart:481](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L481)<br>`_checkAutoConnect()` | **NONE.** Checks only `bluetoothService.permissionsGranted` and `ktmBondedDevice != null`. | ⚠️ **YES.** Calls `connectBccu(..., _activeBike.id)` where ID is `'unregistered'`. |
| **2** | **Manual Connect (Live BLE)** | [bluetooth_screen.dart:86](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/bluetooth_screen.dart#L86)<br>`_connectOrDisconnect()` | **NONE.** Directly invokes `state.connectDevice(device.bleDevice!)`. | ⚠️ **YES.** Passes `_activeBike.id` (`'unregistered'`) to native layer. |
| **3** | **Manual Connect (Bonded)** | [bluetooth_screen.dart:88](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/bluetooth_screen.dart#L88)<br>`_connectOrDisconnect()` | **NONE.** Directly invokes `state.connectBondedDevice(device.bondedDevice!)`. | ⚠️ **YES.** Passes `_activeBike.id` (`'unregistered'`) to native layer. |
| **4** | **Reconnection Flow** | [app_state.dart:2742](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/providers/app_state.dart#L2742)<br>`reconnectBike()` | **NONE.** Falls back to bonded KTM without checking `hasRegisteredBike`. | ⚠️ **YES.** Passes `_activeBike.id` (`'unregistered'`) to native layer. |
| **5** | **Dashboard Header Bluetooth Button** | [dashboard_screen.dart:242](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/lib/screens/dashboard_screen.dart#L242)<br>`_handleBluetoothAction()` | **NONE.** AppBar Bluetooth button opens `BluetoothScreen(autoScan: true)` even when garage is empty. | ⚠️ **YES.** Allows user to trigger entry points #2 & #3. |
| **6** | **Native Ignition ON Auto-Reconnect** | [KtmBccuBleManager.kt:643](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L643)<br>`handleAclConnected()` | **NONE.** Checks device MAC/name, then calls `connect(..., bikeId = currentBikeId)`. | ⚠️ **YES.** If Flutter sent `'unregistered'`, reconnects with `'unregistered'`. |
| **7** | **Native Reconnect Runnable** | [KtmBccuBleManager.kt:530](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L530)<br>`reconnectRunnable` | **NONE.** Reconnects using stored `currentBikeId`. | ⚠️ **YES.** Uses `'unregistered'` if previously supplied. |

---

## 5. THE UNREGISTERED BIKE ID VULNERABILITY (KEY POLLUTION)

### Root Cause Analysis in Native Cryptography
In [KtmBccuBleManager.kt:1609-1634](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L1609-L1634):
```kotlin
// In persistSessionKeys():
val target = "BIKE_$effectiveBikeId"
prefs?.edit()?.putString("bike_session_keys_" + target, hexList)?.apply()

// In loadPersistedSessionKeys():
val target = "BIKE_$effectiveBikeId"
val raw = prefs?.getString("bike_session_keys_" + target, null)
```

### The Failure Cascade
1. If an unregistered user triggers any Bluetooth connection, `_activeBike.id` (`'unregistered'`) is sent across the platform channel.
2. In `KtmBccuBleManager.kt`, `currentBikeId` is set to `"unregistered"`.
3. If the user authenticates with the motorcycle TFT, the 16 AES-128 session keys are saved under:
   `"bike_session_keys_BIKE_unregistered"`!
4. Later, the user registers their bike as `"bike-1794732940301"`.
5. On the next ignition cycle, `KtmBccuBleManager` looks for keys under:
   `"bike_session_keys_BIKE_bike-1794732940301"` ➔ **NULL / NOT FOUND!**
6. Because no cross-bike fallback is allowed ([KtmBccuBleManager.kt:1660](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L1660)), the app assumes this is an unauthenticated bike and sends a pairing prompt or fails zero-prompt reconnection!

---

## 6. HANDLING OF EXISTING USER DATA

### Audit of Existing Test Device Data
On the physical Samsung Galaxy A33 5G, Phase 6 Test 13B confirmed:
- **Rider Profile:** Valid.
- **Registered Motorcycle:** `bike-1794732940301` (`KTM Duke 250 (Electronic Orange)`).
- **Session Keys:** All 16 keys persisted under `bike_session_keys_BIKE_bike-1794732940301`.
- **Active Bond:** `KTM3331` (MAC `XX:XX:XX:XX:33:31`).

### The Safe Gating Rule
Existing users **MUST NOT** be forced to re-register their profile or bike.
The gate condition must be purely state-driven:
```dart
bool get isProfileComplete => riderName.trim().isNotEmpty && riderPhone.trim().isNotEmpty;
bool get isBikeReady => hasRegisteredBike && activeBike.id != 'unregistered';
```
- If `isProfileComplete == true` AND `isBikeReady == true`:
  **Bypass all setup screens immediately and render `MainShell`.**
- Existing users experience zero friction and zero data loss.

---

## 7. EXACT SOURCE FILES & RELEVANT FUNCTIONS

1. **`lib/widgets/auth_gate.dart`**
   - StreamBuilder builder logic (`lines 45–74`): Needs sequential state evaluation:
     `Unauthenticated` ➔ `GoogleLoginScreen`
     `Incomplete Profile` ➔ `ProfileSetupScreen`
     `No Registered Bike` ➔ `BikeRegistrationGateScreen`
     `Ready` ➔ `widget.child` (`MainShell`)
2. **`lib/providers/app_state.dart`**
   - `_checkAutoConnect()` (`lines 481–501`): Add guard: `if (!hasRegisteredBike) return;`
   - `connectDevice()` (`line 2758`): Add guard: `if (!hasRegisteredBike) return false;`
   - `connectBondedDevice()` (`line 2731`): Add guard: `if (!hasRegisteredBike) return false;`
   - `reconnectBike()` (`line 2742`): Add guard: `if (!hasRegisteredBike) return;`
3. **`lib/screens/bluetooth_screen.dart`**
   - `_connectOrDisconnect()` (`lines 76–93`): Guard against calling connect when `!state.hasRegisteredBike`.
   - Device card `CONNECT` button: Display disabled or redirect to Add Bike if unregistered.
4. **`lib/screens/dashboard_screen.dart`**
   - `_handleBluetoothAction()` (`line 812`): If `!state.hasRegisteredBike`, prompt to add bike before scanning.
5. **`android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt`**
   - `connect()` (`line 440`): If `bikeId == "unregistered"`, reject connection to protect keystore integrity.
   - `handleAclConnected()` (`line 643`): If `currentBikeId == "unregistered"` or `null`, suppress connection.

---

## 8. MINIMAL RECOMMENDED IMPLEMENTATION PLAN

To be executed only upon explicit user instruction in subsequent phases:

### Step 1: Add Bluetooth Connection Guards in `AppStateProvider` (Zero UI Risk)
Add `if (!hasRegisteredBike) return;` to:
- `_checkAutoConnect()`
- `connectDevice()`
- `connectBondedDevice()`
- `reconnectBike()`
This immediately prevents `'unregistered'` from ever reaching native Kotlin or polluting session keys.

### Step 2: Create Lightweight, Reusable Profile & Bike Setup Gate
Create two clean, motorsport-styled screens reusing existing widgets:
- `RiderProfileSetupScreen`: Prompts Rider Name (pre-filled with Google display name) and Phone Number. Saves via `setRiderName()` and `setRiderPhone()`.
- `SelectOrAddBikeScreen`: Lists Duke 250 / Duke models with one-tap select or add. Saves via `addBike()` / `setActiveBike()`.

### Step 3: Wire Sequential Gate into `AuthGate`
In `auth_gate.dart`:
```dart
if (auth.currentUser == null) return GoogleLoginScreen(authService: auth);
if (!state.isProfileComplete) return RiderProfileSetupScreen();
if (!state.hasRegisteredBike) return SelectOrAddBikeScreen();
return widget.child;
```

### Step 4: Verification with Unit & Widget Tests
- Verify existing users bypass setup instantly.
- Verify new users sequentially complete Google Auth ➔ Profile ➔ Bike Selection ➔ Dashboard.
- Verify Bluetooth connect buttons are strictly disabled until a bike is confirmed.

---
*Audit completed strictly in READ-ONLY mode. No source code modifications, builds, or data resets were performed.*
