package com.readytonavigate.app

import org.junit.Assert.assertEquals
import org.junit.Test

class KtmTurnParsingCorrectionTest {

    @Test
    fun testTowardsRoadReturnsStraightIcon() {
        val icon = KtmBccuBleManager.parseTurnIcon("towards Salt Office Rd")
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, icon)
    }

    @Test
    fun testProceedTowardsRoadReturnsStraightIcon() {
        val icon = KtmBccuBleManager.parseTurnIcon("Proceed towards Anna Salai")
        assertEquals(BccuProtocol.TurnIcon.GO_STRAIGHT, icon)
    }

    @Test
    fun testUnspecifiedUturnDefaultsToUturnRight() {
        val icon1 = KtmBccuBleManager.parseTurnIcon("Make a U-turn")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, icon1)

        val icon2 = KtmBccuBleManager.parseTurnIcon("Make a U-turn at signal")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, icon2)

        val icon3 = KtmBccuBleManager.parseTurnIcon("Make a U-turn onto OMR")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, icon3)
    }

    @Test
    fun testExplicitUturnDirectionsHonored() {
        val iconLeft = KtmBccuBleManager.parseTurnIcon("Make a U-turn to the left")
        assertEquals(BccuProtocol.TurnIcon.UTURN_LEFT, iconLeft)

        val iconRight = KtmBccuBleManager.parseTurnIcon("Make a U-turn to the right")
        assertEquals(BccuProtocol.TurnIcon.UTURN_RIGHT, iconRight)
    }

    @Test
    fun testExampleB_StraightSegmentParsing() {
        val service = KtmNavListenerService()
        val parsed = service.parseNavigationComponents(
            title = "towards Salt Office Rd",
            text = "18 min • 7.4 km • 5:42 PM",
            subText = "",
            bigText = ""
        )

        assertEquals("Continue", parsed.instruction)
        assertEquals("Salt Office Rd", parsed.road)
        assertEquals("", parsed.distance)
        assertEquals("7.4 km", parsed.destinationDistance)
        assertEquals("5:42 PM", parsed.destinationEta)
    }

    @Test
    fun testExampleA_FullTurnParsingSeparatesDistances() {
        val service = KtmNavListenerService()
        val parsed = service.parseNavigationComponents(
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
    }

    @Test
    fun testStandardManeuversRegressions() {
        assertEquals(BccuProtocol.TurnIcon.QUITE_LEFT, KtmBccuBleManager.parseTurnIcon("Turn left onto 100 Feet Rd"))
        assertEquals(BccuProtocol.TurnIcon.QUITE_RIGHT, KtmBccuBleManager.parseTurnIcon("Turn right onto GST Rd"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_LEFT, KtmBccuBleManager.parseTurnIcon("Slight left towards bypass"))
        assertEquals(BccuProtocol.TurnIcon.LIGHT_RIGHT, KtmBccuBleManager.parseTurnIcon("Slight right onto expressway"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_LEFT, KtmBccuBleManager.parseTurnIcon("Sharp left hairpin bend"))
        assertEquals(BccuProtocol.TurnIcon.HEAVY_RIGHT, KtmBccuBleManager.parseTurnIcon("Sharp right mountain road"))
        assertEquals(BccuProtocol.TurnIcon.KEEP_LEFT, KtmBccuBleManager.parseTurnIcon("Keep left on highway"))
        assertEquals(BccuProtocol.TurnIcon.KEEP_RIGHT, KtmBccuBleManager.parseTurnIcon("Keep right at fork"))
        assertEquals(BccuProtocol.TurnIcon.END, KtmBccuBleManager.parseTurnIcon("You have arrived at your destination"))
    }
}
