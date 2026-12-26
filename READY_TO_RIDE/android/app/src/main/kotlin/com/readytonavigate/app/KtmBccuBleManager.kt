package com.readytonavigate.app

import android.annotation.SuppressLint
import android.bluetooth.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.util.ArrayDeque
import java.util.UUID
import kotlin.math.min

@SuppressLint("MissingPermission")
object KtmBccuBleManager {
    private const val TAG = "KtmBccuBleManager"
    private const val PREFS_NAME = "ktm_bccu_prefs"
    private const val PREF_KEY_PREFIX = "session_keys_"
    private const val PREF_LAST_ADDRESS = "last_connected_device_address"
    private const val PREF_LAST_NAME = "last_connected_device_name"
    private const val PREF_STABLE_IDENTITY = "stable_motorcycle_identity"
    private const val PREF_ACTIVE_BIKE_ID = "active_bike_id"
    private const val PREF_BIKE_IDENTITY_MAP_PREFIX = "bike_identity_"
    private const val PREF_EXPLICIT_DISCONNECT = "explicit_ble_disconnect"

    enum class BccuState {
        NOT_CONFIGURED,
        PERMISSIONS_REQUIRED,
        REGISTRATION_PENDING,
        CONNECTING,
        DISCOVERING_SERVICES,
        AUTHENTICATING,
        CONNECTED,
        RECONNECTING,
        DISCONNECTED,
        ERROR
    }

    private var context: Context? = null
    private var prefs: SharedPreferences? = null
    private var bluetoothGatt: BluetoothGatt? = null

    internal fun setPreferencesForTesting(p: SharedPreferences) {
        prefs = p
    }

    internal fun setCurrentSessionForTesting(session: BccuSession?) {
        currentSession = session
    }

    internal fun setCurrentBikeIdForTesting(bikeId: String?) {
        currentBikeId = cleanBikeId(bikeId)
    }

    internal fun updateStateForTesting(state: BccuState, message: String) {
        currentState = state
    }

    internal fun setTempCryptoForTesting(iv: ByteArray?, secret: ByteArray?) {
        tempIv = iv
        tempSecret = secret
    }

    internal fun handleAuthMessageForTesting(value: ByteArray, session: BccuSession) {
        handleAuthMessage(value, session)
    }

    internal fun isSessionStale(session: BccuSession): Boolean {
        if (currentSession?.sessionId != session.sessionId || currentSession?.bikeId != session.bikeId) {
            Log.w(TAG, "Stale GATT callback rejected for session ${session.sessionId} (bikeId=${session.bikeId}). Active session is ${currentSession?.sessionId} (bikeId=${currentSession?.bikeId})")
            return true
        }
        return false
    }

    internal var isTestingMode: Boolean = false
    internal var lastConnectedAddressForTesting: String? = null
    internal var lastConnectedAutoFlagForTesting: Boolean? = null

