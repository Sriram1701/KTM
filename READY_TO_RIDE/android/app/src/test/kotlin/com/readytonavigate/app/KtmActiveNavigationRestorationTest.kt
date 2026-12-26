package com.readytonavigate.app

import android.app.Notification
import org.junit.Assert.*
import org.junit.After
import org.junit.Before
import org.junit.Test

/**
 * Unit tests for Change 9: Google Maps Active Navigation Restoration Filter.
 */
class KtmActiveNavigationRestorationTest {

    private lateinit var service: KtmNavListenerService

    @Before
    fun setUp() {
        service = KtmNavListenerService()
        KtmNavListenerService.navigationListener = null
    }

    @After
    fun tearDown() {
        KtmNavListenerService.navigationListener = null
    }

    @Test
    fun test1_ongoingNavigationNotificationWithoutCategoryAccepted() {
        val result = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = null,
            isOngoing = true,
            postTime = 1000L,
            title = "350 m",
            text = "Turn left onto MG Road",
            subText = "12 min • 5.4 km",
            bigText = ""
        )
        assertNotNull(result)
        assertEquals(true, result!!["navigationActive"])
        assertEquals("left", result["turnDirection"])
        assertEquals("350 m", result["parsedDistance"])
    }

    @Test
    fun test2_nonOngoingNavigationCategoryWithValidManeuverAccepted() {
        val result = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = false,
            postTime = 2000L,
            title = "Turn right onto Brigade Rd",
            text = "In 120 m • 8 min • 3.2 km",
            subText = "",
            bigText = ""
        )
        assertNotNull(result)
        assertEquals(true, result!!["navigationActive"])
        assertEquals("right", result["turnDirection"])
        assertEquals("120 m", result["parsedDistance"])
    }

    @Test
    fun test3_nonOngoingUnrelatedGoogleMapsNotificationRejected() {
        val result = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_SOCIAL,
            isOngoing = false,
            postTime = 3000L,
            title = "Share your location",
            text = "Tap to share live location with friends",
            subText = "",
            bigText = ""
        )
        assertNull(result)
    }

    @Test
    fun test4_ongoingOfflineMapDownloadRejected() {
        val result = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_PROGRESS,
            isOngoing = true,
            postTime = 4000L,
            title = "Downloading offline map",
            text = "10 min remaining • 45 MB",
            subText = "",
            bigText = ""
        )
        assertNull(result)
    }

    @Test
    fun test5_groupSummaryRejected() {
        val result = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = Notification.FLAG_GROUP_SUMMARY,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = true,
            postTime = 5000L,
            title = "350 m",
            text = "Turn left onto MG Road",
            subText = "",
            bigText = ""
        )
        assertNull(result)
    }

    @Test
    fun test6_missingOrInvalidNavigationContentRejected() {
        val emptyResult = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = true,
            postTime = 6000L,
            title = "",
            text = "",
            subText = "",
            bigText = ""
        )
        assertNull(emptyResult)

        val nonNavContent = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = false,
            postTime = 6001L,
            title = "Google Maps",
            text = "GPS signal lost",
            subText = "",
            bigText = ""
        )
        assertNull(nonNavContent)
    }

    @Test
    fun test7_restorationWorksAndNewerLiveUpdateNotOverwrittenByStaleRestore() {
        val emitted = mutableListOf<Map<String, Any?>>()
        KtmNavListenerService.navigationListener = { emitted.add(it) }

        // 1. Fresh restoration on listener reconnect succeeds
        val restoredPayload = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = false,
            postTime = 10_000L,
            title = "200 m",
            text = "Turn left onto Residency Rd",
            subText = "5 min • 1.8 km",
            bigText = ""
        )
        assertTrue(service.restoreActiveNavigationIfFresh(restoredPayload))
        assertEquals(1, emitted.size)
        assertEquals(10_000L, service.getLastNotificationPostTimeForTesting())

        // 2. Simulate newer live notification already processed (postTime = 20_000L)
        service.setLastNotificationPostTimeForTesting(20_000L)

        // 3. Stale restored notification (postTime = 15_000L < 20_000L) must NOT overwrite live update
        val stalePayload = service.evaluateActiveNavigationCandidate(
            packageName = KtmNavListenerService.GOOGLE_MAPS_PACKAGE,
            flags = 0,
            category = Notification.CATEGORY_NAVIGATION,
            isOngoing = true,
            postTime = 15_000L,
            title = "350 m",
            text = "Turn right onto Old Rd",
            subText = "",
            bigText = ""
        )
        assertFalse(service.restoreActiveNavigationIfFresh(stalePayload))
        assertEquals(1, emitted.size)
        assertEquals(20_000L, service.getLastNotificationPostTimeForTesting())
    }
}
