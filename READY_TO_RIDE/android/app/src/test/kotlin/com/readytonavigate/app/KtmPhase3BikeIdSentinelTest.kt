package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Phase 3 – Change 1 Unit Tests:
 * Native 'unregistered' Bike ID Sentinel Fix & Safe Connection Guard.
 */
class KtmPhase3BikeIdSentinelTest {

    private lateinit var fakePrefs: FakeSharedPreferences

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        fakePrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
    }

    private fun generateDummyKeys(): List<ByteArray> {
        return List(16) { index ->
            ByteArray(16) { byteIndex -> (index + byteIndex).toByte() }
        }
    }

    @Test
    fun testCleanBikeId_UnregisteredLowercase_ReturnsNull() {
        assertNull(KtmBccuBleManager.cleanBikeId("unregistered"))
        assertNull(KtmBccuBleManager.cleanBikeId("  unregistered  "))
        assertNull(KtmBccuBleManager.cleanBikeId("BIKE_unregistered"))
    }

    @Test
    fun testCleanBikeId_UnregisteredUppercase_ReturnsNull() {
        assertNull(KtmBccuBleManager.cleanBikeId("UNREGISTERED"))
        assertNull(KtmBccuBleManager.cleanBikeId("UnRegistered"))
        assertNull(KtmBccuBleManager.cleanBikeId("BIKE_UNREGISTERED"))
    }

    @Test
    fun testCleanBikeId_EmptyAndBlank_ReturnsNull() {
        assertNull(KtmBccuBleManager.cleanBikeId(null))
        assertNull(KtmBccuBleManager.cleanBikeId(""))
        assertNull(KtmBccuBleManager.cleanBikeId("   "))
        assertNull(KtmBccuBleManager.cleanBikeId("BIKE_   "))
    }

    @Test
    fun testCleanBikeId_ValidRegisteredIds_Preserved() {
        assertEquals("bike-1", KtmBccuBleManager.cleanBikeId("bike-1"))
        assertEquals("duke-250-gen3", KtmBccuBleManager.cleanBikeId("  duke-250-gen3  "))
        assertEquals("duke-390", KtmBccuBleManager.cleanBikeId("BIKE_duke-390"))
    }

    @Test
    fun testSetActiveBike_Unregistered_ClearsPrefActiveBikeId() {
        KtmBccuBleManager.setActiveBike("bike-alpha")
        assertEquals("bike-alpha", KtmBccuBleManager.currentBikeId)
        assertEquals("bike-alpha", fakePrefs.getString("active_bike_id", null))

        // Send unregistered sentinel
        KtmBccuBleManager.setActiveBike("unregistered")

        assertNull(KtmBccuBleManager.currentBikeId)
        assertNull(KtmBccuBleManager.currentStableIdentity)
        assertNull(fakePrefs.getString("active_bike_id", null))
    }

    @Test
    fun testSetActiveBike_Unregistered_PreservesExistingSessionKeysAndIdentity() {
        val keys = generateDummyKeys()
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:FF")
        KtmBccuBleManager.persistSessionKeys("bike-alpha", keys)

        val storedKeyBefore = fakePrefs.getString("session_keys_BIKE_bike-alpha", null)
        val storedIdentityBefore = fakePrefs.getString("bike_identity_bike-alpha", null)
        assertNotNull(storedKeyBefore)
        assertEquals("AA:BB:CC:DD:EE:FF", storedIdentityBefore)

        // Switch to unregistered
        KtmBccuBleManager.setActiveBike("unregistered")

        // Stored per-bike credentials and identity mapping must remain completely intact
        assertEquals(storedKeyBefore, fakePrefs.getString("session_keys_BIKE_bike-alpha", null))
        assertEquals(storedIdentityBefore, fakePrefs.getString("bike_identity_bike-alpha", null))
        assertNotNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-alpha"))
    }

    @Test
    fun testConnect_RejectsInvalidAndUnregisteredBikeIds() {
        // 1. Explicit "unregistered"
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM DUKE", bikeId = "unregistered")
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.currentSession)
        assertNull(KtmBccuBleManager.lastConnectedAddressForTesting)

        // 2. Blank / empty
        KtmBccuBleManager.resetForTesting()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM DUKE", bikeId = "   ")
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.currentSession)

        // 3. Null with no active bike in prefs
        KtmBccuBleManager.resetForTesting()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM DUKE", bikeId = null)
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.currentSession)
    }

    @Test
    fun testConnect_ValidRegisteredBikeId_ProceedsNormally() {
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM 250 DUKE", bikeId = "bike-duke-250")

        assertEquals(KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals("AA:BB:CC:DD:EE:FF", KtmBccuBleManager.lastConnectedAddressForTesting)
        assertEquals("bike-duke-250", KtmBccuBleManager.currentBikeId)
        assertNotNull(KtmBccuBleManager.currentSession)
        assertEquals("bike-duke-250", KtmBccuBleManager.currentSession?.bikeId)
    }

    @Test
    fun testDeleteLastRemainingBike_UnregisteredClearsPrefRejectsConnectPreservesHistory() {
        val keys = generateDummyKeys()
        KtmBccuBleManager.setActiveBike("bike-last")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:FF")
        KtmBccuBleManager.persistSessionKeys("bike-last", keys)

        assertEquals("bike-last", fakePrefs.getString("active_bike_id", null))
        val savedKeysBefore = fakePrefs.getString("session_keys_BIKE_bike-last", null)
        val savedIdentityBefore = fakePrefs.getString("bike_identity_bike-last", null)
        assertNotNull(savedKeysBefore)
        assertEquals("AA:BB:CC:DD:EE:FF", savedIdentityBefore)

        // Flutter deletes last bike and sends 'unregistered'
        KtmBccuBleManager.setActiveBike("unregistered")

        // Native active bike preference is cleared
        assertNull(fakePrefs.getString("active_bike_id", null))
        assertNull(KtmBccuBleManager.currentBikeId)
        assertNull(KtmBccuBleManager.currentStableIdentity)

        // Attempting BLE connect without a registered bike is rejected
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", bikeId = null)
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.currentSession)

        // Historical session keys and bike identity remain untouched
        assertEquals(savedKeysBefore, fakePrefs.getString("session_keys_BIKE_bike-last", null))
        assertEquals(savedIdentityBefore, fakePrefs.getString("bike_identity_bike-last", null))
    }

    @Test
    fun testStartupAutoConnect_BlockedWhileAwaitingFlutterSync_EvenWithStaleBikeId() {
        // Stale bike ID persisted in prefs from previous run
        fakePrefs.edit().putString("active_bike_id", "bike-stale-a").apply()
        KtmBccuBleManager.setAwaitingFlutterSyncForTesting(true)

        // Native auto-connect fires before Flutter sync completes
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-stale-a")

        // Must be deferred; no session created and no connect address recorded
        assertTrue(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        assertNull(KtmBccuBleManager.currentSession)
        assertNull(KtmBccuBleManager.lastConnectedAddressForTesting)
    }

    @Test
    fun testStartupHandshake_FlutterAuthoritativeSyncUnblocksValidBikeAndRejectsStale() {
        // Stale bike A in native prefs
        fakePrefs.edit().putString("active_bike_id", "bike-stale-a").apply()
        KtmBccuBleManager.setAwaitingFlutterSyncForTesting(true)

        // 1. Pre-sync auto-connect is blocked
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-stale-a")
        assertNull(KtmBccuBleManager.currentSession)

        // 2. Flutter finishes _loadPersistedBikes() and sends authoritative bike B
        KtmBccuBleManager.setActiveBike("bike-auth-b")
        assertFalse(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        assertEquals("bike-auth-b", KtmBccuBleManager.currentBikeId)
        assertEquals("bike-auth-b", fakePrefs.getString("active_bike_id", null))

        // 3. Valid restored bike reconnects automatically after synchronization
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-auth-b")
        assertEquals(KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertNotNull(KtmBccuBleManager.currentSession)
        assertEquals("bike-auth-b", KtmBccuBleManager.currentSession?.bikeId)
    }

    @Test
    fun testStartupHandshake_FlutterUnregisteredSyncPreventsConnect() {
        fakePrefs.edit().putString("active_bike_id", "bike-stale-a").apply()
        KtmBccuBleManager.setAwaitingFlutterSyncForTesting(true)

        // Flutter reports empty/unregistered garage
        KtmBccuBleManager.setActiveBike("unregistered")
        assertFalse(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        assertNull(KtmBccuBleManager.currentBikeId)
        assertNull(fakePrefs.getString("active_bike_id", null))

        // Auto-connect must still be rejected
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = null)
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.currentSession)
    }

    @Test
    fun testInitIdempotency_HeadlessFirstThenMainActivity_CancelsHeadlessConnectAndAwaitsFlutter() {
        // 1. Headless service initializes first (waitForFlutterSync = false) with stale persisted bike
        fakePrefs.edit().putString("active_bike_id", "bike-stale-headless").apply()
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-stale-headless")
        KtmBccuBleManager.setAwaitingFlutterSyncForTesting(false)
        KtmBccuBleManager.scheduleStartupConnectForTesting("AA:BB:CC:DD:EE:FF", "KTM3331")
        assertTrue(KtmBccuBleManager.hasPendingStartupConnectForTesting())

        // 2. MainActivity launches in same process and calls init(..., waitForFlutterSync = true)
        KtmBccuBleManager.cancelPendingStartupConnectAndAwaitFlutter()

        // Pending headless startup connect must be cancelled and awaitingFlutterSync enabled
        assertFalse(KtmBccuBleManager.hasPendingStartupConnectForTesting())
        assertTrue(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())

        // Any pre-sync auto-connect attempt must be blocked
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-stale-headless")
        assertNull(KtmBccuBleManager.currentSession)

        // 3. Flutter syncs authoritative bike -> unblocks
        KtmBccuBleManager.setActiveBike("bike-flutter-auth")
        assertFalse(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-flutter-auth")
        assertEquals("bike-flutter-auth", KtmBccuBleManager.currentSession?.bikeId)
    }

    @Test
    fun testInitIdempotency_MainActivityFirstThenHeadless_PreservesAwaitingFlutterSync() {
        // 1. MainActivity initializes first (waitForFlutterSync = true)
        KtmBccuBleManager.setAwaitingFlutterSyncForTesting(true)

        // 2. Headless service later calls init(..., waitForFlutterSync = false) -> else-if branch not taken
        // awaitingFlutterSync must remain true until Flutter calls setActiveBike()
        assertTrue(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:FF", name = "KTM3331", auto = true, bikeId = "bike-any")
        assertNull(KtmBccuBleManager.currentSession)
    }
}
