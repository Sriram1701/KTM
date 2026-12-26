package com.readytonavigate.app

import android.content.Context
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.util.Log

object KtmMediaSessionManager {
    private const val TAG = "KtmMediaSessionManager"
    private const val STANDBY_TITLE = "READY TO NAVIGATE"
    private const val DEFAULT_RIDER_NAME = "RIDER"
    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val FLUTTER_RIDER_NAME_KEY = "flutter.ktm_rider_name"
    private const val FLUTTER_SHOW_RIDER_NAME_KEY = "flutter.ktm_tft_show_rider_name"

    private var mediaSession: MediaSession? = null
    private var isInitialized = false
    private var standbyRiderName: String = DEFAULT_RIDER_NAME
    private var showRiderNameInStandby: Boolean = true
    private var lastTitle: String? = null
    private var lastSubtitle: String? = null
    private var isShowingStandby: Boolean = false

    fun isRiderNameVisible(): Boolean = showRiderNameInStandby

    fun setShowRiderNameInStandby(show: Boolean) {
        showRiderNameInStandby = show
    }

    fun formatStandbyWelcome(
        riderName: String?,
        showRiderName: Boolean = showRiderNameInStandby
    ): Pair<String, String> {
        if (!showRiderName) {
            return STANDBY_TITLE to ""
        }
        val trimmed = riderName?.trim().orEmpty()
        val displayRider = if (trimmed.isNotBlank() && !trimmed.equals("Rider", ignoreCase = true)) {
            trimmed.uppercase()
        } else {
            DEFAULT_RIDER_NAME
        }
        return STANDBY_TITLE to "WELCOME, $displayRider"
    }

    fun setStandbyRiderName(riderName: String?) {
        val (_, welcomeSub) = formatStandbyWelcome(riderName, showRiderName = true)
        standbyRiderName = welcomeSub.removePrefix("WELCOME, ")
    }

    internal fun getLastTitleForTesting(): String? = lastTitle
    internal fun getLastSubtitleForTesting(): String? = lastSubtitle
    internal fun isShowingStandbyForTesting(): Boolean = isShowingStandby
    internal fun getStandbyRiderNameForTesting(): String = standbyRiderName

    internal fun isInitializedForTesting(): Boolean = isInitialized

    internal fun resetForTesting() {
        standbyRiderName = DEFAULT_RIDER_NAME
        showRiderNameInStandby = true
        lastTitle = null
        lastSubtitle = null
        isShowingStandby = false
        isInitialized = false
        mediaSession = null
    }

    internal fun restoreRiderNameFromPrefs(prefs: android.content.SharedPreferences) {
        showRiderNameInStandby = prefs.getBoolean(FLUTTER_SHOW_RIDER_NAME_KEY, true)
        var restoredFromPrefs = false
        if (standbyRiderName == DEFAULT_RIDER_NAME) {
            val persisted = prefs.getString(FLUTTER_RIDER_NAME_KEY, null)
            if (!persisted.isNullOrBlank()) {
                setStandbyRiderName(persisted)
                restoredFromPrefs = true
            }
        }
        Log.i(
            TAG,
            "[TFT WELCOME DIAG] restoreRiderNameFromPrefs: restoredFromPrefs=$restoredFromPrefs, hasCustomRiderName=${standbyRiderName != DEFAULT_RIDER_NAME}, showRiderNameInStandby=$showRiderNameInStandby"
        )
    }

    fun init(context: Context) {
        try {
            val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            restoreRiderNameFromPrefs(prefs)
        } catch (e: Exception) {
            Log.w(TAG, "[TFT WELCOME DIAG] Unable to read persisted rider name: ${e.message}")
        }

        if (isInitialized && mediaSession != null) {
            Log.d(TAG, "[TFT WELCOME DIAG] MediaSession already initialized (isActive=${mediaSession?.isActive})")
            return
        }

        try {
            mediaSession = MediaSession(context, "KtmNavigationMediaSession").apply {
                isActive = true
            }
            isInitialized = true
            Log.i(TAG, "[TFT WELCOME DIAG] MediaSession initialized successfully (isActive=${mediaSession?.isActive})")
        } catch (e: Exception) {
            Log.e(TAG, "[TFT WELCOME DIAG] Error initializing MediaSession: ${e.message}")
        }
    }

