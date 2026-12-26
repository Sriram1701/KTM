package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Unit tests for Change 4: TFT Automatic Welcome Restoration Fix.
 */
class KtmWelcomeRestorationTest {

    @Before
    fun setUp() {
        KtmMediaSessionManager.resetForTesting()
        KtmBccuBleManager.resetForTesting()
    }

    @Test
    fun test1_and_2_savedRiderNameRestoredFromFlutterPrefsOnStartup() {
        val prefs = FakeSharedPreferences()
        prefs.edit().putString("flutter.ktm_rider_name", "Sriram").commit()

        KtmMediaSessionManager.restoreRiderNameFromPrefs(prefs)
        assertEquals("SRIRAM", KtmMediaSessionManager.getStandbyRiderNameForTesting())

        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome()
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("WELCOME, SRIRAM", subtitle)
    }

    @Test
    fun test3_and_4_bleDisconnectResetsStandbyDedupAndSameProcessReconnectSendsAgain() {
        // Session 1: send standby welcome once
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        assertEquals("WELCOME, SRIRAM", KtmBccuBleManager.getLastStandbyNotificationTextForTesting())
        assertEquals(1, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)

        // BLE disconnects (temporary link loss) -> dedup cache must clear
        KtmBccuBleManager.disconnect(explicit = false, stopForegroundService = false)
        assertNull(KtmBccuBleManager.getLastStandbyNotificationTextForTesting())

        // Same-process reconnect -> welcome notification is sent again for new session
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        assertEquals("WELCOME, SRIRAM", KtmBccuBleManager.getLastStandbyNotificationTextForTesting())
        assertEquals(2, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)
    }

    @Test
    fun test5_repeatedWelcomeInSameSessionRemainsDeduplicated() {
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")

        assertEquals(1, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)
    }

    @Test
    fun test6_activeNavigationSuppressesStandbyWelcomeNotification() {
        KtmBccuBleManager.setGuidanceActiveForTesting(true)
        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")

        assertNull(KtmBccuBleManager.getLastStandbyNotificationTextForTesting())
        assertEquals(0, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)
    }

    @Test
    fun test7_endingNavigationRestoresSavedRiderStandbyWelcome() {
        val prefs = FakeSharedPreferences()
        prefs.edit().putString("flutter.ktm_rider_name", "Arjun").commit()
        KtmMediaSessionManager.restoreRiderNameFromPrefs(prefs)
        KtmMediaSessionManager.showStandbyWelcome()

        KtmMediaSessionManager.updateNavigation("200 m Turn Left", "100 Feet Rd")
        assertFalse(KtmMediaSessionManager.isShowingStandbyForTesting())

        KtmMediaSessionManager.clearNavigation()
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
        assertEquals("READY TO NAVIGATE", KtmMediaSessionManager.getLastTitleForTesting())
        assertEquals("WELCOME, ARJUN", KtmMediaSessionManager.getLastSubtitleForTesting())
    }

    @Test
    fun test8_explicitStopBehaviorRemainsUnaffected() {
        val mockPrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(mockPrefs)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-duke-390")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:02")

        KtmBccuBleManager.sendNotificationOnceForStandby("WELCOME, SRIRAM")
        assertEquals(1, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)

        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(KtmBccuBleManager.isExplicitDisconnect)
        assertTrue(mockPrefs.getBoolean("explicit_ble_disconnect", false))
        assertNull(KtmBccuBleManager.getLastStandbyNotificationTextForTesting())

        // Auto-connect remains blocked after STOP
        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:02", "KTM Duke 390", auto = true, bikeId = "bike-duke-390")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
    }
}
