package com.readytonavigate.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.util.Locale
import kotlin.math.roundToInt

data class NavStep(
    val lat: Double,
    val lng: Double,
    val instruction: String,
    val road: String,
    val direction: String,
    val distanceMeters: Double
)

class KtmForegroundService : Service() {

    companion object {
        private const val TAG = "KtmForegroundService"
        const val CHANNEL_ID = "ktm_vibe_nav_channel"
        const val NOTIFICATION_ID = 1601

        const val ACTION_START_OR_UPDATE = "com.readytonavigate.app.action.START_OR_UPDATE"
        const val ACTION_STOP = "com.readytonavigate.app.action.STOP"
        const val ACTION_STOP_BLUETOOTH = "com.readytonavigate.app.action.STOP_BLUETOOTH"
        const val ACTION_START_NAVIGATION = "com.readytonavigate.app.action.START_NAVIGATION"
        const val ACTION_STOP_NAVIGATION = "com.readytonavigate.app.action.STOP_NAVIGATION"
        const val ACTION_START_GPS_TRACKING = "com.readytonavigate.app.action.START_GPS_TRACKING"
        const val ACTION_STOP_GPS_TRACKING = "com.readytonavigate.app.action.STOP_GPS_TRACKING"
        const val ACTION_ENTER_STANDBY = "com.readytonavigate.app.action.ENTER_STANDBY"

        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_TEXT = "extra_text"
        const val EXTRA_DESTINATION = "extra_destination"
        const val EXTRA_DISTANCE = "extra_distance"
        const val EXTRA_ETA = "extra_eta"
        const val EXTRA_SESSION_ID = "extra_session_id"

        internal const val BG_NAV_PREFS_NAME = "ktm_bg_nav_prefs"
        internal const val BG_NAV_SESSION_JSON_KEY = "active_nav_session_json"
        internal const val BG_NAV_TOMBSTONE_SESSION_ID_KEY = "invalidated_session_id"
        private const val BCCU_PREFS_NAME = "ktm_bccu_prefs"
        private const val BCCU_PREF_EXPLICIT_DISCONNECT = "explicit_ble_disconnect"
        internal const val MAX_SESSION_AGE_MS = 8 * 60 * 60 * 1000L
        internal const val MAX_UPDATE_AGE_MS = 2 * 60 * 60 * 1000L

        @Volatile
        internal var clockMillisProvider: () -> Long = { System.currentTimeMillis() }

        internal var navPrefsOverrideForTesting: SharedPreferences? = null
        internal var bccuPrefsOverrideForTesting: SharedPreferences? = null
        internal var locationPermissionOverrideForTesting: Boolean? = null
        internal var sdkIntOverrideForTesting: Int? = null
        internal var startForegroundOverrideForTesting: ((Int, Notification?, Int) -> Unit)? = null

        private val invalidatedSessionIds = HashSet<Long>()
        @Volatile
        internal var lastPersistSucceeded: Boolean = true
            private set
        @Volatile
        internal var lastClearSucceeded: Boolean = true
            private set

        var isRunning = false
            private set

        @Volatile
        var isNavigationActive = false
            private set

        @Volatile
        var activeDestination = ""
            private set

        @Volatile
        var activeDestLat: Double = 0.0
            private set

        @Volatile
        var activeDestLng: Double = 0.0
            private set

        @Volatile
        var activeSteps: List<NavStep> = emptyList()
            private set

        @Volatile
        var currentStepIdx: Int = 0
            private set

        @Volatile
        var activeSessionId: Long = 0L
            private set

        @Volatile
        var activeDestinationAddress: String = ""
            private set

        @Volatile
        var activeInitialDistance: String = ""
            private set

        @Volatile
        var activeInitialEta: String = ""
            private set

        @Volatile
        var activeStartedAtMs: Long = 0L
            private set

        @Volatile
        var activeUpdatedAtMs: Long = 0L
            private set

        internal fun resetForTesting() {
            isRunning = false
            isNavigationActive = false
            activeDestination = ""
            activeDestinationAddress = ""
            activeDestLat = 0.0
            activeDestLng = 0.0
            activeSteps = emptyList()
            currentStepIdx = 0
            activeSessionId = 0L
            activeInitialDistance = ""
            activeInitialEta = ""
            activeStartedAtMs = 0L
            activeUpdatedAtMs = 0L
            clockMillisProvider = { System.currentTimeMillis() }
            navPrefsOverrideForTesting = null
            bccuPrefsOverrideForTesting = null
            locationPermissionOverrideForTesting = null
            sdkIntOverrideForTesting = null
            startForegroundOverrideForTesting = null
            synchronized(invalidatedSessionIds) {
                invalidatedSessionIds.clear()
            }
            lastPersistSucceeded = true
            lastClearSucceeded = true
        }

        private fun getNavPrefs(context: Context?): SharedPreferences? =
            navPrefsOverrideForTesting ?: context?.getSharedPreferences(BG_NAV_PREFS_NAME, Context.MODE_PRIVATE)

        private fun getBccuPrefs(context: Context?): SharedPreferences? =
            bccuPrefsOverrideForTesting ?: context?.getSharedPreferences(BCCU_PREFS_NAME, Context.MODE_PRIVATE)

        internal fun isExplicitBleDisconnectActive(context: Context?): Boolean {
            return try {
                getBccuPrefs(context)?.getBoolean(BCCU_PREF_EXPLICIT_DISCONNECT, false) ?: false
            } catch (e: Exception) {
                Log.w(TAG, "Unable to read explicit BLE disconnect flag: ${e.message}")
                false
            }
        }

        internal fun isValidCoordinate(lat: Double, lng: Double): Boolean {
            if (!lat.isFinite() || !lng.isFinite()) return false
            if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) return false
            if (lat == 0.0 && lng == 0.0) return false
            return true
        }

        private fun escapeJson(value: String): String {
            val sb = StringBuilder(value.length + 8)
            for (ch in value) {
                when (ch) {
                    '\\' -> sb.append("\\\\")
                    '"' -> sb.append("\\\"")
                    '\b' -> sb.append("\\b")
                    '\u000C' -> sb.append("\\f")
                    '\n' -> sb.append("\\n")
                    '\r' -> sb.append("\\r")
                    '\t' -> sb.append("\\t")
                    else -> {
                        if (ch.code < 0x20) {
                            sb.append(String.format(Locale.US, "\\u%04x", ch.code))
                        } else {
                            sb.append(ch)
                        }
                    }
                }
            }
            return sb.toString()
        }