    fun showStandbyWelcome(riderName: String? = null, force: Boolean = false): Pair<String, String> {
        if (riderName != null) {
            setStandbyRiderName(riderName)
        }
        val (title, subtitle) = formatStandbyWelcome(standbyRiderName, showRiderNameInStandby)
        if (!force && isShowingStandby && lastTitle == title && lastSubtitle == subtitle) {
            Log.d(TAG, "[TFT WELCOME DIAG] showStandbyWelcome skipped by deduplication (force=false, isShowingStandby=true, subtitlePresent=${subtitle.isNotEmpty()})")
            return title to subtitle
        }

        lastTitle = title
        lastSubtitle = subtitle
        isShowingStandby = true

        try {
            val session = mediaSession
            if (session == null) {
                Log.w(TAG, "[TFT WELCOME DIAG] showStandbyWelcome skipped MediaSession publish: mediaSession is null")
                return title to subtitle
            }
            if (!session.isActive) {
                session.isActive = true
            }

            val description = if (subtitle.isNotEmpty()) "$title • $subtitle" else title
            val metadata = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, subtitle)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, subtitle)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, STANDBY_TITLE)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_DESCRIPTION, description)
                .putLong(MediaMetadata.METADATA_KEY_TRACK_NUMBER, 1L)
                .putLong(MediaMetadata.METADATA_KEY_NUM_TRACKS, 1L)
                .build()
            session.setMetadata(metadata)

            val state = PlaybackState.Builder()
                .setState(PlaybackState.STATE_PAUSED, 0L, 0f)
                .setActions(
                    PlaybackState.ACTION_PLAY or
                    PlaybackState.ACTION_PAUSE or
                    PlaybackState.ACTION_SKIP_TO_NEXT or
                    PlaybackState.ACTION_SKIP_TO_PREVIOUS
                )
                .build()
            session.setPlaybackState(state)
            Log.i(
                TAG,
                "[TFT WELCOME DIAG] MediaSession standby welcome published: title='$title', subtitlePresent=${subtitle.isNotEmpty()}, subtitleLen=${subtitle.length}, playbackState=STATE_PAUSED, sessionActive=${session.isActive}, force=$force"
            )
        } catch (e: Exception) {
            Log.e(TAG, "[TFT WELCOME DIAG] Error updating standby welcome: ${e.message}")
        }
        return title to subtitle
    }

    fun updateNavigation(title: String, subtitle: String, album: String = "READY TO NAVIGATE Navigation") {
        lastTitle = title
        lastSubtitle = subtitle
        isShowingStandby = false

        try {
            val session = mediaSession ?: return
            if (!session.isActive) {
                session.isActive = true
            }

            val metadata = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, subtitle)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, subtitle)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, album)
                .putString(MediaMetadata.METADATA_KEY_DISPLAY_DESCRIPTION, "$title • $subtitle")
                .putLong(MediaMetadata.METADATA_KEY_TRACK_NUMBER, 1L)
                .putLong(MediaMetadata.METADATA_KEY_NUM_TRACKS, 1L)
                .build()

            session.setMetadata(metadata)

            val state = PlaybackState.Builder()
                .setState(PlaybackState.STATE_PLAYING, 0L, 1.0f)
                .setActions(
                    PlaybackState.ACTION_PLAY or
                    PlaybackState.ACTION_PAUSE or
                    PlaybackState.ACTION_SKIP_TO_NEXT or
                    PlaybackState.ACTION_SKIP_TO_PREVIOUS
                )
                .build()

            session.setPlaybackState(state)
            Log.d(TAG, "MediaSession updated with Navigation: '$title' | '$subtitle'")
        } catch (e: Exception) {
            Log.e(TAG, "Error updating MediaSession navigation: ${e.message}")
        }
    }

    fun clearNavigation(): Pair<String, String> {
        return showStandbyWelcome(force = false)
    }

    fun release() {
        try {
            mediaSession?.isActive = false
            mediaSession?.release()
            mediaSession = null
            isInitialized = false
        } catch (e: Exception) {
            Log.e(TAG, "Error releasing MediaSession: ${e.message}")
        }
    }
}

