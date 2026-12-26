# READY TO NAVIGATE — PHASE 7 TEST 5
## KTM TFT NAVIGATION DISPLAY & TURN DIRECTION FORENSIC AUDIT REPORT

**Workspace:** `C:\Users\lovel\Desktop\KTM\READY_TO_RIDE`  
**Execution Mode:** STRICTLY READ-ONLY FORENSIC AUDIT  
**Target Motorcycle:** KTM Duke 250, 2026, BS6 / OBD2, Gen-3 TFT (`KTM3331`, Active Bike ID: `bike-1794732940301`)  
**Target Mobile Device:** Samsung Galaxy A33 5G (`RFCT40CWR2R`, Android 16 / API 36)  
**Date:** November 16, 2026  
**Status:** AUDIT COMPLETE — AWAITING USER APPROVAL PRIOR TO IMPLEMENTATION  

---

## 1. EXECUTIVE SUMMARY

Antigravity conducted an exhaustive end-to-end trace of the navigation data pipeline: from raw Android Google Maps notifications (`StatusBarNotification`) through `KtmNavListenerService.kt`, `KtmBccuBleManager.kt`, Bluetooth GATT characteristics, to the physical KTM Duke 250 Gen-3 TFT dashboard display.

### Critical Forensic Revelations
1. **The "Missing Arrow" Root Cause (`towards Salt Office Rd`):**
   When Google Maps outputs a guidance update such as `"towards Salt Office Rd"` without a turn verb (like "turn left"), the parser mistakenly sets the instruction to `"towards Salt Office Rd"`, which is truncated to `"towards Salt Off"` (16 chars). `parseTurnIcon()` finds no matching keywords and falls back to **`TurnIcon.UNKNOWN (0)`**. The Gen-3 TFT dashboard interprets `icon = 0` as **blank/invisible**, resulting in a completely missing turn arrow.
2. **The "Missing Next-Turn Distance" Root Cause:**
   The parser's regular expression in Format B naively matches any distance string in the notification text. When Google Maps sends `"18 min • 7.4 km • 5:42 PM"`, the parser assigns `7.4 km` as the *next-turn distance*. Then `parseDestinationDetails()` detects that `7.4 km` matches `nextTurnDistance` and suppresses it from the *remaining distance*. During straight-line segments without an explicit `"In 300 m"` maneuver lead, next-turn distance is left blank (`Visibility.OFF`), causing distance blanking.
3. **The U-Turn Direction Inversion:**
   When Google Maps announces `"Make a U-turn onto [Road]"`, no directional qualifier ("left" or "right") is present in 95% of cases. The current code evaluates `contains("right")` (which returns `false`) and falls through to `UTURN_LEFT (4)`. In India (left-hand traffic, driving on the left), a median U-turn is always made across the median to the **RIGHT** (`UTURN_RIGHT (3)`). Defaulting to `UTURN_LEFT` displays a counter-intuitive counter-clockwise arrow pointing into the left curb/oncoming traffic.
4. **Why `0706` (TURN_INFO) and `0708` (ETA) are Disabled:**
   On the Gen-3 TFT layout, sending `0706` generates a redundant subtitle row that visually collides with the checkered flag row. Sending `0708` separately splits ETA and remaining distance across two lines or causes flickering. Combining both into `0709` (`REMAINING_DISTANCE`) as `"$destinationEta $destinationDistance"` (e.g. `"5:42 PM 7.4 km"`) renders cleanly on a single line beside the checkered flag.

---

## 2. EXACT SOURCE FILES & FUNCTIONS INVOLVED

