package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Phase 5 Functional Fixes Unit Tests:
 * - Issue 1: TFT Welcome Notice (READY TO NAVIGATE / WELCOME, [RIDER NAME])
 * - Issue 2: Google Maps Turn Arrow Parsing & Maneuver Updates
 */
class KtmPhase5FunctionalFixesTest {

    private lateinit var navService: KtmNavListenerService

    @Before
    fun setUp() {
        KtmMediaSessionManager.resetForTesting()
        KtmBccuBleManager.resetForTesting()
        navService = KtmNavListenerService()
    }

    @Test
    fun test1_standbyWelcomeUsesDynamicRiderName() {
        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome("Sriram")
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("WELCOME, SRIRAM", subtitle)
        assertEquals("READY TO NAVIGATE", KtmMediaSessionManager.getLastTitleForTesting())
        assertEquals("WELCOME, SRIRAM", KtmMediaSessionManager.getLastSubtitleForTesting())
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
    }

    @Test
    fun test2_emptyOrGenericRiderNameFallsBackToRider() {
        val (t1, s1) = KtmMediaSessionManager.formatStandbyWelcome("")
        assertEquals("READY TO NAVIGATE", t1)
        assertEquals("WELCOME, RIDER", s1)

        val (t2, s2) = KtmMediaSessionManager.formatStandbyWelcome("   ")
        assertEquals("READY TO NAVIGATE", t2)
        assertEquals("WELCOME, RIDER", s2)

        val (t3, s3) = KtmMediaSessionManager.formatStandbyWelcome("Rider")
        assertEquals("READY TO NAVIGATE", t3)
        assertEquals("WELCOME, RIDER", s3)
    }

    @Test
    fun test3_and_4_activeNavigationTransitionsAndReturnsToWelcomeOnEnd() {
        KtmMediaSessionManager.showStandbyWelcome("Sriram")
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())

        // Navigation starts -> transitions away from standby
        KtmMediaSessionManager.updateNavigation("350 m Turn Right", "Anna Salai")
        assertFalse(KtmMediaSessionManager.isShowingStandbyForTesting())
        assertEquals("350 m Turn Right", KtmMediaSessionManager.getLastTitleForTesting())
        assertEquals("Anna Salai", KtmMediaSessionManager.getLastSubtitleForTesting())

        // Navigation ends -> returns to static welcome with preserved rider name
        KtmMediaSessionManager.clearNavigation()
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
        assertEquals("READY TO NAVIGATE", KtmMediaSessionManager.getLastTitleForTesting())
        assertEquals("WELCOME, SRIRAM", KtmMediaSessionManager.getLastSubtitleForTesting())
    }

    @Test
    fun test5_standbyWelcomeDeduplicatesRepeatedCalls() {
        KtmMediaSessionManager.showStandbyWelcome("Sriram")
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
        // Calling again with same rider name during standby is a safe no-op
        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome("Sriram")
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("WELCOME, SRIRAM", subtitle)
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
    }

    @Test
    fun test6_googleMapsTurnArrowMappingsAndBigTextExtraction() {
        // Standard & extended Google Maps maneuvers
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("Turn left onto MG Rd"))
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, KtmBccuBleManager.parseTurnIcon("Turn right onto Anna Salai"))
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, KtmBccuBleManager.parseTurnIcon("Continue straight onto OMR"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_LEFT, KtmBccuBleManager.parseTurnIcon("Turn slightly left toward Bypass"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_RIGHT, KtmBccuBleManager.parseTurnIcon("Turn slightly right onto Ramp"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_LEFT, KtmBccuBleManager.parseTurnIcon("Sharp left onto Ghat Rd"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_RIGHT, KtmBccuBleManager.parseTurnIcon("Sharp right onto Hill Rd"))
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, KtmBccuBleManager.parseTurnIcon("Make a U-turn"))
        assertEquals(BccuProtocol.TurnIcon.UTURN_LEFT, KtmBccuBleManager.parseTurnIcon("Make a U-turn to the left"))
        assertEquals(BccuProtocol.TurnIcon.RAB_SECT_2_RH, KtmBccuBleManager.parseTurnIcon("At the roundabout, take the 2nd exit"))
        assertEquals(BccuProtocol.TurnIcon.RAB_SECT_2_RH, KtmBccuBleManager.parseTurnIcon("Take the 3rd exit onto Ring Rd"))

        // Street name containing "Left" does not override "Continue"
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, KtmBccuBleManager.parseTurnIcon("Continue on Left Canal Rd"))

        // Distance-lead notification with road in text and maneuver in bigText
        val parsed = navService.parseNavigationComponents(
            title = "350 m",
            text = "Anna Salai",
            subText = "12 min • 4.2 km",
            bigText = "Turn right onto Anna Salai"
        )
        assertEquals("350 m", parsed.distance)
        assertEquals("Turn Right", parsed.instruction)
        assertEquals("Anna Salai", parsed.road)
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, KtmBccuBleManager.parseTurnIcon("${parsed.instruction} ${parsed.road}"))
    }

    @Test
    fun test7_maneuverSequenceUpdatesIconCorrectly() {
        val turn1 = navService.parseNavigationComponents(
            title = "Head north on 1st Ave",
            text = "In 200 m • 10 min • 3.0 km",
            subText = "",
            bigText = ""
        )
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, KtmBccuBleManager.parseTurnIcon("${turn1.instruction} ${turn1.road}"))

        val turn2 = navService.parseNavigationComponents(
            title = "150 m",
            text = "Turn left onto 2nd Ave",
            subText = "9 min • 2.8 km",
            bigText = ""
        )
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("${turn2.instruction} ${turn2.road}"))
    }
}
