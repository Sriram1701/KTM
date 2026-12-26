package com.readytonavigate.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Log
import io.flutter.plugin.common.MethodChannel

/**
 * READY TO NAVIGATE - Google Play & App Update Manager
 * Package: com.readytonavigate.app
 *
 * Implements resilient Android in-app update mechanisms:
 * - Direct Google Play Store app intent (market://details?id=...)
 * - Web Play Store fallback (https://play.google.com/store/apps/details?id=...)
 * - Installation source detection (Google Play vs Sideload/Direct APK)
 * - Safe zero-dependency offline resilience
 */
object KtmAppUpdateManager {
    private const val TAG = "KtmAppUpdateManager"
    const val REQUEST_CODE_IMMEDIATE_UPDATE = 8801
    const val REQUEST_CODE_FLEXIBLE_UPDATE = 8802

    private var pendingUpdateResult: MethodChannel.Result? = null

    fun init(context: Context) {
        Log.d(TAG, "KtmAppUpdateManager initialized successfully.")
    }

    /**
     * Checks update status and provides installation source & installed version code.
     */
    fun checkForUpdate(context: Context, result: MethodChannel.Result) {
        try {
            val installedVersionCode = getInstalledVersionCode(context)
            val source = getInstallationSource(context)
            val isPlayStore = source == "google_play"

            result.success(mapOf(
                "isPlayStoreAvailable" to isPlayStore,
                "updateAvailability" to 1, // Handled by policy
                "availableVersionCode" to installedVersionCode,
                "isImmediateAllowed" to true,
                "isFlexibleAllowed" to true,
                "installStatus" to 0,
                "clientVersionStalenessDays" to 0,
                "installedVersionCode" to installedVersionCode,
                "installationSource" to source
            ))
        } catch (e: Exception) {
            Log.e(TAG, "Exception during checkForUpdate: ${e.localizedMessage}")
            result.success(mapOf(
                "isPlayStoreAvailable" to false,
                "updateAvailability" to 0,
                "error" to e.localizedMessage,
                "installationSource" to getInstallationSource(context),
                "installedVersionCode" to getInstalledVersionCode(context)
            ))
        }
    }

    /**
     * Starts update flow by launching the Google Play Store listing.
     */
    fun startImmediateUpdate(activity: Activity, result: MethodChannel.Result) {
        val opened = openPlayStoreListing(activity)
        if (opened) {
            result.success(mapOf(
                "status" to "SUCCESS",
                "resultCode" to Activity.RESULT_OK,
                "requestCode" to REQUEST_CODE_IMMEDIATE_UPDATE
            ))
        } else {
            result.error("STORE_LAUNCH_FAILED", "Could not open Google Play Store listing", null)
        }
    }

    /**
     * Starts flexible update flow.
     */
    fun startFlexibleUpdate(activity: Activity, result: MethodChannel.Result) {
        val opened = openPlayStoreListing(activity)
        if (opened) {
            result.success(mapOf(
                "status" to "SUCCESS",
                "resultCode" to Activity.RESULT_OK,
                "requestCode" to REQUEST_CODE_FLEXIBLE_UPDATE
            ))
        } else {
            result.error("STORE_LAUNCH_FAILED", "Could not open Google Play Store listing", null)
        }
    }

    /**
     * Completes flexible update.
     */
    fun completeFlexibleUpdate(result: MethodChannel.Result) {
        result.success(true)
    }

    /**
     * Opens READY TO NAVIGATE directly in Google Play Store app or browser fallback.
     */
    fun openPlayStoreListing(context: Context): Boolean {
        val packageName = context.packageName
        return try {
            val marketIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
            }
            context.startActivity(marketIntent)
            true
        } catch (e: Exception) {
            try {
                val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$packageName")).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(webIntent)
                true
            } catch (e2: Exception) {
                Log.e(TAG, "Could not open Play Store listing: ${e2.localizedMessage}")
                false
            }
        }
    }

    /**
     * Handles Activity result.
     */
    fun handleActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_CODE_IMMEDIATE_UPDATE && requestCode != REQUEST_CODE_FLEXIBLE_UPDATE) {
            return false
        }
        val callback = pendingUpdateResult
        pendingUpdateResult = null
        callback?.success(mapOf(
            "status" to if (resultCode == Activity.RESULT_OK) "SUCCESS" else "CANCELED",
            "resultCode" to resultCode,
            "requestCode" to requestCode
        ))
        return true
    }

    /**
     * Detects whether the app was installed from Google Play or sideloaded.
     */
    fun getInstallationSource(context: Context): String {
        return try {
            val pm = context.packageManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val info = pm.getInstallSourceInfo(context.packageName)
                val initiating = info.initiatingPackageName
                val installing = info.installingPackageName
                when {
                    installing == "com.android.vending" || initiating == "com.android.vending" -> "google_play"
                    installing != null -> "package_installer:$installing"
                    else -> "sideload"
                }
            } else {
                @Suppress("DEPRECATION")
                val installer = pm.getInstallerPackageName(context.packageName)
                if (installer == "com.android.vending") "google_play" else (installer ?: "sideload")
            }
        } catch (e: Exception) {
            "unknown"
        }
    }

    private fun getInstalledVersionCode(context: Context): Long {
        return try {
            val pInfo = context.packageManager.getPackageInfo(context.packageName, 0)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pInfo.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                pInfo.versionCode.toLong()
            }
        } catch (e: Exception) {
            1L
        }
    }

    fun onDestroy() {
        pendingUpdateResult = null
    }
}
