package com.readytonavigate.app

import java.text.Normalizer
import java.util.UUID

/**
 * GATT layout and wire-format tables for the KTM BCCU BLE protocol,
 * byte-exact reverse engineered from KTM connect and tested on Gen-3 TFT dashboards.
 */
object BccuProtocol {

    private fun uuid(suffix: String) = UUID.fromString("71ced1ac-$suffix-44f5-9454-806ff70b3e02")

    val CCCD: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

    val MAIN_SERVICE: UUID = uuid("0700")
    val AUTH_REQUEST: UUID = uuid("0701")
    val AUTH_REPLY: UUID = uuid("0702")
    val NAVIGATION_STATE: UUID = uuid("0703")
    val TURN_ICON: UUID = uuid("0704")
    val TURN_DISTANCE: UUID = uuid("0705")
    val TURN_INFO: UUID = uuid("0706")
    val TURN_ROAD: UUID = uuid("0707")
    val ETA: UUID = uuid("0708")
    val REMAINING_DISTANCE: UUID = uuid("0709")
    val NOTIFICATION: UUID = uuid("070a")
    val TBT_NAV_REQUEST: UUID = uuid("070b")
    val TBT_NAV_RESPONSE: UUID = uuid("070c")

    val BASE_SERVICE: UUID = uuid("0000")
    val BASE_GET_VIN_REQUEST: UUID = uuid("0001")
    val BASE_VIN: UUID = uuid("0002")

    val DEVICE_INFO_SERVICE: UUID = UUID.fromString("0000180a-0000-1000-8000-00805f9b34fb")

    val RCM_SERVICE: UUID = uuid("0100")
    val RCM_REMOTE_CONTROL: UUID = uuid("0103")

    // Handshake command codes (byte[2] of a decrypted 16-byte control message)
    const val CMD_HELLO = 0
    const val CMD_GENERATE_KEYS = 1
    const val CMD_KEY_ACK_BASE = 16 // 16 | keyIndex (0-15)

    enum class TurnIcon(val binary: Int) {
        UNKNOWN(0), UNDEFINED(1), GO_STRAIGHT(2), UTURN_RIGHT(3), UTURN_LEFT(4),
        KEEP_RIGHT(5), LIGHT_RIGHT(6), QUITE_RIGHT(7), HEAVY_RIGHT(8), KEEP_MIDDLE(9),
        KEEP_LEFT(10), LIGHT_LEFT(11), QUITE_LEFT(12), HEAVY_LEFT(13),
        ENTER_HIGHWAY_RIGHT_LANE(14), ENTER_HIGHWAY_LEFT_LANE(15),
        LEAVE_HIGHWAY_RIGHT_LANE(16), LEAVE_HIGHWAY_LEFT_LANE(17),
        HIGHWAY_KEEP_RIGHT(18), HIGHWAY_KEEP_LEFT(19),
        START(20), END(21), FERRY(22), PASS_STATION(23), HEAD_TO(24), CHANGE_LINE(25),
        RAB_SECT_1_RH(26), RAB_SECT_2_RH(27), RAB_SECT_3_RH(28), RAB_SECT_4_RH(29),
        RAB_SECT_5_RH(30), RAB_SECT_6_RH(31), RAB_SECT_7_RH(32), RAB_SECT_8_RH(33),
        RAB_SECT_9_RH(34), RAB_SECT_10_RH(35), RAB_SECT_11_RH(36), RAB_SECT_12_RH(37),
        RAB_SECT_13_RH(38), RAB_SECT_14_RH(39), RAB_SECT_15_RH(40), RAB_SECT_16_RH(41),
        RAB_SECT_1_LH(42), RAB_SECT_2_LH(43), RAB_SECT_3_LH(44), RAB_SECT_4_LH(45),
        RAB_SECT_5_LH(46), RAB_SECT_6_LH(47), RAB_SECT_7_LH(48), RAB_SECT_8_LH(49),
        RAB_SECT_9_LH(50), RAB_SECT_10_LH(51), RAB_SECT_11_LH(52), RAB_SECT_12_LH(53),
        RAB_SECT_13_LH(54), RAB_SECT_14_LH(55), RAB_SECT_15_LH(56), RAB_SECT_16_LH(57);

        companion object {
            fun fromBinary(b: Int): TurnIcon = entries.firstOrNull { it.binary == b } ?: UNKNOWN
        }
    }

    enum class NotificationIcon(val binary: Int) {
        UNKNOWN(0), NOTIFICATION_REROUTING(1), NOTIFICATION_WAYPOINT(2), TARGET_REACHED(3),
        GPS_LOST(4), WARNING(5), INFORMATION(6), SPEED(7);

        companion object {
            fun fromBinary(b: Int): NotificationIcon = entries.firstOrNull { it.binary == b } ?: UNKNOWN
        }
    }

    enum class HandlebarButton(val bitIndex: Int) {
        SET(0), BACK(1), DOWN(2), UP(3)
    }

