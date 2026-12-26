package com.readytonavigate.app

import android.app.Notification
import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.atomic.AtomicLong

class KtmNavListenerService : NotificationListenerService() {

    data class NavParsedComponents(
        val distance: String,
        val instruction: String,
        val road: String,
        val destinationEta: String,
        val destinationDistance: String
    )

    companion object {
        private const val TAG = "KtmNavListenerService"
        const val GOOGLE_MAPS_PACKAGE = "com.google.android.apps.maps"

        var instance: KtmNavListenerService? = null
        var navigationListener: ((Map<String, Any?>) -> Unit)? = null
        var isServiceConnected: Boolean = false

        private val sequenceCounter = AtomicLong(0)

        fun queryActiveNavigation(): Map<String, Any?>? {
            val service = instance ?: return null
            try {
                val notifications = service.activeNotifications ?: return null
                for (sbn in notifications) {
                    val restored = service.extractActiveNavigationPayload(sbn)
                    if (restored != null) {
                        return restored
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error querying active notifications: ${e.message}")
            }
            return null
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var lastNotificationPostTime: Long = 0L
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "readytonavigate:NavListenerWakeLock")
        } catch (e: Exception) {
            Log.w(TAG, "Failed to create WakeLock: ${e.message}")
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        isServiceConnected = true
        Log.i(TAG, "NotificationListenerService connected successfully.")

        try {
            KtmMediaSessionManager.init(applicationContext)
            KtmBccuBleManager.init(applicationContext)
        } catch (e: Exception) {
            Log.e(TAG, "Error initializing Managers in onListenerConnected: ${e.message}")
        }

        // Query if Google Maps navigation is already active right now
        restoreActiveNavigationIfFresh(queryActiveNavigation())
    }

    internal fun setLastNotificationPostTimeForTesting(postTime: Long) {
        lastNotificationPostTime = postTime
    }

    internal fun getLastNotificationPostTimeForTesting(): Long = lastNotificationPostTime

    internal fun restoreActiveNavigationIfFresh(activePayload: Map<String, Any?>?): Boolean {
        if (activePayload == null || activePayload["navigationActive"] != true) return false
        val restoredPostTime = (activePayload["postTime"] as? Long) ?: 0L
        if (lastNotificationPostTime > 0L && restoredPostTime > 0L && restoredPostTime < lastNotificationPostTime) {
            Log.d(TAG, "Skipping stale active navigation restore (restoredPostTime=$restoredPostTime < last=$lastNotificationPostTime)")
            return false
        }
        if (restoredPostTime > 0L) {
            lastNotificationPostTime = restoredPostTime
        }
        navigationListener?.invoke(activePayload)
        return true
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        instance = null
        isServiceConnected = false
        Log.w(TAG, "NotificationListenerService disconnected.")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return

        if (sbn.packageName != GOOGLE_MAPS_PACKAGE) {
            return
        }

        val seq = sequenceCounter.incrementAndGet()
        val tNotifPosted = SystemClock.elapsedRealtime()

        // Acquire a brief wake lock so CPU doesn't sleep while phone screen is OFF
        try {
            wakeLock?.acquire(5000L)
        } catch (e: Exception) {
            // Ignored
        }

        val postTime = sbn.postTime
        if (lastNotificationPostTime > 0 && postTime < lastNotificationPostTime - 1500L) {
            Log.w(TAG, "Seq #$seq: Dropped stale out-of-order notification (postTime=$postTime, last=$lastNotificationPostTime)")
            return
        }
        lastNotificationPostTime = postTime

        val payload = extractNavigationPayload(sbn) ?: return
        val title = payload["title"] as? String ?: ""
        val text = payload["text"] as? String ?: ""
        val subText = payload["subText"] as? String ?: ""
        val bigText = payload["bigText"] as? String ?: ""
        val infoText = payload["infoText"] as? String ?: ""
        val summaryText = payload["summaryText"] as? String ?: ""

        if (title.isBlank() && text.isBlank() && bigText.isBlank()) return

        Log.d(
            TAG,
            "[NAV DIAG] Seq #$seq received: hasTitle=${title.isNotBlank()}, hasText=${text.isNotBlank()}, hasSub=${subText.isNotBlank()}, hasBig=${bigText.isNotBlank()}, hasInfo=${infoText.isNotBlank()}, hasSummary=${summaryText.isNotBlank()}"
        )

        val parsed = parseNavigationComponents(title, text, subText, bigText, infoText, summaryText)
        val tParsed = SystemClock.elapsedRealtime()
        val parseTimeMs = tParsed - tNotifPosted

        Log.d(
            TAG,
            "[NAV DIAG] Seq #$seq parsed in ${parseTimeMs}ms: dist='${parsed.distance}', maneuver='${parsed.instruction}', road='${parsed.road}', ETA='${parsed.destinationEta}', RemDist='${parsed.destinationDistance}'"
        )

        // Check for genuine destination arrival
        if (isDestinationArrival(title, text, bigText)) {
            Log.i(TAG, "Seq #$seq: Genuine destination arrival detected: title='$title', text='$text'")
            val arrivalPayload = payload.toMutableMap().apply {
                put("seq", seq)
                put("notifElapsedMs", tNotifPosted)
                put("isDestinationArrival", true)
                put("turnDirection", "arrive")
                put("distance", "")
                put("instruction", "Destination Reached")
                put("destinationEta", "")
                put("destinationDistance", "")
            }
            navigationListener?.invoke(arrivalPayload)

            val displayRoad = if (parsed.road.isNotBlank()) parsed.road else "Destination"
            KtmMediaSessionManager.updateNavigation("Destination Reached", displayRoad)
            KtmBccuBleManager.sendTurn(
                icon = BccuProtocol.TurnIcon.END,
                distanceText = "",
                roadText = displayRoad,
                instructionText = "Arrived",
                destinationEta = "",
                destinationDistance = "",
                seq = seq,
                tNotifPosted = tNotifPosted
            )

            // After a 4-second confirmation on TFT, cleanly clear navigation and turn OFF guidance
            mainHandler.postDelayed({
                KtmBccuBleManager.clearNavigation()
                KtmMediaSessionManager.clearNavigation()
                KtmForegroundService.stop(applicationContext)
            }, 4000)
            return
        }

        // Direct Gen-3 KTM Duke TFT BCCU BLE transmission
        val maneuverText = listOf(parsed.instruction, title, text, bigText, subText).filter { it.isNotBlank() }.joinToString(" ")
        var icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        // On distance-only countdown updates without repeated maneuver text, preserve active arrow instead of clearing to UNKNOWN
        if (icon == BccuProtocol.TurnIcon.UNKNOWN && parsed.distance.isNotBlank()) {
            val activeIcon = KtmBccuBleManager.getActiveTurnIconForFallback()
            if (activeIcon != null) {
                icon = activeIcon
            }
        }
        Log.d(TAG, "[NAV DIAG] Seq #$seq maneuver=${icon.name}, ETA='${parsed.destinationEta}', totalDist='${parsed.destinationDistance}'")

        val displayTitle = if (parsed.distance.isNotBlank()) "${parsed.distance} ${parsed.instruction}".trim() else parsed.instruction
        val displaySubtitle = if (parsed.road.isNotBlank()) parsed.road else subText
        KtmMediaSessionManager.updateNavigation(displayTitle, displaySubtitle)

        // Dispatch turn to BCCU BLE manager directly
        try {
            KtmBccuBleManager.sendTurn(
                icon = icon,
                distanceText = parsed.distance,
                roadText = parsed.road,
                instructionText = parsed.instruction,
                destinationEta = parsed.destinationEta,
                destinationDistance = parsed.destinationDistance,
                seq = seq,
                tNotifPosted = tNotifPosted
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error relaying to KtmBccuBleManager: ${e.message}")
        }

        // Ensure foreground service is running to guarantee background & screen-off reliability
        val fgDesc = if (parsed.destinationDistance.isNotBlank()) {
            "${parsed.distance} • ${parsed.destinationDistance} to dest"
        } else {
            "${parsed.distance} ${parsed.instruction}".trim()
        }
        KtmForegroundService.start(applicationContext, "READY TO NAVIGATE • TFT Navigating", fgDesc)

        // Relay to Flutter UI
        val enrichedPayload = payload.toMutableMap().apply {
            put("seq", seq)
            put("notifElapsedMs", tNotifPosted)
            put("turnDirection", turnIconToDirectionToken(icon))
            put("parsedDistance", parsed.distance)
            put("parsedInstruction", parsed.instruction)
            put("parsedRoad", parsed.road)
            put("destinationEta", parsed.destinationEta)
            put("destinationDistance", parsed.destinationDistance)
            put("isDestinationArrival", false)
        }
        navigationListener?.invoke(enrichedPayload)
    }

    private fun isDestinationArrival(title: String, text: String, bigText: String): Boolean {
        val full = "$title $text $bigText".lowercase()
        return Regex("""\b(arrived\s+at|you\s+have\s+arrived|you've\s+arrived|destination\s+reached|reached\s+your\s+destination|destination\s+is\s+on\s+the|destination\s+on\s+the)\b""").containsMatchIn(full) ||
               (Regex("""\barrived\b""").containsMatchIn(full) && !Regex("""\b(turn|onto|in\s+\d+)\b""").containsMatchIn(full))
    }

    fun parseNavigationComponents(
        title: String,
        text: String,
        subText: String,
        bigText: String,
        infoText: String = "",
        summaryText: String = ""
    ): NavParsedComponents {
        fun normWs(s: String) = s.replace('\u00A0', ' ').replace('\u202F', ' ').trim()
        val nTitle = normWs(title)
        val nText = normWs(text)
        val nSubText = normWs(subText)
        val nBigText = normWs(bigText)
        val nInfoText = normWs(infoText)
        val nSummaryText = normWs(summaryText)

        val distanceRegex = Regex("""(?i)\b(\d+(?:\.\d+)?\s*(?:km|m|mi|ft))\b""")
        val nowRegex = Regex("""(?i)\bnow\b""")
        val isNow = nowRegex.containsMatchIn(nTitle) || nowRegex.containsMatchIn(nText)

        val distInTitle = distanceRegex.find(nTitle)?.value?.trim()
        val isTitleNow = nowRegex.containsMatchIn(nTitle) && !Regex("""(?i)\b(turn|onto|keep|head|toward|exit)\b""").containsMatchIn(nTitle)
        val isTitleDistLead = (distInTitle != null || isTitleNow) && !Regex("""(?i)\b(turn|onto|keep|head|toward|exit)\b""").containsMatchIn(nTitle)

        var distance = ""
        var instruction = ""
        var road = ""

        val isTowardsLead = Regex("""(?i)^\s*(?:proceed\s+)?towards?\s+(.+)""").find(nTitle)
        val maneuverRegex = Regex("""(?i)\b(turn|take|keep|stay|use\s+(?:the\s+)?(?:left|right)|head|exit|ramp|merge|u-?turn|make a u|roundabout|rotary|traffic circle|slight|bear|sharp|hard|continue|proceed|straight|fork)\b""")
        val hasTurnVerbInTitle = maneuverRegex.containsMatchIn(nTitle)
        val hasTurnVerbInText = maneuverRegex.containsMatchIn(nText)
        val hasTurnVerbInBigText = maneuverRegex.containsMatchIn(nBigText)

        if (isNow) {
            distance = "Now"
            instruction = when {
                !isTitleDistLead && hasTurnVerbInTitle -> nTitle
                hasTurnVerbInText -> nText
                hasTurnVerbInBigText -> nBigText
                else -> if (isTitleDistLead) nText.ifBlank { nBigText } else nTitle.ifBlank { nText }
            }
            if (isTitleDistLead && !hasTurnVerbInText && hasTurnVerbInBigText && nText.isNotBlank()) {
                road = nText
            }
        } else if (isTitleDistLead) {
            // Format A: Title is distance lead (e.g. "350 m"), Text or BigText is "Turn right onto Anna Salai"
            distance = distInTitle ?: ""
            instruction = when {
                hasTurnVerbInText -> nText
                hasTurnVerbInBigText -> nBigText
                else -> nText.ifBlank { nBigText }
            }
            if (!hasTurnVerbInText && hasTurnVerbInBigText && nText.isNotBlank()) {
                road = nText
            }
        } else if (isTowardsLead != null && !hasTurnVerbInTitle) {
            // Format S: Straight road continuation lead without turn maneuver (e.g. "towards Salt Office Rd")
            val inDistRegex = Regex("""(?i)\bIn\s+(\d+(?:\.\d+)?\s*(?:km|m|mi|ft))\b""")
            val inMatch = inDistRegex.find(nText)
            distance = inMatch?.groupValues?.get(1)?.trim() ?: ""
            instruction = "Continue"
            road = isTowardsLead.groupValues[1].trim()
        } else if (!hasTurnVerbInTitle && (hasTurnVerbInText || hasTurnVerbInBigText)) {
            // Format C: Road name in Title (e.g. "Anna Salai"), Maneuver in Text/Body
            val sourceText = if (hasTurnVerbInText) nText else nBigText
            val parts = sourceText.split(Regex("""[•·]"""))
            val maneuverPart = parts.firstOrNull { maneuverRegex.containsMatchIn(it) }?.trim() ?: sourceText
            instruction = maneuverPart
            if (nTitle.isNotBlank()) {
                road = nTitle
            }

            val inDistRegex = Regex("""(?i)\bIn\s+(\d+(?:\.\d+)?\s*(?:km|m|mi|ft))\b""")
            val inMatch = inDistRegex.find(sourceText)
            if (inMatch != null) {
                distance = inMatch.groupValues[1].trim()
            } else {
                for (part in parts) {
                    val pTrim = part.trim()
                    if (pTrim == maneuverPart) continue
                    val distMatch = distanceRegex.find(pTrim)?.value?.trim()
                    if (distMatch != null && !pTrim.contains("min", true) && !pTrim.contains("hr", true) && !pTrim.contains("hour", true)) {
                        val partIndex = parts.indexOf(part)
                        val priorParts = parts.take(partIndex)
                        val isAfterDuration = priorParts.any { it.contains("min", true) || it.contains("hr", true) || it.contains("hour", true) }
                        val remainingParts = parts.drop(partIndex + 1)
                        val hasSubsequentDist = remainingParts.any { distanceRegex.containsMatchIn(it) }
                        if (!isAfterDuration && (hasSubsequentDist || pTrim.startsWith(distMatch))) {
                            distance = distMatch
                            break
                        }
                    }
                }
            }
        } else {
            // Format B: Title is instruction e.g. "Turn right onto Anna Salai", Text is "In 350 m • 18 min • 7.4 km"
            val inDistRegex = Regex("""(?i)\bIn\s+(\d+(?:\.\d+)?\s*(?:km|m|mi|ft))\b""")
            val inMatch = inDistRegex.find(nText)
            if (inMatch != null) {
                distance = inMatch.groupValues[1].trim()
            } else {
                val firstPart = nText.split(Regex("""[•·]""")).firstOrNull()?.trim() ?: ""
                val firstPartDist = distanceRegex.find(firstPart)?.value?.trim()
                if (firstPartDist != null && !firstPart.contains("min", true) && !firstPart.contains("hr", true) && !firstPart.contains("hour", true)) {
                    distance = firstPartDist
                } else {
                    distance = ""
                }
            }
            if (!hasTurnVerbInTitle && !hasTurnVerbInText && !hasTurnVerbInBigText) {
                instruction = ""
                if (nTitle.isNotBlank()) road = nTitle
            } else {
                instruction = nTitle.ifBlank { nText }
            }
        }

        // Road extraction: search for 'onto', 'toward', or 'on' across each source field separately
        if (road.isBlank()) {
            val ontoRegex = Regex("""(?i)(?:onto|towards|toward|on)\s+([^,•·\n]+)""")
            for (source in listOf(nTitle, nText, nBigText)) {
                if (source.isBlank()) continue
                val match = ontoRegex.find(source)
                if (match != null) {
                    val candidate = match.groupValues[1].trim()
                    val cleaned = candidate.split(Regex("""(?i)\s+(?:toward|towards)\s+""")).first().trim()
                    road = cleaned
                    break
                }
            }

            if (road.isBlank()) {
                if (nSubText.isNotBlank() && !nSubText.contains("min", true) && !nSubText.contains("km", true)) {
                    road = nSubText.split(Regex("""[•·]""")).first().trim()
                } else if (nText.contains("•") || nText.contains("·")) {
                    val parts = nText.split(Regex("""[•·]"""))
                    for (p in parts) {
                        val trimmed = p.trim()
                        if (!trimmed.contains("min", true) && !trimmed.contains("km", true) && !trimmed.contains("m", true) && trimmed.isNotBlank()) {
                            road = trimmed
                            break
                        }
                    }
                }
            }
        }

        val isTitleInstruction = maneuverRegex.containsMatchIn(nTitle)
        if (road.isBlank() && !isTitleDistLead && !isTitleInstruction && nTitle.isNotBlank()) {
            road = nTitle
        } else if (road.isBlank() && nText.isNotBlank() && !isTitleDistLead && !hasTurnVerbInText) {
            road = nText
        }

        // Never let an ETA, duration, or distance token become the road name
        val durationRegex = Regex("""(?i)\b(\d+\s*(?:hours?|hrs?|hr|h|minutes?|mins?|min))\b""")
        val isRoadPart = Regex("""(?i)\b(rd|road|street|st|ave|avenue|hwy|highway|lane|bypass)\b""").containsMatchIn(road)
        if (!isRoadPart && (distanceRegex.containsMatchIn(road) || durationRegex.containsMatchIn(road) || road.equals("now", true))) {
            road = ""
        }

        // Simplify instruction for TFT TURN_INFO (max 16 chars)
        val simplifiedInstruction = simplifyInstruction(instruction)

        // Parse Destination ETA and Remaining Distance
        val (destEta, destDistance) = parseDestinationDetails(nTitle, nText, nSubText, nBigText, distance, nInfoText, nSummaryText)

        return NavParsedComponents(
            distance = distance.take(8).trim(),
            instruction = simplifiedInstruction.take(16).trim(),
            road = road.take(32).trim(),
            destinationEta = destEta.take(24).trim(),
            destinationDistance = destDistance.take(24).trim()
        )
    }

    /**
     * Extracts destination ETA and remaining distance from Google Maps notification fields.
     */
    fun parseDestinationDetails(
        title: String,
        text: String,
        subText: String,
        bigText: String,
        nextTurnDistance: String,
        infoText: String = "",
        summaryText: String = ""
    ): Pair<String, String> {
        fun normWs(s: String) = s.replace('\u00A0', ' ').replace('\u202F', ' ').trim()
        val timeRegex = Regex("""(?i)\b(\d{1,2}:\d{2}\s*(?:AM|PM|am|pm)?)\b""")
        val durationRegex = Regex("""(?i)\b(\d+\s*(?:hours?|hrs?|hr|h)\s*\d+\s*(?:minutes?|mins?|min|m)|\d+\s*(?:hours?|hrs?|hr|h)|\d+\s*(?:minutes?|mins?|min))\b""")
        val distanceRegex = Regex("""(?i)\b(\d+(?:\.\d+)?\s*(?:km|mi|m|ft))\b""")

        var eta = ""
        var remainingDistance = ""

        val nSub = normWs(subText)
        val nSummary = normWs(summaryText)
        val nInfo = normWs(infoText)
        val nText = normWs(text)
        val nBig = normWs(bigText)
        val nTitle = normWs(title)

        // Prioritize route-summary fields first (subText, summaryText, infoText), then text/bigText/title
        val candidates = listOf(nSub, nSummary, nInfo, nText, nBig, nTitle)

        for (idx in candidates.indices) {
            val candidate = candidates[idx]
            if (candidate.isBlank()) continue
            val isSummaryField = idx <= 2

            // 1. Check for specific arrival time (e.g., "5:42 PM" or "10:45 pm")
            if (eta.isBlank()) {
                val timeMatch = timeRegex.find(candidate)
                if (timeMatch != null) {
                    eta = timeMatch.value.trim()
                }
            }

            // 2. Check for remaining duration (e.g., "2 hr", "1h 20m", "45 min") if arrival time not found
            if (eta.isBlank()) {
                val durationMatch = durationRegex.find(candidate)
                if (durationMatch != null) {
                    eta = durationMatch.value.trim()
                }
            }

            // 3. Search for destination remaining distance after masking time/duration spans
            if (remainingDistance.isBlank()) {
                val hasEtaOrDuration = timeRegex.containsMatchIn(candidate) || durationRegex.containsMatchIn(candidate)
                var masked = timeRegex.replace(candidate) { " ".repeat(it.value.length) }
                masked = durationRegex.replace(masked) { " ".repeat(it.value.length) }

                for (m in distanceRegex.findAll(masked)) {
                    val d = m.value.trim()
                    val prefix = masked.substring(0, m.range.first)
                    val isExplicitInNextTurn = Regex("""(?i)\bin\s+$""").containsMatchIn(prefix)
                    val isTitleLeadNextTurn = (idx == 5 && m.range.first == 0 && nextTurnDistance.isNotBlank())
                    val isUntaggedNextTurnMatch = !isSummaryField && !hasEtaOrDuration &&
                        nextTurnDistance.isNotBlank() && d.equals(nextTurnDistance, ignoreCase = true)
                    val isNextTurn = isExplicitInNextTurn || isTitleLeadNextTurn || isUntaggedNextTurnMatch

                    // Check if token is part of a road name (e.g. "100 Feet Rd")
                    val trailing = masked.substring(m.range.last + 1)
                    val isPartOfRoad = Regex("""(?i)^\s*(?:rd|road|street|st|ave|avenue|hwy|highway|lane|bypass)\b""").containsMatchIn(trailing)

                    if (!isNextTurn && !isPartOfRoad) {
                        remainingDistance = d
                        break
                    }
                }
            }

            if (eta.isNotBlank() && remainingDistance.isNotBlank()) break
        }

        return eta to remainingDistance
    }

    private fun simplifyInstruction(raw: String): String {
        if (raw.isBlank()) return ""
        val lower = raw.lowercase().trim()
        return when {
            lower.contains("u-turn") || lower.contains("make a u") || lower.contains("uturn") -> {
                if (lower.contains("left") || lower.contains("counter-clockwise")) "U-Turn Left"
                else "U-Turn Right"
            }
            lower.contains("roundabout") || lower.contains("rotary") -> "Roundabout"
            lower.contains("sharp left") || lower.contains("hard left") -> "Sharp Left"
            lower.contains("sharp right") || lower.contains("hard right") -> "Sharp Right"
            lower.contains("slight left") || lower.contains("bear left") -> "Slight Left"
            lower.contains("slight right") || lower.contains("bear right") -> "Slight Right"
            lower.contains("keep left") || lower.contains("stay left") -> "Keep Left"
            lower.contains("keep right") || lower.contains("stay right") -> "Keep Right"
            lower.contains("turn left") || (lower.contains("left") && lower.contains("turn")) -> "Turn Left"
            lower.contains("turn right") || (lower.contains("right") && lower.contains("turn")) -> "Turn Right"
            lower.contains("arrived") || lower.contains("destination") -> "Arrived"
            lower.contains("straight") || lower.contains("continue") || lower.contains("head ") ||
                lower.startsWith("towards") || lower.startsWith("toward") || lower.contains("proceed") -> "Continue"
            raw.length <= 16 -> raw
            else -> raw.take(16).trim()
        }
    }

    private fun turnIconToDirectionToken(icon: BccuProtocol.TurnIcon): String = when (icon) {
        BccuProtocol.TurnIcon.GO_STRAIGHT -> "straight"
        BccuProtocol.TurnIcon.QUITE_LEFT -> "left"
        BccuProtocol.TurnIcon.QUITE_RIGHT -> "right"
        BccuProtocol.TurnIcon.LIGHT_LEFT -> "slightLeft"
        BccuProtocol.TurnIcon.LIGHT_RIGHT -> "slightRight"
        BccuProtocol.TurnIcon.HEAVY_LEFT -> "sharpLeft"
        BccuProtocol.TurnIcon.HEAVY_RIGHT -> "sharpRight"
        BccuProtocol.TurnIcon.KEEP_LEFT, BccuProtocol.TurnIcon.HIGHWAY_KEEP_LEFT,
        BccuProtocol.TurnIcon.ENTER_HIGHWAY_LEFT_LANE, BccuProtocol.TurnIcon.LEAVE_HIGHWAY_LEFT_LANE -> "keepLeft"
        BccuProtocol.TurnIcon.KEEP_RIGHT, BccuProtocol.TurnIcon.HIGHWAY_KEEP_RIGHT,
        BccuProtocol.TurnIcon.ENTER_HIGHWAY_RIGHT_LANE, BccuProtocol.TurnIcon.LEAVE_HIGHWAY_RIGHT_LANE -> "keepRight"
        BccuProtocol.TurnIcon.UTURN_LEFT -> "uTurnLeft"
        BccuProtocol.TurnIcon.UTURN_RIGHT -> "uTurnRight"
        BccuProtocol.TurnIcon.END -> "arrive"
        in BccuProtocol.TurnIcon.RAB_SECT_1_RH..BccuProtocol.TurnIcon.RAB_SECT_16_LH -> "roundabout"
        else -> "unknown"
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        if (sbn == null) return

        if (sbn.packageName == GOOGLE_MAPS_PACKAGE) {
            Log.i(TAG, "Google Maps Navigation Notification removed.")
            lastNotificationPostTime = 0L
            val payload = mapOf(
                "navigationActive" to false,
                "packageName" to sbn.packageName,
                "title" to "",
                "text" to "",
                "subText" to "",
                "bigText" to "",
                "postTime" to sbn.postTime,
                "isOngoing" to false,
                "destinationEta" to "",
                "destinationDistance" to ""
            )
            navigationListener?.invoke(payload)
            KtmMediaSessionManager.clearNavigation()
            KtmBccuBleManager.clearNavigation()
            KtmForegroundService.stop(applicationContext)
        }
    }

    internal fun evaluateActiveNavigationCandidate(
        packageName: String?,
        flags: Int,
        category: String?,
        isOngoing: Boolean,
        postTime: Long,
        title: String,
        text: String,
        subText: String,
        bigText: String,
        infoText: String = "",
        summaryText: String = ""
    ): Map<String, Any?>? {
        if (packageName != GOOGLE_MAPS_PACKAGE) return null
        if ((flags and Notification.FLAG_GROUP_SUMMARY) != 0) return null

        val isNavCategory = category == Notification.CATEGORY_NAVIGATION
        if (!isNavCategory && !isOngoing) return null
        if (title.isBlank() && text.isBlank() && bigText.isBlank()) return null

        val parsed = parseNavigationComponents(title, text, subText, bigText, infoText, summaryText)
        val combinedText = listOf(parsed.instruction, title, text, bigText, subText).filter { it.isNotBlank() }.joinToString(" ")
        val icon = KtmBccuBleManager.parseTurnIcon(combinedText)

        val hasManeuver = icon != BccuProtocol.TurnIcon.UNKNOWN
        val hasNextDist = parsed.distance.isNotBlank()
        val hasDestInfo = parsed.destinationEta.isNotBlank() || parsed.destinationDistance.isNotBlank()

        // Reject ongoing non-navigation Maps notifications (e.g., offline-map downloads, syncing)
        val lowerCombined = "$title $text $bigText".lowercase()
        val isNonNavUtility = Regex("""\b(offline\s+map|downloading|updating\s+map|map\s+download)\b""").containsMatchIn(lowerCombined)
        if (isNonNavUtility && !hasManeuver) return null

        if (!hasManeuver && !hasNextDist && !hasDestInfo) return null

        return mapOf(
            "navigationActive" to true,
            "packageName" to GOOGLE_MAPS_PACKAGE,
            "title" to title,
            "text" to text,
            "subText" to subText,
            "bigText" to bigText,
            "infoText" to infoText,
            "summaryText" to summaryText,
            "postTime" to postTime,
            "isOngoing" to isOngoing,
            "turnDirection" to turnIconToDirectionToken(icon),
            "parsedDistance" to parsed.distance,
            "parsedInstruction" to parsed.instruction,
            "parsedRoad" to parsed.road,
            "destinationEta" to parsed.destinationEta,
            "destinationDistance" to parsed.destinationDistance
        )
    }

    fun extractActiveNavigationPayload(sbn: StatusBarNotification): Map<String, Any?>? {
        if (sbn.packageName != GOOGLE_MAPS_PACKAGE) return null
        val notification = sbn.notification ?: return null
        val base = extractNavigationPayload(sbn) ?: return null
        return evaluateActiveNavigationCandidate(
            packageName = sbn.packageName,
            flags = notification.flags,
            category = notification.category,
            isOngoing = sbn.isOngoing,
            postTime = sbn.postTime,
            title = base["title"] as? String ?: "",
            text = base["text"] as? String ?: "",
            subText = base["subText"] as? String ?: "",
            bigText = base["bigText"] as? String ?: "",
            infoText = base["infoText"] as? String ?: "",
            summaryText = base["summaryText"] as? String ?: ""
        )
    }

    fun extractNavigationPayload(sbn: StatusBarNotification): Map<String, Any?>? {
        val notification = sbn.notification ?: return null
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) {
            return null
        }
        val extras: Bundle = notification.extras ?: return null

        fun norm(cs: CharSequence?) = cs?.toString()?.replace('\u00A0', ' ')?.replace('\u202F', ' ')?.trim() ?: ""

        val title = norm(extras.getCharSequence(Notification.EXTRA_TITLE))
        val text = norm(extras.getCharSequence(Notification.EXTRA_TEXT))
        val subText = norm(extras.getCharSequence(Notification.EXTRA_SUB_TEXT))
        var bigText = norm(extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
        if (bigText.isBlank()) {
            val textLines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            if (textLines != null && textLines.isNotEmpty()) {
                bigText = textLines.mapNotNull { norm(it).takeIf { s -> s.isNotBlank() } }.joinToString(" • ")
            }
        }
        val infoText = norm(extras.getCharSequence(Notification.EXTRA_INFO_TEXT))
        val summaryText = norm(extras.getCharSequence(Notification.EXTRA_SUMMARY_TEXT))
        val ticker = norm(notification.tickerText)

        if (title.isBlank() && text.isBlank() && bigText.isBlank() && ticker.isBlank()) {
            return null
        }

        return mapOf(
            "navigationActive" to true,
            "packageName" to sbn.packageName,
            "title" to if (title.isNotBlank()) title else ticker,
            "text" to text,
            "subText" to subText,
            "bigText" to bigText,
            "infoText" to infoText,
            "summaryText" to summaryText,
            "postTime" to sbn.postTime,
            "isOngoing" to sbn.isOngoing
        )
    }

    override fun onDestroy() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (e: Exception) {
            // Ignored
        }
        super.onDestroy()
    }
}

