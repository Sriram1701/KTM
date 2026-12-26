# READY TO NAVIGATE — APK FORENSIC COMPARISON & VERSION AUDIT REPORT

**Inspection Mode:** STRICTLY READ-ONLY COMPARISON  
**Target Motorcycle:** KTM Duke 250 (2026, BS6 / OBD2, Gen-3 TFT Dash `KTM3331`)  
**Target Mobile Device:** Samsung Galaxy A33 5G (`RFCT40CWR2R`, Android 16)  
**Workspace:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Date:** November 16, 2026  
**Status:** Audit Complete — Zero Files Modified, Renamed, Deleted, or Rebuilt  

---

## 1. EXECUTIVE SUMMARY

A detailed forensic, binary, and cryptographic comparison was conducted between the existing APK located in the workspace root and the newly generated release APK in the Flutter build output directory:

1. **Existing Root APK:**  
   `C:\Users\lovel\Desktop\KTM\READY_TO_NAVIGATE.apk`  
   - **Timestamp:** November 14, 2026, 13:33:59 IST  
   - **Build Type:** **Debug Build (JIT Mode)** — Multi-DEX (14 `classes.dex` files), unstripped debug symbols, no AOT compilation.  
   - **Status:** **OUTDATED (Legacy)**. Built **before** Phase 6 (auto-reconnect) and Phase 7 (UI cleanup, registration guards, TFT navigation parsing).

2. **Newly Generated Release APK:**  
   `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE\build\app\outputs\flutter-apk\app-release.apk`  
   - **Timestamp:** November 16, 2026, 02:19:16 IST  
   - **Build Type:** **Release Build (AOT Mode)** — Single R8-shrunk `classes.dex`, AOT-compiled `libapp.so`, tree-shaken assets.  
   - **Status:** **CURRENT & VERIFIED (Latest)**. Contains 100% of verified Phase 6 and Phase 7 updates.

3. **Signing Certificate Compatibility:**  
   Both APKs are signed with the **exact same RSA-2048 signing certificate** (`SHA-256: 26d5222c...`). The new release APK can be installed directly over the existing build on the Samsung Galaxy A33 5G without uninstalling the app or losing user data, Bluetooth pairings, or bike profiles.

---

## 2. SIDE-BY-SIDE FORENSIC COMPARISON MATRIX

| Metric / Attribute | Existing Root APK | Newly Generated Release APK | Compatibility / Difference |
| :--- | :--- | :--- | :--- |
| **Filename** | `READY_TO_NAVIGATE.apk` | `app-release.apk` | Root convenience copy vs. official build output |
| **Exact Absolute Path** | `C:\Users\lovel\Desktop\KTM\READY_TO_NAVIGATE.apk` | `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE\build\app\outputs\flutter-apk\app-release.apk` | Located in workspace root vs. `flutter-apk/` |
| **File Size (Bytes)** | `164,277,692 bytes` | `70,281,593 bytes` | New release APK is **94.0 MB smaller (-57.2%)** due to R8 & AOT |
| **File Size (MB)** | `156.67 MB` | `67.03 MB` | Production-optimized binary size |
| **Last Write Time** | `14-11-2026 13:33:59 IST` | `16-11-2026 02:19:16 IST` | **New APK is 36 hours 45 minutes newer** |
| **Package ID / Name** | `com.readytonavigate.app` | `com.readytonavigate.app` | **Exact Match** |
| **Application Label** | `READY TO NAVIGATE` | `READY TO NAVIGATE` | **Exact Match** |
| **Version Name** | `1.0.0` | `1.0.0` | **Exact Match** |
| **Version Code** | `1` | `1` | **Exact Match** |
| **Min SDK / Target SDK** | `minSdk: 24` / `targetSdk: 36` | `minSdk: 24` / `targetSdk: 36` | **Exact Match** (Supports Android 7.0 through Android 16) |
| **Compile SDK** | `compileSdkVersion: 37` | `compileSdkVersion: 37` | **Exact Match** |
| **Main Activity** | `com.readytonavigate.app.MainActivity`| `com.readytonavigate.app.MainActivity` | **Exact Match** |
| **DEX Structure** | 14 files (`classes.dex` to `classes14.dex`) | 1 unified file (`classes.dex`) | Legacy multidex debug vs. optimized R8 shrinker |
| **Dart Runtime** | JIT snapshot (Kernel bytecode) | Native AOT library (`libapp.so`) | Fast startup and reduced memory footprint |
| **SHA-256 Checksum** | `22D03FDFCFAF7BC1B08949529EF84E6968FFA6D78DF818E17F645E6D0904E13F` | `C593EDC0298AA0364239E414FA8E21B8A09AD195124D1CAF7F95EE4C9F9D17F0` | Unique cryptographic binary fingerprints |

