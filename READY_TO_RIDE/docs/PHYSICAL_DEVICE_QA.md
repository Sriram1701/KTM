# Physical Device QA Plan — READY TO NAVIGATE

**Project:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`
**App:** READY TO NAVIGATE (`com.readytonavigate.app`)
**Target hardware:** KTM Duke 250 Gen-3 TFT + companion Android phone
**Status:** Plan only — **no physical tests executed.** Do not claim any physical test passed without actual device evidence.

---

## How to use this plan

- **Automated tests** run on emulators/CI (Flutter unit/widget tests, Functions unit tests, Firestore Rules emulator, Android JUnit). Those results are reported separately.
- **Hardware tests** require a physical Android device (Android 13–15) and a KTM Duke 250 Gen-3 motorcycle with BLE/TFT. Execute manually and record pass/fail with device model, OS version, and app version.
- Automated and hardware results are independent; a passing automated suite does **not** imply hardware behavior.

---

## A. Android platform tests

| # | Area | Check | Pass criteria | Automated? | Status |
|---|------|-------|---------------|------------|--------|
| A1 | Google Sign-In | Sign in with a real Google account on device | Firebase Auth session established; `AuthGate` shows Home Dashboard | Partial (mocked in tests) | NOT VERIFIED on device |
| A2 | App Check | Release build with Play Integrity | Attestation succeeds; callables return valid responses | No | NOT VERIFIED |
| A3 | Contextual permissions | Microphone, location, notification access, nearby devices, Bluetooth | Granted at runtime; denials degrade gracefully | Partial | NOT VERIFIED on device |
| A4 | Android 13–15 notifications | Notification permission post-13; notification channel for ride alerts | Notifications appear; channel settings respected | No | NOT VERIFIED |
| A5 | Background service | Background navigation persists when app backgrounded | Location updates continue; TFT turn data still sent | No | NOT VERIFIED |
| A6 | Battery optimization | App not aggressively killed by OEM battery saver | Background navigation survives screen lock | No | NOT VERIFIED |
| A7 | App restart / process death | Kill app from recents, reopen | Session restored; active bike/navigation state recovered | Partial | NOT VERIFIED on device |

---

## B. KTM Duke 250 Gen-3 tests

| # | Area | Check | Pass criteria | Automated? | Status |
|---|------|-------|---------------|------------|--------|
| B1 | BLE discovery | Scan for KTM motorcycle | KTM Duke 250 Gen-3 appears in scan results | No | NOT VERIFIED |
| B2 | Pairing | Pair phone with motorcycle BLE | Bonded device listed; connection established | No | NOT VERIFIED |
| B3 | BCCU authentication | Authenticate with BCCU | Auth handshake completes; session keys established | No | NOT VERIFIED |
| B4 | TFT communication | Send/receive data over BCCU TFT protocol | TFT displays app data; no protocol errors | No | NOT VERIFIED |
| B5 | Standby welcome message | Ignition ON after app sends welcome | TFT shows welcome message with rider name | No | NOT VERIFIED |
| B6 | Ignition OFF/ON reconnect | Turn ignition off, then on | App reconnects automatically; session identity preserved | No | NOT VERIFIED |
| B7 | Multiple bike isolation | Pair/switch between two bikes | Each bike maintains independent BLE session and odometer | No | NOT VERIFIED |
| B8 | Navigation instructions | Start turn-by-turn navigation | TFT receives turn instructions; phone shows banner | No | NOT VERIFIED |
| B9 | Google Maps notification relay | External Google Maps navigation active | Navigation state relayed to TFT/phone overlay | No | NOT VERIFIED |

---

## C. Voice Assistant tests

| # | Area | Check | Pass criteria | Automated? | Status |
|---|------|-------|---------------|------------|--------|
| C1 | Tamil STT/TTS | Speak Tamil command | Recognized; Tamil spoken response | No | NOT VERIFIED |
| C2 | English STT/TTS | Speak English command | Recognized; English spoken response | Partial (engine tests) | NOT VERIFIED on device |
| C3 | Tanglish commands | Mixed Tamil/English command | Recognized and handled | No | NOT VERIFIED |
| C4 | Fuel & expense ops | "Add fuel 500 rupees 5 litres" | Fuel entry created with correct values | Partial | NOT VERIFIED on device |
| C5 | Maintenance/reminder ops | "Service due in 500 km" | Maintenance reminder created | Partial | NOT VERIFIED on device |
| C6 | Microphone permission | Deny mic permission | App falls back to text input; no crash | Partial | NOT VERIFIED on device |

---

## D. Navigation tests

| # | Area | Check | Pass criteria | Automated? | Status |
|---|------|-------|---------------|------------|--------|
| D1 | Live GPS | Device has location fix | Latitude/longitude update with accuracy | Partial | NOT VERIFIED on device |
| D2 | Route calculation | Set destination | Route polyline, distance, duration, steps computed | Partial (OSRM mock) | NOT VERIFIED on device |
| D3 | Background navigation | Navigation continues in background | Turn-by-turn updates persist | No | NOT VERIFIED |
| D4 | Screen-off behavior | Screen off during navigation | Navigation not killed; audio/turn cues continue | No | NOT VERIFIED |
| D5 | Recovery after GPS loss | GPS signal lost then regained | Route recalculates; no crash | No | NOT VERIFIED |
| D6 | Google Maps external navigation | Tap "Open in Google Maps" | External Maps opens with destination | Partial | NOT VERIFIED on device |

---

## E. Billing tests (Internal Testing track only)

| # | Area | Check | Pass criteria | Automated? | Status |
|---|------|-------|---------------|------------|--------|
| E1 | Product price display | Open Subscription Screen | Price shown from Google Play (not hardcoded) | Partial | NOT VERIFIED on device |
| E2 | Purchase | Subscribe to `ad_free_monthly` (license tester) | Purchase completes; entitlement active | No | NOT VERIFIED |
| E3 | Pending state | Payment pending | UI shows "PAYMENT PENDING..." until verified | No | NOT VERIFIED |
| E4 | Verification | Backend verifies purchase | Entitlement written to Firestore; ads suppressed | No | NOT VERIFIED |
| E5 | Restore | Tap Restore Purchases | Active entitlement restored | No | NOT VERIFIED |
| E6 | Expiry | Expired subscription | UI shows "Subscription Expired" | No | NOT VERIFIED |
| E7 | Cancellation | Cancel auto-renewal | UI shows "Canceled (Active Until Expiry)" until expiry | No | NOT VERIFIED |
| E8 | Grace period | Payment issue | UI shows "Payment Issue (Grace Period)" | No | NOT VERIFIED |
| E9 | Revocation | Refund/revoked | UI shows "Subscription Revoked / Refunded" | No | NOT VERIFIED |

---

## F. Evidence collection template

For each hardware test executed, record:

```
Test ID: B3
Device: <model>, Android <version>
App version: <versionName>/<versionCode>
Result: PASS / FAIL / BLOCKED
Evidence: <screenshot path / logcat excerpt / notes>
Date: <YYYY-MM-DD>
Tester: <name>
```

---

## G. Restrictions respected

- No physical tests executed during this phase.
- No claims made that hardware tests passed.
- Automated tests are clearly separated from hardware tests above.
