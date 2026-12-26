package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Phase 5 Issue 3: Unexpected BLE Disconnection Lifecycle & ACL Tests
 */
class KtmPhase5BleLifecycleTest {

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
    }

    @Test
    fun test1_reinitAndAwaitFlutterSyncDoesNotDisconnectHealthyBle() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        val session = KtmBccuBleManager.BccuSession(1L, bikeId, addr, "KTM Duke 390")
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        // Simulate Activity recreation calling cancelPendingStartupConnectAndAwaitFlutter()
        KtmBccuBleManager.cancelPendingStartupConnectAndAwaitFlutter()

        assertEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertFalse(KtmBccuBleManager.isAwaitingFlutterSyncForTesting())
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
    }

    @Test
    fun test2_googleMapsNotificationProcessingDoesNotInvalidateBleSession() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        val session = KtmBccuBleManager.BccuSession(2L, bikeId, addr, "KTM Duke 390")
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        val navService = KtmNavListenerService()
        val parsed = navService.parseNavigationComponents(
            title = "Turn right onto Anna Salai",
            text = "In 350 m • 18 min • 7.4 km",
            subText = "Anna Salai",
            bigText = ""
        )
        val icon = KtmBccuBleManager.parseTurnIcon("${parsed.instruction} ${parsed.road}")
        KtmBccuBleManager.sendTurn(
            icon = icon,
            distanceText = parsed.distance,
            roadText = parsed.road,
            instructionText = parsed.instruction,
            destinationEta = parsed.destinationEta,
            destinationDistance = parsed.destinationDistance
        )
        KtmBccuBleManager.clearNavigation()

        assertEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
        assertEquals(addr, KtmBccuBleManager.currentDeviceAddress)
    }

    @Test
    fun test3_duplicateSetActiveBikeSameIdPreservesConnectedSession() {
        val bikeId = "bike-duke-390"
        val addr = "AA:BB:CC:DD:EE:02"
        val session = KtmBccuBleManager.BccuSession(3L, bikeId, addr, "KTM Duke 390")
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(addr)
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        // Calling setActiveBike with the already-active bikeId must be a safe no-op
        KtmBccuBleManager.setActiveBike(bikeId)

        assertEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
        assertEquals(addr, KtmBccuBleManager.currentDeviceAddress)
    }

    @Test
    fun test4_and_5_secondaryAclDisconnectIgnoredWhileMatchingBleDisconnectTriggersCleanup() {
        val bikeId = "bike-duke-390"
        val bleAddr = "AA:BB:CC:DD:EE:02"
        val classicAddr = "AA:BB:CC:DD:EE:01"
        val session = KtmBccuBleManager.BccuSession(4L, bikeId, bleAddr, "KTM Duke 390")
        val fakeKeys = List(16) { ByteArray(16) { (it + 1).toByte() } }

        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bleAddr)
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setSessionKeysForTesting(fakeKeys)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        // Secondary Classic MAC ACL disconnect must NOT tear down healthy BLE GATT session
        KtmBccuBleManager.handleAclDisconnected(classicAddr, "KTM Duke 390")
        assertEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
        assertNotNull(KtmBccuBleManager.getSessionKeysForTesting())

        // Genuine matching BLE address ACL disconnect cleans session and preserves bikeId & keys
        KtmBccuBleManager.handleAclDisconnected(bleAddr, "KTM Duke 390")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
        assertFalse(KtmBccuBleManager.isExplicitDisconnectForTesting())
        assertEquals(bikeId, KtmBccuBleManager.currentBikeId)
        assertNotNull(KtmBccuBleManager.getSessionKeysForTesting())
    }
}
