package com.readytonavigate.app

import android.app.Application
import android.app.Service
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.ServiceInfo
import android.os.Build
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Unit tests for Change 12 Step 2: Native Background Navigation Persistence & START_STICKY Restoration.
 */
class KtmBackgroundNavigationPersistenceTest {

    private lateinit var navPrefs: FakeSharedPreferences
    private lateinit var bccuPrefs: FakeSharedPreferences
    private lateinit var service: KtmForegroundService
    private var fixedNowMs: Long = 1_700_000_000_000L

    @Before
    fun setUp() {
        KtmForegroundService.resetForTesting()
        KtmBccuBleManager.resetForTesting()
        navPrefs = FakeSharedPreferences()
        bccuPrefs = FakeSharedPreferences()
        fixedNowMs = 1_700_000_000_000L
        KtmForegroundService.clockMillisProvider = { fixedNowMs }
        KtmForegroundService.navPrefsOverrideForTesting = navPrefs
        KtmForegroundService.bccuPrefsOverrideForTesting = bccuPrefs
        KtmBccuBleManager.setPreferencesForTesting(bccuPrefs)
        service = KtmForegroundService()
    }

    @After
    fun tearDown() {
        KtmForegroundService.resetForTesting()
        KtmBccuBleManager.resetForTesting()
    }

    private fun sampleSteps(): List<Map<String, Any>> = listOf(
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

    @Test
    fun test1_completeNavigationSessionJsonSerialization() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps(),
            initialDistance = "5.0 km",
            initialEta = "10 min",
            destinationAddress = "Cuddalore, Tamil Nadu"
        )

