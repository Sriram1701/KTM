package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Tests for Sticky Notification STOP Button & Explicit Disconnect / Manual Reconnect Lifecycle
 */
class KtmStickyNotificationStopTest {

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
    }

    @Test
    fun test1_stopDisconnectsActiveBleAndPreservesCredentialsAndAddress() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        val fakeKeys = List(16) { ByteArray(16) { (it + 1).toByte() } }
        val session = KtmBccuBleManager.BccuSession(10L, bikeId, addr, "KTM Duke 390")

        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setSessionKeysForTesting(fakeKeys)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        // Simulate Notification STOP action
        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)

        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
        assertTrue(KtmBccuBleManager.isExplicitDisconnectForTesting())
        // Saved bike info, session keys, and device address remain preserved
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
        assertEquals(addr, KtmBccuBleManager.currentDeviceAddress)
        assertNotNull(KtmBccuBleManager.getSessionKeysForTesting())
        assertEquals(16, KtmBccuBleManager.getSessionKeysForTesting()!!.size)
    }

    @Test
    fun test2_stopCancelsReconnectAndBlocksBackgroundAutoReconnect() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setReconnectAttemptForTesting(3)

        // Trigger explicit STOP disconnect
        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)

        assertEquals(0, KtmBccuBleManager.getReconnectAttemptForTesting())
        assertNull(KtmBccuBleManager.getReconnectRunnableForTesting())
        assertTrue(KtmBccuBleManager.isExplicitDisconnectForTesting())

        // Background auto-reconnect triggers must be suppressed while stopped
        KtmBccuBleManager.triggerAutoReconnectForTesting("Test retry after STOP")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
        assertNull(KtmBccuBleManager.getReconnectRunnableForTesting())

        KtmBccuBleManager.handleAclConnected(addr, "KTM Duke 390")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)

        KtmBccuBleManager.connect(addr, "KTM Duke 390", auto = true, bikeId = bikeId)
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
        assertTrue(KtmBccuBleManager.isExplicitDisconnectForTesting())
    }

    @Test
    fun test3_manualConnectClearsExplicitStopAndRestoresConnection() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)

        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(KtmBccuBleManager.isExplicitDisconnectForTesting())

        // User opens app and explicitly presses Connect (auto = false)
        KtmBccuBleManager.connect(addr, "KTM Duke 390", auto = false, bikeId = bikeId)

        assertFalse(KtmBccuBleManager.isExplicitDisconnectForTesting())
        assertEquals(KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals(addr, KtmBccuBleManager.lastConnectedAddressForTesting)
        assertEquals(false, KtmBccuBleManager.lastConnectedAutoFlagForTesting)
    }

    @Test
    fun test4_foregroundServiceStopActionConstantDefined() {
        assertEquals(
            "com.readytonavigate.app.action.STOP_BLUETOOTH",
            KtmForegroundService.ACTION_STOP_BLUETOOTH
        )
        assertFalse(KtmForegroundService.isRunning)
    }

    @Test
    fun test5_explicitStopPersistsAcrossReinitAndClearedOnlyByManualConnect() {
        val mockPrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(mockPrefs)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-duke-390")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:02")

        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(mockPrefs.getBoolean("explicit_ble_disconnect", false))

        // Repeated STOP is safe and keeps persisted flag true
        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(mockPrefs.getBoolean("explicit_ble_disconnect", false))

        // Simulate startup auto-connect check while explicit stop is active
        KtmBccuBleManager.scheduleStartupConnectForTesting("AA:BB:CC:DD:EE:02", "KTM Duke 390")
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:02", "KTM Duke 390", auto = true, bikeId = "bike-duke-390")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
        assertTrue(mockPrefs.getBoolean("explicit_ble_disconnect", false))

        // Manual Connect clears persisted STOP flag
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:02", "KTM Duke 390", auto = false, bikeId = "bike-duke-390")
        assertFalse(KtmBccuBleManager.isExplicitDisconnectForTesting())
        assertFalse(mockPrefs.getBoolean("explicit_ble_disconnect", true))
    }

    @Test
    fun test6_temporaryDisconnectWithoutStopAllowsAutoReconnect() {
        val mockPrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(mockPrefs)
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setCurrentSessionForTesting(KtmBccuBleManager.BccuSession(11L, bikeId, addr, "KTM Duke 390"))
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        // Temporary link loss (explicit = false) must NOT set explicitDisconnect
        KtmBccuBleManager.disconnect(explicit = false, stopForegroundService = false)
        assertFalse(KtmBccuBleManager.isExplicitDisconnectForTesting())
        assertFalse(mockPrefs.getBoolean("explicit_ble_disconnect", false))

        // Auto-reconnect (auto = true) is still allowed
        KtmBccuBleManager.connect(addr, "KTM Duke 390", auto = true, bikeId = bikeId)
        assertEquals(KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals(true, KtmBccuBleManager.lastConnectedAutoFlagForTesting)
    }

    @Test
    fun test7_isExplicitDisconnectReflectsStopAndManualConnect() {
        val mockPrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(mockPrefs)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-1")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:01")

        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(KtmBccuBleManager.isExplicitDisconnect)

        // Auto-connect attempt must not clear isExplicitDisconnect
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:01", "KTM Duke 390", auto = true, bikeId = "bike-1")
        assertTrue(KtmBccuBleManager.isExplicitDisconnect)

        // Manual connect clears isExplicitDisconnect
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:01", "KTM Duke 390", auto = false, bikeId = "bike-1")
        assertFalse(KtmBccuBleManager.isExplicitDisconnect)
    }
}
