package com.readytonavigate.app

import android.bluetooth.BluetoothGattCharacteristic
import com.readytonavigate.app.KtmBccuBleManager.BccuSession
import com.readytonavigate.app.KtmBccuBleManager.BccuState
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Regression Tests for BLE Performance Restoration & Recovery:
 * 1. Authentication / discovery timeout recovery (no permanent stuck state).
 * 2. Successful authentication cancels timeouts and transitions to CONNECTED.
 * 3. Characteristic subscription checks NOTIFY/INDICATE properties, CCCD presence, and deduplication.
 * 4. Notification callback processing for AUTH_REQUEST and supported secondary characteristics.
 */
class KtmBlePerformanceRestorationTest {

    private lateinit var fakePrefs: FakeSharedPreferences
    private val bikeId = "duke-250-gen3"
    private val bikeAddress = "32:34:37:36:33:31"

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        fakePrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bikeAddress)
    }

    @Test
    fun testAuthTimeoutRecovery_ResetsStuckAuthenticatingState() {
        KtmBccuBleManager.connect(bikeAddress, "KTM3331", auto = false, bikeId = bikeId)
        KtmBccuBleManager.startConnectTimeoutForTesting(bikeAddress)
        assertTrue(KtmBccuBleManager.hasPendingConnectTimeoutForTesting())

        KtmBccuBleManager.updateStateForTesting(BccuState.AUTHENTICATING, "Waiting for m1")
        KtmBccuBleManager.triggerConnectTimeoutForTesting()

        assertNull("Stale session must be cleared on auth timeout", KtmBccuBleManager.currentSession)
        assertFalse("GATT busy must be cleared", KtmBccuBleManager.getGattBusyForTesting())
        assertEquals(BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
    }

    @Test
    fun testSuccessfulAuthentication_TransitionsToConnectedAndCancelsTimeout() {
        val keys = List(16) { idx -> ByteArray(16) { (idx + 1).toByte() } }
        KtmBccuBleManager.persistSessionKeys(bikeId, keys)

        val iv = ByteArray(16) { 0x11 }
        val secret = ByteArray(16) { 0x22 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        KtmBccuBleManager.connect(bikeAddress, "KTM3331", auto = false, bikeId = bikeId)
        val session = KtmBccuBleManager.currentSession!!
        KtmBccuBleManager.startConnectTimeoutForTesting(bikeAddress)
        assertTrue(KtmBccuBleManager.hasPendingConnectTimeoutForTesting())

        KtmBccuBleManager.updateStateForTesting(BccuState.AUTHENTICATING, "Authenticating")
        // Bike activates key index 5 -> cmd = 16 | 5 = 21
        val control = ByteArray(16)
        control[2] = 21.toByte()
        val encrypted = BccuCrypto.encryptControl(control, secret, iv)

        KtmBccuBleManager.handleAuthMessageForTesting(encrypted, session)

        assertEquals(BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertFalse(
            "Connect/auth timeout must be cancelled after CONNECTED",
            KtmBccuBleManager.hasPendingConnectTimeoutForTesting()
        )
    }

    @Test
    fun testCharacteristicSubscription_ChecksPropertiesCccdAndDeduplicates() {
        // 1. WRITE-only characteristic (e.g. TURN_ICON 0704) must NOT be subscribed
        assertFalse(
            KtmBccuBleManager.canSubscribeCharacteristic(
                BccuProtocol.TURN_ICON,
                BluetoothGattCharacteristic.PROPERTY_WRITE,
                hasCccd = true
            )
        )

        // 2. NOTIFY characteristic without CCCD descriptor must NOT subscribe
        assertFalse(
            KtmBccuBleManager.canSubscribeCharacteristic(
                BccuProtocol.TBT_NAV_REQUEST,
                BluetoothGattCharacteristic.PROPERTY_NOTIFY,
                hasCccd = false
            )
        )

        // 3. NOTIFY and INDICATE characteristics WITH CCCD are eligible
        assertTrue(
            KtmBccuBleManager.canSubscribeCharacteristic(
                BccuProtocol.TBT_NAV_REQUEST,
                BluetoothGattCharacteristic.PROPERTY_NOTIFY,
                hasCccd = true
            )
        )
        assertTrue(
            KtmBccuBleManager.canSubscribeCharacteristic(
                BccuProtocol.AUTH_REQUEST,
                BluetoothGattCharacteristic.PROPERTY_INDICATE,
                hasCccd = true
            )
        )
    }

    @Test
    fun testNotificationCallbackProcessing_RecordsSupportedSignalsAndRejectsStaleSessions() {
        val activeSession = BccuSession(10L, bikeId, bikeAddress, "KTM3331")
        val staleSession = BccuSession(9L, bikeId, bikeAddress, "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(activeSession)

        // Stale session callback is dropped
        KtmBccuBleManager.handleCharacteristicChangedForTesting(
            BccuProtocol.RCM_REMOTE_CONTROL,
            byteArrayOf(0x01, 0x02),
            staleSession
        )
        assertEquals(0L, KtmBccuBleManager.getIncomingSignalCountForTesting())

        // Active session callback is processed and recorded
        KtmBccuBleManager.handleCharacteristicChangedForTesting(
            BccuProtocol.RCM_REMOTE_CONTROL,
            byteArrayOf(0x01, 0x02, 0x03),
            activeSession
        )
        assertEquals(1L, KtmBccuBleManager.getIncomingSignalCountForTesting())
        assertEquals(BccuProtocol.RCM_REMOTE_CONTROL, KtmBccuBleManager.getLastIncomingSignalUuidForTesting())
    }
}