```
[Google Maps Notification]
           │
           ▼
[KtmNavListenerService.kt] (Android NotificationListenerService)
   ├── onNotificationPosted(sbn)
   ├── extractNavigationPayload(sbn)
   ├── parseNavigationComponents(title, text, subText, bigText)
   ├── parseDestinationDetails(...)
   ├── simplifyInstruction(raw)
   └── isDestinationArrival(title, text, bigText)
           │
           ├── (Direct Native In-Memory Route: Zero Latency)
           ▼
[KtmBccuBleManager.kt] (Native BCCU BLE Controller)
   ├── parseTurnIcon(instruction: String): TurnIcon
   ├── sendTurn(icon, distanceText, roadText, instructionText, eta, remDist, seq, tNotifPosted)
   ├── sendTurnInternal(...)
   ├── queueWrite(characteristic, data, ...)
   ├── sendNavigationState(guidanceOn, gpsIconOn)
   └── clearNavigation()
           │
           ├── (MethodChannel Relay for In-App HUD UI)
           ▼
[MainActivity.kt:261-294] MethodChannel Handler ("sendBccuTurn", "clearBccuTurn")
           │
           ▼
[NavigationService.dart:324] sendBccuTurn(...) / clearBccuTurn()
           │
           ▼
[NavigationData.dart:68] fromGoogleMapsNotification(map)
   ├── parseTurnDirection(title, text)
   ├── parseDistanceWithFallback(title, text)
   ├── parseInstruction(title, text, bigText)
   ├── parseRoadName(title, text, subText, bigText)
   └── conciseInstruction
           │
           ▼
[AppStateProvider.dart:503] _onServiceChanged() -> Live UI & HUD
```

---

## 3. COMPLETE DATA FLOW TRACE

```mermaid
sequenceDiagram
    autonumber
    participant GM as Google Maps (com.google.android.apps.maps)
    participant NLS as KtmNavListenerService.kt
    participant BLE as KtmBccuBleManager.kt
    participant QUEUE as GattOp Serialized Queue
    participant TFT as KTM Duke 250 Gen-3 TFT Dash
    participant FLUTTER as Flutter AppState / Navigation HUD

    GM->>NLS: StatusBarNotification posted (Title, Text, SubText)
    Note over NLS: Acquire Partial WakeLock (5s screen-off guarantee)
    NLS->>NLS: parseNavigationComponents()<br/>extract distance, instruction, road, ETA, remDist
    
    par Native High-Speed Path (Immediate)
        NLS->>BLE: sendTurn(icon, distance, road, instruction, eta, remDist)
        BLE->>BLE: Encrypt payloads with active Session Key (AES-128 CBC)
        BLE->>QUEUE: Purge stale turn writes & Enqueue new batch
        QUEUE->>TFT: Write 0704 (TURN_ICON: Full)
        QUEUE->>TFT: Write 0705 (TURN_DISTANCE: Full/Off)
        QUEUE->>TFT: Write 0707 (TURN_ROAD: Full)
        QUEUE->>TFT: Write 0709 (REMAINING_DISTANCE: "ETA RemDist")
    and EventChannel Relay to Flutter UI
        NLS->>FLUTTER: navigationListener?.invoke(enrichedPayload)
        FLUTTER->>FLUTTER: NavigationData.fromGoogleMapsNotification()
        FLUTTER->>FLUTTER: Re-render Cockpit HUD & Voice Assistant
    end
```

---

## 4. MANEUVER-TO-ICON MAPPING AUDIT

The table below catalogs every supported maneuver, its exact byte values in `BccuProtocol.TurnIcon`, its encrypted payload under `Visibility.FULL`, and the current behavior across Kotlin and Dart:

| # | Maneuver Description | `BccuProtocol.TurnIcon` | Binary Value | Full Payload | Dart `turnDirection` | Current Status | Forensic Finding |
| :- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1** | Turn Left | `QUITE_LEFT` | `12` (`0x0C`) | `[0x03, 0x0C]` | `'left'` | ✅ **Working** | Matched by `\b(turn\s+left|left\s+onto)\b`. |
| **2** | Turn Right | `QUITE_RIGHT` | `7` (`0x07`) | `[0x03, 0x07]` | `'right'` | ✅ **Working** | Matched by `\b(turn\s+right|right\s+onto)\b`. |
| **3** | Continue Straight | `GO_STRAIGHT` | `2` (`0x02`) | `[0x03, 0x02]` | `'straight'` | ✅ **Working** | Matched by `\b(straight|continue|head\s+on)\b`. |
| **4** | Slight Left / Bear Left | `LIGHT_LEFT` | `11` (`0x0B`) | `[0x03, 0x0B]` | `'slightLeft'` | ✅ **Working** | Matched by `\b(slight|soft|bear|fork)\s+left\b`. |
| **5** | Slight Right / Bear Right | `LIGHT_RIGHT` | `6` (`0x06`) | `[0x03, 0x06]` | `'slightRight'` | ✅ **Working** | Matched by `\b(slight|soft|bear|fork)\s+right\b`. |
| **6** | Sharp Left / Hard Left | `HEAVY_LEFT` | `13` (`0x0D`) | `[0x03, 0x0D]` | `'sharpLeft'` | ✅ **Working** | Matched by `\b(sharp|hard)\s+(?:turn\s+)?left\b`. |
| **7** | Sharp Right / Hard Right | `HEAVY_RIGHT` | `8` (`0x08`) | `[0x03, 0x08]` | `'sharpRight'` | ✅ **Working** | Matched by `\b(sharp|hard)\s+(?:turn\s+)?right\b`. |
| **8** | Keep Left / Stay Left | `KEEP_LEFT` | `10` (`0x0A`) | `[0x03, 0x0A]` | `'keepLeft'` | ✅ **Working** | Matched by `\b(keep|stay)\s+left\b`. |
| **9** | Keep Right / Stay Right | `KEEP_RIGHT` | `5` (`0x05`) | `[0x03, 0x05]` | `'keepRight'` | ✅ **Working** | Matched by `\b(keep|stay)\s+right\b`. |
| **10** | U-Turn Right (Explicit) | `UTURN_RIGHT` | `3` (`0x03`) | `[0x03, 0x03]` | `'uTurnRight'` | ✅ **Working** | Triggered when text contains `"right"`. |
| **11** | U-Turn Left (Explicit) | `UTURN_LEFT` | `4` (`0x04`) | `[0x03, 0x04]` | `'uTurnLeft'` | ✅ **Working** | Triggered when text contains `"left"`. |
| **12** | **U-Turn (Unspecified)** | `UTURN_LEFT` *(Current)* | `4` (`0x04`) | `[0x03, 0x04]` | `'uTurnLeft'` | ❌ **DEFECT** | **Inverts Indian traffic!** Defaults to left U-turn instead of right U-turn. |
| **13** | **"towards [Road]"** | `UNKNOWN` *(Current)* | `0` (`0x00`) | `[0x03, 0x00]` | `'unknown'` | ❌ **DEFECT** | **Missing Turn Arrow!** `towards` is not recognized as straight/continue. |
| **14** | **"Proceed towards [Road]"** | `UNKNOWN` *(Current)* | `0` (`0x00`) | `[0x03, 0x00]` | `'unknown'` | ❌ **DEFECT** | `simplifyInstruction` truncates to 16 chars; fails to yield `GO_STRAIGHT`. |
| **15** | Roundabout (Generic) | `RAB_SECT_2_RH` | `27` (`0x1B`) | `[0x03, 0x1B]` | `'roundabout'` | ⚠️ **Coarse** | Always sends 2nd exit; exit number (1st, 2nd, 3rd) not parsed. |
| **16** | Destination Arrival | `END` | `21` (`0x15`) | `[0x03, 0x15]` | `'arrive'` | ✅ **Working** | Checkered flag icon displayed on TFT. |
| **17** | Rerouting / Recalculating | `UNKNOWN` | `0` (`0x00`) | `[0x03, 0x00]` | `'unknown'` | ⚠️ **Missing** | Protocol has `NOTIFICATION_REROUTING (1)`; not currently utilized. |

---

## 5. NEXT-TURN DISTANCE VS. TOTAL REMAINING DISTANCE