        val raw = navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null)
        assertNotNull(raw)
        val json = raw!!
        assertTrue(json.contains("\"nav_active\":true"))
        assertTrue(json.contains("\"session_id\":$fixedNowMs"))
        assertTrue(json.contains("\"destination\":\"Cuddalore\""))
        assertTrue(json.contains("\"destination_address\":\"Cuddalore, Tamil Nadu\""))
        assertTrue(json.contains("\"dest_lat\":11.748"))
        assertTrue(json.contains("\"dest_lng\":79.7714"))
        assertTrue(json.contains("\"current_step_idx\":0"))
        assertTrue(json.contains("\"started_at_ms\":$fixedNowMs"))
        assertTrue(json.contains("\"updated_at_ms\":$fixedNowMs"))
        assertTrue(json.contains("\"initial_distance\":\"5.0 km\""))
        assertTrue(json.contains("\"initial_eta\":\"10 min\""))
        assertTrue(json.contains("Turn right onto Beach Road"))
    }

    @Test
    fun test2_deserializationAndRestoration() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps(),
            initialDistance = "5.0 km",
            initialEta = "10 min",
            destinationAddress = "Cuddalore, TN"
        )

        // Simulate process death clearing all in-memory fields
        KtmForegroundService.clearRuntimeNavigationState()
        assertFalse(KtmForegroundService.isNavigationActive)
        assertTrue(KtmForegroundService.activeSteps.isEmpty())

        assertTrue(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertTrue(KtmForegroundService.isNavigationActive)
        assertEquals("Cuddalore", KtmForegroundService.activeDestination)
        assertEquals("Cuddalore, TN", KtmForegroundService.activeDestinationAddress)
        assertEquals(11.7480, KtmForegroundService.activeDestLat, 0.0001)
        assertEquals(79.7714, KtmForegroundService.activeDestLng, 0.0001)
        assertEquals("5.0 km", KtmForegroundService.activeInitialDistance)
        assertEquals("10 min", KtmForegroundService.activeInitialEta)
    }

    @Test
    fun test3_destinationCoordinatesValidation() {
        assertFalse(KtmForegroundService.isValidCoordinate(0.0, 0.0))
        assertFalse(KtmForegroundService.isValidCoordinate(Double.NaN, 79.7))
        assertFalse(KtmForegroundService.isValidCoordinate(91.0, 79.7))
        assertFalse(KtmForegroundService.isValidCoordinate(11.7, 181.0))
        assertTrue(KtmForegroundService.isValidCoordinate(37.3308, -122.0074))

        val invalidJson =
            "{\"nav_active\":true,\"session_id\":1,\"destination\":\"Nowhere\",\"dest_lat\":0.0,\"dest_lng\":0.0,\"current_step_idx\":0,\"started_at_ms\":$fixedNowMs,\"updated_at_ms\":$fixedNowMs,\"steps\":[]}"
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, invalidJson).commit()

        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test4_routeStepSerializationAndRestoration() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        assertTrue(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertEquals(2, KtmForegroundService.activeSteps.size)
        assertEquals("Turn right onto Beach Road", KtmForegroundService.activeSteps[0].instruction)
        assertEquals("Beach Road", KtmForegroundService.activeSteps[0].road)
        assertEquals("right", KtmForegroundService.activeSteps[0].direction)
        assertEquals(400.0, KtmForegroundService.activeSteps[0].distanceMeters, 0.01)
    }

    @Test
    fun test5_correctCurrentStepIdxRestorationAfterAdvancement() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )

        // Rider reaches within 30m of step 0 (11.7450, 79.7680) -> advances to step 1
        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(
                latitude = 11.74505,
                longitude = 79.76805,
                accuracy = 5.0f,
                speed = 10.0f,
                time = System.currentTimeMillis()
            )
        )
        assertEquals(1, KtmForegroundService.currentStepIdx)

        KtmForegroundService.clearRuntimeNavigationState()
        assertTrue(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertEquals(1, KtmForegroundService.currentStepIdx)
    }

    @Test
    fun test6_nullIntentStartStickyRestoration() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        val result = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_STICKY, result)
        assertTrue(KtmForegroundService.isNavigationActive)
        assertEquals("Cuddalore", KtmForegroundService.activeDestination)
        assertEquals(2, KtmForegroundService.activeSteps.size)
    }

    @Test
    fun test7_invalidOrCorruptSessionRejected() {
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, "{not valid json").commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test8_sessionOlderThan8HoursRejected() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        // Advance clock by 8 hours + 1 second; keep updated_at_ms inside 2h? No, sessionAge > 8h must reject
        fixedNowMs += KtmForegroundService.MAX_SESSION_AGE_MS + 1000L
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test9_lastUpdateOlderThan2HoursRejected() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        // Advance clock by 2 hours + 1 second (within 8h session limit, but > 2h since update)
        fixedNowMs += KtmForegroundService.MAX_UPDATE_AGE_MS + 1000L
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test10_explicitBleStopBlocksRestoration() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        bccuPrefs.edit().putBoolean("explicit_ble_disconnect", true).commit()

        val result = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_NOT_STICKY, result)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test11_actionStopNavigationClearsPersistedSession() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        assertNotNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))

        val res = service.handleStartCommandForTesting(action = KtmForegroundService.ACTION_STOP_NAVIGATION)
        assertEquals(Service.START_NOT_STICKY, res)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test12_actionStopBluetoothClearsPersistedSessionAndPreservesExplicitStop() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        val res = service.handleStartCommandForTesting(action = KtmForegroundService.ACTION_STOP_BLUETOOTH)
        assertEquals(Service.START_NOT_STICKY, res)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
        assertTrue(bccuPrefs.getBoolean("explicit_ble_disconnect", false))
    }

    @Test
    fun test13_destinationArrivalClearsPersistedSession() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        assertNotNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))

        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(
                latitude = 11.7481,
                longitude = 79.7714,
                accuracy = 5.0f,
                speed = 8.0f,
                time = System.currentTimeMillis()
            )
        )
        assertFalse(KtmForegroundService.isNavigationActive)
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test14_temporaryBleDisconnectPreservesNavigationSession() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )

        KtmBccuBleManager.disconnect(explicit = false, stopForegroundService = false)
        assertTrue(KtmForegroundService.isNavigationActive)
        assertNotNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
        assertFalse(bccuPrefs.getBoolean("explicit_ble_disconnect", false))
    }

    @Test
    fun test15_stalePreKillGpsFixIsNeverReusedAfterRestoration() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        service.setCurrentBestPointForTesting(
            KtmForegroundService.LocationPoint(11.7400, 79.7600, time = System.currentTimeMillis())
        )

        // Simulate process death & null-intent restoration
        KtmForegroundService.clearRuntimeNavigationState()
        service.onStartCommand(null, 0, 1)

        assertNull(service.getCurrentBestPointForTesting())
        assertNull(KtmBccuBleManager.latestTurn)

        // Feeding a stale pre-kill GPS point (> 180s old) must be rejected and not emit a turn
        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(
                latitude = 11.7400,
                longitude = 79.7600,
                accuracy = 5.0f,
                speed = 10.0f,
                time = System.currentTimeMillis() - 200_000L
            )
        )
        assertNull(KtmBccuBleManager.latestTurn)
    }

    @Test
    fun test16_freshGpsFixResumesNavigationFromSavedStep() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        // Advance to step 1 before kill
        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(11.74505, 79.76805, accuracy = 5.0f, speed = 10.0f, time = System.currentTimeMillis())
        )
        assertEquals(1, KtmForegroundService.currentStepIdx)
        KtmBccuBleManager.resetForTesting()
        KtmBccuBleManager.setPreferencesForTesting(bccuPrefs)

        // Simulate process death & restoration
        KtmForegroundService.clearRuntimeNavigationState()
        service.onStartCommand(null, 0, 1)
        assertNull(KtmBccuBleManager.latestTurn)

        // Fresh GPS fix 500m away from destination resumes from step 1
        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(
                latitude = 11.7435,
                longitude = 79.7714,
                accuracy = 5.0f,
                speed = 11.0f,
                time = System.currentTimeMillis()
            )
        )
        val turn = KtmBccuBleManager.latestTurn
        assertNotNull(turn)
        assertEquals("Arrive at Cuddalore", turn?.instructionText)
    }

    @Test
    fun test17_onDestroyDoesNotClearPersistedSessionAndDuplicateInitDoesNotDuplicate() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )

        val sid = KtmForegroundService.activeSessionId
        service.handleStartCommandForTesting(
            action = KtmForegroundService.ACTION_START_NAVIGATION,
            isNullStickyIntent = false,
            intentSessionId = sid
        )
        service.handleStartCommandForTesting(
            action = KtmForegroundService.ACTION_START_NAVIGATION,
            isNullStickyIntent = false,
            intentSessionId = sid
        )
        assertTrue(KtmForegroundService.isNavigationActive)

        service.onDestroy()
        // Persisted session must remain recoverable after onDestroy()
        assertNotNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test18_missingLocationPermissionStartsConnectedDeviceOnlyAndDoesNotStartGpsNavigation() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        var observedServiceType = -1
        KtmForegroundService.sdkIntOverrideForTesting = Build.VERSION_CODES.UPSIDE_DOWN_CAKE
        KtmForegroundService.locationPermissionOverrideForTesting = false
        KtmForegroundService.startForegroundOverrideForTesting = { _, _, type ->
            observedServiceType = type
        }

        val res = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_NOT_STICKY, res)
        assertEquals(ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE, observedServiceType)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertFalse(service.isLocationUpdatesRegisteredForTesting())
    }

    @Test
    fun test19_locationPermissionGrantedIncludesLocationTypeAndStartsNavigation() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        var observedServiceType = -1
        KtmForegroundService.sdkIntOverrideForTesting = Build.VERSION_CODES.UPSIDE_DOWN_CAKE
        KtmForegroundService.locationPermissionOverrideForTesting = true
        KtmForegroundService.startForegroundOverrideForTesting = { _, _, type ->
            observedServiceType = type
        }

        val res = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_STICKY, res)
        assertTrue((observedServiceType and ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) != 0)
        assertTrue(KtmForegroundService.isNavigationActive)
    }

    @Test
    fun test20_securityExceptionDuringRestorationStopsNavigationAndClearsStickyRetry() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        KtmForegroundService.sdkIntOverrideForTesting = Build.VERSION_CODES.UPSIDE_DOWN_CAKE
        KtmForegroundService.locationPermissionOverrideForTesting = true
        KtmForegroundService.startForegroundOverrideForTesting = { _, _, type ->
            if ((type and ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) != 0) {
                throw SecurityException("Background location FGS denied on Android 14+")
            }
        }

        val res = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_NOT_STICKY, res)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertFalse(service.isLocationUpdatesRegisteredForTesting())
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test21_foregroundServiceStartFailureStopsNavigationAndReturnsNotSticky() {
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        KtmForegroundService.clearRuntimeNavigationState()

        KtmForegroundService.locationPermissionOverrideForTesting = true
        KtmForegroundService.startForegroundOverrideForTesting = { _, _, _ ->
            throw IllegalStateException("Simulated ForegroundServiceStartNotAllowedException")
        }

        val res = service.onStartCommand(null, 0, 1)
        assertEquals(Service.START_NOT_STICKY, res)
        assertFalse(KtmForegroundService.isNavigationActive)
        assertFalse(service.isLocationUpdatesRegisteredForTesting())
        assertNull(navPrefs.getString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, null))
    }

    @Test
    fun test22_commitFailureOnSessionStartAndStepAdvanceAndCleanupAreDetectedSafely() {
        val failingPrefs = FailingCommitSharedPreferences(navPrefs)
        KtmForegroundService.navPrefsOverrideForTesting = failingPrefs

        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "Cuddalore",
            destLat = 11.7480,
            destLng = 79.7714,
            steps = sampleSteps()
        )
        assertFalse(KtmForegroundService.lastPersistSucceeded)

        // Step advance when commit() fails
        service.processIncomingPoint(
            KtmForegroundService.LocationPoint(11.74505, 79.76805, accuracy = 5.0f, speed = 10.0f, time = System.currentTimeMillis())
        )
        assertEquals(1, KtmForegroundService.currentStepIdx)
        assertFalse(KtmForegroundService.lastPersistSucceeded)

        // Stop/cleanup when commit() fails must not report durable clear success
        val sid = KtmForegroundService.activeSessionId
        KtmForegroundService.stopNavigationSession(Application())
        assertFalse(KtmForegroundService.lastClearSucceeded)
        assertFalse(KtmForegroundService.isNavigationActive)

        // Even if underlying prefs retained JSON, in-memory tombstone blocks same-process restore
        KtmForegroundService.navPrefsOverrideForTesting = navPrefs
        navPrefs.edit().putString(
            KtmForegroundService.BG_NAV_SESSION_JSON_KEY,
            "{\"nav_active\":true,\"session_id\":$sid,\"destination\":\"Cuddalore\",\"destination_address\":\"\",\"dest_lat\":11.748,\"dest_lng\":79.7714,\"current_step_idx\":0,\"started_at_ms\":$fixedNowMs,\"updated_at_ms\":$fixedNowMs,\"initial_distance\":\"\",\"initial_eta\":\"\",\"steps\":[{\"lat\":11.745,\"lng\":79.768,\"instruction\":\"Go\",\"road\":\"Rd\",\"direction\":\"straight\",\"distanceMeters\":100.0}]}"
        ).commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))
    }

    @Test
    fun test23_jsonRoundTripEscapesAndTamilUnicodePreserved() {
        val specialDest = "மதுரை மீனாட்சி \"Temple\" \\ Main\nLine\tTab\bBack\u000CForm"
        val steps = listOf(
            mapOf(
                "lat" to 9.9195,
                "lng" to 78.1193,
                "instruction" to "Turn \"Left\" \\ கோவில்\nNext\tStep",
                "road" to "West Tower St\b\u000C",
                "direction" to "left",
                "distanceMeters" to 250.5
            )
        )
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = specialDest,
            destLat = 9.9195,
            destLng = 78.1193,
            steps = steps
        )
        KtmForegroundService.clearRuntimeNavigationState()

        assertTrue(KtmForegroundService.restorePersistedNavigationSession(Application()))
        assertEquals(specialDest, KtmForegroundService.activeDestination)
        assertEquals("Turn \"Left\" \\ கோவில்\nNext\tStep", KtmForegroundService.activeSteps[0].instruction)
        assertEquals("West Tower St\b\u000C", KtmForegroundService.activeSteps[0].road)
    }

    @Test
    fun test24_jsonParserRejectsTrailingGarbageTruncatedUnicodeNaNInfAndIncompleteSteps() {
        val validJson =
            "{\"nav_active\":true,\"session_id\":10,\"destination\":\"Madurai\",\"destination_address\":\"\",\"dest_lat\":9.9195,\"dest_lng\":78.1193,\"current_step_idx\":0,\"started_at_ms\":$fixedNowMs,\"updated_at_ms\":$fixedNowMs,\"initial_distance\":\"\",\"initial_eta\":\"\",\"steps\":[{\"lat\":9.9195,\"lng\":78.1193,\"instruction\":\"Go\",\"road\":\"Rd\",\"direction\":\"straight\",\"distanceMeters\":10.0}]}"

        // 1. Trailing garbage
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, "$validJson GARBAGE").commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))

        // 2. Truncated \uXXXX escape
        val truncatedU = validJson.replace("\"Madurai\"", "\"Mad\\u12\"")
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, truncatedU).commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))

        // 3. NaN / Infinity in JSON
        val nanJson = validJson.replace("9.9195", "NaN")
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, nanJson).commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))

        val infJson = validJson.replace("10.0", "1e999")
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, infJson).commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))

        // 4. Incomplete step missing 'instruction'
        val incompleteStep = validJson.replace("\"instruction\":\"Go\",", "")
        navPrefs.edit().putString(KtmForegroundService.BG_NAV_SESSION_JSON_KEY, incompleteStep).commit()
        assertFalse(KtmForegroundService.restorePersistedNavigationSession(Application()))

        // 5. Reject non-finite serialization
        KtmForegroundService.startNavigationSession(
            context = Application(),
            destination = "BadCoords",
            destLat = Double.NaN,
            destLng = 78.1,
            steps = sampleSteps()
        )
        assertFalse(KtmForegroundService.lastPersistSucceeded)
    }

    private class FailingCommitSharedPreferences(
        private val delegate: SharedPreferences
    ) : SharedPreferences by delegate {
        override fun edit(): SharedPreferences.Editor = FailingEditor(delegate.edit())

        private class FailingEditor(
            private val editor: SharedPreferences.Editor
        ) : SharedPreferences.Editor by editor {
            override fun putString(key: String?, value: String?): SharedPreferences.Editor {
                editor.putString(key, value)
                return this
            }

            override fun putLong(key: String?, value: Long): SharedPreferences.Editor {
                editor.putLong(key, value)
                return this
            }

            override fun remove(key: String?): SharedPreferences.Editor {
                editor.remove(key)
                return this
            }

            override fun commit(): Boolean = false
        }
    }
}