    internal fun resetForTesting() {
        prefs = null
        currentSession = null
        currentBikeId = null
        currentDeviceAddress = null
        currentDeviceName = null
        currentStableIdentity = null
        sessionKeys = null
        activeSessionKey = null
        latestTurn = null
        bluetoothGatt = null
        currentState = BccuState.DISCONNECTED
        isTestingMode = true
        lastConnectedAddressForTesting = null
        lastConnectedAutoFlagForTesting = null
        reconnectAttempt = 0
        reconnectRunnable = null
        explicitDisconnect = false
        lastDisconnectTimestamp = 0L
        awaitingFlutterSync = false
        startupConnectRunnable = null
        clearGattQueue()
        synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.clear() }
        mtuCompletedForSessionId = -1L
        lastIncomingSignalTimestampMs = 0L
        incomingSignalCount = 0L
        lastIncomingSignalUuid = null
        cancelConnectTimeout()
        resetWrittenCaches()
        isGuidanceActive = false
        lastStandbyNotificationText = null
        standbyNotificationAttemptCountForTesting = 0
        standbyNotificationHiddenCountForTesting = 0
    }

    internal fun setGattBusyForTesting(busy: Boolean) {
        synchronized(gattQueue) {
            gattBusy = busy
        }
    }

    internal fun setInFlightOpForTesting(op: GattOp?, opId: Long) {
        synchronized(gattQueue) {
            currentInFlightOp = op
            inFlightOpId = opId
            gattBusy = (op != null)
        }
    }

    internal fun getReconnectAttemptForTesting(): Int = reconnectAttempt
    internal fun setReconnectAttemptForTesting(attempt: Int) { reconnectAttempt = attempt }
    internal fun triggerAutoReconnectForTesting(reason: String) { scheduleAutoReconnect(reason) }
    internal fun triggerAclConnectedForTesting(address: String, name: String?) { handleAclConnected(address, name) }
    internal fun isExplicitDisconnectForTesting(): Boolean = explicitDisconnect
    internal fun setExplicitDisconnectForTesting(explicit: Boolean) { explicitDisconnect = explicit }
    internal fun getReconnectRunnableForTesting(): Runnable? = reconnectRunnable
    internal fun executeReconnectRunnableForTesting() { reconnectRunnable?.run() }

    internal fun isAwaitingFlutterSyncForTesting(): Boolean = awaitingFlutterSync
    internal fun setAwaitingFlutterSyncForTesting(awaiting: Boolean) { awaitingFlutterSync = awaiting }
    internal fun hasPendingStartupConnectForTesting(): Boolean = startupConnectRunnable != null

    internal fun setCurrentDeviceAddressForTesting(address: String?) {
        currentDeviceAddress = address
    }

    internal fun setCurrentStableIdentityForTesting(identity: String?) {
        currentStableIdentity = identity
    }

    internal fun getSessionKeysForTesting(): List<ByteArray>? = sessionKeys
    internal fun setSessionKeysForTesting(keys: List<ByteArray>?) {
        sessionKeys = keys
    }

    internal fun setCurrentDeviceNameForTesting(name: String?) {
        currentDeviceName = name
    }

    internal fun setBluetoothGattForTesting(gatt: BluetoothGatt?) {
        bluetoothGatt = gatt
    }

    internal fun getBluetoothGattForTesting(): BluetoothGatt? = bluetoothGatt
    var currentDeviceAddress: String? = null
        private set
    var currentDeviceName: String? = null
        private set
    var currentStableIdentity: String? = null
        private set
    var currentBikeId: String? = null
        private set

    data class BccuSession(
        val sessionId: Long,
        val bikeId: String,
        val deviceAddress: String,
        val deviceName: String?
    )

    var currentSession: BccuSession? = null
        private set
    private var sessionCounter: Long = 0L

    var currentState: BccuState = BccuState.DISCONNECTED
        private set

    var onStateChanged: ((BccuState, String) -> Unit)? = null

    private var tempIv: ByteArray? = null
    private var tempSecret: ByteArray? = null
    private var sessionKeys: List<ByteArray>? = null
    private var activeSessionKey: ByteArray? = null

    private val mainHandler by lazy { Handler(Looper.getMainLooper()) }

    // Auto-reconnect state
    private var explicitDisconnect: Boolean = false
    val isExplicitDisconnect: Boolean get() = explicitDisconnect
    private var reconnectAttempt: Int = 0
    private var reconnectRunnable: Runnable? = null
    private var isReceiverRegistered: Boolean = false
    private var isScanningForReconnect: Boolean = false
    private var reconnectScanCallback: android.bluetooth.le.ScanCallback? = null
    private var connectTimeoutRunnable: Runnable? = null
    private var mtuTimeoutRunnable: Runnable? = null
    private const val CONNECT_TIMEOUT_MS = 12000L
    private const val MTU_TIMEOUT_MS = 2500L
    private const val STATE_ON_CONNECT_DELAY_MS = 300L
    private const val MAX_FAST_RECONNECT_ATTEMPTS = 5
    private const val STANDBY_RECONNECT_INTERVAL_MS = 60000L
    private var lastDisconnectTimestamp: Long = 0L

    // Per-session subscription & incoming signal tracking
    private val subscribedCharacteristicUuids = HashSet<UUID>()
    @Volatile private var mtuCompletedForSessionId: Long = -1L
    @Volatile private var lastIncomingSignalTimestampMs: Long = 0L
    @Volatile private var incomingSignalCount: Long = 0L
    @Volatile private var lastIncomingSignalUuid: UUID? = null

    internal fun getSubscribedCharacteristicUuidsForTesting(): Set<UUID> =
        synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.toSet() }
    internal fun getIncomingSignalCountForTesting(): Long = incomingSignalCount
    internal fun getLastIncomingSignalUuidForTesting(): UUID? = lastIncomingSignalUuid
    internal fun triggerConnectTimeoutForTesting() { connectTimeoutRunnable?.run() }
    internal fun startConnectTimeoutForTesting(target: String) { startConnectTimeout(target) }
    internal fun triggerMtuTimeoutForTesting() { mtuTimeoutRunnable?.run() }
    internal fun hasPendingConnectTimeoutForTesting(): Boolean = connectTimeoutRunnable != null
    internal fun hasPendingMtuTimeoutForTesting(): Boolean = mtuTimeoutRunnable != null
    internal fun handleCharacteristicChangedForTesting(uuid: UUID, value: ByteArray, session: BccuSession) {
        handleCharacteristicChanged(uuid, value, session)
    }
    internal fun subscribeIfSupportedForTesting(gatt: BluetoothGatt?, characteristic: BluetoothGattCharacteristic): Boolean {
        return enableCharacteristicSubscription(gatt, characteristic)
    }

    // Cached turn data for seamless replay on reconnect
    data class CachedTurn(
        val icon: BccuProtocol.TurnIcon,
        val distanceText: String,
        val roadText: String,
        val instructionText: String,
        val destinationEta: String,
        val destinationDistance: String,
        val timestamp: Long = SystemClock.elapsedRealtime(),
        val isValid: Boolean = true
    )
    internal var latestTurn: CachedTurn? = null

    // Tracking last written values to eliminate redundant GATT writes
    private var lastWrittenIcon: BccuProtocol.TurnIcon? = null
    private var lastWrittenDistance: String? = null
    private var lastWrittenRoad: String? = null
    private var lastWrittenInfo: String? = null
    private var lastWrittenEta: String? = null
    private var lastWrittenRemainingDist: String? = null

    // Latency measurement state
    internal sealed class GattOp {
        abstract val seq: Long
        abstract val isLastInBatch: Boolean
        abstract val tNotifPosted: Long
        abstract val tEnqueued: Long

        data class WriteChar(
            val char: BluetoothGattCharacteristic,
            val data: ByteArray,
            override val seq: Long = 0L,
            override val isLastInBatch: Boolean = false,
            override val tNotifPosted: Long = 0L,
            override val tEnqueued: Long = 0L,
            val onCommit: (() -> Unit)? = null
        ) : GattOp()

        data class WriteDesc(
            val desc: BluetoothGattDescriptor,
            override val seq: Long = 0L,
            override val isLastInBatch: Boolean = false,
            override val tNotifPosted: Long = 0L,
            override val tEnqueued: Long = 0L
        ) : GattOp()
    }

    private val gattQueue = ArrayDeque<GattOp>()
    @Volatile private var gattBusy = false
    @Volatile private var currentInFlightOp: GattOp? = null
    private var tBatchStart: Long = 0L
    private const val GATT_OP_TIMEOUT_MS = 2500L
    private var gattWatchdogRunnable: Runnable? = null
    @Volatile private var inFlightOpId: Long = 0L
    private var gattOpSeqCounter: Long = 0L

    @Volatile private var isGuidanceActive: Boolean = false

    val isGuidanceActiveState: Boolean
        get() = isGuidanceActive

    internal fun setGuidanceActiveForTesting(active: Boolean) {
        isGuidanceActive = active
    }

    internal fun triggerGattWatchdogForTesting() {
        gattWatchdogRunnable?.run()
    }

    internal fun getGattBusyForTesting(): Boolean = gattBusy
    internal fun getCurrentInFlightOpForTesting(): GattOp? = currentInFlightOp
    internal fun getInFlightOpIdForTesting(): Long = inFlightOpId
    internal fun getGattQueueSizeForTesting(): Int = synchronized(gattQueue) { gattQueue.size }

    fun isKtmName(name: String?): Boolean {
        if (name.isNullOrBlank()) return false
        val lower = name.lowercase().trim()
        val clean = lower.replace(Regex("""[\s\-_]+"""), "")
        return lower.contains("ktm") ||
            lower.contains("duke") ||
            lower.contains("rc") ||
            lower.contains("adventure") ||
            lower.contains("my ride") ||
            lower.contains("sdr") ||
            lower.contains("jodu") ||
            clean.startsWith("ktm") ||
            clean.startsWith("jodu")
    }

    fun getDeviceEffectiveName(dev: BluetoothDevice?): String? {
        if (dev == null) return null
        val devName = try { dev.name } catch (_: SecurityException) { null }
        if (!devName.isNullOrBlank()) return devName
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val alias = dev.alias
                if (!alias.isNullOrBlank()) return alias
            } catch (_: SecurityException) {}
        }
        return null
    }

    fun isMatchingKtmAddressOrName(address: String?, name: String?, dev: BluetoothDevice? = null): Boolean {
        val devAddr = address?.uppercase()?.trim() ?: return false
        val targetAddr = currentDeviceAddress?.uppercase()?.trim() ?: prefs?.getString(PREF_LAST_ADDRESS, null)?.uppercase()?.trim()
        val stableId = currentStableIdentity?.uppercase()?.trim() ?: prefs?.getString(PREF_STABLE_IDENTITY, null)?.uppercase()?.trim()
        val lastName = currentDeviceName ?: prefs?.getString(PREF_LAST_NAME, null)

        // 1. Direct address match against target address, stable identity, or active session
        if (!targetAddr.isNullOrBlank() && devAddr == targetAddr) return true
        if (stableId != null) {
            if (devAddr == stableId || devAddr == stableId.removePrefix("DEVICE_")) return true
        }
        val sessionAddr = currentSession?.deviceAddress?.uppercase()?.trim()
        if (sessionAddr != null && devAddr == sessionAddr) return true

        // 2. Address match against mapped device for active bike profile
        val bikeId = currentBikeId ?: prefs?.getString(PREF_ACTIVE_BIKE_ID, null)
        if (!bikeId.isNullOrBlank()) {
            val mappedAddr = prefs?.getString(PREF_BIKE_IDENTITY_MAP_PREFIX + bikeId, null)?.uppercase()?.trim()
            if (!mappedAddr.isNullOrBlank() && devAddr == mappedAddr) return true
        }

        // 3. Android bonded devices check
        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val bondedDevices = try { adapter?.bondedDevices } catch (_: Exception) { null }
        val bondedMatch = bondedDevices?.firstOrNull { it.address.equals(devAddr, ignoreCase = true) }
        if (bondedMatch != null) {
            val bondedName = getDeviceEffectiveName(bondedMatch)
            if (!bondedName.isNullOrBlank() && (isKtmName(bondedName) || isClassicKtmAudioName(bondedName) || (!lastName.isNullOrBlank() && bondedName.equals(lastName, ignoreCase = true)))) {
                return true
            }
        }

        // 4. Exact configured motorcycle name match
        val effectiveName = name ?: getDeviceEffectiveName(dev)
        if (!effectiveName.isNullOrBlank() && !lastName.isNullOrBlank()) {
            if (effectiveName.equals(lastName, ignoreCase = true)) return true
        }

        // 5. Classic audio name matching against configured motorcycle identity
        // Note: Only allow name-based fallback if no specific target address is configured,
        // or if this device is bonded to Android. This prevents falsely matching random nearby KTM devices.
        val isDeviceBonded = bondedMatch != null
        if (targetAddr.isNullOrBlank() || isDeviceBonded) {
            if (isClassicKtmAudioName(effectiveName) && !lastName.isNullOrBlank() && isKtmName(lastName)) {
                return true
            }
            if (isClassicKtmAudioName(lastName) && !effectiveName.isNullOrBlank() && isKtmName(effectiveName)) {
                return true
            }
        }

        return false
    }

    fun isMatchingKtmDevice(dev: BluetoothDevice?): Boolean {
        if (dev == null) return false
        val effName = getDeviceEffectiveName(dev)
        return isMatchingKtmAddressOrName(dev.address, effName, dev)
    }

    fun resolveStableIdentity(address: String?, name: String?, bikeId: String? = null): String {
        // 1. Prioritize explicit BikeProfile association
        val effectiveBikeId = cleanBikeId(bikeId) ?: cleanBikeId(currentBikeId) ?: cleanBikeId(prefs?.getString(PREF_ACTIVE_BIKE_ID, null))
        if (!effectiveBikeId.isNullOrBlank()) {
            return "BIKE_$effectiveBikeId"
        }

        val normalizedAddr = address?.uppercase()?.trim()
        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val bondedDevices = try { adapter?.bondedDevices } catch (e: Exception) { null }

        // 2. Direct address match in Android bonded devices
        if (!normalizedAddr.isNullOrEmpty() && bondedDevices != null) {
            val directMatch = bondedDevices.firstOrNull { it.address.equals(normalizedAddr, ignoreCase = true) }
            if (directMatch != null) {
                return "DEVICE_${directMatch.address.uppercase().trim()}"
            }
        }

        // 3. Fallback to existing verified stable identity in SharedPreferences
        val savedStable = prefs?.getString(PREF_STABLE_IDENTITY, null)
        if (!savedStable.isNullOrBlank()) {
            return savedStable.uppercase().trim()
        }

        return normalizedAddr?.let { "DEVICE_$it" } ?: ""
    }

    @Volatile private var awaitingFlutterSync: Boolean = false
    private var startupConnectRunnable: Runnable? = null

    fun init(ctx: Context, waitForFlutterSync: Boolean = false) {
        if (context == null) {
            context = ctx.applicationContext
            isTestingMode = false
            awaitingFlutterSync = waitForFlutterSync
            prefs = context?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            explicitDisconnect = prefs?.getBoolean(PREF_EXPLICIT_DISCONNECT, false) ?: false
            registerBluetoothReceivers(context!!)
            Log.i(TAG, "KtmBccuBleManager initialized with context: ${ctx.packageName} (waitForFlutterSync=$waitForFlutterSync)")

            // Restore active bike profile, verified stable identity, and last known connected bike
            val savedBikeId = cleanBikeId(prefs?.getString(PREF_ACTIVE_BIKE_ID, null))
            if (!savedBikeId.isNullOrBlank()) {
                currentBikeId = savedBikeId
                Log.i(TAG, "Restored active bike profile: $savedBikeId")
            } else {
                prefs?.edit()?.remove(PREF_ACTIVE_BIKE_ID)?.apply()
            }

            val savedStable = prefs?.getString(PREF_STABLE_IDENTITY, null)
            if (!savedStable.isNullOrBlank()) {
                currentStableIdentity = savedStable
                Log.i(TAG, "Restored verified stable motorcycle identity: $savedStable")
            }

            val lastAddr = prefs?.getString(PREF_LAST_ADDRESS, null)
            val lastName = prefs?.getString(PREF_LAST_NAME, null)
            if (!lastAddr.isNullOrBlank()) {
                currentDeviceAddress = lastAddr
                currentDeviceName = lastName
                Log.i(TAG, "Restored known KTM bike: $lastName ($lastAddr)")
                if (waitForFlutterSync) {
                    Log.i(TAG, "Deferring startup auto-connect until Flutter synchronizes authoritative active bike ID.")
                } else {
                    val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
                    if (adapter != null && adapter.isEnabled) {
                        val runnable = Runnable {
                            startupConnectRunnable = null
                            if (!awaitingFlutterSync &&
                                (currentState == BccuState.DISCONNECTED || currentState == BccuState.NOT_CONFIGURED) &&
                                !explicitDisconnect
                            ) {
                                Log.i(TAG, "Auto-connecting to previously known bike on service start: $lastAddr (bikeId=$currentBikeId)")
                                connect(lastAddr, lastName, auto = true, bikeId = currentBikeId)
                            }
                        }
                        startupConnectRunnable = runnable
                        mainHandler.postDelayed(runnable, 800)
                    }
                }
            } else {
                updateState(BccuState.NOT_CONFIGURED, "No KTM motorcycle paired or configured")
            }
        } else if (waitForFlutterSync) {
            cancelPendingStartupConnectAndAwaitFlutter()
        }
    }

    internal fun cancelPendingStartupConnectAndAwaitFlutter() {
        startupConnectRunnable?.let {
            mainHandler.removeCallbacks(it)
            startupConnectRunnable = null
        }
        if (currentState == BccuState.DISCONNECTED ||
            currentState == BccuState.NOT_CONFIGURED ||
            currentState == BccuState.RECONNECTING
        ) {
            awaitingFlutterSync = true
            Log.i(TAG, "Flutter UI attached to existing BLE manager: cancelled pending headless startup connect and awaiting Flutter sync.")
        }
    }

    internal fun scheduleStartupConnectForTesting(address: String, name: String?) {
        val runnable = Runnable {
            startupConnectRunnable = null
            if (!awaitingFlutterSync &&
                (currentState == BccuState.DISCONNECTED || currentState == BccuState.NOT_CONFIGURED) &&
                !explicitDisconnect
            ) {
                connect(address, name, auto = true, bikeId = currentBikeId)
            }
        }
        startupConnectRunnable = runnable
        mainHandler.postDelayed(runnable, 800)
    }

    private fun registerBluetoothReceivers(ctx: Context) {
        if (isReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        }
        try {
            ctx.registerReceiver(bluetoothStateReceiver, filter)
            isReceiverRegistered = true
            Log.d(TAG, "Registered Bluetooth state & ACL broadcast receiver.")
        } catch (e: Exception) {
            Log.w(TAG, "Failed to register Bluetooth receiver: ${e.message}")
        }
    }

    private val bluetoothStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val action = intent?.action ?: return
            when (action) {
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                    when (state) {
                        BluetoothAdapter.STATE_ON -> {
                            Log.i(TAG, "Bluetooth Adapter turned ON. Triggering direct auto-reconnect...")
                            cancelReconnectSchedule()
                            reconnectAttempt = 0
                            val addr = currentDeviceAddress ?: prefs?.getString(PREF_LAST_ADDRESS, null)
                            if (!addr.isNullOrBlank() && currentState == BccuState.DISCONNECTED && !explicitDisconnect) {
                                mainHandler.postDelayed({
                                    Log.i(TAG, "Initiating direct connect to $addr after Bluetooth ON...")
                                    connect(addr, currentDeviceName, auto = true, bikeId = currentBikeId)
                                }, STATE_ON_CONNECT_DELAY_MS)
                            }
                        }
                        BluetoothAdapter.STATE_TURNING_OFF, BluetoothAdapter.STATE_OFF -> {
                            Log.w(TAG, "Bluetooth Adapter turned OFF. Resetting GATT link.")
                            cancelReconnectSchedule()
                            disconnect(explicit = false)
                            updateState(BccuState.DISCONNECTED, "Bluetooth turned off")
                        }
                    }
                }
                BluetoothDevice.ACTION_ACL_CONNECTED -> {
                    @Suppress("DEPRECATION")
                    val dev = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    if (dev != null && isMatchingKtmDevice(dev)) {
                        val devAddr = dev.address.uppercase().trim()
                        val devName = getDeviceEffectiveName(dev) ?: currentDeviceName
                        Log.i(TAG, "Motorcycle Classic ACL Connected (Ignition ON / Audio Paired): $devAddr ($devName). Triggering direct GATT connection...")
                        handleAclConnected(devAddr, devName)
                    }
                }
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> {
                    @Suppress("DEPRECATION")
                    val dev = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    if (dev != null && isMatchingKtmDevice(dev)) {
                        val devAddr = dev.address.uppercase().trim()
                        val transport = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            intent.getIntExtra(BluetoothDevice.EXTRA_TRANSPORT, BluetoothDevice.TRANSPORT_AUTO)
                        } else {
                            BluetoothDevice.TRANSPORT_AUTO
                        }
                        handleAclDisconnected(devAddr, getDeviceEffectiveName(dev), transport)
                    }
                }
            }
        }
    }

    fun setActiveBike(bikeId: String?) {
        startupConnectRunnable?.let {
            mainHandler.removeCallbacks(it)
            startupConnectRunnable = null
        }
        awaitingFlutterSync = false

        val cleaned = cleanBikeId(bikeId)
        if (cleaned == null) {
            Log.i(TAG, "Active bike cleared/unregistered (received '$bikeId'). Aborting active session and clearing PREF_ACTIVE_BIKE_ID.")
            disconnect(explicit = true, persistUserStop = false)
            currentBikeId = null
            currentStableIdentity = null
            currentDeviceAddress = null
            currentDeviceName = null
            sessionKeys = null
            activeSessionKey = null
            prefs?.edit()
                ?.remove(PREF_ACTIVE_BIKE_ID)
                ?.remove(PREF_LAST_ADDRESS)
                ?.remove(PREF_LAST_NAME)
                ?.apply()
            return
        }
        if (cleaned != currentBikeId) {
            Log.i(TAG, "Active bike profile changed from '$currentBikeId' to '$cleaned'. Aborting any active or pending session.")
            disconnect(explicit = true, persistUserStop = false)
            currentBikeId = cleaned
            currentStableIdentity = null
            sessionKeys = null
            activeSessionKey = null
            val mappedAddr = prefs?.getString(PREF_BIKE_IDENTITY_MAP_PREFIX + cleaned, null)?.uppercase()?.trim()
            val editor = prefs?.edit()?.putString(PREF_ACTIVE_BIKE_ID, cleaned)
            if (!mappedAddr.isNullOrBlank()) {
                currentDeviceAddress = mappedAddr
                editor?.putString(PREF_LAST_ADDRESS, mappedAddr)
            } else {
                currentDeviceAddress = null
                currentDeviceName = null
                editor?.remove(PREF_LAST_ADDRESS)?.remove(PREF_LAST_NAME)
            }
            editor?.apply()
        }
    }

    fun connect(address: String, name: String? = null, auto: Boolean = false, bikeId: String? = null) {
        if (auto && awaitingFlutterSync) {
            Log.i(TAG, "Deferring auto-connect to $address: awaiting authoritative Flutter bike-state synchronization.")
            return
        }
        if (auto && explicitDisconnect) {
            Log.i(TAG, "Suppressing auto-connect to $address: explicit STOP/disconnect active.")
            return
        }

        val normalized = address.uppercase().trim()
        if (normalized.isEmpty()) {
            updateState(BccuState.DISCONNECTED, "Invalid device address: empty")
            return
        }

        val effectiveBikeId = cleanBikeId(bikeId)
            ?: cleanBikeId(currentBikeId)
            ?: cleanBikeId(prefs?.getString(PREF_ACTIVE_BIKE_ID, null))
        if (effectiveBikeId.isNullOrBlank()) {
            Log.e(TAG, "Cannot initiate BCCU GATT connection: missing or unregistered BikeProfile.id (raw='$bikeId', current='$currentBikeId')")
            updateState(BccuState.ERROR, "Registration failed: no motorcycle profile selected.")
            return
        }

        lastConnectedAddressForTesting = address
        lastConnectedAutoFlagForTesting = auto

        val ctx = context ?: run {
            Log.e(TAG, "Context is null. Call init(context) first.")
            if (isTestingMode) {
                if (!auto) {
                    explicitDisconnect = false
                    prefs?.edit()?.putBoolean(PREF_EXPLICIT_DISCONNECT, false)?.commit()
                }
                currentDeviceAddress = normalized
                if (!name.isNullOrBlank()) currentDeviceName = name
                currentBikeId = effectiveBikeId
                currentSession = BccuSession(++sessionCounter, effectiveBikeId, normalized, name ?: currentDeviceName)
                updateState(BccuState.CONNECTING, "Auto-reconnecting to KTM BCCU ($normalized)...")
                return
            }
            updateState(BccuState.DISCONNECTED, "Internal Error: BLE manager not initialized")
            return
        }

        // If active bike changed or previous session was for another bike, abort it immediately
        if (currentSession != null && currentSession?.bikeId != effectiveBikeId) {
            Log.i(TAG, "Switching session from bike '${currentSession?.bikeId}' to '$effectiveBikeId'. Aborting previous session.")
            disconnect(explicit = true, persistUserStop = false)
        }

        currentBikeId = effectiveBikeId
        prefs?.edit()?.putString(PREF_ACTIVE_BIKE_ID, effectiveBikeId)?.apply()

        cancelReconnectSchedule()
        if (!auto) {
            explicitDisconnect = false
            prefs?.edit()?.putBoolean(PREF_EXPLICIT_DISCONNECT, false)?.commit()
        }

        // Avoid breaking active link or repeating handshake if already connected or connecting to this bike
        val activeAddr = (currentSession?.deviceAddress ?: currentDeviceAddress)?.uppercase()?.trim()
        if (activeAddr == normalized && currentSession?.bikeId == effectiveBikeId) {
            when (currentState) {
                BccuState.CONNECTED -> {
                    Log.i(TAG, "Already connected & authenticated with KTM BCCU ($normalized) for bike $effectiveBikeId. Reusing active session.")
                    return
                }
                BccuState.CONNECTING,
                BccuState.DISCOVERING_SERVICES,
                BccuState.AUTHENTICATING,
                BccuState.REGISTRATION_PENDING -> {
                    Log.i(TAG, "Connection already active/in-progress to KTM BCCU ($normalized) in state $currentState for bike $effectiveBikeId. Suppressing duplicate connect call.")
                    return
                }
                else -> { /* proceed to connect */ }
            }
        }

        // Clean previous GATT reference safely
        try {
            bluetoothGatt?.disconnect()
            bluetoothGatt?.close()
        } catch (e: Exception) {
            Log.w(TAG, "Error closing previous gatt: ${e.message}")
        }
        bluetoothGatt = null
        tempIv = null
        tempSecret = null
        activeSessionKey = null
        synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.clear() }
        mtuCompletedForSessionId = -1L
        clearGattQueue()

        // Create new immutable session
        val newSession = BccuSession(
            sessionId = ++sessionCounter,
            bikeId = effectiveBikeId,
            deviceAddress = normalized,
            deviceName = name ?: currentDeviceName
        )
        currentSession = newSession

        currentDeviceAddress = normalized
        if (!name.isNullOrBlank()) {
            currentDeviceName = name
            prefs?.edit()?.putString(PREF_LAST_NAME, name)?.apply()
        }
        prefs?.edit()?.putString(PREF_LAST_ADDRESS, normalized)?.apply()

        // Resolve and store verified stable motorcycle identity
        val resolvedId = resolveStableIdentity(normalized, name ?: currentDeviceName, effectiveBikeId)
        if (resolvedId.isNotBlank()) {
            currentStableIdentity = resolvedId
            prefs?.edit()?.putString(PREF_STABLE_IDENTITY, resolvedId)?.apply()
            Log.i(TAG, "Active KTM motorcycle stable identity: $resolvedId (bikeId=$effectiveBikeId, session=${newSession.sessionId})")
        }

        val adapter = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        if (adapter == null || !adapter.isEnabled) {
            updateState(BccuState.DISCONNECTED, "Bluetooth adapter not enabled")
            return
        }

        val device: BluetoothDevice = try {
            adapter.getRemoteDevice(normalized)
        } catch (e: Exception) {
            updateState(BccuState.DISCONNECTED, "Invalid device address: $normalized")
            return
        }

        val connMsg = if (auto) "Auto-reconnecting to KTM BCCU ($normalized)..." else "Connecting to KTM BCCU BLE ($normalized)..."
        updateState(BccuState.CONNECTING, connMsg)
        Log.i(TAG, "Initiating connectGatt (TRANSPORT_LE) to $normalized for bike $effectiveBikeId (session=${newSession.sessionId}, auto=$auto)")

        try {
            val callback = BccuGattCallback(newSession)
            bluetoothGatt = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                device.connectGatt(ctx, false, callback, BluetoothDevice.TRANSPORT_LE)
            } else {
                device.connectGatt(ctx, false, callback)
            }
            startConnectTimeout(normalized)
        } catch (e: Exception) {
            Log.e(TAG, "Error calling connectGatt: ${e.message}", e)
            cancelConnectTimeout()
            updateState(BccuState.DISCONNECTED, "GATT connect failed: ${e.message}")
            scheduleAutoReconnect("connectGatt exception: ${e.message}")
        }
    }

    fun disconnect(explicit: Boolean = true, stopForegroundService: Boolean = true, persistUserStop: Boolean = true) {
        cancelConnectTimeout()
        stopAutoReconnectScan()
        currentSession = null // Invalidate session token immediately so all pending callbacks are dropped
        if (explicit) {
            if (persistUserStop) {
                explicitDisconnect = true
                prefs?.edit()?.putBoolean(PREF_EXPLICIT_DISCONNECT, true)?.commit()
            }
            startupConnectRunnable?.let {
                mainHandler.removeCallbacks(it)
                startupConnectRunnable = null
            }
            cancelReconnectSchedule()
            reconnectAttempt = 0
            Log.i(TAG, "User explicitly disconnected (persistUserStop=$persistUserStop). Auto-reconnect paused.")
        }
        try {
            bluetoothGatt?.disconnect()
            bluetoothGatt?.close()
        } catch (e: Exception) {
            Log.e(TAG, "Error disconnecting gatt: ${e.message}")
        }
        bluetoothGatt = null
        tempIv = null
        tempSecret = null
        activeSessionKey = null
        synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.clear() }
        mtuCompletedForSessionId = -1L
        clearGattQueue()
        resetWrittenCaches()
        lastStandbyNotificationText = null
        updateState(BccuState.DISCONNECTED, "Disconnected")

        if (explicit && stopForegroundService) {
            context?.let { KtmForegroundService.stop(it) }
        }
    }

    private fun scheduleAutoReconnect(reason: String) {
        if (explicitDisconnect) {
            Log.d(TAG, "Auto-reconnect suppressed: user explicitly disconnected.")
            return
        }
        val target = currentDeviceAddress ?: prefs?.getString(PREF_LAST_ADDRESS, null)
        if (target.isNullOrBlank()) {
            Log.d(TAG, "Auto-reconnect suppressed: no target address stored.")
            updateState(BccuState.NOT_CONFIGURED, "No motorcycle paired or configured")
            return
        }

        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        if (adapter == null || !adapter.isEnabled) {
            Log.d(TAG, "Auto-reconnect waiting for Bluetooth adapter activation.")
            updateState(BccuState.DISCONNECTED, "Bluetooth is disabled")
            return
        }

        reconnectAttempt++
        val devName = currentDeviceName ?: prefs?.getString(PREF_LAST_NAME, null) ?: "KTM Motorcycle"

        val delayMs: Long
        if (reconnectAttempt <= MAX_FAST_RECONNECT_ATTEMPTS) {
            // Fast tier (attempts 1 to 5): 2s, 4s, 8s, 15s, 30s
            delayMs = when (reconnectAttempt) {
                1 -> 2000L
                2 -> 4000L
                3 -> 8000L
                4 -> 15000L
                else -> 30000L
            }
            Log.i(TAG, "Scheduling fast auto-reconnect attempt #$reconnectAttempt in ${delayMs}ms (reason: $reason)")

            context?.let { ctx ->
                KtmForegroundService.start(
                    ctx,
                    "READY TO NAVIGATE • Reconnecting",
                    "Reconnecting to $devName (attempt $reconnectAttempt)..."
                )
            }
            updateState(
                BccuState.RECONNECTING,
                "Reconnecting to KTM ($target)... Attempt $reconnectAttempt"
            )
        } else {
            // Standby tier (motorcycle ignition is OFF):
            // DO NOT STOP FOREGROUND SERVICE! Maintain foreground service in low-power standby so Android 16
            // keeps the process alive and Bluetooth ACL broadcast receiver active.
            // Release CPU WakeLock and stop location updates to preserve phone battery.
            delayMs = STANDBY_RECONNECT_INTERVAL_MS
            Log.i(TAG, "Motorcycle ignition OFF (attempt #$reconnectAttempt). Entering energy-efficient standby mode (poll in ${delayMs}ms, reason: $reason)")

            context?.let { ctx ->
                KtmForegroundService.enterStandby(
                    ctx,
                    "READY TO NAVIGATE • Waiting for Bike",
                    "Ready to connect when $devName ignition turns ON"
                )
            }
            updateState(
                BccuState.DISCONNECTED,
                "Waiting for $devName ignition ON (Standby active)"
            )
        }

        cancelReconnectSchedule()
        reconnectRunnable = Runnable {
            if (!explicitDisconnect && (currentState == BccuState.DISCONNECTED || currentState == BccuState.RECONNECTING)) {
                Log.i(TAG, "Executing auto-reconnect attempt #$reconnectAttempt to $target (bikeId=$currentBikeId)...")
                if (!target.isNullOrBlank()) {
                    connect(target, currentDeviceName, auto = true, bikeId = currentBikeId)
                } else {
                    startAutoReconnectScan(null, currentDeviceName, currentBikeId)
                }
            }
        }
        mainHandler.postDelayed(reconnectRunnable!!, delayMs)
    }

    internal fun handleAclDisconnected(
        devAddr: String,
        devName: String? = null,
        transport: Int = BluetoothDevice.TRANSPORT_AUTO
    ) {
        val normalizedAddr = devAddr.uppercase().trim()
        val now = SystemClock.elapsedRealtime()
        if (lastDisconnectTimestamp > 0L && now - lastDisconnectTimestamp < 1000L) {
            Log.d(TAG, "Debouncing rapid ACL disconnected event for $normalizedAddr.")
            return
        }

        // Preserve healthy BLE GATT connection if a Classic BR/EDR ACL (e.g. A2DP/HFP) or a different MAC disconnected.
        // Actual BLE GATT disconnections are always delivered directly via BccuGattCallback.onConnectionStateChange.
        if (currentState == BccuState.CONNECTED) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                transport == BluetoothDevice.TRANSPORT_BREDR
            ) {
                Log.i(TAG, "Ignoring Classic BR/EDR ACL disconnect for $normalizedAddr ($devName): active BLE GATT session preserved.")
                return
            }
            val activeBleAddr = (currentSession?.deviceAddress ?: currentDeviceAddress)?.uppercase()?.trim()
            if (!activeBleAddr.isNullOrBlank() && activeBleAddr != normalizedAddr) {
                Log.i(TAG, "Ignoring ACL disconnect for unrelated/secondary address $normalizedAddr (active BLE=$activeBleAddr).")
                return
            }
        }

        lastDisconnectTimestamp = now
        Log.w(TAG, "Motorcycle ACL Disconnected (Ignition OFF / Out of Range): $normalizedAddr.")
        if (!explicitDisconnect) {
            disconnect(explicit = false)
            scheduleAutoReconnect("Motorcycle ignition turned off or out of range")
        }
    }

    internal fun handleAclConnected(devAddr: String, devName: String?) {
        if (explicitDisconnect) {
            Log.i(TAG, "Ignoring ACL connected event for $devAddr: explicit STOP/disconnect active.")
            return
        }
        // 1. Verify that the ACL event is associated with the expected motorcycle identity
        if (!isMatchingKtmAddressOrName(devAddr, devName)) {
            Log.d(TAG, "Ignoring ACL connected event from unrelated/non-matching device: $devAddr ($devName)")
            return
        }

        cancelReconnectSchedule()
        reconnectAttempt = 0

        // 2. Guard: If connection is already established or actively in-flight, preserve it!
        // Do not close GATT, do not clear session, do not cancel timeout, do not restart scanning.
        when (currentState) {
            BccuState.CONNECTED -> {
                Log.i(TAG, "Motorcycle ACL connected while already CONNECTED and authenticated. Retaining active session.")
                return
            }
            BccuState.AUTHENTICATING -> {
                Log.i(TAG, "Motorcycle ACL connected while AUTHENTICATING. Retaining handshake in progress.")
                return
            }
            BccuState.CONNECTING -> {
                Log.i(TAG, "Motorcycle ACL connected while in-flight CONNECTING to $currentDeviceAddress. Retaining in-flight GATT connection.")
                return
            }
            BccuState.DISCOVERING_SERVICES -> {
                Log.i(TAG, "Motorcycle ACL connected while in-flight DISCOVERING_SERVICES on $currentDeviceAddress. Retaining in-flight GATT connection.")
                return
            }
            BccuState.REGISTRATION_PENDING -> {
                Log.i(TAG, "Motorcycle ACL connected while REGISTRATION_PENDING. Retaining registration session.")
                return
            }
            else -> {
                Log.i(TAG, "Fresh motorcycle ignition ON detected while in state $currentState for $devAddr ($devName). Initiating direct GATT connection...")
            }
        }

        // Stale in-flight connection / discovery / reconnecting from when bike was OFF:
        // Cancel connect timeout, close dead GATT socket, invalidate stale session token
        cancelConnectTimeout()
        currentSession = null // Invalidate session token immediately so any delayed callbacks from dead socket are ignored
        try {
            bluetoothGatt?.disconnect()
            bluetoothGatt?.close()
        } catch (e: Exception) {
            Log.w(TAG, "Error cleaning up previous gatt on ACL connect: ${e.message}")
        }
        bluetoothGatt = null
        tempIv = null
        tempSecret = null
        activeSessionKey = null
        clearGattQueue()

        val targetAddr = if (!currentDeviceAddress.isNullOrBlank()) currentDeviceAddress!! else devAddr
        val targetName = devName ?: currentDeviceName
        Log.i(TAG, "Motorcycle Classic ACL Connected (Ignition ON): $targetAddr ($targetName). Initiating direct GATT connection...")
        updateState(BccuState.CONNECTING, "Motorcycle ignition ON detected. Connecting to KTM BCCU ($targetAddr)...")
        connect(targetAddr, targetName, auto = true, bikeId = currentBikeId)
    }

    fun isClassicKtmAudioName(name: String?): Boolean {
        if (name.isNullOrBlank()) return false
        val trimmed = name.trim()
        return Regex("""^KTM[\s\-_]?\d{4}$""", RegexOption.IGNORE_CASE).matches(trimmed)
    }

    internal fun evaluateScanMatch(
        devAddress: String?,
        devName: String?,
        serviceUuids: List<UUID>?,
        targetAddress: String?,
        targetName: String?,
        targetBikeId: String? = null
    ): Boolean {
        if (devAddress.isNullOrBlank()) return false
        val normalizedDevAddr = devAddress.uppercase().trim()
        val normalizedTargetAddr = targetAddress?.uppercase()?.trim()

        // 1. Direct address match against target address
        if (!normalizedTargetAddr.isNullOrBlank() && normalizedDevAddr == normalizedTargetAddr) {
            return true
        }

        // 2. Mapped address for active bike profile
        val effectiveBikeId = cleanBikeId(targetBikeId) ?: cleanBikeId(currentBikeId)
        if (!effectiveBikeId.isNullOrBlank()) {
            val mappedAddr = prefs?.getString(PREF_BIKE_IDENTITY_MAP_PREFIX + effectiveBikeId, null)?.uppercase()?.trim()
            if (!mappedAddr.isNullOrBlank() && normalizedDevAddr == mappedAddr) {
                return true
            }
        }

        // 3. Optional MAIN_SERVICE UUID match (if broadcast, e.g. when TFT is in pairing / settings menu)
        if (serviceUuids != null && serviceUuids.any { it == BccuProtocol.MAIN_SERVICE }) {
            if (devName.isNullOrBlank() || isKtmName(devName)) {
                return true
            }
        }

        // 4. Motorcycle Model Name Matching (Normal Riding Mode on Main Speedometer Screen)
        // If the candidate advertisement has a genuine KTM motorcycle model name (e.g. "KTM 250 DUKE", "KTM 390 DUKE")
        if (!devName.isNullOrBlank() && isKtmName(devName)) {
            val expectedName = targetName ?: currentDeviceName ?: prefs?.getString(PREF_LAST_NAME, null)

            // 4a. If expected name is an exact match: MATCH!
            if (!expectedName.isNullOrBlank() && devName.equals(expectedName, ignoreCase = true)) {
                return true
            }

            // 4b. If expected name is a Classic Bluetooth audio name (e.g. "KTM3331"), or is generic ("KTM Motorcycle"):
            // A Classic audio identity mismatch must NEVER reject a genuine KTM model advertisement!
            if (expectedName.isNullOrBlank() || isClassicKtmAudioName(expectedName) || isKtmName(expectedName)) {
                return true
            }
        }

        // 5. Reject all other non-KTM / arbitrary devices (Smartwatches, TVs, Headphones, Beacons, Phones)
        return false
    }

    private fun startAutoReconnectScan(targetAddress: String?, targetName: String?, targetBikeId: String? = null) {
        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val scanner = adapter?.bluetoothLeScanner
        // If a verified target motorcycle address is available, initiate direct GATT connection immediately.
        // Gen-3 TFT dashboards silence over-the-air BLE advertisements in normal riding mode,
        // so scanning for advertisements would time out even when the motorcycle is active.
        val effectiveTarget = targetAddress ?: currentDeviceAddress ?: prefs?.getString(PREF_LAST_ADDRESS, null)
        if (!effectiveTarget.isNullOrBlank() && adapter != null && adapter.isEnabled) {
            Log.i(TAG, "Target motorcycle address $effectiveTarget available. Initiating direct GATT connection (attempt #$reconnectAttempt)...")
            connect(effectiveTarget, targetName ?: currentDeviceName, auto = true, bikeId = targetBikeId ?: currentBikeId)
            return
        }

        if (scanner == null || !adapter.isEnabled) {
            return
        }

        if (isScanningForReconnect) return
        isScanningForReconnect = true

        // Use an unconstrained ScanFilter so that all candidate BLE advertisements reach onScanResult(),
        // where evaluateScanMatch() safely validates motorcycle identity.
        // On Android 8.1+ (API 26+), passing a non-empty List<ScanFilter> ensures the OS delivers
        // scan callbacks even when the app is in the background or the screen is off.
        val filters = listOf(android.bluetooth.le.ScanFilter.Builder().build())

        val settings = android.bluetooth.le.ScanSettings.Builder()
            .setScanMode(android.bluetooth.le.ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        val callback = object : android.bluetooth.le.ScanCallback() {
            override fun onScanResult(callbackType: Int, result: android.bluetooth.le.ScanResult?) {
                val dev = result?.device ?: return
                val devName = dev.name ?: result.scanRecord?.deviceName
                val uuids = result.scanRecord?.serviceUuids?.map { it.uuid }

                val isMatch = evaluateScanMatch(
                    devAddress = dev.address,
                    devName = devName,
                    serviceUuids = uuids,
                    targetAddress = targetAddress,
                    targetName = targetName,
                    targetBikeId = targetBikeId ?: currentBikeId
                )

                if (isMatch) {
                    Log.i(TAG, "Auto-reconnect scan discovered target KTM motorcycle: ${dev.address} ($devName). Connecting...")
                    stopAutoReconnectScan()
                    connect(dev.address, devName ?: targetName, auto = true, bikeId = targetBikeId ?: currentBikeId)
                }
            }

            override fun onScanFailed(errorCode: Int) {
                Log.w(TAG, "Auto-reconnect scan failed: $errorCode. Scheduling retry...")
                stopAutoReconnectScan()
                scheduleAutoReconnect("Scan failed with error $errorCode")
            }
        }
        reconnectScanCallback = callback

        try {
            scanner.startScan(filters, settings, callback)
            mainHandler.postDelayed({
                if (isScanningForReconnect) {
                    stopAutoReconnectScan()
                    if (currentState == BccuState.RECONNECTING || currentState == BccuState.DISCONNECTED) {
                        Log.d(TAG, "Auto-reconnect scan window finished without match. Scheduling next retry...")
                        scheduleAutoReconnect("Scan window expired without KTM advertisement")
                    }
                }
            }, 4000L)
        } catch (e: Exception) {
            Log.w(TAG, "startScan exception: ${e.message}. Scheduling retry...")
            stopAutoReconnectScan()
            scheduleAutoReconnect("startScan exception: ${e.message}")
        }
    }

    private fun stopAutoReconnectScan() {
        if (!isScanningForReconnect) return
        isScanningForReconnect = false
        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val scanner = adapter?.bluetoothLeScanner
        reconnectScanCallback?.let {
            try {
                scanner?.stopScan(it)
            } catch (e: Exception) {}
        }
        reconnectScanCallback = null
    }

    private fun cancelReconnectSchedule() {
        cancelConnectTimeout()
        stopAutoReconnectScan()
        reconnectRunnable?.let { mainHandler.removeCallbacks(it) }
        reconnectRunnable = null
    }

    private fun startConnectTimeout(target: String) {
        cancelConnectTimeout()
        connectTimeoutRunnable = Runnable {
            connectTimeoutRunnable = null
            if (currentState == BccuState.CONNECTING ||
                currentState == BccuState.DISCOVERING_SERVICES ||
                currentState == BccuState.AUTHENTICATING
            ) {
                Log.w(TAG, "GATT connection/auth timeout (${CONNECT_TIMEOUT_MS}ms) in state $currentState for $target. Resetting handle...")
                cancelMtuTimeout()
                currentSession = null
                try {
                    bluetoothGatt?.disconnect()
                    bluetoothGatt?.close()
                } catch (e: Exception) {
                    Log.w(TAG, "Error closing timed-out gatt: ${e.message}")
                }
                bluetoothGatt = null
                tempIv = null
                tempSecret = null
                activeSessionKey = null
                synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.clear() }
                mtuCompletedForSessionId = -1L
                clearGattQueue()
                updateState(BccuState.DISCONNECTED, "Connection timed out")
                scheduleAutoReconnect("Connection/auth timed out after ${CONNECT_TIMEOUT_MS}ms in state $currentState")
            }
        }
        mainHandler.postDelayed(connectTimeoutRunnable!!, CONNECT_TIMEOUT_MS)
    }

    private fun cancelConnectTimeout() {
        cancelMtuTimeout()
        connectTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        connectTimeoutRunnable = null
    }

    private fun startMtuTimeout(gatt: BluetoothGatt, session: BccuSession) {
        cancelMtuTimeout()
        val runnable = Runnable {
            mtuTimeoutRunnable = null
            if (!isSessionStale(session) && mtuCompletedForSessionId != session.sessionId) {
                Log.w(TAG, "MTU negotiation timeout (${MTU_TIMEOUT_MS}ms) for session ${session.sessionId}; falling back to default MTU.")
                proceedAfterMtu(gatt, session)
            }
        }
        mtuTimeoutRunnable = runnable
        mainHandler.postDelayed(runnable, MTU_TIMEOUT_MS)
    }

    private fun cancelMtuTimeout() {
        mtuTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        mtuTimeoutRunnable = null
    }

    private fun proceedAfterMtu(gatt: BluetoothGatt, session: BccuSession) {
        if (isSessionStale(session) || mtuCompletedForSessionId == session.sessionId) {
            return
        }
        mtuCompletedForSessionId = session.sessionId
        cancelMtuTimeout()
        try {
            gatt.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH)
        } catch (e: Exception) {
            Log.w(TAG, "Error setting connection priority: ${e.message}")
        }

        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE)
        val authReq = mainService?.getCharacteristic(BccuProtocol.AUTH_REQUEST)
        if (authReq != null) {
            Log.i(TAG, "Enabling Indication on AUTH_REQUEST characteristic...")
            enableCharacteristicSubscription(gatt, authReq, preferIndication = true)
            updateState(BccuState.AUTHENTICATING, "Enabled AUTH indication. Waiting for bike nonce m1...")
        } else {
            Log.e(TAG, "AUTH_REQUEST characteristic missing!")
        }
    }

    private fun updateState(newState: BccuState, message: String) {
        currentState = newState
        Log.d(TAG, "BCCU State -> $newState ($message)")
        mainHandler.post {
            onStateChanged?.invoke(newState, message)
        }
    }

    private class BccuGattCallback(val session: BccuSession) : BluetoothGattCallback() {
        private fun isStale(): Boolean {
            return isSessionStale(session)
        }

        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            if (isStale()) {
                try {
                    gatt.disconnect()
                    gatt.close()
                } catch (e: Exception) {}
                return
            }
            Log.i(TAG, "onConnectionStateChange: status=$status, newState=$newState (session=${session.sessionId}, bike=${session.bikeId})")
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                cancelConnectTimeout()
                cancelReconnectSchedule()
                reconnectAttempt = 0
                updateState(BccuState.DISCOVERING_SERVICES, "Connected to KTM BCCU. Discovering Services...")
                // Start a watchdog for service discovery, MTU negotiation, and authentication
                startConnectTimeout(currentDeviceAddress ?: "KTM BCCU")
                mainHandler.post {
                    if (!isStale()) {
                        gatt.discoverServices()
                    }
                }
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                val statusDesc = when (status) {
                    0 -> "Motorcycle ignition turned OFF (normal disconnect)"
                    8 -> "Link supervision timeout (bike turned off or out of range)"
                    19 -> "Peer terminated connection (ignition key turned off)"
                    133 -> "GATT error 133 (connection failed / temporary RF drop)"
                    22 -> "Local host terminated connection"
                    else -> "GATT disconnected (status $status)"
                }
                Log.w(TAG, "GATT disconnected: $statusDesc. Cleaning session...")
                cancelConnectTimeout()
                disconnect(explicit = false)
                if (!explicitDisconnect) {
                    scheduleAutoReconnect(statusDesc)
                }
            }
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            if (isStale()) return
            if (status != BluetoothGatt.GATT_SUCCESS) {
                cancelConnectTimeout()
                updateState(BccuState.DISCONNECTED, "Service discovery failed: $status")
                scheduleAutoReconnect("Service discovery failed: $status")
                return
            }

            val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE)
            if (mainService == null) {
                cancelConnectTimeout()
                Log.w(TAG, "KTM BCCU MAIN_SERVICE not found in GATT table.")
                updateState(BccuState.DISCONNECTED, "KTM Gen-3 BCCU Service not found on device")
                scheduleAutoReconnect("BCCU Service not found")
                return
            }

            // Refresh handshake watchdog for MTU + authentication and guard requestMtu with fallback
            startConnectTimeout(currentDeviceAddress ?: "KTM BCCU")
            startMtuTimeout(gatt, session)
            Log.i(TAG, "Found KTM BCCU MAIN_SERVICE: ${mainService.uuid}. Requesting MTU 517...")
            val mtuRequested = try {
                gatt.requestMtu(517)
            } catch (e: Exception) {
                Log.w(TAG, "requestMtu(517) threw exception: ${e.message}")
                false
            }
            if (!mtuRequested) {
                Log.w(TAG, "requestMtu(517) returned false; proceeding immediately with default MTU.")
                proceedAfterMtu(gatt, session)
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            if (isStale()) return
            Log.i(TAG, "onMtuChanged: mtu=$mtu status=$status (session=${session.sessionId})")
            proceedAfterMtu(gatt, session)
        }

        @Deprecated("Deprecated in Java")
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            if (isStale()) return
            @Suppress("DEPRECATION")
            handleCharacteristicChanged(characteristic.uuid, characteristic.value, session)
        }

        // Android 13+ (API 33+)
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
            if (isStale()) return
            handleCharacteristicChanged(characteristic.uuid, value, session)
        }

        override fun onDescriptorWrite(gatt: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            if (isStale()) return
            Log.d(TAG, "onDescriptorWrite: ${descriptor.uuid}, status=$status")
            gattOpFinished(status == BluetoothGatt.GATT_SUCCESS)
        }

        override fun onCharacteristicWrite(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            if (isStale()) return
            if (characteristic.uuid == BccuProtocol.NOTIFICATION) {
                Log.i(
                    TAG,
                    "[TFT WELCOME DIAG] onCharacteristicWrite uuid=${characteristic.uuid}, status=$status (${if (status == BluetoothGatt.GATT_SUCCESS) "GATT_SUCCESS" else "GATT_ERROR"})"
                )
            }
            gattOpFinished(status == BluetoothGatt.GATT_SUCCESS)
        }
    }

    private fun handleCharacteristicChanged(uuid: UUID, value: ByteArray, session: BccuSession) {
        if (isSessionStale(session)) return
        lastIncomingSignalTimestampMs = SystemClock.elapsedRealtime()
        incomingSignalCount++
        lastIncomingSignalUuid = uuid

        if (uuid == BccuProtocol.AUTH_REQUEST) {
            handleAuthMessage(value, session)
            return
        }

        Log.d(
            TAG,
            "[BLE SIGNAL] Received notification/indication on $uuid (${value.size} bytes, session=${session.sessionId})"
        )
    }

    private fun handleAuthMessage(value: ByteArray, session: BccuSession) {
        if (currentSession?.sessionId != session.sessionId ||
            currentSession?.bikeId != session.bikeId ||
            (currentBikeId != null && currentBikeId != session.bikeId)
        ) {
            Log.w(TAG, "Dropping auth message: session ${session.sessionId} (bike ${session.bikeId}) is no longer active (activeBikeId=$currentBikeId).")
            return
        }

        val iv = tempIv
        val secret = tempSecret

        // Step 1: Received bike's nonce m1
        if (iv == null || secret == null) {
            if (value.size < 16) return
            Log.d(TAG, "Received m1 (bike nonce). Generating m2 and temporary AES secrets...")
            val m1 = value.copyOfRange(0, 16)
            val m2 = BccuCrypto.randomNonce()
            val (newIv, newSecret) = BccuCrypto.computeTempIvAndSecret(m1, m2)
            tempIv = newIv
            tempSecret = newSecret
            writeAuthReply(m2)
            return
        }

        // Step 2: Decrypt control message
        val decrypted = try {
            BccuCrypto.decryptControl(value, secret, iv)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to decrypt control message: ${e.message}")
            return
        }

        if (decrypted.size < 3) return
        val cmd = decrypted[2].toInt() and 0xFF
        Log.d(TAG, "Decrypted control message: cmd=$cmd (session=${session.sessionId}, bike=${session.bikeId})")

        when {
            cmd == BccuProtocol.CMD_HELLO -> {
                cancelConnectTimeout()
                val existingKeys = sessionKeys ?: loadPersistedSessionKeys(session.bikeId)
                if (existingKeys != null && existingKeys.size == 16) {
                    Log.i(TAG, "Received CMD_HELLO from bike. Possessing ${existingKeys.size} valid session keys for bike ${session.bikeId}. Echoing registration confirmation while preserving existing session keys.")
                    updateState(
                        BccuState.REGISTRATION_PENDING,
                        "Motorcycle dashboard prompt: Press Right button on handlebar to confirm registration."
                    )
                    replyControl(BccuProtocol.CMD_HELLO)
                } else {
                    Log.i(TAG, "First-time registration: Received CMD_HELLO from bike! Echoing CMD_HELLO. Dash prompt: 'Do you want to register a new KTM app on this bike'")
                    updateState(
                        BccuState.REGISTRATION_PENDING,
                        "Check motorcycle dash! Press Right button on handlebar to confirm registration."
                    )
                    replyControl(BccuProtocol.CMD_HELLO)
                }
            }
            cmd == BccuProtocol.CMD_GENERATE_KEYS -> {
                val sessionBikeId = session.bikeId
                if (sessionBikeId.isBlank() || session.sessionId != currentSession?.sessionId) {
                    Log.e(TAG, "Cannot persist session keys: session is invalid or stale (session=${session.sessionId}, bikeId=$sessionBikeId)")
                    return
                }
                if (decrypted.size < 16 || iv.size != 16 || secret.size != 16) {
                    Log.e(TAG, "CMD_GENERATE_KEYS rejected: insufficient payload or crypto parameter length (decryptedLen=${decrypted.size}) for bike $sessionBikeId")
                    return
                }

                Log.i(TAG, "Rider confirmed on handlebar! Generating session keys for bike $sessionBikeId (session ${session.sessionId})...")
                val mirrored = BccuCrypto.buildMirrored(decrypted)
                val keys = BccuCrypto.deriveSessionKeys(decrypted, mirrored, iv, secret)
                if (keys.size != 16 || keys.any { it.size != 16 }) {
                    Log.e(TAG, "CMD_GENERATE_KEYS rejected: derived key material invalid (count=${keys.size}) for bike $sessionBikeId")
                    return
                }

                val persisted = persistSessionKeys(sessionBikeId, keys)
                if (!persisted) {
                    Log.e(TAG, "CMD_GENERATE_KEYS aborted: synchronous persistence failed for bike $sessionBikeId. Preserving previous credentials and withholding pairing ACK.")
                    updateState(BccuState.ERROR, "Failed to save motorcycle pairing keys. Please retry pairing.")
                    return
                }

                updateState(BccuState.AUTHENTICATING, "Generating encrypted session keys...")
                sessionKeys = keys

                val stableId = "BIKE_$sessionBikeId"
                currentStableIdentity = stableId

                // Note: device.createBond() removed to eliminate SMP bonding race condition with replyControl(2).
                // KTM BCCU application-layer AES authentication is self-contained and does not require OS bonding.
                replyControl(2)
            }
            cmd in 16..31 -> {
                val keyIndex = cmd and 0x0F
                val keys = sessionKeys ?: loadPersistedSessionKeys(session.bikeId)
                if (keys != null && keyIndex < keys.size) {
                    cancelConnectTimeout()
                    sessionKeys = keys
                    activeSessionKey = keys[keyIndex]
                    Log.i(TAG, "Bike activated session key index $keyIndex for bike ${session.bikeId}. AUTHENTICATION COMPLETE (without prompt)!")
                    replyControl(BccuProtocol.CMD_KEY_ACK_BASE or keyIndex)
                    updateState(BccuState.CONNECTED, "Connected & Authenticated with KTM Gen-3 TFT Dash!")

                    // Subscribe to any additional supported notify/indicate characteristics (e.g. TBT_NAV_REQUEST, RCM_REMOTE_CONTROL)
                    bluetoothGatt?.let { gatt ->
                        subscribeSupportedPostAuthCharacteristics(gatt)
                    }

                    // Start foreground service to maintain rock-solid background & screen-off connectivity
                    context?.let { ctx ->
                        KtmForegroundService.start(ctx, "READY TO NAVIGATE Connected", "Live navigation link active")
                    }

                    // Dispatch immediately behind AUTH_REPLY in the serialized GATT queue (no 400ms artificial delay)
                    mainHandler.post {
                        if (isSessionStale(session)) return@post

                        // 1. Check if Google Maps currently has an active notification
                        val activeNav = KtmNavListenerService.queryActiveNavigation()
                        if (activeNav != null && activeNav["navigationActive"] == true) {
                            val title = activeNav["title"] as? String ?: ""
                            val text = activeNav["text"] as? String ?: ""
                            val subText = activeNav["subText"] as? String ?: ""
                            val bigText = activeNav["bigText"] as? String ?: ""
                            val parsed = KtmNavListenerService.instance?.parseNavigationComponents(title, text, subText, bigText)
                            if (parsed != null && (parsed.distance.isNotBlank() || parsed.instruction.isNotBlank())) {
                                Log.i(TAG, "Restoring active navigation immediately from live Google Maps notification after reconnect.")
                                val maneuverText = listOf(parsed.instruction, title, text, bigText).filter { it.isNotBlank() }.joinToString(" ")
                                val icon = parseTurnIcon(maneuverText)
                                sendTurnInternal(
                                    icon = icon,
                                    distanceText = parsed.distance,
                                    roadText = parsed.road,
                                    instructionText = parsed.instruction,
                                    destinationEta = parsed.destinationEta,
                                    destinationDistance = parsed.destinationDistance,
                                    seq = 0L,
                                    tNotifPosted = SystemClock.elapsedRealtime(),
                                    forceAll = true
                                )
                                return@post
                            }
                        }

                        // 2. Fallback to cached latest turn if still valid and not expired (< 15 mins)
                        val turn = latestTurn
                        if (turn != null) {
                            val ageMs = SystemClock.elapsedRealtime() - turn.timestamp
                            val maxValidityMs = 15 * 60 * 1000L // 15 minutes max
                            if (turn.isValid && turn.icon != BccuProtocol.TurnIcon.END && ageMs < maxValidityMs) {
                                Log.i(TAG, "Replaying cached active navigation turn onto reconnected dash (age=${ageMs / 1000}s).")
                                sendTurnInternal(
                                    icon = turn.icon,
                                    distanceText = turn.distanceText,
                                    roadText = turn.roadText,
                                    instructionText = turn.instructionText,
                                    destinationEta = turn.destinationEta,
                                    destinationDistance = turn.destinationDistance,
                                    seq = 0L,
                                    tNotifPosted = SystemClock.elapsedRealtime(),
                                    forceAll = true
                                )
                                return@post
                            } else {
                                Log.i(TAG, "No valid unexpired navigation turn to replay (expired or ended). Dash ready.")
                            }
                        }

                        // 3. Standby: If no route is active, leave dash in normal gauges mode (guidance OFF) and show static welcome
                        sendNavigationState(guidanceOn = false, gpsIconOn = false)
                        val (_, welcomeSub) = KtmMediaSessionManager.showStandbyWelcome()
                        if (KtmMediaSessionManager.isRiderNameVisible() && welcomeSub.isNotBlank()) {
                            sendNotificationOnceForStandby(welcomeSub, BccuProtocol.NotificationIcon.INFORMATION)
                        } else {
                            clearStandbyNotification()
                        }
                    }
                } else {
                    cancelConnectTimeout()
                    Log.e(TAG, "Bike selected key index $keyIndex but keys are not available for bike: $currentBikeId ($currentStableIdentity / $currentDeviceAddress)")
                    updateState(
                        BccuState.ERROR,
                        "Motorcycle has existing pairing but phone has no session keys for bike $currentBikeId. Please delete phone in motorcycle TFT Settings > Phone Pairing to re-register."
                    )
                }
            }
        }
    }

    private fun replyControl(command: Int) {
        val iv = tempIv ?: return
        val secret = tempSecret ?: return
        val msg = BccuCrypto.buildControlMessage(command)
        val encrypted = BccuCrypto.encryptControl(msg, secret, iv)
        writeAuthReply(encrypted)
    }

    private fun writeAuthReply(data: ByteArray) {
        val gatt = bluetoothGatt ?: return
        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE) ?: return
        val authReply = mainService.getCharacteristic(BccuProtocol.AUTH_REPLY) ?: return
        queueWrite(authReply, data)
    }

    fun sendNavigationState(guidanceOn: Boolean, gpsIconOn: Boolean, volume: Int = 255) {
        val key = activeSessionKey ?: return
        val iv = tempIv ?: return
        val gatt = bluetoothGatt ?: return
        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE) ?: return
        val navStateChar = mainService.getCharacteristic(BccuProtocol.NAVIGATION_STATE) ?: return

        val payload = BccuProtocol.buildNavigationStatePayload(guidanceOn, gpsIconOn, volume)
        val encrypted = BccuCrypto.encryptData(payload, key, iv)
        queueWrite(navStateChar, encrypted)
        isGuidanceActive = guidanceOn
        Log.d(TAG, "Sent NAVIGATION_STATE (guidanceOn=$guidanceOn, gpsIconOn=$gpsIconOn)")
    }

    @Volatile
    private var lastStandbyNotificationText: String? = null

    @Volatile
    internal var standbyNotificationAttemptCountForTesting: Int = 0

    @Volatile
    internal var standbyNotificationHiddenCountForTesting: Int = 0

    internal fun getLastStandbyNotificationTextForTesting(): String? = lastStandbyNotificationText

    fun resetStandbyNotificationDedup() {
        lastStandbyNotificationText = null
    }

    fun clearStandbyNotification() {
        if (isGuidanceActive) {
            Log.d(TAG, "clearStandbyNotification: suppressed while active navigation guidance is running")
            return
        }
        lastStandbyNotificationText = null
        standbyNotificationHiddenCountForTesting++
        sendNotification("", BccuProtocol.NotificationIcon.UNKNOWN, BccuProtocol.Visibility.OFF)
    }

    fun sendNotificationOnceForStandby(
        text: String,
        icon: BccuProtocol.NotificationIcon = BccuProtocol.NotificationIcon.INFORMATION,
        visibility: BccuProtocol.Visibility = BccuProtocol.Visibility.FULL
    ) {
        Log.i(
            TAG,
            "[TFT WELCOME DIAG] sendNotificationOnceForStandby invoked: textLen=${text.length}, icon=$icon, visibility=$visibility, isGuidanceActive=$isGuidanceActive"
        )
        if (isGuidanceActive) {
            Log.d(TAG, "[TFT WELCOME DIAG] sendNotificationOnceForStandby skipped: active navigation guidance is running")
            return
        }
        if (lastStandbyNotificationText == text) {
            Log.d(TAG, "[TFT WELCOME DIAG] sendNotificationOnceForStandby skipped: deduplicated (lastStandbyNotificationText matches)")
            return
        }
        lastStandbyNotificationText = text
        standbyNotificationAttemptCountForTesting++
        sendNotification(text, icon, visibility)
    }

    /**
     * Sends a notification message to the KTM Gen-3 TFT display (UUID 070a).
     * Used for personalized rider welcome greetings and system alerts.
     */
    fun sendNotification(
        text: String,
        icon: BccuProtocol.NotificationIcon = BccuProtocol.NotificationIcon.INFORMATION,
        visibility: BccuProtocol.Visibility = BccuProtocol.Visibility.FULL
    ) {
        val key = activeSessionKey
        val iv = tempIv
        val gatt = bluetoothGatt
        if (key == null || iv == null || gatt == null) {
            Log.w(
                TAG,
                "[TFT WELCOME DIAG] sendNotification suppressed: BCCU not authenticated (hasKey=${key != null}, hasIv=${iv != null}, hasGatt=${gatt != null})"
            )
            return
        }

        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE)
        if (mainService == null) {
            Log.w(TAG, "[TFT WELCOME DIAG] sendNotification aborted: MAIN_SERVICE (${BccuProtocol.MAIN_SERVICE}) not found")
            return
        }
        val notifChar = mainService.getCharacteristic(BccuProtocol.NOTIFICATION)
        if (notifChar == null) {
            Log.w(TAG, "[TFT WELCOME DIAG] sendNotification aborted: characteristic 070A (${BccuProtocol.NOTIFICATION}) not found")
            return
        }

        val payload = BccuProtocol.buildNotificationPayload(icon, text, visibility)
        val headerHex = payload.take(2).joinToString(" ") { "%02X".format(it) }
        val encrypted = BccuCrypto.encryptData(payload, key, iv)
        Log.i(
            TAG,
            "[TFT WELCOME DIAG] Preparing 070A write: mainServiceFound=true, char070AFound=true, charProps=0x${Integer.toHexString(notifChar.properties)}, writeType=WRITE_TYPE_DEFAULT(${BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT}), visibility=${visibility.name}(${visibility.binary}), icon=${icon.name}(${icon.binary}), plaintextLen=${payload.size}, headerHex=$headerHex, textBytesLen=${(payload.size - 2).coerceAtLeast(0)}"
        )
        queueWrite(
            characteristic = notifChar,
            data = encrypted,
            seq = 0L,
            isLastInBatch = true,
            tNotifPosted = SystemClock.elapsedRealtime(),
            tEnqueued = SystemClock.elapsedRealtime()
        )
        Log.i(TAG, "[TFT WELCOME DIAG] Queued 070A NOTIFICATION write to GATT queue (queueSize=${gattQueue.size})")
    }

    /**
     * Dispatches turn updates to KTM TFT display with ultra-low latency:
     * - Caches update for immediate seamless recovery on reconnect.
     * - Compares with previously written values to avoid duplicate BLE packets.
     * - Selectively writes ONLY the characteristics that changed.
     * - Replaces pending, not-yet-started turn writes so latest update executes immediately.
     * - Preserves serialized GATT ordering without aborting in-progress writes.
     * - Measures exact monotonic end-to-end timing.
     */
    fun sendTurn(
        icon: BccuProtocol.TurnIcon,
        distanceText: String,
        roadText: String,
        instructionText: String = "",
        destinationEta: String = "",
        destinationDistance: String = "",
        seq: Long = 0L,
        tNotifPosted: Long = 0L
    ) {
        // Cache the latest turn regardless of connection state so reconnect can replay it immediately
        latestTurn = CachedTurn(
            icon = icon,
            distanceText = distanceText,
            roadText = roadText,
            instructionText = instructionText,
            destinationEta = destinationEta,
            destinationDistance = destinationDistance
        )

        sendTurnInternal(
            icon = icon,
            distanceText = distanceText,
            roadText = roadText,
            instructionText = instructionText,
            destinationEta = destinationEta,
            destinationDistance = destinationDistance,
            seq = seq,
            tNotifPosted = if (tNotifPosted > 0L) tNotifPosted else SystemClock.elapsedRealtime(),
            forceAll = false
        )
    }

    internal fun resolvePrimaryRoadForTft(roadText: String, instructionText: String): String {
        val sanitizedRoad = BccuProtocol.sanitizeForTft(roadText)
        val sanitizedInstruction = BccuProtocol.sanitizeForTft(instructionText)
        val isRoadEtaOrDist = Regex("""(?i)\b(\d+\s*(?:hours?|hrs?|hr|h|minutes?|mins?|min|km|mi|m))\b""").containsMatchIn(sanitizedRoad) &&
                              !Regex("""(?i)\b(rd|road|street|st|ave|avenue|hwy|highway|lane|bypass)\b""").containsMatchIn(sanitizedRoad)
        val cleanRoad = if (sanitizedRoad.isNotBlank() && !isRoadEtaOrDist) sanitizedRoad else sanitizedInstruction
        return if (cleanRoad.isNotBlank()) cleanRoad else "Continue"
    }

    /**
     * Formats ETA and remaining distance into a single printable ASCII line (<= 16 chars)
     * for characteristic 0709 without cutting any token mid-value.
     */
    internal fun formatDestinationSummary(destinationEta: String, destinationDistance: String): String {
        val eta = BccuProtocol.sanitizeForTft(destinationEta).replace(Regex("""\s+"""), " ").trim()
        val dist = BccuProtocol.sanitizeForTft(destinationDistance).replace(Regex("""\s+"""), " ").trim()

        fun compactEta(raw: String): String {
            if (raw.isBlank()) return ""
            var out = raw.replace(
                Regex("""(?i)\b(\d+)\s*(?:hours?|hrs?|hr|h)\s*(\d+)\s*(?:minutes?|mins?|min|m)\b""")
            ) { "${it.groupValues[1]}h${it.groupValues[2]}m" }
            out = out.replace(Regex("""(?i)\b(\d+)\s*(?:hours?|hrs?|hr|h)\b""")) { "${it.groupValues[1]}h" }
            out = out.replace(Regex("""(?i)\b(\d+)\s*(?:minutes?|mins?|min)\b""")) { "${it.groupValues[1]}m" }
            out = out.replace(Regex("""(?i)\b(\d{1,2}:\d{2})\s+(AM|PM)\b""")) {
                "${it.groupValues[1]}${it.groupValues[2].uppercase()}"
            }
            return out.replace(Regex("""\s+"""), " ").trim()
        }

        fun compactDist(raw: String): String {
            if (raw.isBlank()) return ""
            return raw.replace(Regex("""(?i)\b(\d+(?:\.\d+)?)\s+(km|mi|m|ft)\b""")) {
                "${it.groupValues[1]}${it.groupValues[2].lowercase()}"
            }.replace(Regex("""\s+"""), " ").trim()
        }

        val candidates = when {
            eta.isNotBlank() && dist.isNotBlank() -> {
                val cEta = compactEta(eta)
                val cDist = compactDist(dist)
                listOf(
                    "$eta $dist",
                    "$cEta $dist",
                    "$cEta $cDist",
                    cEta,
                    cDist
                )
            }
            dist.isNotBlank() -> listOf(dist, compactDist(dist))
            eta.isNotBlank() -> listOf(eta, compactEta(eta))
            else -> emptyList()
        }

        return candidates.firstOrNull { it.isNotBlank() && it.length <= 16 } ?: ""
    }

    fun getActiveTurnIconForFallback(): BccuProtocol.TurnIcon? {
        val icon = latestTurn?.icon ?: lastWrittenIcon ?: return null
        return if (icon != BccuProtocol.TurnIcon.UNKNOWN && icon != BccuProtocol.TurnIcon.END) icon else null
    }

    internal fun getLastWrittenIconForTesting(): BccuProtocol.TurnIcon? = lastWrittenIcon
    internal fun getLastWrittenDistanceForTesting(): String? = lastWrittenDistance
    internal fun getLastWrittenRemainingDistForTesting(): String? = lastWrittenRemainingDist

    private fun sendTurnInternal(
        icon: BccuProtocol.TurnIcon,
        distanceText: String,
        roadText: String,
        instructionText: String,
        destinationEta: String,
        destinationDistance: String,
        seq: Long,
        tNotifPosted: Long,
        forceAll: Boolean
    ) {
        val key = activeSessionKey
        val iv = tempIv
        val gatt = bluetoothGatt
        if (key == null || iv == null || gatt == null) {
            Log.d(TAG, "sendTurn: suppressed because BCCU is not authenticated (cached for reconnect)")
            return
        }

        val primaryRoad = resolvePrimaryRoadForTft(roadText, instructionText)
        val sanitizedDistance = BccuProtocol.sanitizeForTft(distanceText)

        // Format ETA and remaining distance together in ONE SINGLE LINE (max 16 chars) beside checkered flag
        val destCombined = formatDestinationSummary(destinationEta, destinationDistance)

        val guidanceNeedsActivation = !isGuidanceActive && icon != BccuProtocol.TurnIcon.END
        val iconChanged = forceAll || (icon != lastWrittenIcon)
        val distChanged = forceAll || (sanitizedDistance != lastWrittenDistance)
        val roadChanged = forceAll || (primaryRoad != lastWrittenRoad)
        val infoChanged = forceAll || (lastWrittenInfo != "")
        val etaChanged = forceAll || (lastWrittenEta != "")
        val remDistChanged = forceAll || (destCombined != lastWrittenRemainingDist)

        if (!guidanceNeedsActivation && !iconChanged && !distChanged && !roadChanged && !infoChanged && !etaChanged && !remDistChanged) {
            val elapsed = SystemClock.elapsedRealtime() - tNotifPosted
            Log.d(TAG, "Seq #$seq: No changed fields detected. Skipping redundant GATT writes (elapsed=${elapsed}ms).")
            return
        }

        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE) ?: return
        val tEnqueued = SystemClock.elapsedRealtime()

        // Purge only pending, NOT-YET-STARTED turn writes from queue
        synchronized(gattQueue) {
            gattQueue.removeAll { op ->
                op is GattOp.WriteChar && (
                    op.char.uuid == BccuProtocol.TURN_ICON ||
                    op.char.uuid == BccuProtocol.TURN_DISTANCE ||
                    op.char.uuid == BccuProtocol.TURN_INFO ||
                    op.char.uuid == BccuProtocol.TURN_ROAD ||
                    op.char.uuid == BccuProtocol.ETA ||
                    op.char.uuid == BccuProtocol.REMAINING_DISTANCE
                )
            }
        }

        // Prepare operations list: (characteristic, encryptedPayload, onCommitAction)
        val pendingOps = mutableListOf<Triple<BluetoothGattCharacteristic, ByteArray, () -> Unit>>()

        // 0. Navigation State (0703) - Ensure guidance is ON before sending turn characteristics for new session
        if (guidanceNeedsActivation) {
            mainService.getCharacteristic(BccuProtocol.NAVIGATION_STATE)?.let { char ->
                val payload = BccuProtocol.buildNavigationStatePayload(guidanceOn = true, gpsIconOn = true, volume = 255)
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    isGuidanceActive = true
                })
                Log.i(TAG, "[BLE DIAG] Queuing NAVIGATION_STATE guidanceOn=true & gpsIconOn=true (new navigation session)")
            }
        }

        // 1. Turn Icon (0704)
        if (iconChanged) {
            mainService.getCharacteristic(BccuProtocol.TURN_ICON)?.let { char ->
                val payload = BccuProtocol.buildTurnIconPayload(icon, BccuProtocol.Visibility.FULL)
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenIcon = icon
                })
            }
        }

        // 2. Turn Distance (0705)
        if (distChanged) {
            mainService.getCharacteristic(BccuProtocol.TURN_DISTANCE)?.let { char ->
                val payload = if (sanitizedDistance.isNotBlank()) {
                    BccuProtocol.buildTurnDistancePayload(sanitizedDistance, BccuProtocol.Visibility.FULL)
                } else {
                    BccuProtocol.buildTurnDistancePayload("", BccuProtocol.Visibility.OFF)
                }
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenDistance = sanitizedDistance
                })
            }
        }

        // 3. Turn Road (0707) - First text row: displays road name or instruction, NEVER duplicate ETA/distance
        if (roadChanged) {
            mainService.getCharacteristic(BccuProtocol.TURN_ROAD)?.let { char ->
                val payload = if (primaryRoad.isNotBlank()) {
                    BccuProtocol.buildTurnRoadPayload(primaryRoad, BccuProtocol.Visibility.FULL)
                } else {
                    BccuProtocol.buildTurnRoadPayload("", BccuProtocol.Visibility.OFF)
                }
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenRoad = primaryRoad
                })
            }
        }

        // 4. Turn Info (0706) - Disable secondary subtitle row to remove duplicate ETA/distance row directly above checkered flag
        if (infoChanged) {
            mainService.getCharacteristic(BccuProtocol.TURN_INFO)?.let { char ->
                val payload = BccuProtocol.buildTurnInfoPayload("", BccuProtocol.Visibility.OFF)
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenInfo = ""
                })
            }
        }

        // 5. ETA Characteristic (0708) - Disable separate ETA characteristic to prevent split multi-line rendering
        if (etaChanged) {
            mainService.getCharacteristic(BccuProtocol.ETA)?.let { char ->
                val payload = BccuProtocol.buildEtaPayload("", BccuProtocol.Visibility.OFF)
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenEta = ""
                })
            }
        }

        // 6. Remaining Distance Characteristic (0709) - Display ETA and remaining distance together on ONE line beside checkered flag
        if (remDistChanged) {
            mainService.getCharacteristic(BccuProtocol.REMAINING_DISTANCE)?.let { char ->
                val payload = if (destCombined.isNotBlank()) {
                    BccuProtocol.buildRemainingDistancePayload(destCombined, BccuProtocol.Visibility.FULL)
                } else {
                    BccuProtocol.buildRemainingDistancePayload("", BccuProtocol.Visibility.OFF)
                }
                pendingOps.add(Triple(char, BccuCrypto.encryptData(payload, key, iv)) {
                    lastWrittenRemainingDist = destCombined
                })
            }
        }

        if (pendingOps.isEmpty()) return

        // Enqueue operations into serialized queue; lastWritten* caches commit ONLY on GATT write completion
        for (i in pendingOps.indices) {
            val isLast = (i == pendingOps.size - 1)
            val (char, data, onCommit) = pendingOps[i]
            queueWrite(
                characteristic = char,
                data = data,
                seq = seq,
                isLastInBatch = isLast,
                tNotifPosted = tNotifPosted,
                tEnqueued = tEnqueued,
                onCommit = onCommit
            )
        }

        val queueDelay = tEnqueued - tNotifPosted
        Log.i(TAG, "[BLE DIAG] Dispatched Turn Seq #$seq (${pendingOps.size} GATT writes queued in ${queueDelay}ms): icon=${icon.name}, dist='$sanitizedDistance', road='$primaryRoad', destSummary='$destCombined'")
    }

    fun clearNavigation() {
        latestTurn = null
        resetWrittenCaches()
        val key = activeSessionKey ?: return
        val iv = tempIv ?: return
        val gatt = bluetoothGatt ?: return
        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE) ?: return

        // Purge any pending navigation writes
        synchronized(gattQueue) {
            gattQueue.removeAll { op ->
                op is GattOp.WriteChar && (
                    op.char.uuid == BccuProtocol.TURN_ICON ||
                    op.char.uuid == BccuProtocol.TURN_DISTANCE ||
                    op.char.uuid == BccuProtocol.TURN_INFO ||
                    op.char.uuid == BccuProtocol.TURN_ROAD ||
                    op.char.uuid == BccuProtocol.ETA ||
                    op.char.uuid == BccuProtocol.REMAINING_DISTANCE ||
                    op.char.uuid == BccuProtocol.NAVIGATION_STATE
                )
            }
        }

        mainService.getCharacteristic(BccuProtocol.TURN_ICON)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildTurnIconPayload(BccuProtocol.TurnIcon.UNKNOWN, BccuProtocol.Visibility.OFF), key, iv))
        }
        mainService.getCharacteristic(BccuProtocol.TURN_DISTANCE)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildTurnDistancePayload("", BccuProtocol.Visibility.OFF), key, iv))
        }
        mainService.getCharacteristic(BccuProtocol.TURN_INFO)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildTurnInfoPayload("", BccuProtocol.Visibility.OFF), key, iv))
        }
        mainService.getCharacteristic(BccuProtocol.TURN_ROAD)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildTurnRoadPayload("", BccuProtocol.Visibility.OFF), key, iv))
        }
        mainService.getCharacteristic(BccuProtocol.ETA)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildEtaPayload("", BccuProtocol.Visibility.OFF), key, iv))
        }
        mainService.getCharacteristic(BccuProtocol.REMAINING_DISTANCE)?.let {
            queueWrite(it, BccuCrypto.encryptData(BccuProtocol.buildRemainingDistancePayload("", BccuProtocol.Visibility.OFF), key, iv))
        }

        // Cleanly turn OFF guidance on KTM TFT dash
        sendNavigationState(guidanceOn = false, gpsIconOn = false)
        val (_, welcomeSub) = KtmMediaSessionManager.clearNavigation()
        if (KtmMediaSessionManager.isRiderNameVisible() && welcomeSub.isNotBlank()) {
            sendNotificationOnceForStandby(welcomeSub, BccuProtocol.NotificationIcon.INFORMATION)
        } else {
            clearStandbyNotification()
        }
        Log.i(TAG, "KTM TFT Navigation state cleared (guidance turned OFF)")
    }

    private fun resetWrittenCaches() {
        lastWrittenIcon = null
        lastWrittenDistance = null
        lastWrittenRoad = null
        lastWrittenInfo = null
        lastWrittenEta = null
        lastWrittenRemainingDist = null
        isGuidanceActive = false
    }

    private fun queueWrite(
        characteristic: BluetoothGattCharacteristic,
        data: ByteArray,
        seq: Long = 0L,
        isLastInBatch: Boolean = false,
        tNotifPosted: Long = 0L,
        tEnqueued: Long = 0L,
        onCommit: (() -> Unit)? = null
    ) {
        synchronized(gattQueue) {
            gattQueue.add(
                GattOp.WriteChar(
                    char = characteristic,
                    data = data,
                    seq = seq,
                    isLastInBatch = isLastInBatch,
                    tNotifPosted = tNotifPosted,
                    tEnqueued = tEnqueued,
                    onCommit = onCommit
                )
            )
        }
        processNextGattOp()
    }

    private fun queueDescriptorWrite(descriptor: BluetoothGattDescriptor) {
        synchronized(gattQueue) {
            gattQueue.add(GattOp.WriteDesc(descriptor))
        }
        processNextGattOp()
    }

    private fun armGattWatchdog(opId: Long) {
        cancelGattWatchdog()
        val watchdog = Runnable {
            val stuckOp = synchronized(gattQueue) {
                if (!gattBusy || inFlightOpId != opId) {
                    return@Runnable
                }
                val op = currentInFlightOp
                currentInFlightOp = null
                gattBusy = false
                inFlightOpId = 0L
                op
            }
            Log.w(
                TAG,
                "GATT op #$opId TIMEOUT (2500ms)! Dropped callback detected on in-flight op: $stuckOp. Recovered queue state and advancing to next op."
            )
            processNextGattOp()
        }
        gattWatchdogRunnable = watchdog
        mainHandler.postDelayed(watchdog, GATT_OP_TIMEOUT_MS)
    }

    private fun cancelGattWatchdog() {
        gattWatchdogRunnable?.let {
            mainHandler.removeCallbacks(it)
            gattWatchdogRunnable = null
        }
    }

    private fun processNextGattOp() {
        var opId = 0L
        val op = synchronized(gattQueue) {
            if (gattBusy || gattQueue.isEmpty()) return
            gattBusy = true
            val next = gattQueue.poll() ?: return
            currentInFlightOp = next
            opId = ++gattOpSeqCounter
            inFlightOpId = opId
            next
        }

        if (tBatchStart == 0L) {
            tBatchStart = SystemClock.elapsedRealtime()
        }

        armGattWatchdog(opId)

        when (op) {
            is GattOp.WriteChar -> {
                @Suppress("DEPRECATION")
                op.char.value = op.data
                op.char.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                @Suppress("DEPRECATION")
                val success = bluetoothGatt?.writeCharacteristic(op.char) ?: false
                if (op.char.uuid == BccuProtocol.NOTIFICATION) {
                    Log.i(TAG, "[TFT WELCOME DIAG] GATT writeCharacteristic(070A) writeType=${op.char.writeType}, enqueued=$success")
                }
                if (!success) {
                    Log.e(TAG, "writeCharacteristic failed to enqueue for ${op.char.uuid}")
                    gattOpFinished(false)
                }
            }
            is GattOp.WriteDesc -> {
                @Suppress("DEPRECATION")
                val success = bluetoothGatt?.writeDescriptor(op.desc) ?: false
                if (!success) {
                    Log.e(TAG, "writeDescriptor failed to enqueue for ${op.desc.uuid}")
                    gattOpFinished(false)
                }
            }
        }
    }

    internal fun gattOpFinished(success: Boolean) {
        cancelGattWatchdog()
        val finishedOp = synchronized(gattQueue) {
            if (!gattBusy) {
                // Operation was already timed out by watchdog; late callback ignored
                Log.w(TAG, "Late GATT write callback received for timed-out operation. Ignored to preserve serialized queue ordering.")
                return
            }
            val op = currentInFlightOp
            currentInFlightOp = null
            inFlightOpId = 0L
            gattBusy = false
            if (gattQueue.isEmpty()) {
                tBatchStart = 0L
            }
            op
        }

        if (success && finishedOp is GattOp.WriteChar) {
            finishedOp.onCommit?.invoke()
        }

        if (finishedOp is GattOp.WriteChar) {
            Log.d(TAG, "[BLE DIAG] Write finished uuid=${finishedOp.char.uuid} seq=${finishedOp.seq} success=$success")
            if (finishedOp.char.uuid == BccuProtocol.NOTIFICATION) {
                Log.i(TAG, "[TFT WELCOME DIAG] 070A notification write ${if (success) "SUCCEEDED" else "FAILED"} (uuid=${finishedOp.char.uuid})")
            }
        }

        if (finishedOp != null && finishedOp.isLastInBatch && finishedOp.seq > 0L) {
            val tDone = SystemClock.elapsedRealtime()
            val totalPipelineMs = tDone - finishedOp.tNotifPosted
            val gattElapsedMs = tDone - finishedOp.tEnqueued
            Log.i(
                TAG,
                "[LATENCY METRIC] Seq #${finishedOp.seq} COMPLETE: totalAppDelay=${totalPipelineMs}ms, gattTime=${gattElapsedMs}ms, success=$success"
            )
            tBatchStart = 0L
        }

        processNextGattOp()
    }

    private fun clearGattQueue() {
        cancelGattWatchdog()
        synchronized(gattQueue) {
            gattQueue.clear()
            gattBusy = false
            currentInFlightOp = null
            inFlightOpId = 0L
            tBatchStart = 0L
        }
    }

    private fun subscribeSupportedPostAuthCharacteristics(gatt: BluetoothGatt) {
        val mainService = gatt.getService(BccuProtocol.MAIN_SERVICE)
        mainService?.getCharacteristic(BccuProtocol.TBT_NAV_REQUEST)?.let {
            enableCharacteristicSubscription(gatt, it, preferIndication = false)
        }
        mainService?.getCharacteristic(BccuProtocol.TBT_NAV_RESPONSE)?.let {
            enableCharacteristicSubscription(gatt, it, preferIndication = false)
        }
        val rcmService = gatt.getService(BccuProtocol.RCM_SERVICE)
        rcmService?.getCharacteristic(BccuProtocol.RCM_REMOTE_CONTROL)?.let {
            enableCharacteristicSubscription(gatt, it, preferIndication = false)
        }
        val baseService = gatt.getService(BccuProtocol.BASE_SERVICE)
        baseService?.getCharacteristic(BccuProtocol.BASE_VIN)?.let {
            enableCharacteristicSubscription(gatt, it, preferIndication = false)
        }
    }

    internal fun canSubscribeCharacteristic(uuid: UUID, properties: Int, hasCccd: Boolean): Boolean {
        val supportsIndicate = (properties and BluetoothGattCharacteristic.PROPERTY_INDICATE) != 0
        val supportsNotify = (properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY) != 0
        if (!supportsIndicate && !supportsNotify) return false
        if (!hasCccd) return false
        return synchronized(subscribedCharacteristicUuids) {
            !subscribedCharacteristicUuids.contains(uuid)
        }
    }

    private fun enableCharacteristicSubscription(
        gatt: BluetoothGatt?,
        characteristic: BluetoothGattCharacteristic,
        preferIndication: Boolean = false
    ): Boolean {
        val props = characteristic.properties
        val supportsIndicate = (props and BluetoothGattCharacteristic.PROPERTY_INDICATE) != 0
        val supportsNotify = (props and BluetoothGattCharacteristic.PROPERTY_NOTIFY) != 0

        if (!supportsIndicate && !supportsNotify) {
            Log.d(TAG, "Skipping subscription for ${characteristic.uuid}: neither NOTIFY nor INDICATE supported (props=0x${Integer.toHexString(props)})")
            return false
        }

        synchronized(subscribedCharacteristicUuids) {
            if (subscribedCharacteristicUuids.contains(characteristic.uuid)) {
                Log.d(TAG, "Skipping duplicate subscription for ${characteristic.uuid}")
                return false
            }
            subscribedCharacteristicUuids.add(characteristic.uuid)
        }

        val descriptor = characteristic.getDescriptor(BccuProtocol.CCCD)
        if (descriptor == null) {
            Log.w(TAG, "CCCD descriptor null for ${characteristic.uuid}; skipping subscription")
            synchronized(subscribedCharacteristicUuids) { subscribedCharacteristicUuids.remove(characteristic.uuid) }
            return false
        }

        gatt?.setCharacteristicNotification(characteristic, true)
        val cccdValue = when {
            preferIndication && supportsIndicate -> BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
            supportsNotify -> BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
            else -> BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
        }
        @Suppress("DEPRECATION")
        descriptor.value = cccdValue
        queueDescriptorWrite(descriptor)
        return true
    }

    fun cleanBikeId(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim()
        val stripped = if (trimmed.startsWith("BIKE_", ignoreCase = true)) {
            trimmed.substring(5).trim()
        } else {
            trimmed
        }
        if (stripped.isBlank() || stripped.equals("unregistered", ignoreCase = true)) {
            return null
        }
        return stripped
    }

    fun persistSessionKeys(bikeId: String?, keys: List<ByteArray>): Boolean {
        if (keys.size != 16 || keys.any { it.size != 16 }) {
            Log.e(TAG, "persistSessionKeys: REJECTED. Invalid key material (count=${keys.size}). Expected 16 keys of 16 bytes each.")
            return false
        }
        val effectiveBikeId = cleanBikeId(bikeId)
            ?: cleanBikeId(currentBikeId)
            ?: cleanBikeId(prefs?.getString(PREF_ACTIVE_BIKE_ID, null))

        if (effectiveBikeId.isNullOrBlank()) {
            Log.e(TAG, "persistSessionKeys: REJECTED. Missing valid BikeProfile.id. Keys will NOT be persisted without an explicitly selected BikeProfile.")
            return false
        }

        // Strict isolation: session_keys_BIKE_<bikeId> is the ONLY allowed destination
        val target = "BIKE_$effectiveBikeId"
        val hexList = keys.joinToString(",") { BccuCrypto.hex(it).replace(" ", "") }
        val editor = prefs?.edit() ?: run {
            Log.e(TAG, "persistSessionKeys: REJECTED. SharedPreferences unavailable for $target.")
            return false
        }
        editor.putString(PREF_KEY_PREFIX + target, hexList)
        currentDeviceAddress?.let { addr ->
            editor.putString(PREF_BIKE_IDENTITY_MAP_PREFIX + effectiveBikeId, addr)
        }
        editor.putString(PREF_STABLE_IDENTITY, target)
        // Purge deprecated global LAST_KNOWN fallback to enforce strict per-bike key isolation
        editor.remove(PREF_KEY_PREFIX + "LAST_KNOWN")
        val committed = editor.commit()
        if (!committed) {
            Log.e(TAG, "persistSessionKeys: Failed to commit session keys synchronously for $target.")
            return false
        }
        Log.i(TAG, "Persisted ${keys.size} session keys synchronously for motorcycle identity: $target")
        return true
    }

    fun loadPersistedSessionKeys(bikeId: String? = null): List<ByteArray>? {
        val effectiveBikeId = cleanBikeId(bikeId)
            ?: cleanBikeId(currentBikeId)
            ?: cleanBikeId(prefs?.getString(PREF_ACTIVE_BIKE_ID, null))

        if (effectiveBikeId.isNullOrBlank()) {
            Log.w(TAG, "loadPersistedSessionKeys: No valid BikeProfile selected. Aborting key lookup.")
            return null
        }

        // 1. Direct lookup for this specific bike profile (Target: session_keys_BIKE_<bikeId>)
        val target = "BIKE_$effectiveBikeId"
        val raw = prefs?.getString(PREF_KEY_PREFIX + target, null)
        if (raw != null) {
            val list = parseSessionKeysHex(raw)
            if (list != null && list.size == 16) {
                Log.d(TAG, "Successfully loaded 16 session keys for motorcycle identity: $target")
                return list
            }
        }

        // 2. Safe legacy migration: strictly verify ownership before migrating legacy keys
        // Check 2a: Explicit address mapping saved specifically for this bike
        val mappedAddr = prefs?.getString(PREF_BIKE_IDENTITY_MAP_PREFIX + effectiveBikeId, null)
        if (!mappedAddr.isNullOrBlank()) {
            val legacyRaw = prefs?.getString(PREF_KEY_PREFIX + mappedAddr.uppercase().trim(), null)
            if (legacyRaw != null) {
                val list = parseSessionKeysHex(legacyRaw)
                if (list != null && list.size == 16) {
                    Log.i(TAG, "Migrating verified legacy session keys from mapped address $mappedAddr to $target")
                    persistSessionKeys(effectiveBikeId, list)
                    return list
                }
            }
        }

        // Check 2b removed: Device name matching is forbidden as names do not establish cryptographic ownership.
        Log.w(TAG, "No session keys found for bike '$effectiveBikeId'. No cross-bike fallback allowed.")
        return null
    }

    private fun parseSessionKeysHex(raw: String): List<ByteArray>? {
        val list = raw.split(",").mapNotNull { hexStr ->
            if (hexStr.length == 32) {
                ByteArray(16) { i ->
                    hexStr.substring(i * 2, i * 2 + 2).toInt(16).toByte()
                }
            } else null
        }
        return if (list.size == 16) list else null
    }

    fun parseTurnIcon(instruction: String): BccuProtocol.TurnIcon {
        val t = instruction.lowercase().trim()

        // 1. Explicit destination arrival
        if (Regex("""\b(arrived|you\s+have\s+arrived|destination\s+reached|reached\s+your\s+destination|destination\s+is\s+on\s+the)\b""").containsMatchIn(t) || t == "arrive") {
            return BccuProtocol.TurnIcon.END
        }
        // 2. U-turns
        if (Regex("""\b(u-?turn|make a u)\b""").containsMatchIn(t) || t.contains("uturn")) {
            return if (Regex("""\b(left|to the left|counter-?clockwise)\b""").containsMatchIn(t) || t.contains("uturnleft")) {
                BccuProtocol.TurnIcon.UTURN_LEFT
            } else {
                BccuProtocol.TurnIcon.UTURN_RIGHT // Default to UTURN_RIGHT for Indian riding context (drive on left / RHD)
            }
        }
        // 3. Roundabouts & numbered exits
        if (Regex("""\b(roundabout|rotary|traffic circle)\b""").containsMatchIn(t) ||
            Regex("""\btake\s+(?:the\s+)?\d+(?:st|nd|rd|th)\s+exit\b""").containsMatchIn(t)) {
            return if (Regex("""\bleft\b""").containsMatchIn(t)) BccuProtocol.TurnIcon.RAB_SECT_2_LH else BccuProtocol.TurnIcon.RAB_SECT_2_RH
        }
        // 4. Sharp / Hard turns
        if (Regex("""\b(sharp|hard)\s+(?:turn\s+)?left\b""").containsMatchIn(t) || t == "sharpleft" || t == "heavyleft") {
            return BccuProtocol.TurnIcon.HEAVY_LEFT
        }
        if (Regex("""\b(sharp|hard)\s+(?:turn\s+)?right\b""").containsMatchIn(t) || t == "sharpright" || t == "heavyright") {
            return BccuProtocol.TurnIcon.HEAVY_RIGHT
        }
        // 5. Keep Left / Keep Right / Use lane
        if (Regex("""\b(keep|stay|use(?:\s+the)?)\s+left(?:\s+lane)?\b""").containsMatchIn(t) || t == "keepleft") {
            return BccuProtocol.TurnIcon.KEEP_LEFT
        }
        if (Regex("""\b(keep|stay|use(?:\s+the)?)\s+right(?:\s+lane)?\b""").containsMatchIn(t) || t == "keepright") {
            return BccuProtocol.TurnIcon.KEEP_RIGHT
        }
        // 6. Slight / soft / bear / fork turns
        if (Regex("""\b(slight(?:ly)?|soft|bear|fork)\s+(?:to\s+the\s+)?left\b""").containsMatchIn(t) || t == "slightleft" || t == "lightleft") {
            return BccuProtocol.TurnIcon.LIGHT_LEFT
        }
        if (Regex("""\b(slight(?:ly)?|soft|bear|fork)\s+(?:to\s+the\s+)?right\b""").containsMatchIn(t) || t == "slightright" || t == "lightright") {
            return BccuProtocol.TurnIcon.LIGHT_RIGHT
        }
        // 7. Direct turns & explicit left/right exits/merges
        if (Regex("""\b(turn\s+left|exit\s+left|ramp\s+left|left\s+onto|merge\s+(?:to\s+the\s+)?left)\b""").containsMatchIn(t) || t == "left" || t == "turnleft") {
            return BccuProtocol.TurnIcon.QUITE_LEFT
        }
        if (Regex("""\b(turn\s+right|exit\s+right|ramp\s+right|right\s+onto|merge\s+(?:to\s+the\s+)?right)\b""").containsMatchIn(t) || t == "right" || t == "turnright") {
            return BccuProtocol.TurnIcon.QUITE_RIGHT
        }
        // 8. Straight / Continue maneuvers (checked before bare left/right to avoid street-name false positives)
        if (Regex("""\b(straight|continue|head\s+straight|head\s+on|proceed|towards?|head\s+towards?|head\s+(?:north|south|east|west|northeast|northwest|southeast|southwest)|merge\s+onto|take\s+(?:the\s+)?exit)\b""").containsMatchIn(t) ||
            t.startsWith("towards") || t.startsWith("toward") || t == "straight" || t == "continue") {
            return BccuProtocol.TurnIcon.GO_STRAIGHT
        }
        // 9. General direction words with strict word boundaries
        if (Regex("""\bleft\b""").containsMatchIn(t) && !Regex("""\bright\b""").containsMatchIn(t)) {
            return BccuProtocol.TurnIcon.QUITE_LEFT
        }
        if (Regex("""\bright\b""").containsMatchIn(t) && !Regex("""\bleft\b""").containsMatchIn(t)) {
            return BccuProtocol.TurnIcon.QUITE_RIGHT
        }
        // 10. Unknown / Unrecognized maneuver: safe fallback without incorrectly showing a straight arrow
        return BccuProtocol.TurnIcon.UNKNOWN
    }
}