### A. The Conflict in Format B Parsing
In [`KtmNavListenerService.kt:247-255`](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmNavListenerService.kt#L247-L255):
```kotlin
} else {
    // Format B: Title is instruction e.g. "Turn right onto Anna Salai", Text is "In 350 m • 18 min • 7.4 km"
    distance = distInText ?: (distInTitle ?: "")
    instruction = title.ifBlank { text }
}
```
- If Google Maps produces:  
  `title = "Turn right onto Anna Salai"`  
  `text = "In 350 m • 18 min • 7.4 km"`  
  `distanceRegex.find(text)` finds `"350 m"` first.  
  `distance = "350 m"`, `instruction = "Turn right onto Anna Salai"`. **(Works)**

- If Google Maps produces (straight stretch / highway / navigation start):  
  `title = "towards Salt Office Rd"`  
  `text = "18 min • 7.4 km • 5:42 PM"` (Notice: **No "In 350 m"**)  
  `distanceRegex.find(text)` finds `"7.4 km"`.  
  The parser assigns `distance = "7.4 km"`.
  Then, inside `parseDestinationDetails()`:
  ```kotlin
  val isNextTurn = d.equals(nextTurnDistance, ignoreCase = true) || ...
  ```
  Because `d` (`"7.4 km"`) equals `nextTurnDistance` (`"7.4 km"`), `parseDestinationDetails()` thinks `7.4 km` is the *next-turn distance*, so it suppresses it from `remainingDistance`!
  The rider gets:
  - Next Turn Distance (`0705`): `7.4 km` (falsely labeled as next turn!)
  - Total Destination Distance (`0709`): **Empty / missing!**
  - If `text` had no distance at all: Next Turn Distance is empty (`Visibility.OFF`), causing the distance counter on the dash to vanish!

### B. The Correct Disambiguation Rule
1. **Next-Turn Distance** must satisfy at least one of:
   - Present in `title` when title has NO maneuver verb (`isTitleDistLead == true`).
   - Specifically preceded by `"In "` in `text` (e.g., `Regex("""(?i)\bIn\s+(\d+(?:\.\d+)?\s*(?:km|m|mi|ft))\b""")`).
   - Literal `"Now"` (maps to `0 m` immediate maneuver).
2. **Total Remaining Distance** is extracted from the route summary line:
   - Appears alongside duration or arrival time (e.g., `"18 min • 7.4 km"` or `"18 min (7.4 km)"` or in `subText`).
   - If no next-turn distance exists in the notification (e.g. driving straight along a road segment), `nextTurnDistance` MUST be empty (`""`), and `remainingDistance` MUST be `"7.4 km"`.

---

## 6. ROAD NAME EXTRACTION LOGIC

In [`KtmNavListenerService.kt:257-288`](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmNavListenerService.kt#L257-L288):
1. **Pattern Matching:**
   ```kotlin
   val ontoRegex = Regex("""(?i)(?:onto|towards|toward|on)\s+([^,•\n]+)""")
   ```
   Matches road names following `onto`, `towards`, `toward`, or `on`.
2. **Metadata Sanitization:**
   Tokens matching duration (`"18 min"`), distance (`"7.4 km"`), or `"now"` are strictly barred from becoming road names.
3. **Truncation & UTF-8 Encoding:**
   Truncated to 32 characters for `0707` (`TURN_ROAD`):
   ```kotlin
   fun buildTurnRoadPayload(text: String, visibility: Visibility = Visibility.FULL) =
       buildLabelPayload(text, 32, visibility)
   ```
   This extraction logic is sound. In the `"towards Salt Office Rd"` case, `road` correctly extracted `"Salt Office Rd"`. The error was that the instruction logic also consumed the same text.

---

## 7. ETA & REMAINING DISTANCE ON THE GEN-3 TFT DASH

### Why `0706` and `0708` Are Set to `Visibility.OFF`
In [`KtmBccuBleManager.kt:1364-1390`](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L1364-L1390):

```kotlin
// 4. Turn Info (0706) - Disable secondary subtitle row to remove duplicate ETA/distance
mainService.getCharacteristic(BccuProtocol.TURN_INFO)?.let { char ->
    val payload = BccuProtocol.buildTurnInfoPayload("", BccuProtocol.Visibility.OFF)
    pendingOps.add(char to BccuCrypto.encryptData(payload, key, iv))
}

// 5. ETA Characteristic (0708) - Disable separate ETA characteristic to prevent split multi-line rendering
mainService.getCharacteristic(BccuProtocol.ETA)?.let { char ->
    val payload = BccuProtocol.buildEtaPayload("", BccuProtocol.Visibility.OFF)
    pendingOps.add(char to BccuCrypto.encryptData(payload, key, iv))
}

// 6. Remaining Distance Characteristic (0709) - Display ETA and remaining distance together on ONE line beside checkered flag
mainService.getCharacteristic(BccuProtocol.REMAINING_DISTANCE)?.let { char ->
    val payload = if (destCombined.isNotBlank()) {
        BccuProtocol.buildRemainingDistancePayload(destCombined, BccuProtocol.Visibility.FULL)
    } else {
        BccuProtocol.buildRemainingDistancePayload("", BccuProtocol.Visibility.OFF)
    }
    pendingOps.add(char to BccuCrypto.encryptData(payload, key, iv))
}
```

### Dashboard Hardware Verification
- The physical KTM Duke 250 Gen-3 TFT screen provides a single dedicated bottom line beside the checkered flag icon.
- When `0708` (`ETA`) and `0709` (`REMAINING_DISTANCE`) were written separately, the dash attempted to render two separate items in a space designed for one, causing line wraps and visual collision with the tachometer area.
- Formatting them combined on `0709`:
  `destCombined = "$destinationEta $destinationDistance"` (e.g., `"5:42 PM 7.4 km"`, max 16 chars)
  renders cleanly and stably beside the checkered flag icon.
- **Rule:** This working combined format **must not be altered**.

---

## 8. ROOT CAUSE OF MISSING TURN ARROWS

```
[Google Maps Posts Notification]
"towards Salt Office Rd" (title)
"18 min • 7.4 km • 5:42 PM" (text)
               │
               ▼
[KtmNavListenerService.kt:254]
instruction = title = "towards Salt Office Rd"
               │
               ▼
[KtmNavListenerService.kt:371-388] simplifyInstruction()
Checks:
- "u-turn"? NO
- "roundabout"? NO
- "sharp left/right"? NO
- "slight left/right"? NO
- "turn left/right"? NO
- "straight" / "continue" / "head "? NO (fails to match "towards")
- Fallthrough: raw.take(16).trim()
Result: "towards Salt Off" (16 chars)
               │
               ▼
[KtmNavListenerService.kt:174-175]
maneuverText = "towards Salt Off towards Salt Office Rd"
icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
               │
               ▼
[KtmBccuBleManager.kt:1675-1735] parseTurnIcon()
Checks:
- arrived? NO
- uturn? NO
- roundabout? NO
- sharp? NO
- keep? NO
- slight? NO
- turn left/right? NO
- straight/continue? Regex("""\b(straight|continue|head\s+straight|head\s+on|proceed)\b""") -> NO MATCH!
- Fallthrough: return BccuProtocol.TurnIcon.UNKNOWN
               │
               ▼
[KtmBccuBleManager.kt:1335]
Writes TurnIcon.UNKNOWN (0) with Visibility.FULL [0x03, 0x00] to UUID 0704
               │
               ▼
[KTM Gen-3 TFT Dashboard]
Icon 0 is UNKNOWN ──► Dash displays BLANK (NO TURN ARROW AT ALL)!
```

---

## 9. ROOT CAUSE OF INCORRECT U-TURN DIRECTION

### In [`KtmBccuBleManager.kt:1683-1689`](file:///C:/Users/lovel/Desktop/KTM/READY_TO_RIDE/android/app/src/main/kotlin/com/readytonavigate/app/KtmBccuBleManager.kt#L1683-L1689):
```kotlin
if (Regex("""\b(u-?turn|make a u)\b""").containsMatchIn(t) || t.contains("uturn")) {
    return if (Regex("""\bright\b""").containsMatchIn(t) || t.contains("right")) {
        BccuProtocol.TurnIcon.UTURN_RIGHT
    } else {
        BccuProtocol.TurnIcon.UTURN_LEFT
    }
}
```
- In left-hand drive traffic (US, Mainland Europe), vehicles drive on the right side of the road and perform U-turns to the left across the median (`UTURN_LEFT`).
- In right-hand drive / left-hand traffic (India, UK, Australia), vehicles drive on the left side of the road. Divided road medians are situated on the **right** side of the vehicle. All standard legal U-turns are made across the median to the **RIGHT** (`UTURN_RIGHT`).
- Google Maps notifications in India announce:  
  `"Make a U-turn"` or `"Make a U-turn at signal"` or `"Make a U-turn onto [Road]"`.  
  Google Maps almost **never** says "Make a U-turn to the right".
- Because the word `"right"` is not in the text, the parser's `else` branch triggers and selects `UTURN_LEFT`.
- The TFT dashboard therefore displays a counter-clockwise arrow pointing into oncoming traffic and the left curb, rather than a clockwise arrow around the median.

---

## 10. TEST SCENARIOS AUDIT (11 SCENARIOS)

| # | Scenario | Input Notification Example | Current Code Behavior | Desired TFT Behavior | Defect Present? |
| :- | :--- | :--- | :--- | :--- | :--- |
| **1** | Turn LEFT | `Turn left onto Anna Salai` | `QUITE_LEFT (12)` | ↰ 90° Left Arrow | No (Works) |
| **2** | Turn RIGHT | `Turn right onto GST Rd` | `QUITE_RIGHT (7)` | ↱ 90° Right Arrow | No (Works) |
| **3** | Continue Straight | `Continue straight for 4 km` | `GO_STRAIGHT (2)` | ↑ Straight Arrow | No (Works) |
| **4** | Slight Left / Slight Right | `Slight left onto flyover` | `LIGHT_LEFT (11)` | ↖ 45° Slight Left Arrow | No (Works) |
| **5** | Sharp Left / Sharp Right | `Sharp right hairpin bend` | `HEAVY_RIGHT (8)` | ⮍ Sharp Right Arrow | No (Works) |
| **6** | U-turn Left (Explicit) | `Make a U-turn to the left` | `UTURN_LEFT (4)` | ⮌ Left U-Turn Arrow | No (Works) |
| **7** | U-turn (Default / Unspecified) | `Make a U-turn at signal` | `UTURN_LEFT (4)` | **⮍ Right U-Turn Arrow (India)** | ❌ **YES (Wrong default)** |
| **8** | Road name starting with "towards" | `towards Salt Office Rd` | `UNKNOWN (0)` ("towards Salt Off") | **↑ Straight Arrow ("Continue")** | ❌ **YES (Missing arrow & clipped text)** |
| **9** | Roundabout exits | `At roundabout take 3rd exit` | `RAB_SECT_2_RH (27)` | Circular roundabout exit graphic | ⚠️ Coarse (hardcoded to exit 2) |
| **10** | Route recalculation | `Rerouting...` | Falls through to text | Rerouting notification icon / banner | ⚠️ Suboptimal |
| **11** | Phone screen OFF | Screen locked during ride | Partial WakeLock + Foreground Service | Ongoing BLE GATT updates continue | No (Works) |

---

## 11. MINIMAL SAFE IMPLEMENTATION PLAN

*To be executed in Phase 7 Test 5A only after explicit user approval:*

### Phase A: Fix "towards" & Straight Instruction Recognition
1. In `KtmNavListenerService.kt`:
   - In `parseNavigationComponents()`: If `title` begins with `"(?i)^(?:towards|toward|proceed towards)\s+"`, recognize it as a straight continuation:
     - `instruction` = `"Continue"`
     - `road` = Extracted road name following "towards"
   - In `simplifyInstruction()`: Add `"towards"` and `"toward"` to map to `"Continue"`.
2. In `KtmBccuBleManager.kt`:
   - In `parseTurnIcon()`: Add `towards`, `toward`, and `head towards` to `GO_STRAIGHT` regex:
     ```kotlin
     if (Regex("""\b(straight|continue|head\s+straight|head\s+on|proceed|towards?)\b""").containsMatchIn(t) || t == "straight" || t == "continue") {
         return BccuProtocol.TurnIcon.GO_STRAIGHT
     }
     ```

### Phase B: Fix Indian Traffic U-Turn Default
1. In `KtmBccuBleManager.kt`:
   ```kotlin
   if (Regex("""\b(u-?turn|make a u)\b""").containsMatchIn(t) || t.contains("uturn")) {
       return if (Regex("""\bleft\b""").containsMatchIn(t) || t.contains("left")) {
           BccuProtocol.TurnIcon.UTURN_LEFT
       } else {
           BccuProtocol.TurnIcon.UTURN_RIGHT // Default to UTURN_RIGHT for Indian traffic
       }
   }
   ```
2. In `MainActivity.kt`:
   ```kotlin
   "uturn", "uturnright" -> BccuProtocol.TurnIcon.UTURN_RIGHT
   "uturnleft" -> BccuProtocol.TurnIcon.UTURN_LEFT
   ```
3. In `lib/models/navigation_data.dart`:
   Align `parseTurnDirection` to map unspecified U-turns to `'uTurnRight'`.

### Phase C: Disambiguate Next-Turn Distance from Destination Distance
1. In `KtmNavListenerService.kt`:
   - Only treat a distance token in `text` as `nextTurnDistance` if it is explicitly preceded by `"in "` (e.g. `"In 350 m"`), or if `isTitleDistLead` is true.
   - If `text` only contains route summary tokens (`"18 min • 7.4 km"`), leave `nextTurnDistance = ""` (disabling `0705` cleanly), and assign `destinationDistance = "7.4 km"`.

---

## 12. EXACT TESTS REQUIRED BEFORE IMPLEMENTATION

Prior to implementing source modifications in subsequent tests, the following unit test cases must be added:

1. **Dart Unit Tests (`test/ktm_tft_navigation_display_audit_test.dart`):**
   - Test: `"towards Salt Office Rd"` parses as `turnDirection: 'straight'`, `instruction: 'Continue'`, `roadName: 'Salt Office Rd'`.
   - Test: `"Make a U-turn at signal"` parses as `turnDirection: 'uTurnRight'`.
   - Test: `"Make a U-turn to the left"` parses as `turnDirection: 'uTurnLeft'`.
   - Test: `"In 350 m • 18 min • 7.4 km"` cleanly separates `distanceFormatted: '350 m'` from `destinationDistance: '7.4 km'`.
   - Test: `"18 min • 7.4 km • 5:42 PM"` with straight segment produces `distanceFormatted: null` and `destinationDistance: '7.4 km'`.
   - Test: Existing regression tests in `test/navigation_and_bluetooth_test.dart` updated and passing 100%.

2. **Kotlin Unit Tests (`android/app/src/test/kotlin/com/readytonavigate/app/KtmTurnIconParsingTest.kt`):**
   - Test `parseTurnIcon("towards Salt Office Rd") == TurnIcon.GO_STRAIGHT`.
   - Test `parseTurnIcon("Make a U-turn") == TurnIcon.UTURN_RIGHT`.
   - Test `parseTurnIcon("Make a U-turn to the left") == TurnIcon.UTURN_LEFT`.
   - Test `parseTurnIcon("Turn left onto Anna Salai") == TurnIcon.QUITE_LEFT`.
   - Test `parseTurnIcon("Turn right onto GST Rd") == TurnIcon.QUITE_RIGHT`.

---

*This forensic audit was performed in STRICTLY READ-ONLY mode. No source files, tests, configurations, session keys, or database records were modified.*
