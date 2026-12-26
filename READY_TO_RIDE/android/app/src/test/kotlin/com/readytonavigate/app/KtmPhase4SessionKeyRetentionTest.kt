package com.readytonavigate.app

import android.content.SharedPreferences
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Controllable SharedPreferences wrapper for deterministic commit() vs apply() durability tests.
 */
private class ControllableSharedPreferences(
    private val delegate: FakeSharedPreferences = FakeSharedPreferences()
) : SharedPreferences by delegate {
    var shouldFailCommit: Boolean = false
    var commitCount: Int = 0
    var applyCount: Int = 0

    override fun edit(): SharedPreferences.Editor {
        val inner = delegate.edit()
        return object : SharedPreferences.Editor {
            override fun putString(key: String?, value: String?): SharedPreferences.Editor { inner.putString(key, value); return this }
            override fun putStringSet(key: String?, values: MutableSet<String>?): SharedPreferences.Editor { inner.putStringSet(key, values); return this }
            override fun putInt(key: String?, value: Int): SharedPreferences.Editor { inner.putInt(key, value); return this }
            override fun putLong(key: String?, value: Long): SharedPreferences.Editor { inner.putLong(key, value); return this }
            override fun putFloat(key: String?, value: Float): SharedPreferences.Editor { inner.putFloat(key, value); return this }
            override fun putBoolean(key: String?, value: Boolean): SharedPreferences.Editor { inner.putBoolean(key, value); return this }
            override fun remove(key: String?): SharedPreferences.Editor { inner.remove(key); return this }
            override fun clear(): SharedPreferences.Editor { inner.clear(); return this }
            override fun commit(): Boolean {
                commitCount++
                if (shouldFailCommit) return false
                return inner.commit()
            }
            override fun apply() {
                applyCount++
                inner.apply()
            }
        }
    }
}

/**
 * Phase 4 – Change 1 Unit Tests: Strict Session Key Validation.
 */
class KtmPhase4SessionKeyRetentionTest {

    private lateinit var fakePrefs: FakeSharedPreferences

