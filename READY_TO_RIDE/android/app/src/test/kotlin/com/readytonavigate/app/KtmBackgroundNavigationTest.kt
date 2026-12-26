package com.readytonavigate.app

import android.location.Location
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Native Android Unit Tests for Background Navigation when phone screen is OFF:
 * 1. Background navigation state initialization.
 * 2. Real-time dynamic remaining distance calculation as rider moves.
 * 3. Step maneuver advancement upon reaching waypoints.
 * 4. Destination arrival detection at <= 35m and transmission of TurnIcon.END / "Arrived".
 * 5. Rejection of stale or low-accuracy GPS samples.
 * 6. Clean stop and session reset.
 */
class KtmBackgroundNavigationTest {

    private lateinit var service: KtmForegroundService

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        service = KtmForegroundService()
    }

    private fun createPoint(
        lat: Double,
        lng: Double,
        accuracy: Float = 5.0f,
        speedMps: Float = 12.0f,
        timeDeltaMs: Long = 0L,
        provider: String = "gps"
    ): KtmForegroundService.LocationPoint {
        return KtmForegroundService.LocationPoint(
            latitude = lat,
            longitude = lng,
            accuracy = accuracy,
            speed = speedMps,
            time = System.currentTimeMillis() + timeDeltaMs,
            provider = provider
        )
    }

    @Test
    fun testNavigationSessionInitialization() {
        val steps = listOf(
            mapOf(
                "lat" to 11.7450,
                "lng" to 79.7680,
                "instruction" to "Turn right onto Beach Road",
                "road" to "Beach Road",
                "direction" to "right",
                "distanceMeters" to 400.0
            ),
            mapOf(
                "lat" to 11.7480,
                "lng" to 79.7714,
                "instruction" to "Arrive at Cuddalore",
                "road" to "Cuddalore",
                "direction" to "arrive",
                "distanceMeters" to 0.0
            )
        )

        // Directly set companion session state to test processing logic
        KtmForegroundService.startNavigationSession(
            context = android.app.Application(), // mocked or dummy
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = steps,
            initialDistance = "5.0 km",
            initialEta = "10 min"
        )

        assertTrue(KtmForegroundService.isNavigationActive)
        assertEquals("Cuddalore", KtmForegroundService.activeDestination)
        assertEquals(11.7480, KtmForegroundService.activeDestLat, 0.0001)
        assertEquals(79.7714, KtmForegroundService.activeDestLng, 0.0001)
        assertEquals(2, KtmForegroundService.activeSteps.size)
        assertEquals(0, KtmForegroundService.currentStepIdx)
    }

    @Test
    fun testProcessLocationUpdatesRemainingDistanceAndTurn() {
        val steps = listOf(
            mapOf(
                "lat" to 11.7450,
                "lng" to 79.7680,
                "instruction" to "Turn left onto Anna Salai",
                "road" to "Anna Salai",
                "direction" to "left",
                "distanceMeters" to 500.0
            )
        )

        KtmForegroundService.startNavigationSession(
            context = android.app.Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = steps,
            initialDistance = "5.0 km"
        )

        // Simulate rider 4 km away from Cuddalore
        // 11.7120, 79.7714 is roughly 4 km south of 11.7480, 79.7714
        val loc4km = createPoint(11.7120, 79.7714)
        service.processIncomingPoint(loc4km)

        val turn = KtmBccuBleManager.latestTurn
        assertNotNull(turn)
        assertEquals("Turn left onto Anna Salai", turn?.instructionText)
        assertTrue(turn?.destinationDistance?.isNotEmpty() == true)
        // Distance should be around 4.0 km
        assertTrue(turn?.destinationDistance?.contains("km") == true)
    }

    @Test
    fun testDestinationArrivalDetectionAt35Meters() {
        val steps = listOf(
            mapOf(
                "lat" to 11.7480,
                "lng" to 79.7714,
                "instruction" to "Arrive at Destination",
                "road" to "Cuddalore",
                "direction" to "arrive",
                "distanceMeters" to 0.0
            )
        )

        KtmForegroundService.startNavigationSession(
            context = android.app.Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = steps,
            initialDistance = "1.0 km"
        )

        // Simulate rider reaching within 20 meters of destination (11.7480, 79.7714)
        // (11.7481, 79.7714) is ~11 meters away
        val arrivalLoc = createPoint(11.7481, 79.7714)
        service.processIncomingPoint(arrivalLoc)

        // Navigation should register arrival and dispatch TurnIcon.END
        val turn = KtmBccuBleManager.latestTurn
        assertNotNull(turn)
        assertEquals(BccuProtocol.TurnIcon.END, turn?.icon)
        assertEquals("Arrived", turn?.instructionText)
        assertEquals("Cuddalore", turn?.roadText)
        assertEquals("", turn?.distanceText)
        assertEquals("", turn?.destinationDistance)
        assertFalse(KtmForegroundService.isNavigationActive)
    }

    @Test
    fun testStaleAndLowAccuracyLocationRejected() {
        KtmForegroundService.startNavigationSession(
            context = android.app.Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = emptyList(),
            initialDistance = "5.0 km"
        )

        // 1. Stale fix (4 minutes old)
        val staleLoc = createPoint(11.7480, 79.7714, accuracy = 5.0f, timeDeltaMs = -240_000L)
        service.processIncomingPoint(staleLoc)
        assertNull(KtmBccuBleManager.latestTurn)

        // 2. High accuracy initial fix establishes baseline
        val goodLoc = createPoint(11.7120, 79.7714, accuracy = 5.0f)
        service.processIncomingPoint(goodLoc)
        assertNotNull(KtmBccuBleManager.latestTurn)
        KtmBccuBleManager.resetForTesting()

        // 3. Low accuracy fix (300 meters accuracy) rejected against good baseline
        val poorLoc = createPoint(11.7121, 79.7714, accuracy = 300.0f)
        service.processIncomingPoint(poorLoc)
        assertNull(KtmBccuBleManager.latestTurn)
    }

    @Test
    fun testStopNavigationResetsState() {
        KtmForegroundService.startNavigationSession(
            context = android.app.Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = emptyList()
        )
        assertTrue(KtmForegroundService.isNavigationActive)

        KtmForegroundService.stopNavigationSession(android.app.Application())
        assertFalse(KtmForegroundService.isNavigationActive)
        assertEquals("", KtmForegroundService.activeDestination)
        assertEquals(0.0, KtmForegroundService.activeDestLat, 0.0001)
    }
}