        internal fun serializeActiveSessionToJson(): String {
            if (!isValidCoordinate(activeDestLat, activeDestLng)) {
                throw IllegalStateException("Cannot serialize non-finite or invalid destination coordinates")
            }
            for (s in activeSteps) {
                if (!isValidCoordinate(s.lat, s.lng) || !s.distanceMeters.isFinite() || s.distanceMeters < 0.0) {
                    throw IllegalStateException("Cannot serialize invalid or non-finite NavStep")
                }
            }
            val sb = StringBuilder(512)
            sb.append('{')
            sb.append("\"nav_active\":").append(isNavigationActive).append(',')
            sb.append("\"session_id\":").append(activeSessionId).append(',')
            sb.append("\"destination\":\"").append(escapeJson(activeDestination)).append("\",")
            sb.append("\"destination_address\":\"").append(escapeJson(activeDestinationAddress)).append("\",")
            sb.append("\"dest_lat\":").append(activeDestLat).append(',')
            sb.append("\"dest_lng\":").append(activeDestLng).append(',')
            sb.append("\"current_step_idx\":").append(currentStepIdx).append(',')
            sb.append("\"started_at_ms\":").append(activeStartedAtMs).append(',')
            sb.append("\"updated_at_ms\":").append(activeUpdatedAtMs).append(',')
            sb.append("\"initial_distance\":\"").append(escapeJson(activeInitialDistance)).append("\",")
            sb.append("\"initial_eta\":\"").append(escapeJson(activeInitialEta)).append("\",")
            sb.append("\"steps\":[")
            for (i in activeSteps.indices) {
                if (i > 0) sb.append(',')
                val s = activeSteps[i]
                sb.append('{')
                sb.append("\"lat\":").append(s.lat).append(',')
                sb.append("\"lng\":").append(s.lng).append(',')
                sb.append("\"instruction\":\"").append(escapeJson(s.instruction)).append("\",")
                sb.append("\"road\":\"").append(escapeJson(s.road)).append("\",")
                sb.append("\"direction\":\"").append(escapeJson(s.direction)).append("\",")
                sb.append("\"distanceMeters\":").append(s.distanceMeters)
                sb.append('}')
            }
            sb.append("]}")
            return sb.toString()
        }

        private class MiniJsonParser(private val src: String) {
            private var pos = 0

            fun parseRootValue(): Any? {
                val value = parseValue()
                skipWs()
                if (pos != src.length) {
                    throw IllegalArgumentException("Trailing characters after JSON at $pos")
                }
                return value
            }

            fun parseValue(): Any? {
                skipWs()
                if (pos >= src.length) throw IllegalArgumentException("Unexpected end of JSON")
                return when (val ch = src[pos]) {
                    '{' -> parseObject()
                    '[' -> parseArray()
                    '"' -> parseString()
                    't', 'f' -> parseBoolean()
                    'n' -> parseNull()
                    '-', in '0'..'9' -> parseNumber()
                    else -> throw IllegalArgumentException("Unexpected char '$ch' at $pos")
                }
            }

            private fun skipWs() {
                while (pos < src.length && src[pos].isWhitespace()) pos++
            }

            private fun parseObject(): Map<String, Any?> {
                pos++ // '{'
                skipWs()
                val map = LinkedHashMap<String, Any?>()
                if (pos < src.length && src[pos] == '}') {
                    pos++
                    return map
                }
                while (true) {
                    skipWs()
                    if (pos >= src.length || src[pos] != '"') throw IllegalArgumentException("Expected key at $pos")
                    val key = parseString()
                    skipWs()
                    if (pos >= src.length || src[pos] != ':') throw IllegalArgumentException("Expected ':' at $pos")
                    pos++
                    val value = parseValue()
                    map[key] = value
                    skipWs()
                    if (pos >= src.length) throw IllegalArgumentException("Unterminated object")
                    when (src[pos]) {
                        ',' -> pos++
                        '}' -> {
                            pos++
                            return map
                        }
                        else -> throw IllegalArgumentException("Expected ',' or '}' at $pos")
                    }
                }
            }

            private fun parseArray(): List<Any?> {
                pos++ // '['
                skipWs()
                val list = ArrayList<Any?>()
                if (pos < src.length && src[pos] == ']') {
                    pos++
                    return list
                }
                while (true) {
                    list.add(parseValue())
                    skipWs()
                    if (pos >= src.length) throw IllegalArgumentException("Unterminated array")
                    when (src[pos]) {
                        ',' -> pos++
                        ']' -> {
                            pos++
                            return list
                        }
                        else -> throw IllegalArgumentException("Expected ',' or ']' at $pos")
                    }
                }
            }

            private fun parseString(): String {
                pos++ // '"'
                val sb = StringBuilder()
                while (pos < src.length) {
                    val ch = src[pos++]
                    if (ch == '"') return sb.toString()
                    if (ch == '\\') {
                        if (pos >= src.length) throw IllegalArgumentException("Unterminated escape")
                        when (val esc = src[pos++]) {
                            '"', '\\', '/' -> sb.append(esc)
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'u' -> {
                                if (pos + 4 > src.length) {
                                    throw IllegalArgumentException("Truncated unicode escape at $pos")
                                }
                                val hex = src.substring(pos, pos + 4)
                                sb.append(hex.toInt(16).toChar())
                                pos += 4
                            }
                            else -> sb.append(esc)
                        }
                    } else {
                        sb.append(ch)
                    }
                }
                throw IllegalArgumentException("Unterminated string")
            }

            private fun parseBoolean(): Boolean {
                return if (src.startsWith("true", pos)) {
                    pos += 4
                    true
                } else if (src.startsWith("false", pos)) {
                    pos += 5
                    false
                } else {
                    throw IllegalArgumentException("Invalid boolean at $pos")
                }
            }

            private fun parseNull(): Any? {
                if (src.startsWith("null", pos)) {
                    pos += 4
                    return null
                }
                throw IllegalArgumentException("Invalid null at $pos")
            }

            private fun parseNumber(): Number {
                val start = pos
                while (pos < src.length && src[pos] in "0123456789+-.eE") pos++
                val token = src.substring(start, pos)
                if (token.isEmpty() || token == "-" || token.startsWith("+")) {
                    throw IllegalArgumentException("Invalid number '$token' at $start")
                }
                return if (token.contains('.') || token.contains('e') || token.contains('E')) {
                    val d = token.toDouble()
                    if (!d.isFinite()) throw IllegalArgumentException("Non-finite number '$token'")
                    d
                } else {
                    token.toLong()
                }
            }
        }