    enum class Visibility(val binary: Int) {
        UNKNOWN(-1), FULL(3), HALF(2), OFF(1)
    }

    enum class OnOff(val binary: Int) {
        OFF(0), ON(1)
    }

    /** Build a TURN_ICON characteristic payload: [visibility][iconByte]. */
    fun buildTurnIconPayload(icon: TurnIcon, visibility: Visibility = Visibility.FULL): ByteArray =
        byteArrayOf(visibility.binary.toByte(), icon.binary.toByte())

    /** Build a NOTIFICATION characteristic payload: [visibility][iconByte][ASCII text, max 16 bytes]. */
    fun buildNotificationPayload(icon: NotificationIcon, text: String, visibility: Visibility = Visibility.FULL): ByteArray {
        val clean = sanitizeForTft(text)
        val truncated = if (clean.length > 16) clean.substring(0, 16).trimEnd() else clean
        val textBytes = truncated.toByteArray(Charsets.US_ASCII)
        val out = ByteArray(2 + textBytes.size)
        out[0] = visibility.binary.toByte()
        out[1] = icon.binary.toByte()
        System.arraycopy(textBytes, 0, out, 2, textBytes.size)
        return out
    }

    /**
     * Normalizes and sanitizes arbitrary Unicode text (Google Maps road names, notifications,
     * rider greetings) to printable 7-bit ASCII (0x20..0x7E) supported by KTM Gen-3 TFT displays.
     */
    fun sanitizeForTft(text: String): String {
        if (text.isBlank()) return ""
        val mapped = text
            .replace('\u00A0', ' ')
            .replace("\u2022", "-") // • bullet
            .replace("\u25CF", "-") // ● black circle
            .replace("\u25E6", "-") // ◦ white bullet
            .replace("\u25AA", "-") // ▪ small square
            .replace("\u00B7", "-") // · middle dot
            .replace('\u2013', '-') // – en dash
            .replace('\u2014', '-') // — em dash
            .replace('\u2212', '-') // − minus sign
            .replace('\u2018', '\'') // ‘ left single quote
            .replace('\u2019', '\'') // ’ right single quote
            .replace('\u201A', '\'') // ‚ single low-9 quote
            .replace('\u201C', '"')  // “ left double quote
            .replace('\u201D', '"')  // ” right double quote
            .replace('\u201E', '"')  // „ double low-9 quote
            .replace("\u2026", "...") // … ellipsis
            .replace("\u00B0", " deg") // ° degree symbol

        val decomposed = Normalizer.normalize(mapped, Normalizer.Form.NFKD)
        val sb = StringBuilder(decomposed.length)
        for (ch in decomposed) {
            if (Character.getType(ch) == Character.NON_SPACING_MARK.toInt()) {
                continue
            }
            val code = ch.code
            if (code in 0x20..0x7E) {
                sb.append(ch)
            }
        }
        return sb.toString().replace(Regex("\\s+"), " ").trim()
    }

    /**
     * Build a NAVIGATION_STATE payload: [byte0: bit0=guidanceOn bit1=gpsIconOn][byte1: volume 0-100 or 255=unset].
     */
    fun buildNavigationStatePayload(guidanceOn: Boolean, gpsIconOn: Boolean, volume: Int = 255): ByteArray {
        val flags = (if (guidanceOn) OnOff.ON.binary else OnOff.OFF.binary) or
            ((if (gpsIconOn) OnOff.ON.binary else OnOff.OFF.binary) shl 1)
        return byteArrayOf(flags.toByte(), (volume and 0xFF).toByte())
    }

    private fun elipse(text: String, maxLen: Int): String = when {
        text.length <= maxLen -> text
        maxLen <= 3 -> text.substring(0, maxLen)
        else -> text.substring(0, maxLen - 3) + "..."
    }

    private fun buildLabelPayload(text: String, maxLen: Int, visibility: Visibility): ByteArray {
        val clean = sanitizeForTft(text)
        val bounded = elipse(clean, maxLen)
        val textBytes = bounded.toByteArray(Charsets.US_ASCII)
        return byteArrayOf(visibility.binary.toByte()) + textBytes
    }

    fun buildTurnDistancePayload(text: String, visibility: Visibility = Visibility.FULL) =
        buildLabelPayload(text, 8, visibility)

    fun buildTurnInfoPayload(text: String, visibility: Visibility = Visibility.FULL) =
        buildLabelPayload(text, 16, visibility)

    fun buildTurnRoadPayload(text: String, visibility: Visibility = Visibility.FULL) =
        buildLabelPayload(text, 32, visibility)

    fun buildEtaPayload(text: String, visibility: Visibility = Visibility.FULL) =
        buildLabelPayload(text, 16, visibility)

    fun buildRemainingDistancePayload(text: String, visibility: Visibility = Visibility.FULL) =
        buildLabelPayload(text, 16, visibility)
}
