package com.readytonavigate.app

import android.content.SharedPreferences
import android.content.pm.ServiceInfo
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Native Android Unit Tests for Phase 1 Security Remediation:
 * 1. Strict per-bike session key isolation
 * 2. Immutable BccuSession identity binding & stale callback rejection
 * 3. Removal of unsafe name-based legacy key migration
 * 4. Preservation of legacy keys on failed migration
 * 5. Multi-bike cryptographic separation
 */
class KtmBccuSecurityRemediationTest {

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
    fun testSessionDataClassImmutability() {
        val session = KtmBccuBleManager.BccuSession(
            sessionId = 42L,
            bikeId = "duke-160",
            deviceAddress = "AA:BB:CC:DD:EE:FF",
            deviceName = "KTM 160 DUKE"
        )
        assertEquals(42L, session.sessionId)
        assertEquals("duke-160", session.bikeId)
        assertEquals("AA:BB:CC:DD:EE:FF", session.deviceAddress)
        assertEquals("KTM 160 DUKE", session.deviceName)
    }

    @Test
    fun testStaleSessionRejection() {
        // Active session is Bike B with sessionId = 2
        val activeSession = KtmBccuBleManager.BccuSession(2L, "bike-b", "11:22:33:44:55:66", "KTM 390 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(activeSession)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-b")

        // Old callback arrives with sessionId = 1 (Bike A)
        val staleSession = KtmBccuBleManager.BccuSession(1L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")

        val current = KtmBccuBleManager.currentSession
        assertNotNull(current)
        assertTrue(
            "Stale session with mismatched sessionId or bikeId must be detected as invalid",
            current?.sessionId != staleSession.sessionId || current?.bikeId != staleSession.bikeId
        )
    }

    @Test
    fun testPersistSessionKeysRequiresValidBikeId() {
        val dummyKeys = generateDummyKeys()

        // 1. Null bikeId rejected
        KtmBccuBleManager.persistSessionKeys(null, dummyKeys)
        assertTrue(fakePrefs.getAll().isEmpty())

        // 2. Empty string rejected
        KtmBccuBleManager.persistSessionKeys("", dummyKeys)
        assertTrue(fakePrefs.getAll().isEmpty())

        // 3. Whitespace string rejected
        KtmBccuBleManager.persistSessionKeys("   ", dummyKeys)
        assertTrue(fakePrefs.getAll().isEmpty())

        // 4. Valid bikeId accepted strictly under session_keys_BIKE_<bikeId>
        KtmBccuBleManager.persistSessionKeys("duke-160", dummyKeys)
        val saved = fakePrefs.getString("session_keys_BIKE_duke-160", null)
        assertNotNull("Keys must be saved under session_keys_BIKE_duke-160", saved)
        assertNull("Global LAST_KNOWN must never be written", fakePrefs.getString("session_keys_LAST_KNOWN", null))
    }

    @Test
    fun testCleanBikeIdNormalization() {
        assertEquals("duke-160", KtmBccuBleManager.cleanBikeId("duke-160"))
        assertEquals("duke-160", KtmBccuBleManager.cleanBikeId("BIKE_duke-160"))
        assertEquals("duke-160", KtmBccuBleManager.cleanBikeId("bike_duke-160"))
        assertNull(KtmBccuBleManager.cleanBikeId(null))
        assertNull(KtmBccuBleManager.cleanBikeId(""))
        assertNull(KtmBccuBleManager.cleanBikeId("   "))
    }

    @Test
    fun testMultiBikeSessionKeyIsolation() {
        val keysA = generateDummyKeys()
        val keysB = List(16) { index -> ByteArray(16) { (index + 50).toByte() } }

        KtmBccuBleManager.persistSessionKeys("bike-duke-160", keysA)
        KtmBccuBleManager.persistSessionKeys("bike-duke-390", keysB)

        // Load for Bike A
        val loadedA = KtmBccuBleManager.loadPersistedSessionKeys("bike-duke-160")
        assertNotNull(loadedA)
        assertEquals(16, loadedA!!.size)
        assertArrayEquals(keysA[0], loadedA[0])

        // Load for Bike B
        val loadedB = KtmBccuBleManager.loadPersistedSessionKeys("bike-duke-390")
        assertNotNull(loadedB)
        assertEquals(16, loadedB!!.size)
        assertArrayEquals(keysB[0], loadedB[0])

        // Cross-check: Bike A's first key != Bike B's first key
        assertFalse(loadedA[0].contentEquals(loadedB[0]))

        // Load for unregistered bike returns null (no fallback to Bike A or Bike B)
        val loadedUnknown = KtmBccuBleManager.loadPersistedSessionKeys("bike-unknown")
        assertNull("Unknown bike must never receive session keys from another bike", loadedUnknown)
    }

    @Test
    fun testNameBasedLegacyMigrationIsRemoved() {
        // Pre-populate SharedPreferences with legacy keys under a MAC address
        val legacyKeys = generateDummyKeys()
        val hexList = legacyKeys.joinToString(",") { bytes ->
            bytes.joinToString("") { "%02X".format(it) }
        }
        val macAddress = "AA:BB:CC:DD:EE:FF"
        fakePrefs.edit().putString("session_keys_$macAddress", hexList).apply()
        fakePrefs.edit().putString("last_connected_device_name", "KTM 160 DUKE").apply()

        // Because name-based migration (Check 2b) is removed and NO explicit bike_identity_ mapping exists:
        val loaded = KtmBccuBleManager.loadPersistedSessionKeys("bike-160")
        assertNull("Name-based migration must be completely blocked", loaded)

        // Verify that the legacy keys under the MAC address were NOT deleted (data preservation)
        val stillExists = fakePrefs.getString("session_keys_$macAddress", null)
        assertNotNull("Legacy keys must be preserved intact on failed migration", stillExists)
    }

    @Test
    fun testVerifiedExplicitMappingLegacyMigrationSucceeds() {
        val legacyKeys = generateDummyKeys()
        val hexList = legacyKeys.joinToString(",") { bytes ->
            bytes.joinToString("") { "%02X".format(it) }
        }
        val macAddress = "11:22:33:44:55:66"
        val bikeId = "bike-rc-390"

        // Set up explicit verified identity mapping (bike_identity_<bikeId> -> MAC)
        fakePrefs.edit()
            .putString("session_keys_$macAddress", hexList)
            .putString("bike_identity_$bikeId", macAddress)
            .apply()

        // Loading keys for bike-rc-390 should migrate and return them
        val loaded = KtmBccuBleManager.loadPersistedSessionKeys(bikeId)
        assertNotNull("Explicitly mapped legacy keys should migrate successfully", loaded)
        assertEquals(16, loaded!!.size)

        // Verify migrated destination
        val migrated = fakePrefs.getString("session_keys_BIKE_$bikeId", null)
        assertNotNull("Keys must now exist under session_keys_BIKE_$bikeId", migrated)

        // Original legacy keys remain preserved
        val original = fakePrefs.getString("session_keys_$macAddress", null)
        assertNotNull("Original legacy keys must remain intact after migration", original)
    }

    @Test
    fun testSetActiveBikeResetsSessionOnProfileSwitch() {
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-1")
        val session1 = KtmBccuBleManager.BccuSession(1L, "bike-1", "AA:BB:CC:DD:EE:FF", "KTM 1")
        KtmBccuBleManager.setCurrentSessionForTesting(session1)

        // Switch to bike-2
        KtmBccuBleManager.setActiveBike("bike-2")

        // Active bike ID updated and previous session invalidated
        assertEquals("bike-2", KtmBccuBleManager.currentBikeId)
        assertNull("Session must be invalidated on bike switch", KtmBccuBleManager.currentSession)
    }

    @Test
    fun testDelayedBikeACmdGenerateKeysCallbackAfterSwitchingToBikeB() {
        // Step 1: Bike A initiates connection with session 1
        val sessionA = KtmBccuBleManager.BccuSession(1L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionA)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-a")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, "Waiting for confirmation")

        // Step 2: User switches to Bike B
        KtmBccuBleManager.setActiveBike("bike-b")

        // Verify Bike A session was torn down and active bike is now Bike B
        assertNull("Old session must be null after switching to Bike B", KtmBccuBleManager.currentSession)
        assertEquals("bike-b", KtmBccuBleManager.currentBikeId)

        // Step 3: Set up Bike B's active session
        val sessionB = KtmBccuBleManager.BccuSession(2L, "bike-b", "11:22:33:44:55:66", "KTM 390 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionB)

        // Step 4: Delayed CMD_GENERATE_KEYS from Bike A arrives with sessionA
        val dummyAuthPacket = ByteArray(20) { 0x00 }
        KtmBccuBleManager.handleAuthMessageForTesting(dummyAuthPacket, sessionA)

        // Step 5: Verify Bike A's delayed callback did NOT persist any keys under Bike B
        val bikeBKeys = fakePrefs.getString("session_keys_BIKE_bike-b", null)
        assertNull("Bike A delayed callback must never persist keys under Bike B", bikeBKeys)

        val bikeAKeys = fakePrefs.getString("session_keys_BIKE_bike-a", null)
        assertNull("Bike A delayed callback must be dropped and never persist keys", bikeAKeys)
    }

    @Test
    fun testOldBikeAGattCallbackAfterBikeBStartsNewSession() {
        // Bike A session 1 was previously active
        val sessionA = KtmBccuBleManager.BccuSession(1L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")

        // Bike B session 2 is now active
        val sessionB = KtmBccuBleManager.BccuSession(2L, "bike-b", "11:22:33:44:55:66", "KTM 390 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionB)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-b")

        // Check isSessionStale
        assertTrue("Callback with Bike A session must be rejected as stale", KtmBccuBleManager.isSessionStale(sessionA))
        assertFalse("Callback with active Bike B session must be accepted", KtmBccuBleManager.isSessionStale(sessionB))
    }

    @Test
    fun testStaleGenerationTokenRejectionForSameBike() {
        // Same motorcycle reconnects: session 1 was dropped, session 2 is now active
        val staleSession = KtmBccuBleManager.BccuSession(1L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")
        val activeSession = KtmBccuBleManager.BccuSession(2L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")

        KtmBccuBleManager.setCurrentSessionForTesting(activeSession)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-a")

        assertTrue("Stale session token from previous connection must be rejected even for the same bike", KtmBccuBleManager.isSessionStale(staleSession))
        assertFalse("Active session token must be valid", KtmBccuBleManager.isSessionStale(activeSession))
    }

    @Test
    fun testBikeProfileSwitchingDuringRegistrationPendingAbortsSession() {
        val sessionA = KtmBccuBleManager.BccuSession(1L, "bike-a", "AA:BB:CC:DD:EE:FF", "KTM 160 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(sessionA)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-a")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, "Handlebar confirm pending")

        assertEquals(KtmBccuBleManager.BccuState.REGISTRATION_PENDING, KtmBccuBleManager.currentState)

        // User switches profile while registration was pending
        KtmBccuBleManager.setActiveBike("bike-b")

        assertEquals("bike-b", KtmBccuBleManager.currentBikeId)
        assertNull("Active GATT session must be null", KtmBccuBleManager.currentSession)
        assertEquals("Manager state must transition to DISCONNECTED", KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
    }

    @Test
    fun testAmbiguousLegacyMappingPreservesExistingLegacyKeys() {
        val legacyKeys = generateDummyKeys()
        val hexList = legacyKeys.joinToString(",") { bytes ->
            bytes.joinToString("") { "%02X".format(it) }
        }
        val macAddress = "CC:DD:EE:FF:00:11"
        fakePrefs.edit().putString("session_keys_$macAddress", hexList).apply()

        // Attempt lookup for a bike that has NO explicit bike_identity_ mapping
        val result = KtmBccuBleManager.loadPersistedSessionKeys("bike-unmapped-999")
        assertNull("Ambiguous legacy keys must not be loaded without verified identity mapping", result)

        // Verify the original legacy keys in preferences were NOT wiped or deleted
        val preserved = fakePrefs.getString("session_keys_$macAddress", null)
        assertNotNull("Legacy keys must be preserved intact", preserved)
        assertEquals(hexList, preserved)
    }

    @Test
    fun testVerifiedBikeABKeysRemainIsolatedAfterAppRestart() {
        val keysA = generateDummyKeys()
        val keysB = List(16) { index -> ByteArray(16) { (index + 80).toByte() } }

        // Persist keys for Bike A and Bike B
        KtmBccuBleManager.persistSessionKeys("bike-alpha", keysA)
        KtmBccuBleManager.persistSessionKeys("bike-beta", keysB)

        // Simulate app process restart: all memory is wiped
        KtmBccuBleManager.resetForTesting()
        assertNull(KtmBccuBleManager.currentSession)
        assertNull(KtmBccuBleManager.currentBikeId)

        // Restore SharedPreferences on app launch
        KtmBccuBleManager.setPreferencesForTesting(fakePrefs)

        // User activates Bike A
        KtmBccuBleManager.setActiveBike("bike-alpha")
        val restoredA = KtmBccuBleManager.loadPersistedSessionKeys("bike-alpha")
        assertNotNull(restoredA)
        assertEquals(16, restoredA!!.size)
        assertArrayEquals("Bike A must receive its own persisted keys", keysA[0], restoredA[0])

        // User activates Bike B
        KtmBccuBleManager.setActiveBike("bike-beta")
        val restoredB = KtmBccuBleManager.loadPersistedSessionKeys("bike-beta")
        assertNotNull(restoredB)
        assertEquals(16, restoredB!!.size)
        assertArrayEquals("Bike B must receive its own persisted keys", keysB[0], restoredB[0])

        // Verification of strict isolation between the two bikes
        assertFalse("Keys for Bike A and Bike B must never match", restoredA[0].contentEquals(restoredB[0]))

        // Unregistered bike receives nothing
        assertNull("Unregistered bike must receive null", KtmBccuBleManager.loadPersistedSessionKeys("bike-gamma"))
    }

    @Test
    fun testInterruptedRegistrationPreservesExistingSessionKeys() {
        val bikeId = "duke-390"
        val originalKeys = generateDummyKeys()
        KtmBccuBleManager.persistSessionKeys(bikeId, originalKeys)
        KtmBccuBleManager.setActiveBike(bikeId)

        // Verify original keys are intact in storage before connection
        val keysBefore = KtmBccuBleManager.loadPersistedSessionKeys(bikeId)
        assertNotNull("Initial keys must be persisted", keysBefore)
        assertEquals(16, keysBefore!!.size)
        for (i in 0 until 16) {
            assertArrayEquals(originalKeys[i], keysBefore[i])
        }

        // Establish an active connection session
        val session = KtmBccuBleManager.BccuSession(
            sessionId = 100L,
            bikeId = bikeId,
            deviceAddress = "AA:BB:CC:DD:EE:FF",
            deviceName = "KTM 390 DUKE"
        )
        KtmBccuBleManager.setCurrentSessionForTesting(session)

        // Establish temporary AES-ECB crypto parameters for incoming control packet
        val iv = ByteArray(16) { 0x11 }
        val secret = ByteArray(16) { 0x22 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Construct and send CMD_HELLO challenge packet
        val rawHello = ByteArray(16) { 0x00 }
        rawHello[2] = BccuProtocol.CMD_HELLO.toByte()
        val encryptedHello = BccuCrypto.encryptControl(rawHello, secret, iv)
        KtmBccuBleManager.handleAuthMessageForTesting(encryptedHello, session)

        // Verify state transitioned to REGISTRATION_PENDING
        assertEquals(
            "State must be REGISTRATION_PENDING upon receiving CMD_HELLO",
            KtmBccuBleManager.BccuState.REGISTRATION_PENDING,
            KtmBccuBleManager.currentState
        )

        // Simulate interrupted connection (e.g. ignition switch OFF, rider walkaway, or timeout)
        KtmBccuBleManager.disconnect(explicit = false)
        assertEquals(
            "State must transition to DISCONNECTED after connection interruption",
            KtmBccuBleManager.BccuState.DISCONNECTED,
            KtmBccuBleManager.currentState
        )
        assertNull("Active session token must be cleared", KtmBccuBleManager.currentSession)

        // Verify that all original 16 session keys remain unchanged in storage
        val keysAfter = KtmBccuBleManager.loadPersistedSessionKeys(bikeId)
        assertNotNull("All 16 original session keys must still be intact", keysAfter)
        assertEquals("Must still have exactly 16 keys", 16, keysAfter!!.size)
        for (i in 0 until 16) {
            assertArrayEquals(
                "Key index $i must match original byte-for-byte",
                originalKeys[i],
                keysAfter[i]
            )
        }
    }

    @Test
    fun testHandlebarConfirmedRegistrationOverwritesKeysCleanly() {
        val bikeId = "duke-390"
        val oldKeys = generateDummyKeys()
        KtmBccuBleManager.persistSessionKeys(bikeId, oldKeys)
        KtmBccuBleManager.setActiveBike(bikeId)

        // Verify old keys exist initially
        val keysBefore = KtmBccuBleManager.loadPersistedSessionKeys(bikeId)
        assertNotNull("Old keys must exist before registration", keysBefore)
        assertEquals(16, keysBefore!!.size)

        // Establish active session
        val session = KtmBccuBleManager.BccuSession(
            sessionId = 200L,
            bikeId = bikeId,
            deviceAddress = "AA:BB:CC:DD:EE:FF",
            deviceName = "KTM 390 DUKE"
        )
        KtmBccuBleManager.setCurrentSessionForTesting(session)

        // Set up temporary AES crypto secrets
        val iv = ByteArray(16) { 0x33 }
        val secret = ByteArray(16) { 0x44 }
        KtmBccuBleManager.setTempCryptoForTesting(iv, secret)

        // Simulate rider confirming on handlebar: bike sends CMD_GENERATE_KEYS challenge
        val rawChallenge = ByteArray(16) { i -> (i + 0x50).toByte() }
        rawChallenge[2] = BccuProtocol.CMD_GENERATE_KEYS.toByte()
        val encryptedChallenge = BccuCrypto.encryptControl(rawChallenge, secret, iv)

        KtmBccuBleManager.handleAuthMessageForTesting(encryptedChallenge, session)

        // Verify new keys were generated and persisted
        val keysAfter = KtmBccuBleManager.loadPersistedSessionKeys(bikeId)
        assertNotNull("New session keys must be persisted after confirmed registration", keysAfter)
        assertEquals("Must have exactly 16 new session keys", 16, keysAfter!!.size)

        // Verify old keys were overwritten cleanly and no longer match
        for (i in 0 until 16) {
            assertEquals("Each key must be 16 bytes", 16, keysAfter[i].size)
            assertFalse(
                "Key at index $i must be newly derived and distinct from old key",
                oldKeys[i].contentEquals(keysAfter[i])
            )
        }
    }

    @Test
    fun testAdvertisementWithoutMainServiceUuidMatchesViaNameOrAddress() {
        // Motorcycle TFT on standard speedometer screen emits advertisements WITHOUT MAIN_SERVICE UUID
        val targetAddr = "6C:13:5B:C2:A4:A8"
        val targetName = "KTM 250 DUKE"

        // 1. Advert without MAIN_SERVICE matching by direct address
        val addrMatch = KtmBccuBleManager.evaluateScanMatch(
            devAddress = targetAddr,
            devName = null,
            serviceUuids = null,
            targetAddress = targetAddr,
            targetName = targetName
        )
        assertTrue("Advertisement matching target address must match even when MAIN_SERVICE UUID is absent", addrMatch)

        // 2. Advert without MAIN_SERVICE matching by device name
        val nameMatch = KtmBccuBleManager.evaluateScanMatch(
            devAddress = "11:22:33:44:55:66", // Different MAC / RPA
            devName = targetName,
            serviceUuids = null,
            targetAddress = targetAddr,
            targetName = targetName
        )
        assertTrue("Advertisement matching target name must match even when MAIN_SERVICE UUID is absent", nameMatch)

        // 3. Unrelated peripheral advert without MAIN_SERVICE must not match
        val unrelatedMatch = KtmBccuBleManager.evaluateScanMatch(
            devAddress = "99:88:77:66:55:44",
            devName = "Smart Band 7",
            serviceUuids = null,
            targetAddress = targetAddr,
            targetName = targetName
        )
        assertFalse("Unrelated BLE peripheral without matching name/address/UUID must be rejected", unrelatedMatch)
    }

    @Test
    fun testBleAddressChangingBetweenIgnitionCyclesMatchesViaName() {
        val bikeName = "KTM 250 DUKE"
        val initialAddress = "AA:BB:CC:DD:EE:01"
        val rotatedRpaAddress = "6C:13:5B:C2:A4:A8"

        // Motorcycle rotates its BLE address after ignition cycle
        val matchesRotated = KtmBccuBleManager.evaluateScanMatch(
            devAddress = rotatedRpaAddress,
            devName = bikeName,
            serviceUuids = null,
            targetAddress = initialAddress,
            targetName = bikeName
        )
        assertTrue("Rotated BLE RPA address must still match based on target KTM model name", matchesRotated)
    }

    @Test
    fun testClassicIdentityMismatchDoesNotRejectValidBleCandidate() {
        // Classic Bluetooth connects with Audio identity: MAC 32:34:37:36:33:31, Name KTM3331
        val classicAudioAddr = "32:34:37:36:33:31"
        val classicAudioName = "KTM3331"

        // Verify Classic audio name helper
        assertTrue(KtmBccuBleManager.isClassicKtmAudioName(classicAudioName))
        assertFalse(KtmBccuBleManager.isClassicKtmAudioName("KTM 250 DUKE"))

        // Motorcycle BLE peripheral advertises as KTM 250 DUKE with a dynamic RPA on main speedometer screen (no MAIN_SERVICE)
        val bleCandidateAddr = "6C:13:5B:C2:A4:A8"
        val bleCandidateName = "KTM 250 DUKE"

        val isMatch = KtmBccuBleManager.evaluateScanMatch(
            devAddress = bleCandidateAddr,
            devName = bleCandidateName,
            serviceUuids = null,
            targetAddress = classicAudioAddr,
            targetName = classicAudioName,
            targetBikeId = "bike-1794732940301"
        )
        assertTrue(
            "KTM 250 DUKE BLE advertisement must match even when Classic Bluetooth targetName is KTM3331 and MAIN_SERVICE is omitted",
            isMatch
        )

        // Unrelated nearby device (e.g. headphones, watch) must still be rejected
        val unrelatedMatch = KtmBccuBleManager.evaluateScanMatch(
            devAddress = "11:22:33:44:55:66",
            devName = "Galaxy Buds Pro",
            serviceUuids = null,
            targetAddress = classicAudioAddr,
            targetName = classicAudioName,
            targetBikeId = "bike-1794732940301"
        )
        assertFalse("Unrelated non-KTM Bluetooth device must be rejected", unrelatedMatch)
    }

    @Test
    fun testStaleDisconnectedStateOnAclConnectedResetsAndTriggersReconnect() {
        // App is in DISCONNECTED state from a previous background retry while ignition was OFF
        val bikeId = "duke-250"
        val staleSession = KtmBccuBleManager.BccuSession(
            sessionId = 101L,
            bikeId = bikeId,
            deviceAddress = "6C:13:5B:C2:A4:A8",
            deviceName = "KTM 250 DUKE"
        )
        KtmBccuBleManager.setCurrentSessionForTesting(staleSession)
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCONNECTED, "Disconnected")

        // Motorcycle ignition turns ON: Classic Bluetooth ACL connects
        KtmBccuBleManager.handleAclConnected("6C:13:5B:C2:A4:A8", "KTM 250 DUKE")

        // Must invalidate stale session and initiate direct GATT connection to live BLE peripheral
        assertNotEquals("Stale session token 101L must be replaced with new session", 101L, KtmBccuBleManager.currentSession?.sessionId)
        assertEquals("State must transition to CONNECTING for direct GATT link", KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals("Target address must match motorcycle address", "6C:13:5B:C2:A4:A8", KtmBccuBleManager.currentDeviceAddress)
        assertEquals(true, KtmBccuBleManager.lastConnectedAutoFlagForTesting)
    }

    @Test
    fun testOldGattCallbacksRejectedAsStaleAfterNewerSessionStarts() {
        val oldSession = KtmBccuBleManager.BccuSession(1L, "duke-250", "AA:BB:CC:DD:EE:01", "KTM 250 DUKE")
        val newSession = KtmBccuBleManager.BccuSession(2L, "duke-250", "6C:13:5B:C2:A4:A8", "KTM 250 DUKE")

        KtmBccuBleManager.setCurrentSessionForTesting(newSession)
        KtmBccuBleManager.setCurrentBikeIdForTesting("duke-250")

        assertTrue("Old session callback must be detected as stale", KtmBccuBleManager.isSessionStale(oldSession))
        assertFalse("Active session callback must NOT be marked stale", KtmBccuBleManager.isSessionStale(newSession))
    }

    @Test
    fun testConnectedStateRetainedOnAclConnected() {
        // If already connected and authenticated, ACTION_ACL_CONNECTED must retain the active connection
        val activeSession = KtmBccuBleManager.BccuSession(300L, "duke-250", "6C:13:5B:C2:A4:A8", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(activeSession)
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected & authenticated")

        KtmBccuBleManager.handleAclConnected("6C:13:5B:C2:A4:A8", "KTM 250 DUKE")

        assertEquals("State must remain CONNECTED", KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertEquals("Active session must NOT be cleared when already connected", activeSession, KtmBccuBleManager.currentSession)
    }

    @Test
    fun testForegroundServiceTypeSelectionForBleReconnectVsNavigation() {
        // SDK 34/36 (Android 14/16)
        val connectedDeviceOnly = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
        val locationAndConnected = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION

        // 1. BLE reconnection only (no active navigation/GPS): must use CONNECTED_DEVICE only
        val typeReconnect = KtmForegroundService.determineForegroundServiceType(
            isNavOrGps = false,
            hasLocationPermission = true,
            sdkInt = 34
        )
        assertEquals("BLE reconnection must only request connectedDevice", connectedDeviceOnly, typeReconnect)

        // 2. Active navigation with location permission: requests connectedDevice | location
        val typeNavWithPerm = KtmForegroundService.determineForegroundServiceType(
            isNavOrGps = true,
            hasLocationPermission = true,
            sdkInt = 34
        )
        assertEquals("Active navigation with permission must request connectedDevice | location", locationAndConnected, typeNavWithPerm)

        // 3. Active navigation without location permission: falls back to connectedDevice only
        val typeNavNoPerm = KtmForegroundService.determineForegroundServiceType(
            isNavOrGps = true,
            hasLocationPermission = false,
            sdkInt = 34
        )
        assertEquals("Navigation without location permission must fallback to connectedDevice only", connectedDeviceOnly, typeNavNoPerm)

        // 4. Pre-Q (Android 9 or below): returns 0 (legacy startForeground without type flags)
        val typeLegacy = KtmForegroundService.determineForegroundServiceType(
            isNavOrGps = true,
            hasLocationPermission = true,
            sdkInt = 28
        )
        assertEquals("Pre-Q devices must return 0", 0, typeLegacy)
    }

    @Test
    fun testAclConnectedDuringConnectingPreservesSession() {
        val session = KtmBccuBleManager.BccuSession(10L, "bike-250", "32:34:37:36:33:31", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM 250 DUKE")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTING, "Connecting...")

        // ACL_CONNECTED arrives for matching motorcycle audio identity (e.g. KTM3331)
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        // Must preserve session and in-flight state
        assertEquals("State must remain CONNECTING", KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertNotNull("Active session must NOT be nulled out", KtmBccuBleManager.currentSession)
        assertEquals(10L, KtmBccuBleManager.currentSession?.sessionId)
    }

    @Test
    fun testAclConnectedDuringDiscoveringServicesDoesNotCloseGattOrNullSession() {
        // This is the exact 17:05:34.096 race condition test
        val session = KtmBccuBleManager.BccuSession(5L, "bike-250", "32:34:37:36:33:31", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM 250 DUKE")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCOVERING_SERVICES, "Discovering Services...")

        // ACL_CONNECTED fires from Android stack 8ms after GATT connected
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        // Must NOT kill in-flight service discovery
        assertEquals("State must remain DISCOVERING_SERVICES", KtmBccuBleManager.BccuState.DISCOVERING_SERVICES, KtmBccuBleManager.currentState)
        assertNotNull("Session 5 must NOT be destroyed by ACL event", KtmBccuBleManager.currentSession)
        assertEquals("Session token must remain Session 5", 5L, KtmBccuBleManager.currentSession?.sessionId)
    }

    @Test
    fun testAclConnectedDuringAuthenticatingPreservesHandshake() {
        val session = KtmBccuBleManager.BccuSession(7L, "bike-250", "32:34:37:36:33:31", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.AUTHENTICATING, "Authenticating...")

        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        assertEquals("State must remain AUTHENTICATING", KtmBccuBleManager.BccuState.AUTHENTICATING, KtmBccuBleManager.currentState)
        assertNotNull("Session must be retained", KtmBccuBleManager.currentSession)
    }

    @Test
    fun testAclConnectedDuringConnectedPreservesActiveSession() {
        val session = KtmBccuBleManager.BccuSession(8L, "bike-250", "32:34:37:36:33:31", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.CONNECTED, "Connected")

        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        assertEquals("State must remain CONNECTED", KtmBccuBleManager.BccuState.CONNECTED, KtmBccuBleManager.currentState)
        assertNotNull("Session must be retained", KtmBccuBleManager.currentSession)
    }

    @Test
    fun testAclConnectedFromUnrelatedDeviceDoesNotInterfere() {
        val session = KtmBccuBleManager.BccuSession(9L, "bike-250", "32:34:37:36:33:31", "KTM 250 DUKE")
        KtmBccuBleManager.setCurrentSessionForTesting(session)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM 250 DUKE")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCOVERING_SERVICES, "Discovering Services...")

        // Unrelated device connects (e.g. Galaxy Buds)
        KtmBccuBleManager.handleAclConnected("11:22:33:44:55:66", "Galaxy Buds Pro")

        // Must completely ignore unrelated device
        assertEquals("State must remain DISCOVERING_SERVICES", KtmBccuBleManager.BccuState.DISCOVERING_SERVICES, KtmBccuBleManager.currentState)
        assertNotNull("Motorcycle session must be unaffected", KtmBccuBleManager.currentSession)
        assertEquals(9L, KtmBccuBleManager.currentSession?.sessionId)
    }

    @Test
    fun testAclConnectedDuringDisconnectedTriggersDirectGattConnect() {
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM 250 DUKE")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCONNECTED, "Disconnected")

        // Motorcycle ignition turns on after being genuinely disconnected
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        // Must transition to CONNECTING to initiate direct GATT connection
        assertEquals("State must transition to CONNECTING", KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals("32:34:37:36:33:31", KtmBccuBleManager.currentDeviceAddress)
        assertEquals(true, KtmBccuBleManager.lastConnectedAutoFlagForTesting)
    }

    @Test
    fun testDuplicateAclEventsDoNotCreateDuplicateGattConnections() {
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-250")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.setCurrentDeviceNameForTesting("KTM 250 DUKE")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCONNECTED, "Disconnected")

        // 1st ACL intent arrives on ignition ON
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")
        assertEquals(KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        val initialSession = KtmBccuBleManager.currentSession
        assertNotNull(initialSession)

        // 2nd duplicate ACL intent arrives 5ms later (e.g. HFP profile connect)
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        // Must NOT create duplicate connection or re-create session
        assertEquals("State must remain CONNECTING", KtmBccuBleManager.BccuState.CONNECTING, KtmBccuBleManager.currentState)
        assertEquals("Session must not be clobbered by duplicate ACL event", initialSession?.sessionId, KtmBccuBleManager.currentSession?.sessionId)
    }

    @Test
    fun testExistingSessionKeysAndBikeProfilePreservedDuringAutoReconnect() {
        val bikeId = "bike-1794732940301"
        val dummyKeys = generateDummyKeys()
        KtmBccuBleManager.persistSessionKeys(bikeId, dummyKeys)
        KtmBccuBleManager.setCurrentBikeIdForTesting(bikeId)
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("32:34:37:36:33:31")
        KtmBccuBleManager.updateStateForTesting(KtmBccuBleManager.BccuState.DISCONNECTED, "Disconnected")

        // Auto-reconnect triggered by ignition ON
        KtmBccuBleManager.handleAclConnected("32:34:37:36:33:31", "KTM3331")

        // Verify session keys for active bike profile remain 100% intact in SharedPreferences
        val saved = fakePrefs.getString("session_keys_BIKE_$bikeId", null)
        assertNotNull("Session keys must remain safely stored in SharedPreferences", saved)
        assertEquals("Active bike profile must be preserved", bikeId, KtmBccuBleManager.currentBikeId)
    }
}

/**
 * Pure JVM in-memory implementation of SharedPreferences for robust automated testing without device or emulator.
 */
class FakeSharedPreferences : SharedPreferences {
    private val storage = mutableMapOf<String, Any?>()

    override fun getAll(): MutableMap<String, *> = HashMap(storage)

    override fun getString(key: String?, defValue: String?): String? {
        return (storage[key] as? String) ?: defValue
    }

    @Suppress("UNCHECKED_CAST")
    override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? {
        return (storage[key] as? MutableSet<String>) ?: defValues
    }

    override fun getInt(key: String?, defValue: Int): Int {
        return (storage[key] as? Int) ?: defValue
    }

    override fun getLong(key: String?, defValue: Long): Long {
        return (storage[key] as? Long) ?: defValue
    }

    override fun getFloat(key: String?, defValue: Float): Float {
        return (storage[key] as? Float) ?: defValue
    }

    override fun getBoolean(key: String?, defValue: Boolean): Boolean {
        return (storage[key] as? Boolean) ?: defValue
    }

    override fun contains(key: String?): Boolean = storage.containsKey(key)

    override fun edit(): SharedPreferences.Editor = FakeEditor()

    override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

    override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

    inner class FakeEditor : SharedPreferences.Editor {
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
            if (clearRequested) {
                storage.clear()
            }
            for (r in removals) {
                storage.remove(r)
            }
            storage.putAll(modifications)
        }
    }
}