        internal fun persistActiveNavigationSession(context: Context?): Boolean {
            return try {
                val prefs = getNavPrefs(context) ?: run {
                    lastPersistSucceeded = false
                    return false
                }
                val json = serializeActiveSessionToJson()
                var ok = false
                for (attempt in 1..2) {
                    ok = prefs.edit()
                        .putString(BG_NAV_SESSION_JSON_KEY, json)
                        .remove(BG_NAV_TOMBSTONE_SESSION_ID_KEY)
                        .commit()
                    if (ok) break
                }
                lastPersistSucceeded = ok
                if (!ok) {
                    Log.e(TAG, "Failed to commit active navigation session to $BG_NAV_PREFS_NAME after bounded retry")
                }
                ok
            } catch (e: Exception) {
                lastPersistSucceeded = false
                Log.e(TAG, "Error persisting active navigation session: ${e.message}")
                false
            }
        }

        internal fun clearPersistedNavigationSession(context: Context?, sessionIdHint: Long = activeSessionId): Boolean {
            if (sessionIdHint > 0L) {
                synchronized(invalidatedSessionIds) {
                    invalidatedSessionIds.add(sessionIdHint)
                }
            }
            return try {
                val prefs = getNavPrefs(context) ?: run {
                    lastClearSucceeded = false
                    return false
                }
                var ok = false
                for (attempt in 1..2) {
                    val editor = prefs.edit().remove(BG_NAV_SESSION_JSON_KEY)
                    if (sessionIdHint > 0L) {
                        editor.putLong(BG_NAV_TOMBSTONE_SESSION_ID_KEY, sessionIdHint)
                    }
                    ok = editor.commit()
                    if (ok) break
                }
                if (!ok) {
                    // Defensive overwrite attempt if remove() failed
                    ok = prefs.edit().putString(BG_NAV_SESSION_JSON_KEY, "").commit()
                }
                lastClearSucceeded = ok
                if (!ok) {
                    Log.e(TAG, "CRITICAL: Durable cleanup of $BG_NAV_PREFS_NAME failed; stale session may remain on disk.")
                }
                ok
            } catch (e: Exception) {
                lastClearSucceeded = false
                Log.e(TAG, "Error clearing persisted navigation session: ${e.message}")
                false
            }
        }

        internal fun clearRuntimeNavigationState() {
            isNavigationActive = false
            activeDestination = ""
            activeDestinationAddress = ""
            activeDestLat = 0.0
            activeDestLng = 0.0
            activeSteps = emptyList()
            currentStepIdx = 0
            activeSessionId = 0L
            activeInitialDistance = ""
            activeInitialEta = ""
            activeStartedAtMs = 0L
            activeUpdatedAtMs = 0L
        }

        internal fun restorePersistedNavigationSession(context: Context?): Boolean {
            val prefs = try {
                getNavPrefs(context)
            } catch (e: Exception) {
                Log.e(TAG, "Error opening persisted navigation preferences: ${e.message}")
                return false
            } ?: return false

            val rawJson = try {
                prefs.getString(BG_NAV_SESSION_JSON_KEY, null)
            } catch (e: Exception) {
                Log.e(TAG, "Error reading persisted navigation session: ${e.message}")
                return false
            }
            if (rawJson.isNullOrBlank()) return false

            return try {
                @Suppress("UNCHECKED_CAST")
                val obj = MiniJsonParser(rawJson).parseRootValue() as? Map<String, Any?> ?: run {
                    clearPersistedNavigationSession(context)
                    return false
                }
                if (obj["nav_active"] != true) return false

                val sessionId = (obj["session_id"] as? Number)?.toLong() ?: 0L
                val tombstonedId = try {
                    prefs.getLong(BG_NAV_TOMBSTONE_SESSION_ID_KEY, -1L)
                } catch (_: Exception) {
                    -1L
                }
                val isInvalidatedInMemory = synchronized(invalidatedSessionIds) {
                    sessionId > 0L && invalidatedSessionIds.contains(sessionId)
                }
                if (sessionId > 0L && (isInvalidatedInMemory || tombstonedId == sessionId)) {
                    Log.w(TAG, "Rejected persisted nav session $sessionId: invalidated/tombstoned.")
                    clearPersistedNavigationSession(context, sessionId)
                    return false
                }
                val dest = (obj["destination"] as? String)?.trim() ?: ""
                val destAddr = (obj["destination_address"] as? String)?.trim() ?: ""
                val destLat = (obj["dest_lat"] as? Number)?.toDouble() ?: Double.NaN
                val destLng = (obj["dest_lng"] as? Number)?.toDouble() ?: Double.NaN
                val stepIdx = (obj["current_step_idx"] as? Number)?.toInt() ?: -1
                val startedAt = (obj["started_at_ms"] as? Number)?.toLong() ?: 0L
                val updatedAt = (obj["updated_at_ms"] as? Number)?.toLong() ?: 0L
                val initDist = (obj["initial_distance"] as? String) ?: ""
                val initEta = (obj["initial_eta"] as? String) ?: ""

                if (dest.isEmpty() || !isValidCoordinate(destLat, destLng)) {
                    Log.w(TAG, "Rejected persisted nav session: invalid destination or coordinates.")
                    clearPersistedNavigationSession(context)
                    return false
                }

                val nowMs = clockMillisProvider()
                val sessionAge = nowMs - startedAt
                val updateAge = nowMs - updatedAt
                if (startedAt <= 0L || updatedAt <= 0L ||
                    sessionAge < 0L || sessionAge > MAX_SESSION_AGE_MS ||
                    updateAge < 0L || updateAge > MAX_UPDATE_AGE_MS
                ) {
                    Log.w(TAG, "Rejected persisted nav session: expired (sessionAge=${sessionAge}ms, updateAge=${updateAge}ms).")
                    clearPersistedNavigationSession(context)
                    return false
                }

                @Suppress("UNCHECKED_CAST")
                val stepsList = obj["steps"] as? List<Any?>
                if (stepsList == null || stepsList.isEmpty()) {
                    Log.w(TAG, "Rejected persisted nav session: missing or empty steps.")
                    clearPersistedNavigationSession(context)
                    return false
                }

                val parsedSteps = ArrayList<NavStep>(stepsList.size)
                for (i in stepsList.indices) {
                    @Suppress("UNCHECKED_CAST")
                    val s = stepsList[i] as? Map<String, Any?> ?: run {
                        clearPersistedNavigationSession(context)
                        return false
                    }
                    val sLat = (s["lat"] as? Number)?.toDouble() ?: Double.NaN
                    val sLng = (s["lng"] as? Number)?.toDouble() ?: Double.NaN
                    val distNum = s["distanceMeters"] as? Number
                    val instr = s["instruction"] as? String
                    val road = s["road"] as? String
                    val dir = s["direction"] as? String
                    if (distNum == null || instr == null || road == null || dir == null) {
                        Log.w(TAG, "Rejected persisted nav session: incomplete step fields at index $i.")
                        clearPersistedNavigationSession(context, sessionId)
                        return false
                    }
                    val distM = distNum.toDouble()
                    if (!isValidCoordinate(sLat, sLng) || !distM.isFinite() || distM < 0.0) {
                        Log.w(TAG, "Rejected persisted nav session: invalid step at index $i.")
                        clearPersistedNavigationSession(context, sessionId)
                        return false
                    }
                    parsedSteps.add(
                        NavStep(
                            lat = sLat,
                            lng = sLng,
                            instruction = instr,
                            road = road,
                            direction = dir,
                            distanceMeters = distM
                        )
                    )
                }

                if (stepIdx < 0 || stepIdx >= parsedSteps.size) {
                    Log.w(TAG, "Rejected persisted nav session: current_step_idx=$stepIdx out of bounds (size=${parsedSteps.size}).")
                    clearPersistedNavigationSession(context)
                    return false
                }

                activeSessionId = sessionId
                activeDestination = dest
                activeDestinationAddress = destAddr
                activeDestLat = destLat
                activeDestLng = destLng
                activeSteps = parsedSteps
                currentStepIdx = stepIdx
                activeStartedAtMs = startedAt
                activeUpdatedAtMs = updatedAt
                activeInitialDistance = initDist
                activeInitialEta = initEta
                isNavigationActive = true
                Log.i(TAG, "Restored persisted background navigation session '$dest' (step=$stepIdx/${parsedSteps.size}).")
                true
            } catch (e: Exception) {
                Log.e(TAG, "Corrupt persisted navigation session rejected: ${e.message}")
                clearPersistedNavigationSession(context)
                false
            }
        }

