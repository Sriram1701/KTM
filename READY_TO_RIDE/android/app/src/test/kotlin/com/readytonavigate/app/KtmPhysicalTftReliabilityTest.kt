package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Unit tests for Change 8: Physical KTM TFT Navigation Reliability Fix.
 */
class KtmPhysicalTftReliabilityTest {

    private val listener = KtmNavListenerService()

    @Before
    fun setUp() {
        KtmMediaSessionManager.resetForTesting()
        KtmBccuBleManager.resetForTesting()
    }

    @Test
    fun test1_multipleSuccessiveGoogleMapsTurnUpdates() {
        val u1 = listener.parseNavigationComponents(
            title = "350 m",
            text = "Turn left onto MG Road",
            subText = "18 min · 12.4 km · 10:45\u202Fpm",
            bigText = ""
        )
        assertEquals("350 m", u1.distance)
        assertEquals("Turn Left", u1.instruction)
        assertEquals("MG Road", u1.road)
        assertEquals("10:45 pm", u1.destinationEta)
        assertEquals("12.4 km", u1.destinationDistance)

        val u2 = listener.parseNavigationComponents(
            title = "Turn right onto Brigade Rd",
            text = "In 120 m • 16 min • 11.8 km",
            subText = "",
            bigText = ""
        )
        assertEquals("120 m", u2.distance)
        assertEquals("Turn Right", u2.instruction)
        assertEquals("Brigade Rd", u2.road)
        assertEquals("16 min", u2.destinationEta)
        assertEquals("11.8 km", u2.destinationDistance)
    }

