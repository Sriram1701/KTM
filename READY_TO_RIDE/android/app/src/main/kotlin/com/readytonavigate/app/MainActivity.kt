package com.readytonavigate.app

import android.app.Activity
import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import java.util.Locale
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import android.util.Log
import com.google.android.gms.common.api.ResolvableApiException
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import com.google.android.gms.location.LocationSettingsResponse
import com.google.android.gms.location.Priority
import com.google.android.gms.location.SettingsClient
import com.google.android.gms.tasks.Task
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "KtmMainActivity"
        private const val REQUEST_CHECK_LOCATION_SETTINGS = 1009
        private val mainHandler = Handler(Looper.getMainLooper())
        var eventSink: EventChannel.EventSink? = null
        var gpsEventSink: EventChannel.EventSink? = null

        fun broadcastLocation(loc: Location) {
            val payload = mapOf(
                "latitude" to loc.latitude,
                "longitude" to loc.longitude,
                "altitude" to loc.altitude,
                "speed" to (loc.speed * 3.6), // convert m/s to km/h
                "accuracy" to loc.accuracy.toDouble(),
                "bearing" to loc.bearing.toDouble(),
                "timestampMs" to loc.time,
                "provider" to (loc.provider ?: "gps")
            )
            mainHandler.post {
                try {
                    gpsEventSink?.success(payload)
                } catch (_: Exception) {}
            }
        }

        fun broadcastNavigationUpdate(payload: Map<String, Any?>) {
            mainHandler.post {
                try {
                    eventSink?.success(payload)
                } catch (_: Exception) {}
            }
        }
    }

    private val NAV_METHOD_CHANNEL = "com.readytonavigate.app/navigation"
    private val UPDATE_METHOD_CHANNEL = "com.readytonavigate.app/app_update"
    private val NAV_EVENT_CHANNEL = "com.readytonavigate.app/navigation_events"
    private val BCCU_EVENT_CHANNEL = "com.readytonavigate.app/bccu_events"
    private val GPS_EVENT_CHANNEL = "com.readytonavigate.app/gps_events"

    private var bccuEventSink: EventChannel.EventSink? = null

    private var locationManager: LocationManager? = null
    private var gpsLocationListener: LocationListener? = null
    private var isGpsTrackingActive: Boolean = false
    private var currentBestLocation: Location? = null
    private var pendingGpsResult: MethodChannel.Result? = null

    private var tts: TextToSpeech? = null
    private var ttsInitialized = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Initialize MediaSession and BCCU BLE manager for KTM TFT display
        KtmMediaSessionManager.init(applicationContext)
        KtmBccuBleManager.init(applicationContext, waitForFlutterSync = true)
        KtmAppUpdateManager.init(this)

        // MethodChannel for Play Core In-App Updates and installation source
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkForPlayStoreUpdate" -> {
                    KtmAppUpdateManager.checkForUpdate(this, result)
                }
                "startImmediateUpdate" -> {
                    KtmAppUpdateManager.startImmediateUpdate(this, result)
                }
                "startFlexibleUpdate" -> {
                    KtmAppUpdateManager.startFlexibleUpdate(this, result)
                }
                "completeFlexibleUpdate" -> {
                    KtmAppUpdateManager.completeFlexibleUpdate(result)
                }
                "openPlayStoreListing" -> {
                    val opened = KtmAppUpdateManager.openPlayStoreListing(this)
                    result.success(opened)
                }
                "getInstallationSource" -> {
                    val source = KtmAppUpdateManager.getInstallationSource(this)
                    result.success(source)
                }
                else -> result.notImplemented()
            }
        }

        // MethodChannel for permission queries, bonded devices, and settings intents
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isNotificationAccessGranted" -> {
                    val isGranted = isNotificationAccessGranted(context)
                    result.success(isGranted)
                }
                "openNotificationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }
                "openAppDetailsSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", packageName, null)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }
                "openBluetoothSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }
                "isBluetoothSupported" -> {
                    val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                    result.success(bluetoothManager?.adapter != null)
                }
                "isBluetoothEnabled" -> {
                    val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                    result.success(bluetoothManager?.adapter?.isEnabled == true)
                }
                "getAndroidSdkVersion" -> {
                    result.success(Build.VERSION.SDK_INT)
                }
                "getBondedDevices" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val hasConnect = ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
                            if (!hasConnect) {
                                result.success(emptyList<Map<String, Any?>>())
                                return@setMethodCallHandler
                            }
                        }
                        val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                        val adapter = bluetoothManager?.adapter
                        val bondedList = mutableListOf<Map<String, Any?>>()
                        adapter?.bondedDevices?.forEach { dev ->
                            bondedList.add(
                                mapOf(
                                    "name" to (dev.name ?: "Unknown Device"),
                                    "address" to dev.address,
                                    "type" to dev.type,
                                    "bondState" to dev.bondState
                                )
                            )
                        }
                        result.success(bondedList)
                    } catch (e: Exception) {
                        result.error("BLUETOOTH_ERROR", e.localizedMessage, null)
                    }
                }
                "queryActiveNavigation" -> {
                    val payload = KtmNavListenerService.queryActiveNavigation()
                    result.success(payload)
                }
                "updateTftMediaNavigation" -> {
                    val title = call.argument<String>("title") ?: ""
                    val subtitle = call.argument<String>("subtitle") ?: ""
                    KtmMediaSessionManager.updateNavigation(title, subtitle)
                    result.success(true)
                }
                "clearTftMediaNavigation" -> {
                    KtmMediaSessionManager.clearNavigation()
                    result.success(true)
                }
                "sendTftWelcomeMessage" -> {
                    val rawName = call.argument<String>("riderName")?.trim() ?: ""
                    val showRiderName = call.argument<Boolean>("showRiderName")
                    if (showRiderName != null) {
                        KtmMediaSessionManager.setShowRiderNameInStandby(showRiderName)
                    }
                    KtmMediaSessionManager.setStandbyRiderName(rawName)

                    val isNavActive = KtmBccuBleManager.isGuidanceActiveState ||
                        KtmForegroundService.isNavigationActive ||
                        (KtmNavListenerService.queryActiveNavigation()?.get("navigationActive") == true)

                    if (!isNavActive) {
                        val (_, welcomeSub) = KtmMediaSessionManager.showStandbyWelcome(rawName)

                        // Dispatch via BCCU BLE Notification characteristic (070a) if Gen-3 BCCU is connected
                        if (KtmBccuBleManager.currentState == KtmBccuBleManager.BccuState.CONNECTED) {
                            if (KtmMediaSessionManager.isRiderNameVisible() && welcomeSub.isNotBlank()) {
                                KtmBccuBleManager.sendNotificationOnceForStandby(
                                    welcomeSub,
                                    BccuProtocol.NotificationIcon.INFORMATION
                                )
                            } else {
                                KtmBccuBleManager.clearStandbyNotification()
                            }
                        }
                    } else {
                        KtmBccuBleManager.resetStandbyNotificationDedup()
                    }

                    result.success(true)
                }
                "setTftWelcomeVisibility" -> {
                    val showRiderName = call.argument<Boolean>("showRiderName") ?: true
                    val rawName = call.argument<String>("riderName")?.trim() ?: ""
                    val currentBleState = KtmBccuBleManager.currentState
                    KtmMediaSessionManager.setShowRiderNameInStandby(showRiderName)
                    if (rawName.isNotEmpty()) {
                        KtmMediaSessionManager.setStandbyRiderName(rawName)
                    }

                    val isNavActive = KtmBccuBleManager.isGuidanceActiveState ||
                        KtmForegroundService.isNavigationActive ||
                        (KtmNavListenerService.queryActiveNavigation()?.get("navigationActive") == true)

                    Log.i(
                        TAG,
                        "[TFT WELCOME DIAG] setTftWelcomeVisibility invoked: showRiderName=$showRiderName, hasRiderName=${rawName.isNotEmpty()}, isNavActive=$isNavActive, bccuState=$currentBleState"
                    )

                    if (!isNavActive) {
                        val (_, welcomeSub) = KtmMediaSessionManager.showStandbyWelcome(force = true)
                        if (currentBleState == KtmBccuBleManager.BccuState.CONNECTED) {
                            if (showRiderName && welcomeSub.isNotBlank()) {
                                Log.i(TAG, "[TFT WELCOME DIAG] Requesting standby welcome 070A notification (subtitleLen=${welcomeSub.length})")
                                KtmBccuBleManager.resetStandbyNotificationDedup()
                                KtmBccuBleManager.sendNotificationOnceForStandby(
                                    welcomeSub,
                                    BccuProtocol.NotificationIcon.INFORMATION
                                )
                            } else {
                                Log.i(TAG, "[TFT WELCOME DIAG] Requesting standby 070A notification clear")
                                KtmBccuBleManager.clearStandbyNotification()
                            }
                        } else {
                            Log.d(TAG, "[TFT WELCOME DIAG] Skipping 070A dispatch: bccuState=$currentBleState != CONNECTED")
                        }
                    } else {
                        // Defer standby display update until navigation ends
                        Log.i(TAG, "[TFT WELCOME DIAG] Standby update deferred because isNavActive=true")
                        KtmBccuBleManager.resetStandbyNotificationDedup()
                    }

                    result.success(true)
                }
                "connectBccu" -> {
                    val address = call.argument<String>("address") ?: ""
                    val name = call.argument<String>("name")
                    val bikeId = call.argument<String>("bikeId")
                    val auto = call.argument<Boolean>("auto") ?: false
                    if (address.isNotEmpty()) {
                        KtmBccuBleManager.connect(address, name, auto = auto, bikeId = bikeId)
                        result.success(true)
                    } else {
                        result.error("INVALID_ADDRESS", "Address cannot be empty", null)
                    }
                }
                "disconnectBccu" -> {
                    KtmBccuBleManager.disconnect(explicit = true)
                    result.success(true)
                }
                "setActiveBike" -> {
                    val bikeId = call.argument<String>("bikeId")
                    KtmBccuBleManager.setActiveBike(bikeId)
                    result.success(true)
                }
                "getBccuState" -> {
                    result.success(mapOf(
                        "state" to KtmBccuBleManager.currentState.name,
                        "deviceAddress" to (KtmBccuBleManager.currentDeviceAddress ?: ""),
                        "deviceName" to (KtmBccuBleManager.currentDeviceName ?: ""),
                        "stableIdentity" to (KtmBccuBleManager.currentStableIdentity ?: ""),
                        "bikeId" to (KtmBccuBleManager.currentBikeId ?: ""),
                        "explicitDisconnect" to KtmBccuBleManager.isExplicitDisconnect
                    ))
                }
                "sendBccuTurn" -> {
                    val instruction = call.argument<String>("instruction") ?: ""
                    val distance = call.argument<String>("distance") ?: ""
                    val road = call.argument<String>("road") ?: ""
                    val direction = call.argument<String>("direction") ?: ""
                    val destinationEta = call.argument<String>("destinationEta") ?: ""
                    val destinationDistance = call.argument<String>("destinationDistance") ?: ""
                    val dirNorm = direction.lowercase().replace(" ", "").replace("-", "").replace("_", "")
                    val icon = when {
                        dirNorm == "left" || dirNorm == "turnleft" -> BccuProtocol.TurnIcon.QUITE_LEFT
                        dirNorm == "right" || dirNorm == "turnright" -> BccuProtocol.TurnIcon.QUITE_RIGHT
                        dirNorm == "slightleft" || dirNorm == "lightleft" -> BccuProtocol.TurnIcon.LIGHT_LEFT
                        dirNorm == "slightright" || dirNorm == "lightright" -> BccuProtocol.TurnIcon.LIGHT_RIGHT
                        dirNorm == "heavyleft" || dirNorm == "sharpleft" -> BccuProtocol.TurnIcon.HEAVY_LEFT
                        dirNorm == "heavyright" || dirNorm == "sharpright" -> BccuProtocol.TurnIcon.HEAVY_RIGHT
                        dirNorm == "keepleft" -> BccuProtocol.TurnIcon.KEEP_LEFT
                        dirNorm == "keepright" -> BccuProtocol.TurnIcon.KEEP_RIGHT
                        dirNorm == "uturnleft" -> BccuProtocol.TurnIcon.UTURN_LEFT
                        dirNorm == "uturn" || dirNorm == "uturnright" -> BccuProtocol.TurnIcon.UTURN_RIGHT
                        dirNorm == "roundabout" || dirNorm == "rotary" -> BccuProtocol.TurnIcon.RAB_SECT_2_RH
                        dirNorm == "arrive" || dirNorm == "destination" -> BccuProtocol.TurnIcon.END
                        dirNorm == "straight" || dirNorm == "continue" || dirNorm.startsWith("toward") -> BccuProtocol.TurnIcon.GO_STRAIGHT
                        else -> KtmBccuBleManager.parseTurnIcon("$instruction $road $direction")
                    }
                    KtmBccuBleManager.sendTurn(
                        icon = icon,
                        distanceText = distance,
                        roadText = road,
                        instructionText = instruction,
                        destinationEta = destinationEta,
                        destinationDistance = destinationDistance
                    )
                    result.success(true)
                }
                "clearBccuTurn" -> {
                    KtmBccuBleManager.clearNavigation()
                    result.success(true)
                }
                "startBackgroundNavigation" -> {
                    val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    if (!hasFine && !hasCoarse) {
                        result.error("PERMISSION_DENIED", "Location permission not granted", null)
                        return@setMethodCallHandler
                    }
                    val destination = call.argument<String>("destination") ?: ""
                    val destLat = call.argument<Double>("destLat") ?: 0.0
                    val destLng = call.argument<Double>("destLng") ?: 0.0
                    @Suppress("UNCHECKED_CAST")
                    val stepsList = (call.argument<List<Map<String, Any>>>("steps") ?: emptyList())
                    val initialDistance = call.argument<String>("initialDistance") ?: ""
                    val initialEta = call.argument<String>("initialEta") ?: ""

                    KtmForegroundService.startNavigationSession(
                        context = applicationContext,
                        destination = destination,
                        destLat = destLat,
                        destLng = destLng,
                        steps = stepsList,
                        initialDistance = initialDistance,
                        initialEta = initialEta
                    )
                    result.success(true)
                }
                "stopBackgroundNavigation" -> {
                    KtmForegroundService.stopNavigationSession(applicationContext)
                    result.success(true)
                }
                "startGpsTracking" -> {
                    val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    if (!hasFine && !hasCoarse) {
                        result.error("PERMISSION_DENIED", "Location permission not granted", null)
                        return@setMethodCallHandler
                    }
                    val force = call.argument<Boolean>("force") ?: false
                    try {
                        startGpsUpdates(force = force)
                        KtmForegroundService.startGpsTracking(applicationContext)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("GPS_ERROR", e.localizedMessage, null)
                    }
                }
                "stopGpsTracking" -> {
                    stopGpsUpdates()
                    KtmForegroundService.stopGpsTracking(applicationContext)
                    if (KtmBccuBleManager.currentState == KtmBccuBleManager.BccuState.DISCONNECTED) {
                        KtmForegroundService.stop(applicationContext)
                    }
                    result.success(true)
                }
                "isLocationServiceEnabled" -> {
                    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                    val isGps = lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true
                    val isNet = lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) == true
                    result.success(isGps || isNet)
                }
                "promptEnableLocation" -> {
                    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                    val isGps = lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true
                    val isNet = lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) == true
                    if (isGps || isNet) {
                        result.success(true)
                        return@setMethodCallHandler
                    }

                    try {
                        val locationRequest = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 1000).build()
                        val builder = LocationSettingsRequest.Builder()
                            .addLocationRequest(locationRequest)
                            .setAlwaysShow(true)
                        val client: SettingsClient = LocationServices.getSettingsClient(this)
                        val task: Task<LocationSettingsResponse> = client.checkLocationSettings(builder.build())

                        task.addOnSuccessListener {
                            result.success(true)
                        }

                        task.addOnFailureListener { exception ->
                            if (exception is ResolvableApiException) {
                                try {
                                    pendingGpsResult = result
                                    exception.startResolutionForResult(this@MainActivity, REQUEST_CHECK_LOCATION_SETTINGS)
                                } catch (e: Exception) {
                                    pendingGpsResult = null
                                    result.success(false)
                                }
                            } else {
                                result.success(false)
                            }
                        }
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "getCurrentLocation" -> {
                    val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    if (!hasFine && !hasCoarse) {
                        result.error("PERMISSION_DENIED", "Location permission not granted", null)
                        return@setMethodCallHandler
                    }
                    val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                    val isGps = lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true
                    val isNet = lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) == true
                    if (!isGps && !isNet) {
                        result.error("LOCATION_DISABLED", "Location services are turned off", null)
                        return@setMethodCallHandler
                    }

                    startGpsUpdates(force = true)

                    val lastGps = try { lm?.getLastKnownLocation(LocationManager.GPS_PROVIDER) } catch (e: Exception) { null }
                    val lastNet = try { lm?.getLastKnownLocation(LocationManager.NETWORK_PROVIDER) } catch (e: Exception) { null }
                    val lastPassive = try { lm?.getLastKnownLocation(LocationManager.PASSIVE_PROVIDER) } catch (e: Exception) { null }
                    val candidates = listOfNotNull(lastGps, lastNet, lastPassive, currentBestLocation)
                    val best = candidates.filter { it.latitude != 0.0 && it.longitude != 0.0 }.maxByOrNull { it.time }

                    if (best != null) {
                        currentBestLocation = best
                        result.success(mapOf(
                            "latitude" to best.latitude,
                            "longitude" to best.longitude,
                            "altitude" to best.altitude,
                            "speed" to (best.speed * 3.6),
                            "accuracy" to best.accuracy.toDouble(),
                            "bearing" to best.bearing.toDouble(),
                            "timestampMs" to best.time,
                            "provider" to (best.provider ?: "gps")
                        ))
                    } else {
                        result.success(null)
                    }
                }
                "isLocationPermissionGranted" -> {
                    val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    result.success(hasFine || hasCoarse)
                }
                "isBackgroundLocationGranted" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val hasBg = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED
                        result.success(hasBg)
                    } else {
                        result.success(true)
                    }
                }
                "isNearbyDevicesGranted" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val scan = ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
                        val connect = ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
                        result.success(scan && connect)
                    } else {
                        val fine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        val coarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                        result.success(fine || coarse)
                    }
                }
                "isNotificationPermissionGranted" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val post = ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                        result.success(post)
                    } else {
                        result.success(true)
                    }
                }
                "openLocationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INTENT_ERROR", e.localizedMessage, null)
                    }
                }
                "isBatteryOptimizationIgnored" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
                    val isIgnoring = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        pm?.isIgnoringBatteryOptimizations(packageName) ?: false
                    } else {
                        true
                    }
                    result.success(isIgnoring)
                }
                "openBatteryOptimizationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val fallbackIntent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(fallbackIntent)
                            result.success(true)
                        } catch (e2: Exception) {
                            result.error("INTENT_ERROR", e2.localizedMessage, null)
                        }
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val language = call.argument<String>("language") ?: "ta-IN"
                    val rate = (call.argument<Double>("rate") ?: 1.0).toFloat()
                    if (text.isNotEmpty()) {
                        if (tts == null) {
                            tts = TextToSpeech(applicationContext) { status ->
                                if (status == TextToSpeech.SUCCESS) {
                                    ttsInitialized = true
                                    speakWithTts(text, language, rate)
                                }
                            }
                        } else {
                            speakWithTts(text, language, rate)
                        }
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "stopSpeaking" -> {
                    try {
                        tts?.stop()
                    } catch (e: Exception) {}
                    result.success(true)
                }
                "isTtsAvailable" -> {
                    result.success(ttsInitialized)
                }
                "getTamilVoiceInfo" -> {
                    if (tts == null) {
                        tts = TextToSpeech(applicationContext) { status ->
                            if (status == TextToSpeech.SUCCESS) {
                                ttsInitialized = true
                            }
                        }
                    }
                    val t = tts
                    var info: Map<String, Any?> = mapOf(
                        "isAvailable" to ttsInitialized,
                        "selectedVoice" to (selectedTamilVoiceName ?: "default"),
                        "hasTamilSupport" to false,
                        "availableTamilVoices" to emptyList<String>()
                    )
                    if (t != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                        try {
                            val voices = t.voices ?: emptySet()
                            val tamilList = voices.filter { v ->
                                val loc = v.locale
                                (loc != null && loc.language.equals("ta", ignoreCase = true)) ||
                                v.name.contains("ta-in", ignoreCase = true) ||
                                v.name.contains("ta_", ignoreCase = true)
                            }.map { it.name }
                            val hasSupport = tamilList.isNotEmpty() || (t.isLanguageAvailable(Locale("ta", "IN")) >= TextToSpeech.LANG_AVAILABLE)
                            info = mapOf(
                                "isAvailable" to true,
                                "selectedVoice" to (selectedTamilVoiceName ?: tamilList.firstOrNull() ?: "default"),
                                "hasTamilSupport" to hasSupport,
                                "availableTamilVoices" to tamilList
                            )
                        } catch (e: Exception) {
                            Log.w(TAG, "getTamilVoiceInfo error: ${e.message}")
                        }
                    }
                    result.success(info)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // EventChannel for live Google Maps navigation updates
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    KtmNavListenerService.navigationListener = { payload ->
                        runOnUiThread {
                            eventSink?.success(payload)
                        }
                    }

                    // Immediately query if Google Maps navigation is already in progress
                    val currentNav = KtmNavListenerService.queryActiveNavigation()
                    if (currentNav != null) {
                        runOnUiThread {
                            eventSink?.success(currentNav)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    KtmNavListenerService.navigationListener = null
                    eventSink = null
                }
            }
        )

        // EventChannel for KTM BCCU BLE connection & registration state
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, BCCU_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    bccuEventSink = events
                    KtmBccuBleManager.onStateChanged = { state, message ->
                        runOnUiThread {
                            bccuEventSink?.success(mapOf(
                                "state" to state.name,
                                "message" to message,
                                "deviceAddress" to (KtmBccuBleManager.currentDeviceAddress ?: ""),
                                "deviceName" to (KtmBccuBleManager.currentDeviceName ?: ""),
                                "stableIdentity" to (KtmBccuBleManager.currentStableIdentity ?: ""),
                                "bikeId" to (KtmBccuBleManager.currentBikeId ?: ""),
                                "explicitDisconnect" to KtmBccuBleManager.isExplicitDisconnect
                            ))
                        }
                    }
                    runOnUiThread {
                        bccuEventSink?.success(mapOf(
                            "state" to KtmBccuBleManager.currentState.name,
                            "message" to "Initialized",
                            "deviceAddress" to (KtmBccuBleManager.currentDeviceAddress ?: ""),
                            "deviceName" to (KtmBccuBleManager.currentDeviceName ?: ""),
                            "stableIdentity" to (KtmBccuBleManager.currentStableIdentity ?: ""),
                            "bikeId" to (KtmBccuBleManager.currentBikeId ?: ""),
                            "explicitDisconnect" to KtmBccuBleManager.isExplicitDisconnect
                        ))
                    }
                }

                override fun onCancel(arguments: Any?) {
                    KtmBccuBleManager.onStateChanged = null
                    bccuEventSink = null
                }
            }
        )

        // EventChannel for live GPS updates from device LocationManager
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, GPS_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    gpsEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    gpsEventSink = null
                }
            }
        )
    }

    /**
     * Determines whether one Location reading is better than the current Location fix.
     * Uses Android platform location arbitration strategy to prevent low-accuracy network
     * or cell-tower estimates from clobbering high-accuracy GPS fixes.
     */
    private fun isBetterLocation(location: Location, currentBest: Location?): Boolean {
        if (currentBest == null) {
            return true
        }

        val timeDelta = location.time - currentBest.time
        val isSignificantlyNewer = timeDelta > 60_000L // 1 minute
        val isSignificantlyOlder = timeDelta < -60_000L
        val isNewer = timeDelta > 0

        if (isSignificantlyNewer) {
            return true
        } else if (isSignificantlyOlder) {
            return false
        }

        val accuracyDelta = (location.accuracy - currentBest.accuracy).toInt()
        val isLessAccurate = accuracyDelta > 0
        val isMoreAccurate = accuracyDelta < 0
        val isSignificantlyLessAccurate = accuracyDelta > 100

        val isFromSameProvider = location.provider == currentBest.provider

        // Never let a network provider fix with poor accuracy (> 100m) override a recent GPS fix
        if (location.provider == LocationManager.NETWORK_PROVIDER && currentBest.provider == LocationManager.GPS_PROVIDER) {
            if (timeDelta < 45_000L && currentBest.accuracy < 50.0f) {
                return false
            }
        }

        if (isMoreAccurate) {
            return true
        } else if (isNewer && !isLessAccurate) {
            return true
        } else if (isNewer && !isSignificantlyLessAccurate && isFromSameProvider) {
            return true
        }

        return false
    }

    private fun startGpsUpdates(force: Boolean = false) {
        if (locationManager == null) {
            locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        }
        val lm = locationManager ?: return

        // If force is requested, remove previous listeners to re-bind with refreshed provider availability
        if (force && isGpsTrackingActive && gpsLocationListener != null) {
            try {
                lm.removeUpdates(gpsLocationListener!!)
            } catch (_: Exception) {}
            isGpsTrackingActive = false
        } else if (isGpsTrackingActive) {
            Log.d(TAG, "GPS tracking is already actively listening. Skipping duplicate registration.")
            return
        }

        if (gpsLocationListener == null) {
            gpsLocationListener = object : LocationListener {
                override fun onLocationChanged(loc: Location) {
                    val now = System.currentTimeMillis()
                    // Reject impossible future timestamps or locations older than 3 minutes
                    if (loc.time > now + 30_000L || loc.time < now - 180_000L) {
                        Log.d(TAG, "Dropped stale/invalid timestamp location: ${loc.time} vs now $now")
                        return
                    }

                    // Reject invalid/zero coordinates
                    if (loc.latitude == 0.0 && loc.longitude == 0.0) return
                    if (loc.latitude.isNaN() || loc.longitude.isNaN()) return
                    if (loc.latitude < -90.0 || loc.latitude > 90.0 || loc.longitude < -180.0 || loc.longitude > 180.0) return

                    // Location arbitration: verify this incoming sample is actually better than current best
                    if (!isBetterLocation(loc, currentBestLocation)) {
                        Log.d(TAG, "Suppressed erratic/less accurate location (${loc.provider}, acc=${loc.accuracy}m) in favor of current best (${currentBestLocation?.provider}, acc=${currentBestLocation?.accuracy}m)")
                        return
                    }

                    currentBestLocation = loc

                    val payload = mapOf(
                        "latitude" to loc.latitude,
                        "longitude" to loc.longitude,
                        "altitude" to loc.altitude,
                        "speed" to (loc.speed * 3.6), // convert m/s to km/h
                        "accuracy" to loc.accuracy.toDouble(),
                        "bearing" to loc.bearing.toDouble(),
                        "timestampMs" to loc.time,
                        "provider" to (loc.provider ?: "gps")
                    )
                    runOnUiThread {
                        gpsEventSink?.success(payload)
                    }
                }
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
        }

        val listener = gpsLocationListener ?: return
        try {
            val now = System.currentTimeMillis()
            val maxStaleTime = 600_000L // 10 minutes max for cached last known

            val lastGps = try { lm.getLastKnownLocation(LocationManager.GPS_PROVIDER) } catch (e: Exception) { null }
            val lastNet = try { lm.getLastKnownLocation(LocationManager.NETWORK_PROVIDER) } catch (e: Exception) { null }
            val lastPassive = try { lm.getLastKnownLocation(LocationManager.PASSIVE_PROVIDER) } catch (e: Exception) { null }

            val validGps = if (lastGps != null && (now - lastGps.time) < maxStaleTime && lastGps.accuracy < 100f) lastGps else null
            val validNet = if (lastNet != null && (now - lastNet.time) < maxStaleTime && lastNet.accuracy < 150f) lastNet else null
            val validPassive = if (lastPassive != null && (now - lastPassive.time) < maxStaleTime && lastPassive.accuracy < 150f) lastPassive else null

            val bestLastKnown = listOfNotNull(validGps, validNet, validPassive).maxByOrNull { it.time }

            if (bestLastKnown != null) {
                currentBestLocation = bestLastKnown
                listener.onLocationChanged(bestLastKnown)
            }

            var registeredAny = false
            // Register primary satellite GPS provider (high accuracy)
            if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 2.0f, listener)
                registeredAny = true
            }
            // Register secondary network provider (fallback for indoor satellite acquisition)
            if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 2000L, 5.0f, listener)
                registeredAny = true
            }
            // Register fused provider if available on Android 12+
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && lm.isProviderEnabled(LocationManager.FUSED_PROVIDER)) {
                try {
                    lm.requestLocationUpdates(LocationManager.FUSED_PROVIDER, 1000L, 2.0f, listener)
                    registeredAny = true
                } catch (_: Exception) {}
            }

            isGpsTrackingActive = registeredAny
            Log.i(TAG, "GPS location listener active (registeredAny=$registeredAny) with provider arbitration.")
        } catch (e: SecurityException) {
            Log.w(TAG, "Location permission revoked or missing: ${e.message}")
            isGpsTrackingActive = false
        }
    }

    private fun stopGpsUpdates() {
        val listener = gpsLocationListener ?: return
        try {
            locationManager?.removeUpdates(listener)
            isGpsTrackingActive = false
            Log.i(TAG, "GPS location updates cleanly stopped.")
        } catch (e: Exception) {
            Log.w(TAG, "Error removing location updates: ${e.message}")
        }
    }

    private fun isNotificationAccessGranted(context: Context): Boolean {
        val packageName = context.packageName
        val enabledPackages = NotificationManagerCompat.getEnabledListenerPackages(context)
        return enabledPackages.contains(packageName)
    }

    private var selectedTamilVoiceName: String? = null

    private fun selectBestTamilFemaleVoice(ttsInstance: TextToSpeech): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) {
            return false
        }
        try {
            val voices = ttsInstance.voices
            if (voices == null || voices.isEmpty()) {
                return false
            }

            // Find all voices for Tamil language (India / Sri Lanka / Singapore / Global)
            val tamilVoices = voices.filter { v ->
                val loc = v.locale
                (loc != null && loc.language.equals("ta", ignoreCase = true)) ||
                v.name.contains("ta-in", ignoreCase = true) ||
                v.name.contains("ta_", ignoreCase = true)
            }

            if (tamilVoices.isEmpty()) {
                Log.w(TAG, "No Tamil voices found in TTS engine.")
                return false
            }

            // Rank Tamil voices:
            // High score: Female identifiers (taf, tag, female, woman)
            // Quality bonus: High quality / Network acoustic models
            // Penalty: Explicit male voices (tam, male)
            val ranked = tamilVoices.map { voice ->
                var score = 0
                val nameLower = voice.name.lowercase(Locale.ROOT)
                val features = try { voice.features ?: emptySet<String>() } catch (_: Exception) { emptySet<String>() }
                val featuresLower = features.map { it.lowercase(Locale.ROOT) }

                // Female indicators: Google TTS uses 'taf' and 'tag' for Tamil female voices
                if (nameLower.contains("taf") || nameLower.contains("tag") ||
                    nameLower.contains("female") || nameLower.contains("woman") ||
                    featuresLower.any { it.contains("female") }) {
                    score += 60
                }

                // Explicit male voices to avoid
                if (nameLower.contains("tam") || nameLower.contains("male") ||
                    featuresLower.any { it.contains("male") && !it.contains("female") }) {
                    score -= 40
                }

                // Voice quality ranking
                when (voice.quality) {
                    Voice.QUALITY_VERY_HIGH -> score += 30
                    Voice.QUALITY_HIGH -> score += 20
                    Voice.QUALITY_NORMAL -> score += 10
                }

                // Prefer network voices if available for superior neural naturalness
                if (nameLower.contains("network")) {
                    score += 15
                }

                Pair(voice, score)
            }.sortedByDescending { it.second }

            val bestVoice = ranked.firstOrNull()?.first
            if (bestVoice != null) {
                ttsInstance.voice = bestVoice
                selectedTamilVoiceName = bestVoice.name
                Log.i(TAG, "Selected Tamil female voice: ${bestVoice.name} (quality: ${bestVoice.quality})")
                return true
            }
        } catch (e: Exception) {
            Log.w(TAG, "Error selecting Tamil female voice: ${e.message}")
        }
        return false
    }

    private fun speakWithTts(text: String, language: String, rate: Float) {
        val t = tts ?: return
        try {
            t.stop() // Always cancel previous speech to prevent overlap
            if (language.startsWith("ta")) {
                val voiceSelected = selectBestTamilFemaleVoice(t)
                val langResult = t.setLanguage(Locale("ta", "IN"))
                if (!voiceSelected && (langResult == TextToSpeech.LANG_MISSING_DATA || langResult == TextToSpeech.LANG_NOT_SUPPORTED)) {
                    Log.w(TAG, "Tamil language not supported by TTS engine; falling back to English.")
                    t.setLanguage(Locale.ENGLISH)
                    t.setPitch(1.0f)
                    t.setSpeechRate(rate)
                } else {
                    // Optimized pitch (1.12f) and rate (0.94f) for warm, natural Tamil female speech
                    t.setPitch(1.12f)
                    val naturalTamilRate = if (rate in 0.85f..1.1f) 0.94f else rate
                    t.setSpeechRate(naturalTamilRate)
                }
            } else {
                t.setLanguage(Locale.ENGLISH)
                t.setPitch(1.05f)
                t.setSpeechRate(rate)
            }
            val utteranceId = "ktm_voice_${System.currentTimeMillis()}"
            t.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
        } catch (e: Exception) {
            Log.e(TAG, "Error in speakWithTts: ${e.message}")
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_CHECK_LOCATION_SETTINGS) {
            val enabled = (resultCode == Activity.RESULT_OK)
            if (enabled) {
                startGpsUpdates(force = true)
            }
            pendingGpsResult?.success(enabled)
            pendingGpsResult = null
            return
        }
        if (KtmAppUpdateManager.handleActivityResult(requestCode, resultCode)) {
            return
        }
    }

    override fun onDestroy() {
        stopGpsUpdates()
        try {
            KtmAppUpdateManager.onDestroy()
        } catch (e: Exception) {}
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (e: Exception) {}
        // Do NOT disconnect KtmBccuBleManager if motorcycle link or active navigation is running in background.
        // Background services (KtmForegroundService & KtmNavListenerService) maintain the connection.
        if (KtmBccuBleManager.currentState == KtmBccuBleManager.BccuState.DISCONNECTED) {
            KtmMediaSessionManager.release()
        }
        super.onDestroy()
    }
}

