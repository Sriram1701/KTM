package com.readytonavigate.app

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

/**
 * Unit tests for Change 5: TFT Welcome Rider Name Toggle.
 */
class KtmWelcomeToggleTest {

    @Before
    fun setUp() {
        KtmMediaSessionManager.resetForTesting()
        KtmBccuBleManager.resetForTesting()
    }

    @Test
    fun test1_defaultPreferenceIsEnabledAndSendsPersonalizedWelcome() {
        assertTrue(KtmMediaSessionManager.isRiderNameVisible())
        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome("Sriram")
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("WELCOME, SRIRAM", subtitle)

        KtmBccuBleManager.sendNotificationOnceForStandby(subtitle)
        assertEquals(1, KtmBccuBleManager.standbyNotificationAttemptCountForTesting)
        assertEquals("WELCOME, SRIRAM", KtmBccuBleManager.getLastStandbyNotificationTextForTesting())
    }

    @Test
    fun test2_disabledStateKeepsHeadingHidesRiderNameAndUses070aVisibilityOff() {
        KtmMediaSessionManager.setStandbyRiderName("Sriram")
        KtmMediaSessionManager.setShowRiderNameInStandby(false)

        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome(force = true)
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("", subtitle)
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())

        KtmBccuBleManager.clearStandbyNotification()
        assertEquals(1, KtmBccuBleManager.standbyNotificationHiddenCountForTesting)
        assertNull(KtmBccuBleManager.getLastStandbyNotificationTextForTesting())

        // Verify exact existing 070a Visibility.OFF packet format: [Visibility.OFF (1), NotificationIcon.UNKNOWN (0)]
        val offPayload = BccuProtocol.buildNotificationPayload(
            BccuProtocol.NotificationIcon.UNKNOWN,
            "",
            BccuProtocol.Visibility.OFF
        )
        assertArrayEquals(byteArrayOf(1, 0), offPayload)
    }

    @Test
    fun test3_backgroundInitializationRespectsSavedHiddenPreference() {
        val prefs = FakeSharedPreferences()
        prefs.edit()
            .putString("flutter.ktm_rider_name", "Sriram")
            .putBoolean("flutter.ktm_tft_show_rider_name", false)
            .commit()

        KtmMediaSessionManager.restoreRiderNameFromPrefs(prefs)
        assertFalse(KtmMediaSessionManager.isRiderNameVisible())
        assertEquals("SRIRAM", KtmMediaSessionManager.getStandbyRiderNameForTesting())

        val (title, subtitle) = KtmMediaSessionManager.showStandbyWelcome()
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("", subtitle)
    }

    @Test
    fun test4_toggleDuringNavigationDefersUntilClearNavigationRestoresLatestPreference() {
        KtmMediaSessionManager.setStandbyRiderName("Sriram")
        KtmMediaSessionManager.showStandbyWelcome()

        // Active navigation starts
        KtmMediaSessionManager.updateNavigation("350 m Turn Right", "MG Road")
        KtmBccuBleManager.setGuidanceActiveForTesting(true)
        assertFalse(KtmMediaSessionManager.isShowingStandbyForTesting())

        // User toggles rider name OFF during navigation -> standby display must not overwrite active nav
        KtmMediaSessionManager.setShowRiderNameInStandby(false)
        KtmBccuBleManager.clearStandbyNotification()
        assertFalse(KtmMediaSessionManager.isShowingStandbyForTesting())
        assertEquals("350 m Turn Right", KtmMediaSessionManager.getLastTitleForTesting())
        assertEquals(0, KtmBccuBleManager.standbyNotificationHiddenCountForTesting)

        // Navigation ends -> clearNavigation restores standby with hidden rider name
        KtmBccuBleManager.setGuidanceActiveForTesting(false)
        val (title, subtitle) = KtmMediaSessionManager.clearNavigation()
        assertTrue(KtmMediaSessionManager.isShowingStandbyForTesting())
        assertEquals("READY TO NAVIGATE", title)
        assertEquals("", subtitle)

        // Toggling back ON later restores personalized welcome
        KtmMediaSessionManager.setShowRiderNameInStandby(true)
        val (titleOn, subOn) = KtmMediaSessionManager.showStandbyWelcome(force = true)
        assertEquals("READY TO NAVIGATE", titleOn)
        assertEquals("WELCOME, SRIRAM", subOn)
    }

    @Test
    fun test5_explicitStopBehaviorRemainsUnaffected() {
        val mockPrefs = FakeSharedPreferences()
        KtmBccuBleManager.setPreferencesForTesting(mockPrefs)
        KtmBccuBleManager.setCurrentBikeIdForTesting("bike-duke-390")
        KtmBccuBleManager.setCurrentDeviceAddressForTesting("AA:BB:CC:DD:EE:02")

        KtmBccuBleManager.disconnect(explicit = true, stopForegroundService = false)
        assertTrue(KtmBccuBleManager.isExplicitDisconnect)
        assertTrue(mockPrefs.getBoolean("explicit_ble_disconnect", false))

        KtmBccuBleManager.connect("AA:BB:CC:DD:EE:02", "KTM Duke 390", auto = true, bikeId = "bike-duke-390")
        assertEquals(KtmBccuBleManager.BccuState.DISCONNECTED, KtmBccuBleManager.currentState)
    }
}
