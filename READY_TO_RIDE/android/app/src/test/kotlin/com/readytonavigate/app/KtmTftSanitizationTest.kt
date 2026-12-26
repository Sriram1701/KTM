package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Test

/**
 * Tests for TFT Language & Symbol Encoding Fix (ASCII Sanitization & Byte-Safe Truncation).
 */
class KtmTftSanitizationTest {

    private fun assertPrintableAscii(bytes: ByteArray, headerLen: Int) {
        for (i in headerLen until bytes.size) {
            val code = bytes[i].toInt() and 0xFF
            assertTrue("Byte at $i ($code) is not printable ASCII", code in 0x20..0x7E)
        }
    }

    @Test
    fun test1_tamilTextStrippedSafelyLeavingAsciiOrEmpty() {
        assertEquals("", BccuProtocol.sanitizeForTft("அண்ணா சாலை"))
        assertEquals("Anna Salai", BccuProtocol.sanitizeForTft("அண்ணா Anna Salai சாலை"))
    }

    @Test
    fun test2_hindiTextStrippedSafelyLeavingAsciiOrEmpty() {
        assertEquals("", BccuProtocol.sanitizeForTft("महात्मा गांधी मार्ग"))
        assertEquals("MG Road", BccuProtocol.sanitizeForTft("एमजी MG Road मार्ग"))
    }

    @Test
    fun test3_accentedLatinNormalizedViaNfkd() {
        assertEquals("Cafe Creme Brulle", BccuProtocol.sanitizeForTft("Café Crème Brûllé"))
        assertEquals("Sao Paulo N", BccuProtocol.sanitizeForTft("São Paulo Ñ"))
    }

    @Test
    fun test4_smartQuotesBulletsDashesAndDegreeMapped() {
        val raw = "Turn right • 'Rider's' “Way” — 90°…"
        val clean = BccuProtocol.sanitizeForTft(raw)
        assertEquals("Turn right - 'Rider's' \"Way\" - 90 deg...", clean)
    }

    @Test
    fun test5_emojisAndUnsupportedUnicodeRemoved() {
        val raw = "🏍️ Turn Left ↰ onto OMR 🏁"
        assertEquals("Turn Left onto OMR", BccuProtocol.sanitizeForTft(raw))
    }

    @Test
    fun test6_emptyOrRegionalRoadFallsBackToSanitizedInstructionOrContinue() {
        assertEquals(
            "Turn Right",
            KtmBccuBleManager.resolvePrimaryRoadForTft("அண்ணா சாலை", "Turn Right")
        )
        assertEquals(
            "Continue",
            KtmBccuBleManager.resolvePrimaryRoadForTft("அண்ணா சாலை", "வலது புறம்")
        )
        assertEquals(
            "Continue",
            KtmBccuBleManager.resolvePrimaryRoadForTft("", "")
        )
    }

    @Test
    fun test7_and_8_longTextByteSafeTruncationAndPrintableAsciiPayloads() {
        val longRoad = "Café • Grand Southern Trunk Road — NH45 🏍️"
        val roadPayload = BccuProtocol.buildTurnRoadPayload(longRoad)
        // [visibility] + max 32 bytes
        assertTrue(roadPayload.size <= 1 + 32)
        assertPrintableAscii(roadPayload, 1)
        val roadText = String(roadPayload, 1, roadPayload.size - 1, Charsets.US_ASCII)
        assertEquals("Cafe - Grand Southern Trunk R...", roadText)

        val distPayload = BccuProtocol.buildTurnDistancePayload("125.4 km •")
        assertTrue(distPayload.size <= 1 + 8)
        assertPrintableAscii(distPayload, 1)

        val notifPayload = BccuProtocol.buildNotificationPayload(
            BccuProtocol.NotificationIcon.INFORMATION,
            "WELCOME, SRIRAM • 🏍️"
        )
        assertTrue(notifPayload.size <= 2 + 16)
        assertPrintableAscii(notifPayload, 2)
        val notifText = String(notifPayload, 2, notifPayload.size - 2, Charsets.US_ASCII)
        assertEquals("WELCOME, SRIRAM", notifText)
    }
}