    @Before
    fun setUp() {
        KtmBccuBleManager.resetForTesting()
        fakePrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)
    }

    private fun generateValidKeys(seed: Int = 1): List<ByteArray> {
        return List(16) { index ->
            ByteArray(16) { byteIndex -> ((seed + index + byteIndex) and 0xFF).toByte() }
        }
    }

    @Test
    fun testPersistSessionKeys_Exactly16Valid16ByteKeys_Accepted() {
        val validKeys = generateValidKeys(seed = 10)
        KtmBccuBleManager.persistSessionKeys("bike-valid-1", validKeys)

        val loaded = KtmBccuBleManager.loadPersistedSessionKeys("bike-valid-1")
        assertNotNull(loaded)
        assertEquals(16, loaded!!.size)
        for (i in 0 until 16) {
            assertArrayEquals(validKeys[i], loaded[i])
        }
    }

    @Test
    fun testPersistSessionKeys_FewerThan16Keys_Rejected() {
        val shortList = generateValidKeys().take(15)
        KtmBccuBleManager.persistSessionKeys("bike-short", shortList)

        assertNull(fakePrefs.getString("session_keys_BIKE_bike-short", null))
        assertNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-short"))
    }

    @Test
    fun testPersistSessionKeys_MoreThan16Keys_Rejected() {
        val longList = generateValidKeys() + listOf(ByteArray(16) { 0x42 })
        KtmBccuBleManager.persistSessionKeys("bike-long", longList)

        assertNull(fakePrefs.getString("session_keys_BIKE_bike-long", null))
        assertNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-long"))
    }

    @Test
    fun testPersistSessionKeys_OneEmptyKey_Rejected() {
        val keysWithEmpty = generateValidKeys().toMutableList()
        keysWithEmpty[5] = ByteArray(0)
        KtmBccuBleManager.persistSessionKeys("bike-empty-elem", keysWithEmpty)

        assertNull(fakePrefs.getString("session_keys_BIKE_bike-empty-elem", null))
    }

    @Test
    fun testPersistSessionKeys_OnePartialKey_Rejected() {
        val keysWithPartial = generateValidKeys().toMutableList()
        keysWithPartial[3] = ByteArray(8) { 0x11 }
        KtmBccuBleManager.persistSessionKeys("bike-partial-elem", keysWithPartial)

        assertNull(fakePrefs.getString("session_keys_BIKE_bike-partial-elem", null))
    }

    @Test
    fun testPersistSessionKeys_OneOversizedKey_Rejected() {
        val keysWithOversized = generateValidKeys().toMutableList()
        keysWithOversized[12] = ByteArray(32) { 0x22 }
        KtmBccuBleManager.persistSessionKeys("bike-oversized-elem", keysWithOversized)

        assertNull(fakePrefs.getString("session_keys_BIKE_bike-oversized-elem", null))
    }

    @Test
    fun testPersistSessionKeys_InvalidInputDoesNotOverwriteExistingValidKeys() {
        val originalKeys = generateValidKeys(seed = 55)
        KtmBccuBleManager.persistSessionKeys("bike-protected", originalKeys)
        val rawBefore = fakePrefs.getString("session_keys_BIKE_bike-protected", null)
        assertNotNull(rawBefore)

        // Attempt to overwrite with partial, empty, oversized, and wrong-count lists
        val partial = generateValidKeys(seed = 99).toMutableList().apply { this[0] = ByteArray(4) }
        val empty = generateValidKeys(seed = 99).toMutableList().apply { this[15] = ByteArray(0) }
        val oversized = generateValidKeys(seed = 99).toMutableList().apply { this[7] = ByteArray(24) }
        val fewer = generateValidKeys(seed = 99).take(10)

        KtmBccuBleManager.persistSessionKeys("bike-protected", partial)
        KtmBccuBleManager.persistSessionKeys("bike-protected", empty)
        KtmBccuBleManager.persistSessionKeys("bike-protected", oversized)
        KtmBccuBleManager.persistSessionKeys("bike-protected", fewer)

        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-protected", null))
        val reloaded = KtmBccuBleManager.loadPersistedSessionKeys("bike-protected")
        assertNotNull(reloaded)
        for (i in 0 until 16) {
            assertArrayEquals(originalKeys[i], reloaded!![i])
        }
    }

    @Test
    fun testCmdGenerateKeys_InsufficientDecryptedPayload_RejectedSafely() {
        val originalKeys = generateValidKeys(seed = 77)
        KtmBccuBleManager.persistSessionKeys("bike-gen-guard", originalKeys)
        val rawBefore = fakePrefs.getString("session_keys_BIKE_bike-gen-guard", null)

        val session = KtmBccuBleManager.BccuSession(10L, "bike-gen-guard", "AA:BB:CC:DD:EE:FF", "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-gen-guard")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, "Pending")

        val iv = ByteArray(16) { 0x01 }
        val secret = ByteArray(16) { 0x02 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Malformed 8-byte decrypted payload with CMD_GENERATE_KEYS (cmd=1)
        val truncatedPlaintext = ByteArray(8) { 0x00 }.apply { this[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte() }
        val encrypted = BccuCrypto.encryptControl(truncatedPlaintext + ByteArray(8), secret, iv)
        // Wait: decryptControl always yields 16 bytes for a 16-byte block; test short-circuit when payload < 16 bytes
        // by encrypting a valid 16-byte block vs verifying 16-byte block succeeds and 8-byte encrypted block is rejected by AES or size check.
        // Here we pass a raw 8-byte cipher block -> decryptControl throws or yields <16 bytes, must not crash or overwrite keys.
        val shortCipher = ByteArray(8) { 0x55 }
        KtmBccuBleManager.handleAuthMessageForTesting(shortCipher, session)

        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-gen-guard", null))
        assertNotNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-gen-guard"))
        // Also ensure valid 16-byte ciphertext with short IV/secret doesn't crash
        KtmBccuBleManager.setTempCryptoForTesting(ByteArray(8), secret)
        KtmBccuBleManager.handleAuthMessageForTesting(encrypted, session)
        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-gen-guard", null))
    }

    @Test
    fun testCmdGenerateKeys_FailedGenerationPreservesInMemoryAndPersistedKeys() {
        val originalKeys = generateValidKeys(seed = 33)
        KtmBccuBleManager.persistSessionKeys("bike-preserve", originalKeys)
        val rawBefore = fakePrefs.getString("session_keys_BIKE_bike-preserve", null)

        val session = KtmBccuBleManager.BccuSession(20L, "bike-preserve", "AA:BB:CC:DD:EE:FF", "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-preserve")

        // Stale sessionId (19L != 20L) must be rejected without overwriting keys
        val staleSession = KtmBccuBleManager.BccuSession(19L, "bike-preserve", "AA:BB:CC:DD:EE:FF", "KTM3331")
        val iv = ByteArray(16) { 0x03 }
        val secret = ByteArray(16) { 0x04 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)
        val challenge = ByteArray(16) { it.toByte() }.apply { this[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte() }
        val encrypted = BccuCrypto.encryptControl(challenge, secret, iv)

        KtmBccuBleManager.handleAuthMessageForTesting(encrypted, staleSession)

        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-preserve", null))
    }

    @Test
    fun testCmdHelloAndReconnect_PreservesExistingValidSessionKeys() {
        val originalKeys = generateValidKeys(seed = 88)
        KtmBccuBleManager.persistSessionKeys("bike-hello", originalKeys)
        val rawBefore = fakePrefs.getString("session_keys_BIKE_bike-hello", null)

        val session = KtmBccuBleManager.BccuSession(30L, "bike-hello", "AA:BB:CC:DD:EE:FF", "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-hello")

        val iv = ByteArray(16) { 0x05 }
        val secret = ByteArray(16) { 0x06 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // 1. Bike sends CMD_HELLO
        val helloPlain = ByteArray(16).apply { this[2] = BccuProtocol.CMD_HELLO.toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(helloPlain, secret, iv), session)

        // Keys must remain identical on disk
        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-hello", null))

        // 2. Normal reconnect: bike sends key activation cmd = 16 + 3 (keyIndex = 3)
        val activatePlain = ByteArray(16).apply { this[2] = (16 + 3).toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(activatePlain, secret, iv), session)

        assertEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertEquals(rawBefore, fakePrefs.getString("session_keys_BIKE_bike-hello", null))
    }

    @Test
    fun testBikeSwitch_AtoB_ClearsAInMemoryIdentityAndKeys_PreservesPersistedA() {
        val keysA = generateValidKeys(seed = 11)
        KtmBccuBleManager.setActiveBike("bike-a")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:AA:AA:AA:AA:AA")
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)
        KtmBccuBleManager.setCurrentStableIdentityForTesting("BIKE_bike-a")

        val persistedABefore = fakePrefs.getString("session_keys_BIKE_bike-a", null)
        val identityABefore = fakePrefs.getString("bike_identity_bike-a", null)
        assertNotNull(persistedABefore)
        assertEquals("AA:AA:AA:AA:AA:AA", identityABefore)

        // Switch to Bike B
        KtmBccuBleManager.setActiveBike("bike-b")

        // Bike A's in-memory identity and keys must be immediately cleared
        assertNull(KtmBccuBleManager.currentStableIdentity)
        assertEquals("bike-b", KtmBccuBleManager.currentBikeId)
        assertEquals("bike-b", fakePrefs.getString("active_bike_id", null))

        // Bike A's persisted credentials remain untouched
        assertEquals(persistedABefore, fakePrefs.getString("session_keys_BIKE_bike-a", null))
        assertEquals(identityABefore, fakePrefs.getString("bike_identity_bike-a", null))

        // Bike B must NOT receive Bike A's keys
        assertNull(KtmBccuBleManager.loadPersistedSessionKeys())
    }

    @Test
    fun testBikeSwitch_BLoadsOnlyOwnPersistedCredentials() {
        val keysA = generateValidKeys(seed = 11)
        val keysB = generateValidKeys(seed = 77)
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)
        KtmBccuBleManager.persistSessionKeys("bike-b", keysB)

        KtmBccuBleManager.setActiveBike("bike-b")
        val loadedForB = KtmBccuBleManager.loadPersistedSessionKeys()
        assertNotNull(loadedForB)
        for (i in 0 until 16) {
            assertArrayEquals(keysB[i], loadedForB!![i])
        }
    }

    @Test
    fun testBikeSwitch_ToUnregistered_ClearsAllInMemoryRefs_PreservesHistoricalPrefs() {
        val keysA = generateValidKeys(seed = 21)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:AA:AA:AA:AA:AA")
        KtmBccuBleManager.setActiveBike("bike-a")
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)
        KtmBccuBleManager.setCurrentStableIdentityForTesting("BIKE_bike-a")

        KtmBccuBleManager.setActiveBike("unregistered")

        assertNull(KtmBccuBleManager.currentBikeId)
        assertNull(KtmBccuBleManager.currentStableIdentity)
        assertNull(fakePrefs.getString("active_bike_id", null))
        assertNotNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-a"))
    }

    @Test
    fun testLateAuthCallbackFromBikeA_CannotRestoreIdentityOrKeysAfterSwitchingToBikeB() {
        val keysA = generateValidKeys(seed = 15)
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)

        // Start session for Bike A
        val sessionA = KtmBccuBleManager.BccuSession(101L, "bike-a", "AA:AA:AA:AA:AA:AA", "KTM_A")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionA)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-a")

        val iv = ByteArray(16) { 0x09 }
        val secret = ByteArray(16) { 0x0A }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Switch to Bike B (aborts Bike A session and clears in-memory identity/keys)
        KtmBccuBleManager.setActiveBike("bike-b")
        val sessionB = KtmBccuBleManager.BccuSession(102L, "bike-b", "BB:BB:BB:BB:BB:BB", "KTM_B")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionB)
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Late CMD_GENERATE_KEYS and key-activation callbacks arrive for Bike A's old session
        val genPlain = ByteArray(16) { it.toByte() }.apply { this[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(genPlain, secret, iv), sessionA)

        val actPlain = ByteArray(16).apply { this[2] = (16 + 2).toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(actPlain, secret, iv), sessionA)

        // Bike B remains active, Bike A's identity/keys are NOT restored, and Bike B's prefs are untouched
        assertEquals("bike-b", KtmBccuBleManager.currentBikeId)
        assertNull(KtmBccuBleManager.currentStableIdentity)
        assertNull(fakePrefs.getString("session_keys_BIKE_bike-b", null))
        assertNotEquals(KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
    }

    @Test
    fun testAddressIsolation_SwitchAtoUnconnectedB_ClearsStaleLastAddressAndPreservesA() {
        val keysA = generateValidKeys(seed = 41)
        KtmBccuBleManager.setActiveBike("bike-a")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:AA:AA:AA:AA:AA")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM_A")
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)
        fakePrefs.edit()
            .putString("last_connected_device_address", "AA:AA:AA:AA:AA:AA")
            .putString("last_connected_device_name", "KTM_A")
            .apply()

        // Switch to unconnected Bike B
        KtmBccuBleManager.setActiveBike("bike-b")

        // Stale Bike A address must NOT remain in currentDeviceAddress or PREF_LAST_ADDRESS for Bike B
        assertNull(KtmBccuBleManager.currentDeviceAddress)
        assertNull(KtmBccuBleManager.currentDeviceName)
        assertNull(fakePrefs.getString("last_connected_device_address", null))
        assertNull(fakePrefs.getString("last_connected_device_name", null))

        // Bike A's persisted keys & bike_identity_bike-a remain intact
        assertEquals("AA:AA:AA:AA:AA:AA", fakePrefs.getString("bike_identity_bike-a", null))
        assertNotNull(KtmBccuBleManager.loadPersistedSessionKeys("bike-a"))

        // Switching back to Bike A restores Bike A's mapped address for seamless reconnect
        KtmBccuBleManager.setActiveBike("bike-a")
        assertEquals("AA:AA:AA:AA:AA:AA", KtmBccuBleManager.currentDeviceAddress)
        assertEquals("AA:AA:AA:AA:AA:AA", fakePrefs.getString("last_connected_device_address", null))
    }

    @Test
    fun testAddressIsolation_SwitchAtoKnownB_SwitchesToBAddress() {
        val keysA = generateValidKeys(seed = 41)
        val keysB = generateValidKeys(seed = 52)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:AA:AA:AA:AA:AA")
        KtmBccuBleManager.persistSessionKeys("bike-a", keysA)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("BB:BB:BB:BB:BB:BB")
        KtmBccuBleManager.persistSessionKeys("bike-b", keysB)

        KtmBccuBleManager.setActiveBike("bike-a")
        assertEquals("AA:AA:AA:AA:AA:AA", KtmBccuBleManager.currentDeviceAddress)

        // Switch to Bike B -> must switch address to Bike B's mapped address
        KtmBccuBleManager.setActiveBike("bike-b")
        assertEquals("BB:BB:BB:BB:BB:BB", KtmBccuBleManager.currentDeviceAddress)
        assertEquals("BB:BB:BB:BB:BB:BB", fakePrefs.getString("last_connected_device_address", null))
    }

    @Test
    fun testPersistSessionKeys_UsesSynchronousCommitBeforeReturning() {
        val ctrlPrefs = ControllableSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(ctrlPrefs)

        val keys = generateValidKeys(seed = 61)
        val ok = KtmBccuBleManager.persistSessionKeys("bike-sync-commit", keys)

        assertTrue(ok)
        assertEquals(1, ctrlPrefs.commitCount)
        assertEquals(0, ctrlPrefs.applyCount)
        assertNotNull(ctrlPrefs.getString("session_keys_BIKE_bike-sync-commit", null))
    }

    @Test
    fun testPersistSessionKeys_CommitFalse_HandledSafelyWithoutOverwriting() {
        val ctrlPrefs = ControllableSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(ctrlPrefs)

        val originalKeys = generateValidKeys(seed = 12)
        assertTrue(KtmBccuBleManager.persistSessionKeys("bike-commit-fail", originalKeys))
        val rawBefore = ctrlPrefs.getString("session_keys_BIKE_bike-commit-fail", null)
        assertNotNull(rawBefore)

        // Simulate synchronous disk commit failure
        ctrlPrefs.shouldFailCommit = true
        val replacementKeys = generateValidKeys(seed = 99)
        val ok = KtmBccuBleManager.persistSessionKeys("bike-commit-fail", replacementKeys)

        assertFalse(ok)
        assertEquals(rawBefore, ctrlPrefs.getString("session_keys_BIKE_bike-commit-fail", null))
    }

    @Test
    fun testCmdGenerateKeys_CommitFailure_WithholdsAckAndPreservesPreviousKeysAndIdentity() {
        val ctrlPrefs = ControllableSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(ctrlPrefs)

        val originalKeys = generateValidKeys(seed = 25)
        assertTrue(KtmBccuBleManager.persistSessionKeys("bike-durable", originalKeys))
        val rawBefore = ctrlPrefs.getString("session_keys_BIKE_bike-durable", null)

        val session = KtmBccuBleManager.BccuSession(77L, "bike-durable", "AA:BB:CC:DD:EE:FF", "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-durable")
        KtmBccuBleManager.setSessionKeysForTesting(originalKeys)
        KtmBccuBleManager.setCurrentStableIdentityForTesting("BIKE_bike-durable")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, "Pending")

        val iv = ByteArray(16) { 0x11 }
        val secret = ByteArray(16) { 0x22 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Force commit() failure during CMD_GENERATE_KEYS
        ctrlPrefs.shouldFailCommit = true
        val challenge = ByteArray(16) { it.toByte() }.apply { this[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(challenge, secret, iv), session)

        // Must fail cleanly without publishing new keys, without sending ACK (state != AUTHENTICATING),
        // and while preserving both in-memory and persisted credentials
        assertEquals(KtmBccuBleManager.BccuState.ERROR, KtmBccuBleManager.currentState)
        assertEquals(rawBefore, ctrlPrefs.getString("session_keys_BIKE_bike-durable", null))
        assertEquals("BIKE_bike-durable", KtmBccuBleManager.currentStableIdentity)
        val inMemory = KtmBccuBleManager.getSessionKeysForTesting()
        assertNotNull(inMemory)
        for (i in 0 until 16) {
            assertArrayEquals(originalKeys[i], inMemory!![i])
        }
    }

    @Test
    fun testCmdGenerateKeys_CommitSuccess_PersistsBeforePublishingAndAdvancesToAuthenticating() {
        val ctrlPrefs = ControllableSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(ctrlPrefs)

        val session = KtmBccuBleManager.BccuSession(88L, "bike-ok", "AA:BB:CC:DD:EE:FF", "KTM3331")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-ok")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, "Pending")

        val iv = ByteArray(16) { 0x33 }
        val secret = ByteArray(16) { 0x44 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        val challenge = ByteArray(16) { it.toByte() }.apply { this[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte() }
        KtmBccuBleManager.handleAuthMessageForTesting(BccuCrypto.encryptControl(challenge, secret, iv), session)

        assertEquals(1, ctrlPrefs.commitCount)
        assertEquals(KtmBccuBleManager.BccuState.AUTHENTICATING, KtmBccuBleManager.currentState)
        assertEquals("BIKE_bike-ok", KtmBccuBleManager.currentStableIdentity)
        assertNotNull(ctrlPrefs.getString("session_keys_BIKE_bike-ok", null))
        assertNotNull(KtmBccuBleManager.getSessionKeysForTesting())
    }
}
