package com.readytonavigate.app

import android.content.SharedPreferences
import com.readytonavigate.app.KtmBccuBleManager.BccuState
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Unit Tests for Critical Bluetooth Auto-Reconnect:
 * 1. Persistent Foreground Service standby logic (no premature kill after 15 attempts).
 * 2. Direct GATT reconnection for verified bike address bypassing BLE advertising.
 * 3. Robust device matching by address, bonded devices, and alias without false-matching unrelated KTMs.
 * 4. Immediate motorcycle ignition ON trigger on ACTION_ACL_CONNECTED with in-flight deduplication.
 * 5. Zero-prompt stored session key re-authentication preservation.
 */
class KtmBluetoothAutoReconnectTest {

    private lateinit var fakePrefs: FakeSharedPreferences
    private val bikeAddress = "32:34:37:36:33:31"
    private val bikeAudioName = "KTM3331"
    private val bikeProfileId = "duke-250-gen3"

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        fakePrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
    }

    @Test
    fun testDeviceMatchingDirectAddress() {
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bikeAddress)
        KtmBccuBleManager.setCurrentDeviceNameForTesting(bikeAudioName)

        // Exact address match
        assertTrue(
            "Target address must match currentDeviceAddress",
            KtmBccuBleManager.isMatchingKtmAddressOrName(bikeAddress, null)
        )
        assertTrue(
            "Address matching must be case-insensitive",
            KtmBccuBleManager.isMatchingKtmAddressOrName(bikeAddress.lowercase(), null)
        )
    }

    @Test
    fun testDeviceMatchingFallbackToStoredPreferences() {
        // currentDeviceAddress is null, but stored in SharedPreferences
        fakePrefs.edit().putString("last_connected_device_address", bikeAddress).apply()
        fakePrefs.edit().putString("last_connected_device_name", bikeAudioName).apply()

        assertTrue(
            "Device address must match PREF_LAST_ADDRESS when in-memory address is not yet populated",
            KtmBccuBleManager.isMatchingKtmAddressOrName(bikeAddress, null)
        )
    }

    @Test
    fun testDeviceMatchingMappedBikeProfileAddress() {
        fakePrefs.edit().putString("bike_identity_duke-250-gen3", bikeAddress).apply()
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeProfileId)

        assertTrue(
            "Device address must match mapped bike profile identity",
            KtmBccuBleManager.isMatchingKtmAddressOrName(bikeAddress, null)
        )
    }

    @Test
    fun testDeviceMatchingStableIdentity() {
        fakePrefs.edit().putString("stable_motorcycle_identity", "DEVICE_$bikeAddress").apply()

        assertTrue(
            "Device address must match verified stable identity DEVICE_<MAC>",
            KtmBccuBleManager.isMatchingKtmAddressOrName(bikeAddress, null)
        )
    }

    @Test
    fun testDeviceMatchingRejectsUnrelatedKtmDeviceWhenTargetConfigured() {
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bikeAddress)
        KtmBccuBleManager.setCurrentDeviceNameForTesting(bikeAudioName)

        val strangerAddress = "11:22:33:44:55:66"
        val strangerName = "KTM 390 DUKE"

        // Unrelated device broadcasting "KTM 390 DUKE" with different unbonded address
        assertFalse(
            "Must NOT falsely match unrelated motorcycle when target motorcycle address is configured",
            KtmBccuBleManager.isMatchingKtmAddressOrName(strangerAddress, strangerName)
        )
    }

    @Test
    fun testAclConnectedResetsAttemptCounterAndTriggersDirectConnect() {
        fakePrefs.edit().putString("last_connected_device_address", bikeAddress).apply()
        fakePrefs.edit().putString("last_connected_device_name", bikeAudioName).apply()
        fakePrefs.edit().putString("active_bike_id", bikeProfileId).apply()
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeProfileId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bikeAddress)
        KtmBccuBleManager.setCurrentDeviceNameForTesting(bikeAudioName)

        // Simulate 8 failed attempts while motorcycle was OFF (now in standby)
        KtmBccuBleManager.setReconnectAttemptForTesting(8)
        assertEquals(8, KtmBccuBleManager.getReconnectAttemptForTesting())

        // Motorcycle ignition turns ON -> ACTION_ACL_CONNECTED arrives
        KtmBccuBleManager.triggerAclConnectedForTesting(bikeAddress, bikeAudioName)

        // Attempt counter must be reset to 0
        assertEquals(
            "Ignition ON (ACL connected) must reset reconnect attempt counter to 0",
            0,
            KtmBccuBleManager.getReconnectAttemptForTesting()
        )

        // Direct connect must have been invoked with auto = true
        assertEquals(
            "Direct GATT connect must be called with the target bike address",
            bikeAddress,
            KtmBccuBleManager.lastConnectedAddressForTesting
        )
        assertEquals(
            "Direct GATT connect must have auto=true flag",
            true,
            KtmBccuBleManager.lastConnectedAutoFlagForTesting
        )
    }

    @Test
    fun testAclConnectedGuardsInFlightActiveConnections() {
        KtmBccuBleManager.setCurrentDeviceAddressForTesting(bikeAddress)
        KtmBccuBleManager.setCurrentDeviceNameForTesting(bikeAudioName)
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeProfileId)

        // 1. Guard CONNECTED state
        KtmBccuBleManager.updateStateForTesting(BccuState.CONNECTED, "Already connected")
        KtmBccuBleManager.lastConnectedAddressForTesting = null
        KtmBccuBleManager.triggerAclConnectedForTesting(bikeAddress, bikeAudioName)
        assertNull(
            "Duplicate ACL event while CONNECTED must NOT re-trigger GATT connect",
            KtmBccuBleManager.lastConnectedAddressForTesting
        )

        // 2. Guard AUTHENTICATING state
        KtmBccuBleManager.updateStateForTesting(BccuState.AUTHENTICATING, "Handshake active")
        KtmBccuBleManager.lastConnectedAddressForTesting = null
        KtmBccuBleManager.triggerAclConnectedForTesting(bikeAddress, bikeAudioName)
        assertNull(
            "Duplicate ACL event while AUTHENTICATING must NOT interrupt handshake",
            KtmBccuBleManager.lastConnectedAddressForTesting
        )

        // 3. Guard CONNECTING state
        KtmBccuBleManager.updateStateForTesting(BccuState.CONNECTING, "Connecting in flight")
        KtmBccuBleManager.lastConnectedAddressForTesting = null
        KtmBccuBleManager.triggerAclConnectedForTesting(bikeAddress, bikeAudioName)
        assertNull(
            "Duplicate ACL event while CONNECTING must NOT interrupt in-flight connection",
            KtmBccuBleManager.lastConnectedAddressForTesting
        )
    }

    @Test
    fun testForegroundServiceActionEnterStandbyConstant() {
        assertEquals(
            "ACTION_ENTER_STANDBY must match standard intent action string",
            "com.readytonavigate.app.action.ENTER_STANDBY",
            KtmForegroundService.ACTION_ENTER_STANDBY
        )
    }

    @Test
    fun testZeroPromptStoredSessionKeyIsolation() {
        val dummyKeys = List(16) { index ->
            ByteArray(16) { byteIndex -> (index * 16 + byteIndex).toByte() }
        }

        // Store keys for active bike
        KtmBccuBleManager.persistSessionKeys(bikeProfileId, dummyKeys)

        val retrievedKeys = KtmBccuBleManager.loadPersistedSessionKeys(bikeProfileId)
        assertNotNull("Stored session keys must be retrievable", retrievedKeys)
        assertEquals("Must restore all 16 session keys", 16, retrievedKeys?.size)

        // Ensure key index 1 challenge accesses the correct key without rider registration prompt
        val challengeKeyIndex = 1
        val expectedKey = dummyKeys[challengeKeyIndex]
        val actualKey = retrievedKeys?.getOrNull(challengeKeyIndex)
        assertArrayEquals(
            "Challenge response must reuse stored key at dynamic index without prompt",
            expectedKey,
            actualKey
        )
    }

    // Lightweight in-memory SharedPreferences for native unit testing
    class FakeSharedPreferences : SharedPreferences {
        private val storage = mutableMapOf<String, Any?>()

        override fun getAll(): MutableMap<String, *> = HashMap(storage)
        override fun getString(key: String?, defValue: String?): String? = (storage[key] as? String) ?: defValue
        @Suppress("UNCHECKED_CAST")
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = (storage[key] as? MutableSet<String>) ?: defValues
        override fun getInt(key: String?, defValue: Int): Int = (storage[key] as? Int) ?: defValue
        override fun getLong(key: String?, defValue: Long): Long = (storage[key] as? Long) ?: defValue
        override fun getFloat(key: String?, defValue: Float): Float = (storage[key] as? Float) ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean): Boolean = (storage[key] as? Boolean) ?: defValue
        override fun contains(key: String?): Boolean = storage.containsKey(key)
        override fun edit(): SharedPreferences.Editor = Editor(storage)
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

        class Editor(private val storage: MutableMap<String, Any?>) : SharedPreferences.Editor {
            private val modifications = mutableMapOf<String, Any?>()
            private val removals = mutableSetOf<String>()
            private var clearRequested = false

            override fun putString(key: String?, value: String?): SharedPreferences.Editor {
                if (key != null) modifications[key] = value
                return this
            }
            override fun putStringSet(key: String?, values: MutableSet<String>?): SharedPreferences.Editor {
                if (key != null) modifications[key] = values
                return this
            }
            override fun putInt(key: String?, value: Int): SharedPreferences.Editor {
                if (key != null) modifications[key] = value
                return this
            }
            override fun putLong(key: String?, value: Long): SharedPreferences.Editor {
                if (key != null) modifications[key] = value
                return this
            }
            override fun putFloat(key: String?, value: Float): SharedPreferences.Editor {
                if (key != null) modifications[key] = value
                return this
            }
            override fun putBoolean(key: String?, value: Boolean): SharedPreferences.Editor {
                if (key != null) modifications[key] = value
                return this
            }
            override fun remove(key: String?): SharedPreferences.Editor {
                if (key != null) removals.add(key)
                return this
            }
            override fun clear(): SharedPreferences.Editor {
                clearRequested = true
                return this
            }
            override fun commit(): Boolean {
                apply()
                return true
            }
            override fun apply() {
                if (clearRequested) storage.clear()
                for (r in removals) storage.remove(r)
                storage.putAll(modifications)
            }
        }
    }
}
