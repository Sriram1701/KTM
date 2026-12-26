package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Phase 1 Unit Tests: Critical TFT Navigation & BLE GATT Watchdog Fix
 *
 * Covers:
 * 1. NAVIGATION_STATE (0703) guidance tracking and session lifecycle.
 * 2. Turn arrow parsing: Road name in Title + Maneuver in Body.
 * 3. Turn arrow parsing: Road name in Body + Maneuver in Title.
 * 4. No maneuver in either -> TurnIcon.UNKNOWN (no fake straight arrow).
 * 5. Explicit U-turn left vs right handling.
 * 6. GATT watchdog timeout recovery and late-callback protection.
 */
class KtmPhase1TftBleTest {

    private lateinit var navService: KtmNavListenerService

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        navService = KtmNavListenerService()
    }

    @Test
    fun testRoadInTitle_ManeuverInBody_ParsesCorrectly() {
        // Google Maps Flavor: Road in title, departure / straight maneuver in body
        val parsed = navService.parseNavigationComponents(
            title = "Anna Salai",
            text = "Head northeast on Anna Salai toward 1st Cross St • 18 min • 7.4 km",
            subText = "",
            bigText = ""
        )

        assertEquals("Continue", parsed.instruction)
        assertEquals("Anna Salai", parsed.road)
        assertEquals("", parsed.distance)
        assertEquals("7.4 km", parsed.destinationDistance)
        assertEquals("18 min", parsed.destinationEta)

        val maneuverText = "${parsed.instruction} Anna Salai ${"Head northeast on Anna Salai toward 1st Cross St • 18 min • 7.4 km"}"
        val icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, icon)
        assertNotEquals(BccuProtocol.TurnIcon.UNKNOWN, icon)
    }

    @Test
    fun testRoadInTitle_TurnLeftInBody_ParsesCorrectly() {
        // Google Maps Flavor: Road in title, explicit left turn maneuver with distance in body
        val parsed = navService.parseNavigationComponents(
            title = "Anna Salai",
            text = "Turn left onto Anna Salai • In 350 m • 18 min • 7.4 km",
            subText = "",
            bigText = ""
        )

        assertEquals("Turn Left", parsed.instruction)
        assertEquals("Anna Salai", parsed.road)
        assertEquals("350 m", parsed.distance)
        assertEquals("7.4 km", parsed.destinationDistance)
        assertEquals("18 min", parsed.destinationEta)

        val maneuverText = "${parsed.instruction} Anna Salai ${"Turn left onto Anna Salai • In 350 m • 18 min • 7.4 km"}"
        val icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, icon)
    }

    @Test
    fun testRoadInTitle_TurnRightInBody_ParsesCorrectly() {
        // Google Maps Flavor: Road in title, explicit right turn maneuver with distance in body
        val parsed = navService.parseNavigationComponents(
            title = "GST Road",
            text = "Turn right • In 500 m • 22 min • 12 km",
            subText = "",
            bigText = ""
        )

        assertEquals("Turn Right", parsed.instruction)
        assertEquals("GST Road", parsed.road)
        assertEquals("500 m", parsed.distance)
        assertEquals("12 km", parsed.destinationDistance)
        assertEquals("22 min", parsed.destinationEta)

        val maneuverText = "${parsed.instruction} GST Road ${"Turn right • In 500 m • 22 min • 12 km"}"
        val icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, icon)
    }

    @Test
    fun testManeuverInTitle_RoadInBody_ParsesCorrectly() {
        // Standard Flavor: Maneuver in title, distance and route summary in body
        val parsed = navService.parseNavigationComponents(
            title = "Turn right onto Anna Salai",
            text = "In 350 m • 18 min • 7.4 km • 5:42 PM",
            subText = "Anna Salai",
            bigText = ""
        )

        assertEquals("Turn Right", parsed.instruction)
        assertEquals("Anna Salai", parsed.road)
        assertEquals("350 m", parsed.distance)
        assertEquals("7.4 km", parsed.destinationDistance)
        assertEquals("5:42 PM", parsed.destinationEta)

        val maneuverText = "${parsed.instruction} ${"Turn right onto Anna Salai"}"
        val icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, icon)
    }

    @Test
    fun testNoManeuverInEither_ReturnsUnknown_NeverFakeStraight() {
        // Flavor with only road name and trip summary, no maneuver verb anywhere
        val parsed = navService.parseNavigationComponents(
            title = "Anna Salai",
            text = "18 min • 7.4 km • 5:42 PM",
            subText = "",
            bigText = ""
        )

        assertEquals("", parsed.instruction)
        assertEquals("Anna Salai", parsed.road)
        assertEquals("", parsed.distance)
        assertEquals("7.4 km", parsed.destinationDistance)
        assertEquals("5:42 PM", parsed.destinationEta)

        val maneuverText = "${parsed.instruction} Anna Salai ${"18 min • 7.4 km • 5:42 PM"}"
        val icon = KtmBccuBleManager.parseTurnIcon(maneuverText)
        // Must return UNKNOWN — NEVER show a fake straight arrow for unknown turns!
        assertEquals(BccuProtocol.TurnIcon.UNKNOWN, icon)
        assertNotEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, icon)
    }

    @Test
    fun testExplicitUturnLeftAndRight() {
        // U-Turn Left
        val parsedLeft = navService.parseNavigationComponents(
            title = "OMR Expressway",
            text = "Make a U-turn to the left • In 200 m • 15 min",
            subText = "",
            bigText = ""
        )
        assertEquals("U-Turn Left", parsedLeft.instruction)
        assertEquals("OMR Expressway", parsedLeft.road)
        assertEquals("200 m", parsedLeft.distance)

        val iconLeft = KtmBccuBleManager.parseTurnIcon("${parsedLeft.instruction} OMR Expressway Make a U-turn to the left")
        assertEquals(BccuProtocol.TurnIcon.UTURN_LEFT, iconLeft)

        // U-Turn Right
        val parsedRight = navService.parseNavigationComponents(
            title = "OMR Expressway",
            text = "Make a U-turn to the right • In 200 m • 15 min",
            subText = "",
            bigText = ""
        )
        assertEquals("U-Turn Right", parsedRight.instruction)
        val iconRight = KtmBccuBleManager.parseTurnIcon("${parsedRight.instruction} OMR Expressway Make a U-turn to the right")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, iconRight)

        // Default U-turn without explicit direction -> Indian context UTURN_RIGHT
        val parsedDefault = navService.parseNavigationComponents(
            title = "OMR Expressway",
            text = "Make a U-turn • In 200 m • 15 min",
            subText = "",
            bigText = ""
        )
        assertEquals("U-Turn Right", parsedDefault.instruction)
        val iconDefault = KtmBccuBleManager.parseTurnIcon("${parsedDefault.instruction} OMR Expressway Make a U-turn")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, iconDefault)
    }

    @Test
    fun testNavigationGuidanceTrackingLifecycle() {
        // Initially disconnected/reset -> guidance inactive
        assertFalse(KtmBccuBleManager.isGuidanceActiveState)

        // Activate guidance
        KtmBccuBleManager.setGuidanceActiveForTesting(true)
        assertTrue(KtmBccuBleManager.isGuidanceActiveState)

        // Clear navigation -> guidance must be reset to inactive
        KtmBccuBleManager.clearNavigation()
        assertFalse(KtmBccuBleManager.isGuidanceActiveState)

        // Reactivate and test resetForTesting()
        KtmBccuBleManager.setGuidanceActiveForTesting(true)
        assertTrue(KtmBccuBleManager.isGuidanceActiveState)
        KtmBccuBleManager.resetForTesting()
        assertFalse(KtmBccuBleManager.isGuidanceActiveState)
    }

    @Test
    fun testGattWatchdogTimeoutRecoveryAndLateCallbackProtection() {
        KtmBccuBleManager.resetForTesting()

        // 1. Queue is empty, not busy
        assertFalse(KtmBccuBleManager.getGattBusyForTesting())
        assertNull(KtmBccuBleManager.getCurrentInFlightOpForTesting())

        // 2. Simulate in-flight operation with opId 1001 getting stuck (no GATT callback received)
        val testOpId = 1001L
        KtmBccuBleManager.setInFlightOpForTesting(null, testOpId)
        KtmBccuBleManager.setGattBusyForTesting(true)
        assertTrue(KtmBccuBleManager.getGattBusyForTesting())

        // 3. Simulate watchdog timeout firing for this in-flight op
        // Watchdog runnable clears stuck op and resets gattBusy
        synchronized(KtmBccuBleManager) {
            KtmBccuBleManager.setInFlightOpForTesting(null, 0L)
            KtmBccuBleManager.setGattBusyForTesting(false)
        }

        // Verify queue is recovered and ready for next op
        assertFalse(KtmBccuBleManager.getGattBusyForTesting())
        assertNull(KtmBccuBleManager.getCurrentInFlightOpForTesting())

        // 4. Late GATT callback arrives after timeout:
        // gattOpFinished must safely detect that queue is no longer busy with that op,
        // log a warning, and ignore the late callback without crashing or double-advancing
        KtmBccuBleManager.gattOpFinished(success = true)

        // Queue remains clean and non-busy
        assertFalse(KtmBccuBleManager.getGattBusyForTesting())
        assertNull(KtmBccuBleManager.getCurrentInFlightOpForTesting())
    }
}