---

## 3. SIGNING CERTIFICATE & UPDATE COMPATIBILITY

Inspection via Android SDK `apksigner` confirmed the cryptographic certificate identity:

```text
Signer #1 Certificate DN:
C=US, O=Android, CN=Android Debug

Signer #1 Certificate SHA-256 Digest:
26d5222c670dd54f05a657b8fa5cf62ee64f7143f6e29d3dcf1a63ed858c9ff8

Signer #1 Certificate SHA-1 Digest:
fc7ffa87a7704bd4c4d92edae3f23c771fca1bd7

Signer #1 Public Key SHA-256 Digest:
a36d18d1d79d3e149f9ec834c2f6d4ed9656be3ea0625b3a8a6e68ba553e5a3e

Signature Scheme:
APK Signature Scheme v2 (Verified: true)
```

### Compatibility Assessment:
* Both APKs were signed with the **identical debug keystore**.
* **Zero Signature Mismatch:** Android Package Manager will recognize the new release APK as an authentic, signed update for `com.readytonavigate.app`.
* **Data Retention:** Installing the new APK will **not** trigger a `INSTALL_FAILED_UPDATE_INCOMPATIBLE` error.
* All saved bike profiles, session keys, custom service thresholds, and ride records will remain preserved on the phone during update.

---

## 4. CODEBASE & FEATURE CONTENT COMPARISON

| Feature / Subsystem | Existing Root APK (`READY_TO_NAVIGATE.apk`) | New Release APK (`app-release.apk`) |
| :--- | :--- | :--- |
| **Phase 6 Test 13A (Auto-Reconnect)** | ❌ Missing. Used legacy BLE scan mode subject to Android 16 background throttling. |  **Included.** Implements direct GATT `connectGatt(autoConnect=false)` with 10s timeout, exponential backoff (2s–30s), and lock guards. |
| **Phase 7 Test 2A (Login UI Clean)** | ❌ Cluttered. Displays "AUTHENTICATION REQUIRED" badge, feature bullet points, Firebase footer, and "to access your cockpit and navigation". |  **Included.** Cleaned up. Displays only centered `'Sign in'` text with official Google button. |
| **Phase 7 Test 4 (BLE Guards)** | ❌ Missing. Attempted auto-connect and BLE operations even when bike was unregistered. |  **Included.** Strictly blocks `_checkAutoConnect`, `connectDevice`, `connectBondedDevice`, and `reconnectBike` when unregistered. |
| **Phase 7 Test 5 & 5A (Straight Arrows)** | ❌ Defective. Google Maps `"towards [Road]"` notifications showed `UNKNOWN` (0x00) icon on TFT. |  **Included.** Converts to `"Continue"`, extracts road name, maps to `GO_STRAIGHT` (0x01). |
| **Phase 7 Test 5 & 5A (U-Turn Direction)** | ❌ Defective. Unspecified U-turns mapped to `UTURN_LEFT` (incompatible with Indian traffic). |  **Included.** Unspecified U-turns default to `UTURN_RIGHT` / `uTurnRight` (0x05) for Indian driving context. |
| **Phase 7 Test 5 & 5A (Distance Split)** | ❌ Defective. Total destination distance (e.g. 7.4 km) often replaced turn distance (350 m). |  **Included.** Next-turn distance (350 m) and remaining route distance (7.4 km) are cleanly separated. |

---

## 5. AUDIT VERDICT

1. **Which APK is newer?**  
   The newly generated release APK (`build\app\outputs\flutter-apk\app-release.apk`) is **36 hours and 45 minutes newer** than the existing root APK.

2. **Which APK contains the latest project updates?**  
   **`build\app\outputs\flutter-apk\app-release.apk`** is the only APK that contains the verified Phase 6 auto-reconnect engine, Phase 7 login cleanup, registration guards, and TFT navigation corrections.

3. **Is the existing root APK safe to keep?**  
   Yes. Neither APK was moved, deleted, renamed, or modified.

4. **Recommendation for physical field testing:**  
   Install **`build\app\outputs\flutter-apk\app-release.apk`** on the Samsung Galaxy A33 5G for your bike testing tomorrow.