    @Test
    fun test2_sameManeuverChangingDistanceAndDistanceOnlyFallback() {
        val p1 = listener.parseNavigationComponents("350 m", "Turn left onto MG Road", "10 min • 5.2 km", "")
        val p2 = listener.parseNavigationComponents("300 m", "Turn left onto MG Road", "10 min • 5.1 km", "")
        val p3 = listener.parseNavigationComponents("250 m", "Turn left onto MG Road", "9 min • 5.0 km", "")

        assertEquals("350 m", p1.distance)
        assertEquals("300 m", p2.distance)
        assertEquals("250 m", p3.distance)
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon(p2.instruction))
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon(p3.instruction))

        // Cache active turn and verify distance-only fallback preserves active arrow
        KtmBccuBleManager.sendTurn(
            icon = BccuProtocol.TurnIcon.QUITE_LEFT,
            distanceText = "300 m",
            roadText = "MG Road",
            instructionText = "Turn Left",
            destinationEta = "10 min",
            destinationDistance = "5.1 km"
        )
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.getActiveTurnIconForFallback())
    }

    @Test
    fun test3_and_4_rapidManeuversAndDeferredCacheCommitPreventsLostArrows() {
        // Before any GATT write completes, lastWrittenIcon must remain null (not optimistically committed)
        KtmBccuBleManager.sendTurn(
            icon = BccuProtocol.TurnIcon.QUITE_LEFT,
            distanceText = "350 m",
            roadText = "MG Road",
            instructionText = "Turn Left",
            destinationEta = "10 min",
            destinationDistance = "5.2 km"
        )
        assertNull(KtmBccuBleManager.getLastWrittenIconForTesting())
        assertNull(KtmBccuBleManager.getLastWrittenDistanceForTesting())

        // Even if gattOpFinished(false) occurs, caches remain uncommitted so next update retries
        KtmBccuBleManager.gattOpFinished(false)
        assertNull(KtmBccuBleManager.getLastWrittenIconForTesting())

        // Rapidly switching maneuvers
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("Turn left onto MG Rd"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_RIGHT, KtmBccuBleManager.parseTurnIcon("Sharp right onto Ring Rd"))
        assertEquals(BccuProtocol.TurnIcon.RAB_SECT_2_RH, KtmBccuBleManager.parseTurnIcon("At the roundabout, take the 2nd exit"))
    }

    @Test
    fun test5_allSupportedManeuverDirections() {
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, KtmBccuBleManager.parseTurnIcon("Continue straight onto NH44"))
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, KtmBccuBleManager.parseTurnIcon("Merge onto Outer Ring Rd"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_LEFT, KtmBccuBleManager.parseTurnIcon("Slight left onto Service Rd"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_RIGHT, KtmBccuBleManager.parseTurnIcon("Bear right at the fork"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_LEFT, KtmBccuBleManager.parseTurnIcon("Fork left toward Airport"))
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("Turn left onto 100 Feet Rd"))
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, KtmBccuBleManager.parseTurnIcon("Turn right onto Church St"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_LEFT, KtmBccuBleManager.parseTurnIcon("Sharp left onto Hill Rd"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_RIGHT, KtmBccuBleManager.parseTurnIcon("Hard right onto Bypass"))
        assertEquals(BccuProtocol.TurnIcon.KEEP_LEFT, KtmBccuBleManager.parseTurnIcon("Use the left lane to stay on NH48"))
        assertEquals(BccuProtocol.TurnIcon.KEEP_RIGHT, KtmBccuBleManager.parseTurnIcon("Keep right at the junction"))
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, KtmBccuBleManager.parseTurnIcon("Make a U-turn"))
        assertEquals(BccuProtocol.TurnIcon.UTURN_LEFT, KtmBccuBleManager.parseTurnIcon("Make a U-turn to the left"))
        assertEquals(BccuProtocol.TurnIcon.RAB_SECT_2_RH, KtmBccuBleManager.parseTurnIcon("Take the 3rd exit at the roundabout"))
        // "toward destination" with turn must NOT prematurely return END
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("Turn left toward destination"))
        assertEquals(BccuProtocol.TurnIcon.END, KtmBccuBleManager.parseTurnIcon("You have arrived at your destination"))
    }

    @Test
    fun test6_to_10_etaTotalDistanceSeparationAndEmptyReset() {
        // 6 & 7: Extract ETA (including NBSP/narrow-NBSP AM/PM) and total distance from summary/infoText
        val c1 = listener.parseNavigationComponents(
            title = "10 m",
            text = "Turn right onto Residency Rd",
            subText = "",
            bigText = "",
            infoText = "10:45\u202Fpm · 12.4 km"
        )
        assertEquals("10 m", c1.distance)
        assertEquals("10:45 pm", c1.destinationEta)
        assertEquals("12.4 km", c1.destinationDistance)
        assertEquals("10:45 pm 12.4 km", KtmBccuBleManager.formatDestinationSummary(c1.destinationEta, c1.destinationDistance))

        // 8: Next-turn distance ("10 m") in text must NOT shadow "12.4 km" in bigText when subText is blank
        val (eta2, remDist2) = listener.parseDestinationDetails(
            title = "Turn right",
            text = "10 m • Turn right onto Residency Rd",
            subText = "",
            bigText = "22 min • 12.4 km",
            nextTurnDistance = "10 m"
        )
        assertEquals("22 min", eta2)
        assertEquals("12.4 km", remDist2)

        // 9: Duration strings never parsed as distances
        val (eta3, remDist3) = listener.parseDestinationDetails(
            title = "10 m",
            text = "Continue",
            subText = "1h 20m",
            bigText = "",
            nextTurnDistance = "10 m"
        )
        assertEquals("1h 20m", eta3)
        assertEquals("", remDist3)

        // 10: Missing ETA/distance clears stale summary
        assertEquals("", KtmBccuBleManager.formatDestinationSummary("", ""))
    }

    @Test
    fun test11_to_14_riderNameTogglePayloadsNavSuppressionAndReconnect() {
        // 11: ON -> FULL payload with WELCOME, SRIRAM; OFF -> OFF payload [1, 0] and empty subtitle
        KtmMediaSessionManager.setStandbyRiderName("Sriram")
        KtmMediaSessionManager.setShowRiderNameInStandby(true)
        val (tOn, sOn) = KtmMediaSessionManager.showStandbyWelcome(force = true)
        assertEquals("READY TO NAVIGATE", tOn)
        assertEquals("WELCOME, SRIRAM", sOn)
        val fullPayload = BccuProtocol.buildNotificationPayload(
            BccuProtocol.NotificationIcon.INFORMATION,
            sOn,
            BccuProtocol.Visibility.FULL
        )
        assertEquals(BccuProtocol.Visibility.FULL.binary.toByte(), fullPayload[0])

        KtmMediaSessionManager.setShowRiderNameInStandby(false)
        val (tOff, sOff) = KtmMediaSessionManager.showStandbyWelcome(force = true)
        assertEquals("READY TO NAVIGATE", tOff)
        assertEquals("", sOff)
        val offPayload = BccuProtocol.buildNotificationPayload(
            BccuProtocol.NotificationIcon.UNKNOWN,
            sOff,
            BccuProtocol.Visibility.OFF
        )
        assertArrayEquals(byteArrayOf(1, 0), offPayload)

        // 12 & 13: Navigation suppresses welcome; ending navigation restores saved preference (false)
        KtmMediaSessionManager.updateNavigation("10 m Turn Right", "MG Rd")
        KtmBccuBleManager.setGuidanceActiveForTesting(true)
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        assertEquals(0, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)

        KtmBccuBleManager.setGuidanceActiveForTesting(false)
        val (tRestored, sRestored) = KtmMediaSessionManager.clearNavigation()
        assertEquals("READY TO NAVIGATE", tRestored)
        assertEquals("", sRestored)

        // 14: Reconnect preserves hidden rider-name preference from FlutterSharedPreferences
        KtmMediaSessionManager.resetForTesting()
        val prefs = FakeSharedPreferences()
        prefs.edit()
            .putString("flutter.ktm_rider_name", "Sriram")
            .putBoolean("flutter.ktm_tft_show_rider_name", false)
            .commit()
        KtmMediaSessionManager.restoreRiderNameFromPrefs(prefs)
        assertFalse(KtmMediaSessionManager.isRiderNameVisible())
        val (tReconn, sReconn) = KtmMediaSessionManager.showStandbyWelcome()
        assertEquals("READY TO NAVIGATE", tReconn)
        assertEquals("", sReconn)
    }
}