        private var instance: KtmForegroundService? = null

        fun start(context: Context, title: String? = null, text: String? = null) {
            try {
                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_START_OR_UPDATE
                    if (!title.isNullOrBlank()) putExtra(EXTRA_TITLE, title)
                    if (!text.isNullOrBlank()) putExtra(EXTRA_TEXT, text)
                }
                startServiceCompat(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error starting KtmForegroundService: ${e.message}")
            }
        }

        fun startGpsTracking(context: Context) {
            try {
                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_START_GPS_TRACKING
                }
                startServiceCompat(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error starting GPS tracking in service: ${e.message}")
            }
        }

        fun stopGpsTracking(context: Context) {
            if (!isNavigationActive) {
                stop(context)
            }
        }

        fun startNavigationSession(
            context: Context,
            destination: String,
            destLat: Double,
            destLng: Double,
            steps: List<Map<String, Any>>,
            initialDistance: String = "",
            initialEta: String = "",
            destinationAddress: String = ""
        ) {
            try {
                val nowMs = clockMillisProvider()
                activeSessionId = nowMs
                activeDestination = destination.trim()
                activeDestinationAddress = destinationAddress.trim()
                activeDestLat = destLat
                activeDestLng = destLng
                currentStepIdx = 0
                activeStartedAtMs = nowMs
                activeUpdatedAtMs = nowMs
                activeInitialDistance = initialDistance
                activeInitialEta = initialEta
                isNavigationActive = true

                activeSteps = steps.mapNotNull { map ->
                    val lat = (map["lat"] as? Number)?.toDouble() ?: return@mapNotNull null
                    val lng = (map["lng"] as? Number)?.toDouble() ?: return@mapNotNull null
                    val instruction = map["instruction"] as? String ?: ""
                    val road = map["road"] as? String ?: ""
                    val direction = map["direction"] as? String ?: "straight"
                    val distMeters = (map["distanceMeters"] as? Number)?.toDouble() ?: 0.0
                    NavStep(lat, lng, instruction, road, direction, distMeters)
                }

                val persisted = persistActiveNavigationSession(context)
                if (!persisted) {
                    Log.w(TAG, "Navigation session active in memory only; durable persistence commit failed.")
                }

                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_START_NAVIGATION
                    putExtra(EXTRA_DESTINATION, destination)
                    putExtra(EXTRA_DISTANCE, initialDistance)
                    putExtra(EXTRA_ETA, initialEta)
                    putExtra(EXTRA_SESSION_ID, activeSessionId)
                }
                startServiceCompat(context, intent)
                Log.i(TAG, "Started background navigation session for '$destination' (lat=$destLat, lng=$destLng, steps=${activeSteps.size})")
            } catch (e: Exception) {
                Log.e(TAG, "Error starting navigation session: ${e.message}")
            }
        }

        fun stopNavigationSession(context: Context) {
            try {
                val sid = activeSessionId
                clearRuntimeNavigationState()
                val cleared = clearPersistedNavigationSession(context, sid)
                if (!cleared) {
                    Log.e(TAG, "stopNavigationSession: persistent cleanup commit failed for session $sid.")
                }

                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_STOP_NAVIGATION
                }
                startServiceCompat(context, intent)
                Log.i(TAG, "Stopped background navigation session (durableClear=$cleared).")
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping navigation session: ${e.message}")
            }
        }

        fun stop(context: Context) {
            if (!isRunning) return
            try {
                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_STOP
                }
                startServiceCompat(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping service: ${e.message}")
            }
        }

        fun enterStandby(context: Context, title: String? = null, text: String? = null) {
            try {
                val intent = Intent(context, KtmForegroundService::class.java).apply {
                    action = ACTION_ENTER_STANDBY
                    if (!title.isNullOrBlank()) putExtra(EXTRA_TITLE, title)
                    if (!text.isNullOrBlank()) putExtra(EXTRA_TEXT, text)
                }
                startServiceCompat(context, intent)
                Log.i(TAG, "Transitioning KtmForegroundService to low-power standby mode.")
            } catch (e: Exception) {
                Log.e(TAG, "Error transitioning KtmForegroundService to standby: ${e.message}")
            }
        }

        fun calculateDistanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Float {
            val r = 6371000.0 // Earth radius in meters
            val dLat = Math.toRadians(lat2 - lat1)
            val dLon = Math.toRadians(lon2 - lon1)
            val a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
                    Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) *
                    Math.sin(dLon / 2) * Math.sin(dLon / 2)
            val c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
            return (r * c).toFloat()
        }

        fun determineForegroundServiceType(
            isNavOrGps: Boolean,
            hasLocationPermission: Boolean,
            sdkInt: Int = Build.VERSION.SDK_INT
        ): Int {
            return if (sdkInt >= Build.VERSION_CODES.Q) {
                if (isNavOrGps && hasLocationPermission) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                } else {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
                }
            } else {
                0
            }
        }

        private fun startServiceCompat(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
    }

    data class LocationPoint(
        val latitude: Double,
        val longitude: Double,
        val accuracy: Float = 5.0f,
        val speed: Float = 0.0f,
        val time: Long = System.currentTimeMillis(),
        val provider: String? = "gps"
    )

    private var wakeLock: PowerManager.WakeLock? = null
    private var locationManager: LocationManager? = null
    private var locationListener: LocationListener? = null
    private var isLocationUpdatesRegistered: Boolean = false
    private var currentBestPoint: LocationPoint? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    internal fun isLocationUpdatesRegisteredForTesting(): Boolean = isLocationUpdatesRegistered
    internal fun getCurrentBestPointForTesting(): LocationPoint? = currentBestPoint
    internal fun setCurrentBestPointForTesting(point: LocationPoint?) { currentBestPoint = point }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        acquireWakeLock()
        try {
            KtmBccuBleManager.init(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "Error initializing KtmBccuBleManager in service onCreate: ${e.message}")
        }
        try {
            KtmMediaSessionManager.init(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "Error initializing KtmMediaSessionManager in service onCreate: ${e.message}")
        }
        // Do not unconditionally start location updates here; location updates are only activated
        // when navigation or GPS route tracking is explicitly active.
        isRunning = true
        Log.i(TAG, "KtmForegroundService created with WakeLock.")
    }

    private fun safeAppContext(): Context? = try { applicationContext } catch (_: Throwable) { null }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return handleStartCommandInternal(
            intent = intent,
            explicitAction = intent?.action,
            isNullStickyIntent = (intent == null),
            intentSessionId = intent?.getLongExtra(EXTRA_SESSION_ID, 0L) ?: 0L
        )
    }

    internal fun handleStartCommandForTesting(
        action: String?,
        isNullStickyIntent: Boolean = (action == null),
        intentSessionId: Long = 0L
    ): Int = handleStartCommandInternal(
        intent = null,
        explicitAction = action,
        isNullStickyIntent = isNullStickyIntent,
        intentSessionId = intentSessionId
    )

    private fun handleStartCommandInternal(
        intent: Intent?,
        explicitAction: String?,
        isNullStickyIntent: Boolean,
        intentSessionId: Long
    ): Int {
        val safeCtx = safeAppContext()
        var action = explicitAction ?: ACTION_START_OR_UPDATE
        var restoredFromPersistence = false

        if (isNullStickyIntent) {
            if (isExplicitBleDisconnectActive(safeCtx)) {
                Log.i(TAG, "START_STICKY restart suppressed: explicit BLE STOP is active. Clearing stale nav state.")
                clearRuntimeNavigationState()
                clearPersistedNavigationSession(safeCtx)
                stopLocationUpdates()
                releaseWakeLock()
                stopForegroundCompat()
                try {
                    (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.cancel(NOTIFICATION_ID)
                } catch (_: Throwable) {}
                try { stopSelf() } catch (_: Throwable) {}
                isRunning = false
                return START_NOT_STICKY
            }

            if (!isNavigationActive && restorePersistedNavigationSession(safeCtx)) {
                currentBestPoint = null // Require fresh GPS fix after process death
                restoredFromPersistence = true
                action = ACTION_START_NAVIGATION
            }
        }

        // 1. Immediately fulfill foreground service contract
        val initialTitle = intent?.getStringExtra(EXTRA_TITLE)
            ?: intent?.getStringExtra(EXTRA_DESTINATION)
            ?: (if (restoredFromPersistence && activeDestination.isNotEmpty()) activeDestination else "READY TO NAVIGATE")
        val initialText = intent?.getStringExtra(EXTRA_TEXT)
            ?: intent?.getStringExtra(EXTRA_DISTANCE)
            ?: (if (restoredFromPersistence) "Resuming navigation • Waiting for GPS" else "Navigation active")

        val minimalNotification = try {
            NotificationCompat.Builder(this, CHANNEL_ID)
                .setContentTitle(initialTitle)
                .setContentText(initialText)
                .setSmallIcon(applicationInfo.icon)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
                .setOngoing(true)
                .build()
        } catch (_: Throwable) {
            null
        }

        val isNavOrGps = (action == ACTION_START_NAVIGATION || action == ACTION_START_GPS_TRACKING || isNavigationActive)
        val hasLocationPermission = locationPermissionOverrideForTesting ?: try {
            ContextCompat.checkSelfPermission(
                this,
                android.Manifest.permission.ACCESS_FINE_LOCATION
            ) == PackageManager.PERMISSION_GRANTED
        } catch (e: Exception) {
            false
        }

        val sdkInt = sdkIntOverrideForTesting ?: Build.VERSION.SDK_INT
        val serviceType = determineForegroundServiceType(isNavOrGps, hasLocationPermission, sdkInt)
        val includesLocationType = if (sdkInt >= Build.VERSION_CODES.Q) {
            (serviceType and ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) != 0
        } else {
            hasLocationPermission
        }
        var locationForegroundGranted = false
        var foregroundStarted = false

        try {
            val override = startForegroundOverrideForTesting
            if (override != null) {
                override(NOTIFICATION_ID, minimalNotification, serviceType)
            } else if (minimalNotification != null) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIFICATION_ID, minimalNotification, serviceType)
                } else {
                    startForeground(NOTIFICATION_ID, minimalNotification)
                }
            }
            isRunning = true
            foregroundStarted = true
            locationForegroundGranted = includesLocationType
        } catch (se: SecurityException) {
            Log.e(TAG, "startForeground SecurityException with type $serviceType: ${se.message}", se)
            locationForegroundGranted = false
            if (isNavOrGps) {
                isNavigationActive = false
            }
            try {
                val override = startForegroundOverrideForTesting
                if (override != null) {
                    override(NOTIFICATION_ID, minimalNotification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
                } else if (minimalNotification != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        startForeground(
                            NOTIFICATION_ID,
                            minimalNotification,
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
                        )
                    } else {
                        startForeground(NOTIFICATION_ID, minimalNotification)
                    }
                }
                isRunning = true
                foregroundStarted = true
            } catch (e: Throwable) {
                Log.e(TAG, "Critical: fallback startForeground failed: ${e.message}", e)
                isRunning = false
            }
        } catch (e: Throwable) {
            val isStartNotAllowed = e.javaClass.name == "android.app.ForegroundServiceStartNotAllowedException"
            Log.e(TAG, "Critical: startForeground failed (startNotAllowed=$isStartNotAllowed): ${e.message}", e)
            locationForegroundGranted = false
            if (isNavOrGps) {
                isNavigationActive = false
            }
            isRunning = false
        }

        // 2. Handle specific action
        when (action) {
            ACTION_STOP_BLUETOOTH -> {
                Log.i(TAG, "Received notification STOP action: disconnecting BLE and stopping foreground service.")
                KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
                val sid = activeSessionId
                clearRuntimeNavigationState()
                val cleared = clearPersistedNavigationSession(safeCtx, sid)
                if (!cleared) {
                    Log.e(TAG, "ACTION_STOP_BLUETOOTH: persistent nav cleanup failed for session $sid.")
                }
                stopLocationUpdates()
                releaseWakeLock()
                stopForegroundCompat()
                try {
                    (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.cancel(NOTIFICATION_ID)
                } catch (_: Throwable) {}
                try { stopSelf() } catch (_: Throwable) {}
                isRunning = false
                return START_NOT_STICKY
            }
            ACTION_STOP, ACTION_STOP_NAVIGATION -> {
                Log.i(TAG, "Received stop action: $action")
                val sid = activeSessionId
                clearRuntimeNavigationState()
                val cleared = clearPersistedNavigationSession(safeCtx, sid)
                if (!cleared) {
                    Log.e(TAG, "$action: persistent nav cleanup failed for session $sid.")
                }
                stopLocationUpdates()
                releaseWakeLock()
                stopForegroundCompat()
                try {
                    (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.cancel(NOTIFICATION_ID)
                } catch (_: Throwable) {}
                try { stopSelf() } catch (_: Throwable) {}
                isRunning = false
                return START_NOT_STICKY
            }
            ACTION_START_NAVIGATION -> {
                if (!locationForegroundGranted) {
                    Log.w(TAG, "Location foreground service unavailable (foregroundStarted=$foregroundStarted, hasLocationPermission=$hasLocationPermission); GPS navigation aborted.")
                    val sid = activeSessionId
                    clearRuntimeNavigationState()
                    if (restoredFromPersistence || !foregroundStarted || !hasLocationPermission) {
                        clearPersistedNavigationSession(safeCtx, sid)
                    }
                    stopLocationUpdates()
                    releaseWakeLock()
                    if (!foregroundStarted) {
                        stopForegroundCompat()
                        try { stopSelf() } catch (_: Throwable) {}
                        isRunning = false
                    }
                    return START_NOT_STICKY
                }
                val resolvedSessionId = if (intentSessionId > 0L) intentSessionId else (intent?.getLongExtra(EXTRA_SESSION_ID, 0L) ?: 0L)
                val isDuplicateDelivery = !restoredFromPersistence &&
                    isNavigationActive &&
                    resolvedSessionId > 0L &&
                    resolvedSessionId == activeSessionId &&
                    isLocationUpdatesRegistered &&
                    wakeLock?.isHeld == true
                if (isDuplicateDelivery) {
                    Log.d(TAG, "Ignoring duplicate ACTION_START_NAVIGATION for session $resolvedSessionId")
                    return START_STICKY
                }

                acquireWakeLock()
                startLocationUpdates()
                val dest = activeDestination
                if (restoredFromPersistence) {
                    val step = activeSteps.getOrNull(currentStepIdx)
                    val summaryTitle = dest.ifEmpty { "READY TO NAVIGATE" }
                    val summaryText = if (step != null && step.instruction.isNotBlank()) {
                        "Resumed • ${step.instruction}"
                    } else {
                        "Resuming navigation • Waiting for GPS"
                    }
                    updateNotification(summaryTitle, summaryText)
                    KtmMediaSessionManager.updateNavigation(
                        step?.instruction?.ifBlank { summaryTitle } ?: summaryTitle,
                        step?.road?.ifBlank { summaryTitle } ?: summaryTitle
                    )
                } else {
                    val dist = intent?.getStringExtra(EXTRA_DISTANCE) ?: ""
                    val text = if (dist.isNotBlank()) "Distance: $dist • Turn-by-turn active" else "Turn-by-turn navigation active"
                    updateNotification(dest.ifEmpty { "READY TO NAVIGATE" }, text)
                }
            }
            ACTION_START_GPS_TRACKING -> {
                acquireWakeLock()
                startLocationUpdates()
                updateNotification("READY TO NAVIGATE Tracking Active", "Recording motorcycle GPS route in background")
            }
            ACTION_ENTER_STANDBY -> {
                Log.i(TAG, "Received enter standby action: releasing WakeLock & stopping GPS to conserve battery.")
                stopLocationUpdates()
                releaseWakeLock()
                val title = intent?.getStringExtra(EXTRA_TITLE) ?: "READY TO NAVIGATE • Waiting for Bike"
                val text = intent?.getStringExtra(EXTRA_TEXT) ?: "Ready to connect when motorcycle ignition turns ON"
                updateNotification(title, text)
            }
            else -> {
                if (isNavigationActive) {
                    startLocationUpdates()
                } else {
                    stopLocationUpdates()
                }
                val title = intent?.getStringExtra(EXTRA_TITLE) ?: "READY TO NAVIGATE"
                val text = intent?.getStringExtra(EXTRA_TEXT) ?: "Service running"
                updateNotification(title, text)
            }
        }

        return START_STICKY
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock == null) {
                val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "readytonavigate:nav_bg_wakelock")
                wakeLock?.setReferenceCounted(false)
            }
            if (wakeLock?.isHeld != true) {
                wakeLock?.acquire(8 * 60 * 60 * 1000L) // 8-hour max safety limit
                Log.i(TAG, "Acquired partial WakeLock for background navigation.")
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not acquire WakeLock: ${e.message}")
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
                Log.i(TAG, "Released partial WakeLock.")
            }
        } catch (e: Exception) {
            Log.w(TAG, "Error releasing WakeLock: ${e.message}")
        }
    }

    internal fun isWakeLockHeldForTesting(): Boolean = wakeLock?.isHeld == true
    internal fun acquireWakeLockForTesting() { acquireWakeLock() }
    internal fun releaseWakeLockForTesting() { releaseWakeLock() }

    private fun startLocationUpdates() {
        if (isLocationUpdatesRegistered) return
        if (locationManager == null) {
            locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        }
        val lm = locationManager ?: return

        if (locationListener == null) {
            locationListener = object : LocationListener {
                override fun onLocationChanged(loc: Location) {
                    processIncomingLocation(loc)
                }
                @Deprecated("Deprecated in Java")
                @Suppress("DEPRECATION")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
        }

        val listener = locationListener ?: return
        try {
            // Provide last known location immediately if fresh (skipped when restored session awaits fresh fix)
            if (activeStartedAtMs == 0L || (clockMillisProvider() - activeStartedAtMs) < 5000L) {
                val lastGps = try { lm.getLastKnownLocation(LocationManager.GPS_PROVIDER) } catch (_: Exception) { null }
                val lastNet = try { lm.getLastKnownLocation(LocationManager.NETWORK_PROVIDER) } catch (_: Exception) { null }
                val now = System.currentTimeMillis()
                val best = when {
                    lastGps != null && (now - lastGps.time) < 180_000L -> lastGps
                    lastNet != null && (now - lastNet.time) < 180_000L -> lastNet
                    else -> null
                }
                if (best != null && currentBestPoint == null) {
                    processIncomingLocation(best)
                }
            }

            // Register GPS provider (1-second interval, 1-meter threshold)
            if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 1.0f, listener)
            }
            // Register Network provider (2-second interval, 3-meter threshold as backup)
            if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 2000L, 3.0f, listener)
            }
            isLocationUpdatesRegistered = true
            Log.i(TAG, "Location updates active in KtmForegroundService.")
        } catch (e: SecurityException) {
            Log.w(TAG, "Location permission missing: ${e.message}")
        } catch (e: Exception) {
            Log.e(TAG, "Error requesting location updates: ${e.message}")
        }
    }

    private fun stopLocationUpdates() {
        isLocationUpdatesRegistered = false
        val listener = locationListener ?: return
        try {
            locationManager?.removeUpdates(listener)
            Log.i(TAG, "Location updates stopped in KtmForegroundService.")
        } catch (e: Exception) {
            Log.w(TAG, "Error removing location updates: ${e.message}")
        }
    }

    private fun isBetterLocation(point: LocationPoint, currentBest: LocationPoint?): Boolean {
        if (currentBest == null) return true

        val timeDelta = point.time - currentBest.time
        val isSignificantlyNewer = timeDelta > 60_000L
        val isSignificantlyOlder = timeDelta < -60_000L
        val isNewer = timeDelta > 0

        if (isSignificantlyNewer) return true
        if (isSignificantlyOlder) return false

        val accuracyDelta = (point.accuracy - currentBest.accuracy).toInt()
        val isMoreAccurate = accuracyDelta < 0
        val isSignificantlyLessAccurate = accuracyDelta > 100
        val isFromSameProvider = point.provider == currentBest.provider

        if (point.provider == LocationManager.NETWORK_PROVIDER && currentBest.provider == LocationManager.GPS_PROVIDER) {
            if (timeDelta < 45_000L && currentBest.accuracy < 50.0f) {
                return false
            }
        }

        if (isMoreAccurate) return true
        if (isNewer && accuracyDelta <= 0) return true
        if (isNewer && !isSignificantlyLessAccurate && isFromSameProvider) return true

        return false
    }

    internal fun processIncomingLocation(loc: Location) {
        val point = LocationPoint(
            latitude = loc.latitude,
            longitude = loc.longitude,
            accuracy = loc.accuracy,
            speed = loc.speed,
            time = loc.time,
            provider = loc.provider
        )
        processIncomingPoint(point, loc)
    }

    internal fun processIncomingPoint(point: LocationPoint, rawLocation: Location? = null) {
        val now = System.currentTimeMillis()

        // 1. Timestamp & Coordinate Validation
        if (point.time > now + 30_000L || point.time < now - 180_000L) {
            Log.d(TAG, "Dropped stale GPS coordinate: ${point.time} vs now $now")
            return
        }
        if (point.latitude == 0.0 && point.longitude == 0.0) return
        if (point.latitude.isNaN() || point.longitude.isNaN()) return
        if (point.latitude < -90.0 || point.latitude > 90.0 || point.longitude < -180.0 || point.longitude > 180.0) return

        if (!isBetterLocation(point, currentBestPoint)) {
            Log.d(TAG, "Suppressed erratic location (${point.provider}, acc=${point.accuracy}m)")
            return
        }
        currentBestPoint = point

        // 2. Broadcast to MainActivity for Flutter UI
        if (rawLocation != null) {
            MainActivity.broadcastLocation(rawLocation)
        }

        // 3. Background Navigation Progress & TFT updates when screen is OFF or app is paused
        if (!isNavigationActive) return

        val thisSessionId = activeSessionId
        val destLat = activeDestLat
        val destLng = activeDestLng
        val destName = activeDestination

        val distToDestMeters = if (destLat != 0.0 && destLng != 0.0) {
            calculateDistanceMeters(point.latitude, point.longitude, destLat, destLng)
        } else {
            -1.0f
        }

        // 4. Destination Arrival Detection (<= 35 meters)
        if (distToDestMeters in 0.0f..35.0f) {
            Log.i(TAG, "Destination arrival detected for '$destName' ($distToDestMeters m).")
            val sid = activeSessionId
            clearRuntimeNavigationState()
            val cleared = clearPersistedNavigationSession(safeAppContext(), sid)
            if (!cleared) {
                Log.e(TAG, "Arrival cleanup: persistent session clear failed for session $sid.")
            }

            // Send Arrived to KTM TFT
            KtmBccuBleManager.sendTurn(
                icon = BccuProtocol.TurnIcon.END,
                distanceText = "",
                roadText = destName,
                instructionText = "Arrived",
                destinationEta = "",
                destinationDistance = "",
                seq = System.currentTimeMillis()
            )
            KtmMediaSessionManager.updateNavigation("Arrived at $destName", "Destination Reached")
            updateNotification("Arrived at $destName", "You have reached your destination")

            val arrivalPayload = mapOf(
                "isDestinationArrival" to true,
                "instruction" to "Arrived",
                "turnDirection" to "arrive",
                "distance" to "",
                "destinationDistance" to "",
                "destinationEta" to "",
                "road" to destName
            )
            MainActivity.broadcastNavigationUpdate(arrivalPayload)

            mainHandler.postDelayed({
                if (activeSessionId == thisSessionId && !isNavigationActive) {
                    KtmBccuBleManager.clearNavigation()
                    KtmMediaSessionManager.clearNavigation()
                    stopForegroundCompat()
                    stopSelf()
                }
            }, 5000)
            return
        }

        // 5. Dynamic Remaining Distance Formatting
        val remainingDistanceStr = when {
            distToDestMeters < 0 -> ""
            distToDestMeters < 1000f -> "${distToDestMeters.roundToInt()} m"
            else -> String.format(Locale.US, "%.1f km", distToDestMeters / 1000.0f)
        }

        // 6. Dynamic ETA Calculation based on current or estimated motorcycle speed
        val speedKmh = point.speed * 3.6
        val remainingSeconds = if (speedKmh > 10.0 && distToDestMeters > 0) {
            (distToDestMeters / point.speed).roundToInt()
        } else if (distToDestMeters > 0) {
            (distToDestMeters / 9.72).roundToInt() // estimate ~35 km/h in transit
        } else {
            0
        }
        val remainingEtaStr = if (remainingSeconds > 0) {
            val mins = remainingSeconds / 60
            if (mins < 60) {
                "$mins min"
            } else {
                val hours = mins / 60
                val remMins = mins % 60
                if (remMins > 0) "${hours}h ${remMins}m" else "${hours}h"
            }
        } else {
            ""
        }

        // 7. Route Maneuver Step Advancement & Next-Turn Distance Calculation
        var nextTurnDistanceStr = ""
        var currentInstruction = "Continue"
        var currentRoad = destName
        var currentDirection = "straight"
        var currentIcon = BccuProtocol.TurnIcon.GO_STRAIGHT

        val steps = activeSteps
        if (steps.isNotEmpty() && currentStepIdx < steps.size) {
            val targetStep = steps[currentStepIdx]
            val distToStep = calculateDistanceMeters(point.latitude, point.longitude, targetStep.lat, targetStep.lng)

            // Advance step when within 30 meters of waypoint
            if (distToStep < 30.0f && currentStepIdx < steps.size - 1) {
                currentStepIdx++
                activeUpdatedAtMs = clockMillisProvider()
                val stepSaved = persistActiveNavigationSession(safeAppContext())
                if (!stepSaved) {
                    Log.w(TAG, "Step advancement to $currentStepIdx could not be durably persisted.")
                }
                Log.i(TAG, "Advanced to route step $currentStepIdx of ${steps.size}")
            }

            val activeStep = steps[currentStepIdx]
            val distToActive = calculateDistanceMeters(point.latitude, point.longitude, activeStep.lat, activeStep.lng)

            nextTurnDistanceStr = if (distToActive < 1000f) {
                "${distToActive.roundToInt()} m"
            } else {
                String.format(Locale.US, "%.1f km", distToActive / 1000.0f)
            }
            currentInstruction = activeStep.instruction
            currentRoad = if (activeStep.road.isNotBlank()) activeStep.road else destName
            currentDirection = activeStep.direction
            currentIcon = parseDirectionToTurnIcon(activeStep.direction)
        } else {
            nextTurnDistanceStr = remainingDistanceStr
        }

        // 8. Direct Gen-3 KTM Duke TFT BCCU BLE Transmission (Active even when screen is OFF!)
        KtmBccuBleManager.sendTurn(
            icon = currentIcon,
            distanceText = nextTurnDistanceStr,
            roadText = currentRoad,
            instructionText = currentInstruction,
            destinationEta = remainingEtaStr,
            destinationDistance = remainingDistanceStr,
            seq = System.currentTimeMillis()
        )

        // 9. Dispatch to Bluetooth AVRCP / MediaSession for all motorcycle dashboards
        val mediaTitle = if (nextTurnDistanceStr.isNotBlank()) "In $nextTurnDistanceStr $currentInstruction".trim() else currentInstruction
        val mediaSubtitle = if (remainingDistanceStr.isNotBlank()) "$currentRoad • $remainingDistanceStr to $destName" else currentRoad
        KtmMediaSessionManager.updateNavigation(mediaTitle, mediaSubtitle)

        // 10. Update Foreground Notification with live progress
        val notifTitle = if (remainingDistanceStr.isNotBlank()) "$destName • $remainingDistanceStr remaining" else destName
        val notifText = if (remainingEtaStr.isNotBlank()) "In $nextTurnDistanceStr $currentInstruction • ETA: $remainingEtaStr" else "In $nextTurnDistanceStr $currentInstruction"
        updateNotification(notifTitle, notifText)

        // 11. Broadcast progress to Flutter UI
        val progressPayload = mapOf(
            "isDestinationArrival" to false,
            "parsedInstruction" to currentInstruction,
            "parsedDistance" to nextTurnDistanceStr,
            "parsedRoad" to currentRoad,
            "destinationDistance" to remainingDistanceStr,
            "destinationEta" to remainingEtaStr,
            "turnDirection" to currentDirection
        )
        MainActivity.broadcastNavigationUpdate(progressPayload)
    }

    private fun parseDirectionToTurnIcon(direction: String): BccuProtocol.TurnIcon {
        val dirNorm = direction.lowercase().replace(" ", "").replace("-", "").replace("_", "")
        return when (dirNorm) {
            "left", "turnleft" -> BccuProtocol.TurnIcon.QUITE_LEFT
            "right", "turnright" -> BccuProtocol.TurnIcon.QUITE_RIGHT
            "slightleft", "lightleft" -> BccuProtocol.TurnIcon.LIGHT_LEFT
            "slightright", "lightright" -> BccuProtocol.TurnIcon.LIGHT_RIGHT
            "heavyleft", "sharpleft" -> BccuProtocol.TurnIcon.HEAVY_LEFT
            "heavyright", "sharpright" -> BccuProtocol.TurnIcon.HEAVY_RIGHT
            "keepleft" -> BccuProtocol.TurnIcon.KEEP_LEFT
            "keepright" -> BccuProtocol.TurnIcon.KEEP_RIGHT
            "uturn", "uturnleft" -> BccuProtocol.TurnIcon.UTURN_LEFT
            "uturnright" -> BccuProtocol.TurnIcon.UTURN_RIGHT
            "roundabout", "rotary" -> BccuProtocol.TurnIcon.RAB_SECT_2_RH
            "arrive", "destination" -> BccuProtocol.TurnIcon.END
            "straight", "continue" -> BccuProtocol.TurnIcon.GO_STRAIGHT
            else -> KtmBccuBleManager.parseTurnIcon(direction)
        }
    }

    private fun updateNotification(title: String, text: String) {
        try {
            val richNotification = buildNotification(title, text)
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.notify(NOTIFICATION_ID, richNotification)
        } catch (e: Throwable) {
            Log.d(TAG, "Notification update skipped or unavailable: ${e.message}")
        }
    }

    private fun buildNotification(title: String, text: String): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }

        val pendingIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        val pendingIntent = if (launchIntent != null) {
            PendingIntent.getActivity(this, 0, launchIntent, pendingIntentFlags)
        } else null

        val stopIntent = Intent(this, KtmForegroundService::class.java).apply {
            action = ACTION_STOP_BLUETOOTH
        }
        val stopPendingIntent = PendingIntent.getService(this, 101, stopIntent, pendingIntentFlags)

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(applicationInfo.icon)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
            .addAction(0, "STOP", stopPendingIntent)

        if (pendingIntent != null) {
            builder.setContentIntent(pendingIntent)
        }

        return builder.build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "READY TO NAVIGATE Navigation Service",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps motorcycle TFT navigation active when screen is off"
                setShowBadge(false)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.createNotificationChannel(channel)
        }
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error stopping foreground: ${e.message}")
        }
    }

    override fun onDestroy() {
        // Do NOT clear persisted navigation state here; Android may call onDestroy() during
        // process/lifecycle transitions where navigation must remain recoverable via START_STICKY.
        isRunning = false
        isNavigationActive = false
        stopLocationUpdates()
        releaseWakeLock()
        stopForegroundCompat()
        Log.i(TAG, "KtmForegroundService destroyed.")
        super.onDestroy()
    }
}
