import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import '../models/map_place.dart';
import '../models/navigation_data.dart';
import '../services/auth_service.dart';
import '../services/bluetooth_service.dart';
import '../services/navigation_service.dart';
import '../services/ride_tracking_service.dart';
import '../services/telemetry_service.dart';
import '../services/routing_service.dart';
import '../services/voice_assistant_service.dart';
import '../services/diagnostic_service.dart';
import '../services/maintenance_notification_service.dart';
import '../services/places_service.dart';
import '../theme/ktm_theme.dart';

enum KtmSetupState {
  notConfigured,
  permissionsRequired,
  registrationPending,
  connecting,
  authenticating,
  connected,
  reconnecting,
  disconnected,
  error,
}

enum LocationQuality {
  accurate,      // High precision GPS fix (accuracy <= 35m)
  approximate,   // Moderate precision (accuracy 35m - 150m)
  poor,          // Low precision (> 150m, cellular/rough network fix)
  stale,         // Stale fix older than threshold (> 180s)
  unavailable,   // No fix received yet
}

enum BackupImportMode {
  merge,
  overwrite,
}

class AppStateProvider extends ChangeNotifier {
  final KtmBluetoothManager bluetoothService;
  final NavigationService navigationService;
  final VoiceAssistantService voiceAssistant;
  final bool enableNativeGps;

  static List<BikeProfile> _getDefaultTestBikes() => [
    BikeProfile(
      id: 'bike-1',
      model: 'KTM Duke 160',
      year: '2025',
      nickname: 'The Orange Beast',
      odometer: 14280,
      fuelLevel: 78,
      batteryVoltage: 12.8,
      tftStatus: 'TFT Protocol Unverified (Smartphone HUD Mode)',
      tftVerified: false,
      deviceName: 'KTM_DUKE_160_BT',
    ),
    BikeProfile(
      id: 'bike-2',
      model: 'KTM 390 Duke',
      year: '2024',
      nickname: 'Track Weapon',
      odometer: 6420,
      fuelLevel: 45,
      batteryVoltage: 12.6,
      tftStatus: 'KTM MY RIDE (Proprietary Protocol)',
      tftVerified: false,
      deviceName: 'KTM_MY_RIDE_94A2',
    ),
    BikeProfile(
      id: 'bike-3',
      model: 'KTM 250 Adventure',
      year: '2024',
      nickname: 'Trail Blazer',
      odometer: 21500,
      fuelLevel: 90,
      batteryVoltage: 12.7,
      tftStatus: 'LCD / Unverified TFT Guidance',
      tftVerified: false,
      deviceName: 'KTM_ADV_BLE_33D1',
    ),
  ];

  // Bikes & Garage (Fully persistent across app launches)
  List<BikeProfile> _bikes = [];

  late BikeProfile _activeBike;
  bool _activeBikeSetInMemory = false;

  // Appearance & Theme State (Fully dynamic & persistent)
  Color _accentColor = KtmTheme.orange;
  ThemeMode _displayMode = ThemeMode.dark;

  // App Preferences
  String _speedUnit = 'km/h';
  String _distanceUnit = 'km';
  String _tempUnit = '°C';
  bool _soundAlertsEnabled = true;
  bool _hapticsEnabled = true;

  // Ride Preferences
  bool _autoRideRecording = true;
  double _minSpeedThresholdKmh = 10.0;
  int _autoStopDelayMinutes = 5;

  // Rider Profile
  String _riderName = '';
  bool _riderNameSetInMemory = false;
  String _riderPhone = '';

  // Costs Preferences
  String _currencySymbol = '₹';
  int _reminderThresholdKm = 500;

  // Map Feature Interest State (Persistent)
  bool _isMapInterestRegistered = false;
  int _mapInterestedRidersCount = 0;

  // Active Map Navigation Session for Automatic Ride Recording
  bool _isMapNavigationActive = false;
  String _activeDestination = '';

  // Permission Health Status
  Map<String, bool> _permissionHealth = {
    'bluetooth': false,
    'location': false,
    'background_location': false,
    'notification_access': false,
    'notification_permission': false,
    'nearby_devices': false,
  };

  // Pending selected place requested from external screens (e.g. SavedPlacesScreen)
  MapPlace? _pendingNavigationPlace;
  MapPlace? get pendingNavigationPlace => _pendingNavigationPlace;
  void setPendingNavigationPlace(MapPlace? place) {
    _pendingNavigationPlace = place;
    notifyListeners();
  }

  // Requested shell tab index navigation (e.g. 1 for Navigation Screen)
  int? _requestedNavigationTabIndex;
  int? get requestedNavigationTabIndex => _requestedNavigationTabIndex;
  void requestTabNavigation(int index) {
    _requestedNavigationTabIndex = index;
    notifyListeners();
  }
  void clearRequestedTabNavigation() {
    _requestedNavigationTabIndex = null;
  }

  // Service Reminders (Configurable Intervals with Full Motorcycle Task Support)
  // In-App Notification Center
  List<AppNotification> _notifications = [];

  List<ServiceReminder> _serviceReminders = [];

  // Ride History State (Pure real data, no hardcoded sample values in production)
  final RideTrackingService rideTrackingService = RideTrackingService();
  List<RideRecord> _savedRides = [];
  static const EventChannel _gpsEventChannel = EventChannel('com.readytonavigate.app/gps_events');
  static const MethodChannel _navMethodChannel = MethodChannel('com.readytonavigate.app/navigation');
  StreamSubscription? _gpsSubscription;
  double? _currentLatitude;
  double? _currentLongitude;
  double? _currentAccuracyMeters;
  DateTime? _lastLocationTime;
  LocationQuality _locationQuality = LocationQuality.unavailable;
  String? _locationProvider;

  // Fuel & Expenses & Maintenance State (Pure real data, no hardcoded sample values in production)
  List<FuelEntry> _fuelEntries = [];
  List<ExpenseEntry> _expenseEntries = [];
  List<MaintenanceEntry> _maintenanceEntries = [];
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  // Emergency SOS
  bool _isSosActive = false;
  int _sosCountdown = 10;
  Timer? _sosTimer;

  // Persistent Setup Completion State
  bool _isSetupCompleted = false;
  bool get isSetupCompleted => _isSetupCompleted;

  // AI Voice Assistant Tracking
  bool _prevBtConnected = false;
  String _prevNavInstruction = '';

  // TFT Welcome Message Session State
  static const String tftShowRiderNameKey = 'ktm_tft_show_rider_name';
  bool _hasSentWelcomeThisSession = false;
  bool get hasSentWelcomeThisSession => _hasSentWelcomeThisSession;
  bool _showTftRiderName = true;
  bool get showTftRiderName => _showTftRiderName;
  bool _isPreferencesLoaded = false;
  bool get isPreferencesLoaded => _isPreferencesLoaded;
  Completer<void>? _prefsLoadedCompleter;
  bool _isBikesLoaded = false;
  bool get isBikesLoaded => _isBikesLoaded;
  Completer<void>? _bikesLoadedCompleter;
  bool _autoConnectInFlight = false;

  @visibleForTesting
  Future<void> get prefsLoadedForTesting => _prefsLoadedCompleter?.future ?? Future<void>.value();

  @visibleForTesting
  Future<void> get bikesLoadedForTesting => _bikesLoadedCompleter?.future ?? Future<void>.value();

  @visibleForTesting
  void setWelcomeSentForTesting(bool value) {
    _hasSentWelcomeThisSession = value;
  }

  /// Sends personalized welcome message to motorcycle TFT (AVRCP + BCCU BLE)
  Future<void> sendTftWelcomeMessage({bool force = false}) async {
    if (isNavigationSessionActive) return;
    if (!force && _hasSentWelcomeThisSession) return;
    _hasSentWelcomeThisSession = true;

    if (!_isPreferencesLoaded && _prefsLoadedCompleter != null) {
      await _prefsLoadedCompleter!.future;
    }

    if (isNavigationSessionActive) {
      _hasSentWelcomeThisSession = false;
      return;
    }

    final name = riderDisplayName;
    unawaited(navigationService.sendTftWelcomeMessage(name, showRiderName: _showTftRiderName));
  }

  Future<void> toggleTftShowRiderName() => setTftShowRiderName(!_showTftRiderName);

  Future<void> setTftShowRiderName(bool show) async {
    _showTftRiderName = show;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(tftShowRiderNameKey, show);
    } catch (e) {
      debugPrint('Error persisting $tftShowRiderNameKey: $e');
    }
    await navigationService.setTftWelcomeVisibility(show, riderDisplayName);
  }

  // Active Map Route Steps & Turn-by-Turn Guidance Engine
  RouteInfo? _activeRoute;
  List<RouteStep> _activeRouteSteps = [];
  int _currentStepIndex = 0;

  RouteInfo? get activeRoute => _activeRoute;
  List<RouteStep> get activeRouteSteps => _activeRouteSteps;
  int get currentStepIndex => _currentStepIndex;
  RouteStep? get currentRouteStep =>
      (_activeRouteSteps.isNotEmpty && _currentStepIndex < _activeRouteSteps.length)
          ? _activeRouteSteps[_currentStepIndex]
          : null;

  static const String _legacyOwnerUidKey = 'ktm_legacy_owner_uid_v1';
  static const List<String> _userOwnedKeys = [
    'ktm_rider_name',
    'ktm_rider_phone',
    'ktm_setup_completed',
    'ktm_garage_bikes_v1',
    'ktm_active_bike_id_v1',
    'ktm_fuel_entries_v2',
    'ktm_expense_entries_v2',
    'ktm_maintenance_entries_v1',
    'ktm_service_reminders_v2',
    'ktm_saved_rides_v1',
    'ktm_app_notifications_v1',
    'ktm_map_interest_registered',
    'ktm_map_interest_count',
  ];

  String? _activeAuthUid;
  bool _hasSeenAuthUser = false;
  bool _didSwitchAccount = false;
  Future<void>? _migrationFuture;
  String? _migrationUid;

  AppStateProvider({
    KtmBluetoothManager? btService,
    NavigationService? navService,
    VoiceAssistantService? voiceService,
    this.enableNativeGps = true,
  })  : bluetoothService = btService ?? KtmBluetoothManager(),
        navigationService = navService ?? NavigationService(),
        voiceAssistant = voiceService ?? VoiceAssistantService() {
    final initialUid = AuthService.instance.currentUser?.uid.trim();
    if (initialUid != null && initialUid.isNotEmpty) {
      _activeAuthUid = initialUid;
      _hasSeenAuthUser = true;
    }

    if (_isTestHarness) {
      _bikes = _getDefaultTestBikes();
      _activeBike = _bikes.first;
    } else {
      _bikes = [];
      _activeBike = BikeProfile.empty();
    }
    _prefsLoadedCompleter = Completer<void>();
    _bikesLoadedCompleter = Completer<void>();

    AuthService.instance.addListener(_onAuthServiceChanged);
    bluetoothService.addListener(_onServiceChanged);
    navigationService.addListener(_onServiceChanged);
    voiceAssistant.addListener(notifyListeners);

    rideTrackingService.addListener(_onRideTrackerChanged);
    rideTrackingService.onRideAutoStarted = _onRideAutoStarted;
    rideTrackingService.onRideAutoStopped = _onRideAutoStopped;

    _loadPersistedSetupState();
    _loadPersistedBikes();
    _loadPersistedThemeAndPreferences();
    _loadPersistedFuelAndExpenses();
    _loadPersistedRides();
    _loadPersistedNotifications();
    refreshPermissionHealth();
    if (enableNativeGps) {
      _initGpsStream();
    }

    // Initial check for known/bonded bike auto-connect
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAutoConnect();
    });
  }

  bool get _isTestHarness => WidgetsBinding.instance.runtimeType.toString().contains('TestWidgetsFlutterBinding');

  String _userKey(String baseKey, [String? uidOverride]) {
    final uid = (uidOverride ?? _activeAuthUid)?.trim();
    if (uid != null && uid.isNotEmpty) {
      return 'u_${uid}_$baseKey';
    }
    return baseKey;
  }

  Future<bool> _ensureAuthScopeReady(SharedPreferences prefs) async {
    final uid = _activeAuthUid;
    if (uid != null && uid.isNotEmpty) {
      _hasSeenAuthUser = true;
      if (_migrationUid != uid || _migrationFuture == null) {
        _migrationUid = uid;
        _migrationFuture = _migrateLegacyUserKeysIfNeeded(prefs, uid);
      }
      await _migrationFuture;
      return true;
    }
    if (_hasSeenAuthUser || prefs.containsKey(_legacyOwnerUidKey)) {
      return false;
    }
    return true;
  }

  Future<void> _migrateLegacyUserKeysIfNeeded(
    SharedPreferences prefs,
    String uid,
  ) async {
    final existingOwner = prefs.getString(_legacyOwnerUidKey);
    if (existingOwner != null && existingOwner.isNotEmpty) {
      return;
    }

    for (final baseKey in _userOwnedKeys) {
      final scopedKey = _userKey(baseKey, uid);
      if (!prefs.containsKey(scopedKey) && prefs.containsKey(baseKey)) {
        final rawVal = prefs.get(baseKey);
        if (rawVal is String) {
          await prefs.setString(scopedKey, rawVal);
        } else if (rawVal is bool) {
          await prefs.setBool(scopedKey, rawVal);
        } else if (rawVal is int) {
          await prefs.setInt(scopedKey, rawVal);
        } else if (rawVal is double) {
          await prefs.setDouble(scopedKey, rawVal);
        } else if (rawVal is List<String>) {
          await prefs.setStringList(scopedKey, rawVal);
        }
      }
    }

    await prefs.setString(_legacyOwnerUidKey, uid);
    for (final baseKey in _userOwnedKeys) {
      if (baseKey == 'ktm_rider_name') continue;
      if (prefs.containsKey(baseKey)) {
        await prefs.remove(baseKey);
      }
    }
  }

  void _onAuthServiceChanged() {
    if (_isDisposed) return;
    final nextRaw = AuthService.instance.currentUser?.uid.trim();
    final nextUid = (nextRaw != null && nextRaw.isNotEmpty) ? nextRaw : null;
    if (nextUid == _activeAuthUid) return;

    _activeAuthUid = nextUid;
    if (nextUid != null) {
      _hasSeenAuthUser = true;
    }
    _didSwitchAccount = true;
    _migrationFuture = null;
    _migrationUid = null;
    unawaited(_switchAccountState(nextUid));
  }

  void _resetInMemoryUserState() {
    _riderName = '';
    _riderPhone = '';
    _isSetupCompleted = false;
    _bikes = [];
    _activeBike = BikeProfile.empty();
    _fuelEntries = [];
    _expenseEntries = [];
    _maintenanceEntries = [];
    _serviceReminders = [];
    _savedRides = [];
    _notifications = [];
    _isMapInterestRegistered = false;
    _mapInterestedRidersCount = 0;
  }

  Future<void> _switchAccountState(String? uid) async {
    if (_isDisposed) return;
    if (isNavigationSessionActive) {
      await stopNavigationSession();
    }
    if (rideTrackingService.isRecording) {
      rideTrackingService.cancelRecording();
    }

    _resetInMemoryUserState();
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid == null) {
        await prefs.remove('ktm_rider_name');
        unawaited(_syncActiveBikeToNative('unregistered'));
        return;
      }

      await _ensureAuthScopeReady(prefs);
      await Future.wait([
        _loadPersistedSetupState(),
        _loadPersistedBikes(),
        _loadPersistedThemeAndPreferences(),
        _loadPersistedFuelAndExpenses(),
        _loadPersistedRides(),
        _loadPersistedNotifications(),
      ]);
    } catch (e) {
      debugPrint('AppStateProvider: account switch sync notice: $e');
    }
  }

  Future<void> _loadPersistedBikes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final canAccess = await _ensureAuthScopeReady(prefs);
      if (!canAccess) {
        _bikes = [];
        _activeBike = BikeProfile.empty();
        await _syncActiveBikeToNative('unregistered');
        _isBikesLoaded = true;
        if (_bikesLoadedCompleter != null && !_bikesLoadedCompleter!.isCompleted) {
          _bikesLoadedCompleter!.complete();
        }
        notifyListeners();
        return;
      }
      final bikesJson = prefs.getString(_userKey('ktm_garage_bikes_v1'));
      if (bikesJson != null) {
        final decoded = jsonDecode(bikesJson) as List<dynamic>;
        _bikes = decoded.map((item) => BikeProfile.fromJson(item as Map<String, dynamic>)).toList();
      } else {
        // Fresh install: If running in initial automated test constructor, keep test fixture;
        // On real devices or after account switching, start with empty garage.
        if (!_isTestHarness || _didSwitchAccount) {
          _bikes = [];
        }
      }
      if (!_activeBikeSetInMemory) {
        final activeId = prefs.getString(_userKey('ktm_active_bike_id_v1'));
        if (activeId != null && activeId.isNotEmpty && _bikes.isNotEmpty) {
          final found = _bikes.firstWhere((b) => b.id == activeId, orElse: () => _bikes.first);
          _activeBike = found;
        } else if (_bikes.isNotEmpty) {
          _activeBike = _bikes.first;
        } else {
          _activeBike = BikeProfile.empty();
        }
      }
      _activeBikeSetInMemory = false;
      await _syncActiveBikeToNative(_activeBike.id);
      await navigationService.queryBccuState();
      _isBikesLoaded = true;
      if (_bikesLoadedCompleter != null && !_bikesLoadedCompleter!.isCompleted) {
        _bikesLoadedCompleter!.complete();
      }
      notifyListeners();
      _checkAutoConnect();
    } catch (e) {
      debugPrint('Error loading persisted bikes: $e');
      if (_bikesLoadedCompleter != null && !_bikesLoadedCompleter!.isCompleted) {
        _bikesLoadedCompleter!.complete();
      }
    }
  }

  Future<void> _saveBikes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_bikes.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_garage_bikes_v1'), data);
      if (_bikes.isNotEmpty) {
        await prefs.setString(_userKey('ktm_active_bike_id_v1'), _activeBike.id);
      } else {
        await prefs.remove(_userKey('ktm_active_bike_id_v1'));
      }
    } catch (e) {
      debugPrint('Error saving bikes: $e');
    }
  }

  Future<void> _loadPersistedThemeAndPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hex = prefs.getString('ktm_accent_color_hex');
      if (hex != null && hex.isNotEmpty) {
        _accentColor = KtmTheme.hexToColor(hex);
        KtmTheme.orange = _accentColor;
      }
      final modeStr = prefs.getString('ktm_display_mode');
      if (modeStr == 'system') {
        _displayMode = ThemeMode.system;
      } else {
        _displayMode = ThemeMode.dark;
      }

      final speed = prefs.getString('ktm_speed_unit');
      if (speed != null && speed.isNotEmpty) _speedUnit = speed;

      final dist = prefs.getString('ktm_distance_unit');
      if (dist != null && dist.isNotEmpty) _distanceUnit = dist;

      final temp = prefs.getString('ktm_temp_unit');
      if (temp != null && temp.isNotEmpty) _tempUnit = temp;

      final sound = prefs.getBool('ktm_sound_alerts');
      if (sound != null) _soundAlertsEnabled = sound;

      final haptics = prefs.getBool('ktm_haptics_enabled');
      if (haptics != null) _hapticsEnabled = haptics;

      final auto = prefs.getBool('ktm_auto_ride_recording');
      if (auto != null) _autoRideRecording = auto;

      final minSpd = prefs.getDouble('ktm_min_speed_threshold');
      if (minSpd != null) _minSpeedThresholdKmh = minSpd;

      final autoStop = prefs.getInt('ktm_auto_stop_delay_minutes');
      if (autoStop != null) _autoStopDelayMinutes = autoStop;

      final curr = prefs.getString('ktm_currency_symbol');
      if (curr != null && curr.isNotEmpty) _currencySymbol = curr;

      final remThresh = prefs.getInt('ktm_reminder_threshold_km');
      if (remThresh != null && remThresh > 0) _reminderThresholdKm = remThresh;

      final canAccessUser = await _ensureAuthScopeReady(prefs);
      if (canAccessUser) {
        final rName = prefs.getString(_userKey('ktm_rider_name'));
        if (!_riderNameSetInMemory || rName != null) {
          _riderName = rName ?? '';
        }
        _riderNameSetInMemory = false;
        if (_activeAuthUid != null) {
          if (_riderName.isNotEmpty) {
            await prefs.setString('ktm_rider_name', _riderName);
          } else {
            await prefs.remove('ktm_rider_name');
          }
        }
        final rPhone = prefs.getString(_userKey('ktm_rider_phone'));
        _riderPhone = rPhone ?? '';

        final mapInt = prefs.getBool(_userKey('ktm_map_interest_registered'));
        _isMapInterestRegistered = mapInt ?? false;

        final mapCount = prefs.getInt(_userKey('ktm_map_interest_count'));
        _mapInterestedRidersCount = mapCount ?? 0;
      }

      final showTftName = prefs.getBool(tftShowRiderNameKey);
      if (showTftName != null) _showTftRiderName = showTftName;

      // If motorcycle was already connected before preferences finished loading,
      // greet the rider with their genuine loaded profile name
      if (isBtConnected && !_hasSentWelcomeThisSession) {
        voiceAssistant.announceWelcome(riderDisplayName);
        sendTftWelcomeMessage();
      }

      notifyListeners();
    } catch (e) {
      debugPrint('Error loading theme and preferences: $e');
    } finally {
      _isPreferencesLoaded = true;
      if (_prefsLoadedCompleter != null && !_prefsLoadedCompleter!.isCompleted) {
        _prefsLoadedCompleter!.complete();
      }
      notifyListeners();
    }
  }

  Future<void> _loadPersistedSetupState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final saved = prefs.getBool(_userKey('ktm_setup_completed')) ?? false;
      if (saved != _isSetupCompleted) {
        _isSetupCompleted = saved;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Persisted setup state fallback: $e');
    }
  }

  void _checkAutoConnect() {
    if (_isDisposed) return;

    // 0. Startup Restoration Guard: Never evaluate auto-connect before persisted bikes & native sync complete
    if (!_isBikesLoaded) {
      return;
    }

    // 1. Registration Guard: Never attempt Bluetooth connection without a verified, registered bike
    if (!hasRegisteredBike || _activeBike.id.trim().isEmpty || _activeBike.id == 'unregistered') {
      return;
    }

    // 2. Native Sync Guard: Never auto-connect if native active-bike synchronization failed or disagrees
    if (!navigationService.lastBikeSyncSucceeded || navigationService.bikeId != _activeBike.id) {
      return;
    }

    // 2b. Explicit STOP Guard: Never auto-connect when user explicitly stopped BLE
    if (navigationService.explicitDisconnect) {
      return;
    }

    // 3. Contextual: Do not attempt auto-connect on startup if Bluetooth permissions are not granted
    if (!bluetoothService.permissionsGranted) {
      return;
    }

    // 4. If native BCCU is already connected, connecting, or discovering services, reflect it
    if (navigationService.bccuState != 'DISCONNECTED' && navigationService.bccuState != 'NOT_CONFIGURED') {
      if (navigationService.connectedDeviceName != null && navigationService.connectedDeviceName!.isNotEmpty) {
        _activeBike = _activeBike.copyWith(deviceName: navigationService.connectedDeviceName);
      }
      notifyListeners();
      return;
    }

    // 5. Duplicate-Connect Guard: Prevent overlapping startup/auto-connect attempts
    if (_autoConnectInFlight) {
      return;
    }

    // 6. If native has not started an auto-connection and a paired KTM bike exists, trigger single authoritative auto-connect
    final ktm = ktmBondedDevice;
    if (ktm != null &&
        (navigationService.bccuState == 'DISCONNECTED' ||
            navigationService.bccuState == 'NOT_CONFIGURED')) {
      _autoConnectInFlight = true;
      navigationService.connectBccu(ktm.address, ktm.name, _activeBike.id, true).whenComplete(() {
        _autoConnectInFlight = false;
      });
    }
  }

  @visibleForTesting
  void checkAutoConnectForTesting() => _checkAutoConnect();

  /// Synchronizes BCCU BLE state when app returns to foreground without disrupting an active session.
  Future<void> syncBccuOnResume() async {
    if (_isDisposed) return;
    await navigationService.queryBccuState();
    if ((navigationService.bccuState == 'DISCONNECTED' ||
            navigationService.bccuState == 'NOT_CONFIGURED') &&
        !navigationService.explicitDisconnect) {
      _checkAutoConnect();
    }
  }

  void _onServiceChanged() {
    // Note: During live navigation, KtmNavListenerService directly transmits to
    // KtmBccuBleManager on native Android with zero latency and zero queue contention.
    // It also directly updates KtmMediaSessionManager on native Android.
    // We notify listeners so Flutter UI renders live turn and destination details synchronously.
    rideTrackingService.setBleConnectionState(isBtConnected);

    // Trigger pending startup auto-connect once BluetoothService finishes initializing
    // (permissions & bonded devices) after persisted bikes are loaded.
    if (_isBikesLoaded &&
        !isBtConnected &&
        !_autoConnectInFlight &&
        (navigationService.bccuState == 'DISCONNECTED' ||
            navigationService.bccuState == 'NOT_CONFIGURED') &&
        !navigationService.explicitDisconnect &&
        bluetoothService.permissionsGranted &&
        ktmBondedDevice != null) {
      _checkAutoConnect();
    }

    // Automatic Ride Recording: Check if both Navigation & Bluetooth conditions are met
    _checkAutomaticRideRecordingTrigger();

    // Announce Bluetooth connection transitions & Send Personalized TFT Welcome
    final currentlyBtConnected = isBtConnected;
    if (!_prevBtConnected && currentlyBtConnected) {
      voiceAssistant.announceBikeConnected(_activeBike.model);
      if (_isPreferencesLoaded) {
        voiceAssistant.announceWelcome(riderDisplayName);
        if (!_hasSentWelcomeThisSession) {
          sendTftWelcomeMessage();
        }
      }
      addNotification(
        id: 'bt-conn-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Motorcycle Connected',
        message: '${_activeBike.model} connected successfully via Bluetooth.',
        category: NotificationCategory.bluetooth,
      );
    } else if (_prevBtConnected && !currentlyBtConnected) {
      // Motorcycle transitioned from connected -> disconnected: reset greeting flag for next ride
      _hasSentWelcomeThisSession = false;
    }
    _prevBtConnected = currentlyBtConnected;

    // Spoken turn-by-turn guidance via AI Voice Assistant
    final nav = navigationService.currentNavigation;
    if (nav.navigationActive) {
      final instructionKey = '${nav.turnDirection}_${nav.distanceFormatted}_${nav.roadName}';
      if (instructionKey != _prevNavInstruction && nav.turnDirection != 'unknown') {
        _prevNavInstruction = instructionKey;
        voiceAssistant.announceTurn(
          direction: nav.turnDirection,
          distance: nav.distanceFormatted ?? '',
          road: nav.roadName,
        );
      }
    } else {
      _prevNavInstruction = '';
    }

    notifyListeners();
  }

  /// Automatically starts ride recording when BOTH Navigation session and Motorcycle Bluetooth
  /// connection are active. Automatically finalizes and saves the ride when navigation ends.
  Future<void> _checkAutomaticRideRecordingTrigger() async {
    final bool navActive = isNavigationSessionActive;
    final bool btConnected = isBtConnected;

    if (navActive && btConnected) {
      // Both conditions satisfied: Start automatic ride recording
      if (!rideTrackingService.isRecording) {
        debugPrint('Auto Ride Recording: Both Navigation and Bluetooth active. Starting automatic ride recording.');
        await startNativeGpsTracking();
        final dest = _activeDestination.isNotEmpty
            ? _activeDestination
            : (navigationService.currentNavigation.rawTitle?.isNotEmpty == true
                ? navigationService.currentNavigation.rawTitle!
                : (navigationService.currentNavigation.roadName.isNotEmpty
                    ? navigationService.currentNavigation.roadName
                    : 'Navigation Route'));
        rideTrackingService.startAutomaticNavigationRide(
          bikeId: _activeBike.id,
          destination: dest,
        );
        notifyListeners();
      }
    } else if (!navActive && rideTrackingService.isRecording) {
      // Navigation session ended or cancelled: automatically finalize and save
      debugPrint('Auto Ride Recording: Navigation ended. Auto-finalizing ride.');
      await _autoFinalizeActiveRide();
    }
  }

  /// Finalizes the active automatic ride and saves to Ride History if meaningful data was collected
  Future<void> _autoFinalizeActiveRide() async {
    final dest = _activeDestination.isNotEmpty
        ? _activeDestination
        : (navigationService.currentNavigation.rawTitle?.isNotEmpty == true
            ? navigationService.currentNavigation.rawTitle!
            : (navigationService.currentNavigation.roadName.isNotEmpty
                ? navigationService.currentNavigation.roadName
                : 'Destination'));

    final ride = rideTrackingService.stopAndFinalizeRide(
      endLocationName: dest,
    );

    _activeDestination = '';
    _isMapNavigationActive = false;

    if (ride != null) {
      // Save only if meaningful ride data was collected (avoid saving 0m cancelled sessions)
      if (ride.distanceKm >= 0.05 || ride.durationSeconds >= 20) {
        await saveRideRecord(ride);
    await addNotification(
      id: 'ride-${ride.id}',
      title: 'Ride Completed',
      message: 'Recorded ${ride.distanceKm.toStringAsFixed(1)} km in ${(ride.durationSeconds / 60).round()} mins.',
      category: NotificationCategory.ride,
      actionPayload: ride.id,
    );
        debugPrint('Auto Ride Recording: Saved completed ride ${ride.id} (${ride.distanceKm} km, ${ride.durationSeconds}s)');
      } else {
        debugPrint('Auto Ride Recording: Discarded trivial ride (${ride.distanceKm} km, ${ride.durationSeconds}s)');
      }
    }

    if (!isBtConnected) {
      await stopNativeGpsTracking();
    }
    notifyListeners();
  }

  void _onRideTrackerChanged() {
    notifyListeners();
  }

  void _onRideAutoStarted(RideRecord ride) {
    debugPrint('Automatic ride recording started: ${ride.id}');
    notifyListeners();
  }

  Future<void> _onRideAutoStopped(RideRecord ride) async {
    debugPrint('Automatic ride recording auto-stopped: ${ride.id}, distance: ${ride.distanceKm} km');
    await saveRideRecord(ride);
  }

  void _initGpsStream() {
    try {
      _gpsSubscription = _gpsEventChannel.receiveBroadcastStream().listen((dynamic event) {
        if (event is Map) {
          final lat = (event['latitude'] as num?)?.toDouble() ?? 0.0;
          final lon = (event['longitude'] as num?)?.toDouble() ?? 0.0;
          final alt = (event['altitude'] as num?)?.toDouble() ?? 0.0;
          final speed = (event['speed'] as num?)?.toDouble() ?? 0.0;
          final acc = (event['accuracy'] as num?)?.toDouble() ?? 0.0;
          final timeMs = (event['timestampMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
          final provider = (event['provider'] as String?) ?? 'gps';

          _processIncomingLocation(
            lat: lat,
            lon: lon,
            alt: alt,
            speed: speed,
            accuracy: acc,
            timestampMs: timeMs,
            provider: provider,
          );
        }
      }, onError: (err) {
        debugPrint('GPS EventChannel stream error: $err');
      });
    } catch (e) {
      debugPrint('GPS stream initialization fallback: $e');
    }
  }

  void _processIncomingLocation({
    required double lat,
    required double lon,
    required double alt,
    required double speed,
    required double accuracy,
    required int timestampMs,
    required String provider,
    bool skipFreshnessCheck = false,
  }) {
    // 1. Sanity check coordinates
    if (lat == 0.0 && lon == 0.0) return;
    if (lat.isNaN || lon.isNaN) return;
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) return;

    // 2. Reject impossible future or excessively stale timestamps (> 3 minutes)
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!skipFreshnessCheck && (timestampMs > nowMs + 30000 || timestampMs < nowMs - 180000)) {
      debugPrint('Dropped stale/skewed GPS coordinate: timestamp $timestampMs vs now $nowMs');
      return;
    }

    final locTime = DateTime.fromMillisecondsSinceEpoch(timestampMs);

    // 3. Assess quality based on accuracy radius
    final LocationQuality quality;
    if (accuracy <= 35.0) {
      quality = LocationQuality.accurate;
    } else if (accuracy <= 150.0) {
      quality = LocationQuality.approximate;
    } else {
      quality = LocationQuality.poor;
    }

    // 4. If we already hold an accurate fix, do not let a poor reading (>150m) override the user coordinates
    if (_locationQuality == LocationQuality.accurate && quality == LocationQuality.poor) {
      debugPrint('Suppressed poor location fix (acc=${accuracy}m) preserving accurate fix');
      return;
    }

    // 5. Stationary micro-jitter suppression: if stationary (speed < 1.0 km/h) and movement is < 2.5m,
    // don't cause map camera jitter or route recalculations
    if (_currentLatitude != null && _currentLongitude != null) {
      final jitterDist = _calculateDistanceMeters(_currentLatitude!, _currentLongitude!, lat, lon);
      if (jitterDist < 2.5 && speed < 1.0) {
        _lastLocationTime = locTime;
        _currentAccuracyMeters = accuracy;
        _locationQuality = quality;
        _locationProvider = provider;
        return;
      }
    }

    // 6. Update position, invoke tracking, and notify UI listeners
    _currentLatitude = lat;
    _currentLongitude = lon;
    _currentAccuracyMeters = accuracy;
    _lastLocationTime = locTime;
    _locationQuality = quality;
    _locationProvider = provider;

    final sample = GpsPoint(
      latitude: lat,
      longitude: lon,
      altitude: alt,
      speedKmh: speed,
      accuracyMeters: accuracy,
      timestamp: locTime,
    );

    _onGpsLocationUpdated(lat, lon);
    rideTrackingService.processGpsSample(sample);
    notifyListeners();
  }

  Future<void> startNativeGpsTracking({bool force = false}) async {
    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.gps,
      eventType: 'GPS_TRACKING_STARTED',
      details: {'force': force},
    );
    if (!enableNativeGps) return;
    try {
      await _navMethodChannel.invokeMethod('startGpsTracking', {'force': force});
    } catch (e) {
      debugPrint('startGpsTracking fallback: $e');
      DiagnosticService.instance.logEvent(
        category: DiagnosticCategory.gps,
        eventType: 'GPS_METHOD_FALLBACK',
        severity: DiagnosticSeverity.warning,
        details: {'error': e.toString()},
      );
    }
  }

  /// Verifies if device GPS / Location Services are switched on
  Future<bool> isLocationServiceEnabled() async {
    if (kIsWeb) return true;
    if (!enableNativeGps) return true;
    try {
      final bool? enabled = await _navMethodChannel.invokeMethod<bool>('isLocationServiceEnabled');
      if (enabled != null) return enabled;
    } catch (e) {
      debugPrint('isLocationServiceEnabled error: $e');
    }
    try {
      return await Permission.location.serviceStatus.isEnabled;
    } catch (_) {
      return true;
    }
  }

  /// Triggers the native Android system prompt to enable Location without leaving the app
  Future<bool> promptEnableLocation() async {
    if (kIsWeb) return true;
    if (!enableNativeGps) return true;
    try {
      final bool? enabled = await _navMethodChannel.invokeMethod<bool>('promptEnableLocation');
      if (enabled != null) return enabled;
    } catch (e) {
      debugPrint('promptEnableLocation error: $e');
    }
    return false;
  }

  /// Requests the most up-to-date user coordinate directly from native GPS/network providers
  Future<Map<String, dynamic>?> getCurrentLocation({bool forceRefresh = false}) async {
    if (!enableNativeGps) {
      if (_currentLatitude != null && _currentLongitude != null) {
        return {
          'latitude': _currentLatitude,
          'longitude': _currentLongitude,
          'accuracy': _currentAccuracyMeters ?? 10.0,
          'provider': _locationProvider ?? 'simulated',
        };
      }
      return null;
    }
    try {
      final result = await _navMethodChannel.invokeMethod('getCurrentLocation');
      if (result != null && result is Map) {
        final map = Map<String, dynamic>.from(result);
        final lat = (map['latitude'] as num).toDouble();
        final lon = (map['longitude'] as num).toDouble();
        final acc = ((map['accuracy'] ?? 10.0) as num).toDouble();
        final provider = (map['provider'] ?? 'gps').toString();
        updateUserLocation(lat, lon, accuracy: acc, provider: provider);
        return map;
      }
    } catch (e) {
      debugPrint('getCurrentLocation error: $e');
    }
    if (_currentLatitude != null && _currentLongitude != null) {
      return {
        'latitude': _currentLatitude,
        'longitude': _currentLongitude,
        'accuracy': _currentAccuracyMeters ?? 10.0,
        'provider': _locationProvider ?? 'gps',
      };
    }
    return null;
  }

  Future<void> stopNativeGpsTracking() async {
    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.gps,
      eventType: 'GPS_TRACKING_STOPPED',
    );
    if (!enableNativeGps) return;
    try {
      await _navMethodChannel.invokeMethod('stopGpsTracking');
    } catch (e) {
      debugPrint('stopGpsTracking fallback: $e');
    }
  }

  static String getManeuverSymbol(String direction) {
    final norm = direction.toLowerCase().replaceAll(' ', '').replaceAll('_', '').replaceAll('-', '');
    switch (norm) {
      case 'straight':
      case 'continue':
        return '↑';
      case 'left':
      case 'turnleft':
        return '↰';
      case 'right':
      case 'turnright':
        return '↱';
      case 'slightleft':
      case 'lightleft':
        return '↖';
      case 'slightright':
      case 'lightright':
        return '↗';
      case 'sharpleft':
      case 'heavyleft':
        return '⮤';
      case 'sharpright':
      case 'heavyright':
        return '⮥';
      case 'keepleft':
        return '⇖';
      case 'keepright':
        return '⇗';
      case 'uturn':
      case 'uturnleft':
        return '↶';
      case 'uturnright':
        return '↷';
      case 'roundabout':
      case 'rotary':
        return '⟳';
      case 'arrive':
      case 'destination':
        return '🏁';
      default:
        // Handle unknown maneuver types safely without incorrectly displaying a straight arrow
        return '';
    }
  }

  // Comprehensive Setup & Connection State Machine
  KtmSetupState get setupState {
    if (!bluetoothService.permissionsGranted) {
      return KtmSetupState.permissionsRequired;
    }
    if (ktmBondedDevice == null &&
        (navigationService.connectedDeviceAddress == null || navigationService.connectedDeviceAddress!.isEmpty) &&
        _activeBike.deviceName.isEmpty) {
      return KtmSetupState.notConfigured;
    }

    switch (navigationService.bccuState) {
      case 'CONNECTED':
      case 'AUTHENTICATED':
        return KtmSetupState.connected;
      case 'CONNECTING':
        return KtmSetupState.connecting;
      case 'DISCOVERING_SERVICES':
      case 'AUTHENTICATING':
        return KtmSetupState.authenticating;
      case 'REGISTRATION_PENDING':
      case 'HANDSHAKE_WAITING_FOR_DASH_CONFIRMATION':
      case 'WAITING_USER':
        return KtmSetupState.registrationPending;
      case 'RECONNECTING':
        return KtmSetupState.reconnecting;
      case 'ERROR':
        return KtmSetupState.error;
      case 'NOT_CONFIGURED':
        return KtmSetupState.notConfigured;
      case 'PERMISSIONS_REQUIRED':
        return KtmSetupState.permissionsRequired;
      case 'DISCONNECTED':
      default:
        return KtmSetupState.disconnected;
    }
  }

  /// Whether the ONE Setup Container must appear on the Home Dashboard.
  /// Disappears completely once setup is completed.
  /// Reappears ONLY if a required permission (Bluetooth or Notification Access)
  /// is revoked or configuration is genuinely missing.
  /// Temporary Bluetooth adapter toggles or motorcycle disconnections do NOT
  /// cause setup to reappear or reset pairing data.
  bool get shouldShowSetupContainer {
    if (!bluetoothService.permissionsGranted) return true;
    if (!isNotificationAccessGranted) return true;
    if (!_isSetupCompleted) return true;
    return false;
  }

  Future<void> completeSetup() async {
    _isSetupCompleted = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      await prefs.setBool(_userKey('ktm_setup_completed'), true);
    } catch (e) {
      debugPrint('Error saving persistent setup state: $e');
    }
  }

  Future<void> resetSetupState() async {
    _isSetupCompleted = false;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      await prefs.remove(_userKey('ktm_setup_completed'));
    } catch (e) {
      debugPrint('Error resetting persistent setup state: $e');
    }
  }

  void setSetupCompletedForTest(bool value) {
    _isSetupCompleted = value;
    notifyListeners();
  }

  @visibleForTesting
  void setPermissionsGrantedForTesting(bool granted) {
    // ignore: invalid_use_of_visible_for_testing_member
    bluetoothService.setPermissionsGrantedForTesting(granted);
    // ignore: invalid_use_of_visible_for_testing_member
    navigationService.setNotificationAccessGrantedForTesting(granted);
    notifyListeners();
  }

  // Getters
  List<BikeProfile> get bikes => _bikes;
  BikeProfile get activeBike => _activeBike;
  bool get hasRegisteredBike => _bikes.isNotEmpty && _activeBike.id != 'unregistered';

  void clearAllBikesForNewUser() {
    _bikes = [];
    _activeBike = BikeProfile.empty();
    _isBikesLoaded = true;
    if (_bikesLoadedCompleter != null && !_bikesLoadedCompleter!.isCompleted) {
      _bikesLoadedCompleter!.complete();
    }
    unawaited(_syncActiveBikeToNative('unregistered'));
    _saveBikes();
    notifyListeners();
  }

  /// Clears only the deleted user's local profile, garage, logs, rides,
  /// notifications, diagnostics, and saved places after confirmed server-side deletion.
  /// Preserves BLE pairing, TFT configuration, other local accounts, and device-level preferences.
  Future<void> clearDeletedUserLocalData() async {
    if (isNavigationSessionActive) {
      await stopNavigationSession();
    }
    if (rideTrackingService.isRecording) {
      rideTrackingService.cancelRecording();
    }

    final deletedUid = _activeAuthUid ?? AuthService.instance.currentUser?.uid.trim();
    _resetInMemoryUserState();
    _isBikesLoaded = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final removals = <Future<bool>>[
        prefs.remove('ktm_rider_name'),
        prefs.remove('ktm_active_ride_checkpoint'),
        prefs.remove('ktm_pending_diag_report_payload'),
        prefs.remove('ktm_remote_support_tickets_v1'),
      ];

      final trimmedUid = deletedUid?.trim();
      if (trimmedUid != null && trimmedUid.isNotEmpty) {
        for (final baseKey in _userOwnedKeys) {
          removals.add(prefs.remove(_userKey(baseKey, trimmedUid)));
        }
        if (prefs.getString(_legacyOwnerUidKey) == trimmedUid) {
          removals.add(prefs.remove(_legacyOwnerUidKey));
          for (final baseKey in _userOwnedKeys) {
            removals.add(prefs.remove(baseKey));
          }
        }
      } else {
        for (final baseKey in _userOwnedKeys) {
          removals.add(prefs.remove(baseKey));
        }
      }

      for (final k in prefs.getKeys()) {
        if (k.startsWith('ktm_diag_') && k.endsWith('_logs_v1')) {
          removals.add(prefs.remove(k));
        }
      }
      await Future.wait(removals);
    } catch (e) {
      debugPrint('AppStateProvider: failed to clear deleted user preferences: $e');
    }

    await PlacesService().clearSavedPlacesOnAccountDelete(deletedUid: deletedUid);
    unawaited(_syncActiveBikeToNative('unregistered'));
    notifyListeners();
  }

  bool get isBluetoothConnected => isBccuAuthenticated || navigationService.isBccuConnected || bluetoothService.isConnected;
  bool get isBtConnected => isBluetoothConnected;
  bool get isBccuConnecting => navigationService.isBccuConnecting;
  bool get isBccuReconnecting => navigationService.isBccuReconnecting;
  bool get isBccuConnected => navigationService.isBccuConnected;
  bool get isBccuError => navigationService.isBccuError;
  String get connectedDeviceName =>
      (navigationService.connectedDeviceName != null && navigationService.connectedDeviceName!.isNotEmpty)
          ? navigationService.connectedDeviceName!
          : bluetoothService.connectedDeviceDisplayName;

  RealBluetoothState get bluetoothState => bluetoothService.currentState;
  String get bluetoothStatusText => bluetoothService.statusDisplayString;
  bool get isScanning => bluetoothService.isScanning;
  List<ScanResult> get scanResults => bluetoothService.scanResults;
  List<BondedDeviceInfo> get bondedDevices => bluetoothService.bondedDevices;
  BondedDeviceInfo? get ktmBondedDevice => bluetoothService.ktmBondedDevice;
  List<DiagnosticLogEntry> get diagnosticLogs => bluetoothService.diagnosticLogs;

  NavigationData get navigationData => navigationService.currentNavigation;
  bool get isNotificationAccessGranted => navigationService.isNotificationAccessGranted;

  String get bccuState => navigationService.bccuState;
  String get bccuMessage => navigationService.bccuMessage;
  bool get isBccuAuthenticated => navigationService.isBccuAuthenticated;
  bool get isBccuWaitingUser => navigationService.isBccuWaitingUser;

  // AI Voice Assistant
  VoiceAssistantService get voiceAssistantService => voiceAssistant;
  bool get isVoiceAssistantEnabled => voiceAssistant.isEnabled;
  bool get isTamilVoice => voiceAssistant.isTamil;
  void toggleVoiceAssistant() {
    voiceAssistant.setEnabled(!voiceAssistant.isEnabled);
    notifyListeners();
  }


  // In-App Notification Center
  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  int get unreadNotificationCount => _notifications.where((n) => !n.isRead).length;

  Future<void> _loadPersistedNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final notifJson = prefs.getString(_userKey('ktm_app_notifications_v1'));
      if (notifJson != null && notifJson.isNotEmpty) {
        final decoded = jsonDecode(notifJson) as List<dynamic>;
        _notifications = decoded
            .map((item) => AppNotification.fromJson(item as Map<String, dynamic>))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error loading notifications: $e');
    }
  }

  Future<void> _saveNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_notifications.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_app_notifications_v1'), data);
    } catch (e) {
      debugPrint('Error saving notifications: $e');
    }
  }

  Future<void> addNotification({
    required String id,
    required String title,
    required String message,
    NotificationCategory category = NotificationCategory.system,
    String? actionPayload,
    DateTime? timestamp,
  }) async {
    // 1. Deduplication by explicit ID
    if (_notifications.any((n) => n.id == id)) return;

    // 2. Deduplication by title + category within last 15 minutes to prevent spam
    final now = timestamp ?? DateTime.now();
    final isRecentDuplicate = _notifications.any((n) =>
        n.title == title &&
        n.category == category &&
        now.difference(n.timestamp).inMinutes.abs() < 15);
    if (isRecentDuplicate) return;

    final newNotif = AppNotification(
      id: id,
      title: title,
      message: message,
      timestamp: now,
      isRead: false,
      category: category,
      actionPayload: actionPayload,
    );

    _notifications.insert(0, newNotif);
    // Keep list bounded to last 50 items
    if (_notifications.length > 50) {
      _notifications = _notifications.sublist(0, 50);
    }

    notifyListeners();
    await _saveNotifications();
  }

  Future<void> markNotificationAsRead(String id) async {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1 && !_notifications[idx].isRead) {
      _notifications[idx] = _notifications[idx].copyWith(isRead: true);
      notifyListeners();
      await _saveNotifications();
    }
  }

  Future<void> markAllNotificationsAsRead() async {
    bool changed = false;
    _notifications = _notifications.map((n) {
      if (!n.isRead) {
        changed = true;
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();
    if (changed) {
      notifyListeners();
      await _saveNotifications();
    }
  }

  Future<void> clearAllNotifications() async {
    _notifications.clear();
    notifyListeners();
    await _saveNotifications();
  }

  List<ServiceReminder> get serviceReminders => _serviceReminders;
  List<RideRecord> get rideRecords => List.unmodifiable(_savedRides);

  double get totalRideDistanceKm =>
      _savedRides.fold(0.0, (sum, r) => sum + r.distanceKm);

  int get totalRidesCount => _savedRides.length;

  int get totalRidingDurationSeconds =>
      _savedRides.fold(0, (sum, r) => sum + r.durationSeconds);

  String get totalRidingTimeStr {
    final totalSecs = totalRidingDurationSeconds;
    final hours = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    if (hours > 0) {
      return '${hours}h ${mins}m';
    }
    return '${mins}m';
  }

  double get averageRidingSpeedKmh {
    if (_savedRides.isEmpty) return 0.0;
    final totalDist = totalRideDistanceKm;
    final totalHours = totalRidingDurationSeconds / 3600.0;
    if (totalHours > 0) return totalDist / totalHours;
    return 0.0;
  }

  // Appearance & Theme Getters
  Color get accentColor => _accentColor;
  ThemeMode get displayMode => _displayMode;
  ThemeData get currentTheme => KtmTheme.getThemeWithAccent(_accentColor, mode: _displayMode);

  // Rider Profile Getters & Setters
  String get riderName => _riderName;
  String get riderDisplayName => _riderName.trim().isNotEmpty ? _riderName.trim() : 'Rider';

  Future<void> setRiderName(String name) async {
    _riderName = name.trim();
    _riderNameSetInMemory = true;
    _isPreferencesLoaded = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      await prefs.setString(_userKey('ktm_rider_name'), _riderName);
      if (_activeAuthUid != null) {
        if (_riderName.isNotEmpty) {
          await prefs.setString('ktm_rider_name', _riderName);
        } else {
          await prefs.remove('ktm_rider_name');
        }
      }
    } catch (e) {
      debugPrint('Error saving rider name: $e');
    }
  }

  String get riderPhone => _riderPhone;

  Future<void> setRiderPhone(String phone) async {
    _riderPhone = phone.trim();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      await prefs.setString(_userKey('ktm_rider_phone'), _riderPhone);
    } catch (e) {
      debugPrint('Error saving rider phone: $e');
    }
  }

  /// 4 Core Home Dashboard Connection Statuses
  String get homeConnectionStatusText {
    if (isBluetoothConnected) return 'Connected';
    if (isBccuReconnecting) return 'Reconnecting';
    if (isBccuConnecting) return 'Connecting';
    return 'Disconnected';
  }

  // App Preferences Getters
  String get speedUnit => _speedUnit;
  String get distanceUnit => _distanceUnit;
  String get tempUnit => _tempUnit;
  bool get soundAlertsEnabled => _soundAlertsEnabled;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get autoRideRecording => _autoRideRecording;
  double get minSpeedThresholdKmh => _minSpeedThresholdKmh;
  int get autoStopDelayMinutes => _autoStopDelayMinutes;
  String get currencySymbol => _currencySymbol;
  int get reminderThresholdKm => _reminderThresholdKm;
  Map<String, bool> get permissionHealth => _permissionHealth;

  double? get currentLatitude => _currentLatitude;
  double? get currentLongitude => _currentLongitude;
  double? get currentAccuracyMeters => _currentAccuracyMeters;
  DateTime? get lastLocationTime => _lastLocationTime;
  LocationQuality get locationQuality => _locationQuality;
  String? get locationProvider => _locationProvider;
  bool get isGpsAccurate => _locationQuality == LocationQuality.accurate;
  bool get hasValidGpsLocation =>
      _currentLatitude != null &&
      _currentLongitude != null &&
      _currentLatitude != 0.0 &&
      _currentLongitude != 0.0 &&
      _locationQuality != LocationQuality.unavailable;

  void updateUserLocation(double lat, double lon, {double accuracy = 10.0, String provider = 'manual'}) {
    if (lat != 0.0 && lon != 0.0) {
      _currentLatitude = lat;
      _currentLongitude = lon;
      _currentAccuracyMeters = accuracy;
      _lastLocationTime = DateTime.now();
      _locationQuality = accuracy <= 35.0 ? LocationQuality.accurate : LocationQuality.approximate;
      _locationProvider = provider;
      _onGpsLocationUpdated(lat, lon);
      notifyListeners();
    }
  }

  bool get isRideRecordingActive => rideTrackingService.isRecording;
  List<FuelEntry> get fuelEntries => _fuelEntries;
  List<ExpenseEntry> get expenseEntries => _expenseEntries;
  List<MaintenanceEntry> get maintenanceEntries => List.unmodifiable(_maintenanceEntries);
  DateTime get selectedMonth => _selectedMonth;

  void setSelectedMonth(DateTime month) {
    _selectedMonth = DateTime(month.year, month.month);
    notifyListeners();
  }

  /// Fuel entries for active bike, with computed interval-based mileage metrics
  List<FuelEntry> get activeBikeFuelEntries {
    final bikeEntries = _fuelEntries.where((e) => e.bikeId == _activeBike.id).toList();
    return computeIntervalMetrics(bikeEntries);
  }

  /// Expense entries for active bike, sorted newest first
  List<ExpenseEntry> get activeBikeExpenseEntries {
    final list = _expenseEntries.where((e) => e.bikeId == _activeBike.id).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Maintenance entries for active bike, sorted newest first
  List<MaintenanceEntry> get activeBikeMaintenanceEntries {
    final list = _maintenanceEntries.where((e) => e.bikeId == _activeBike.id).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Accurate full-tank-to-full-tank mileage algorithm.
  /// Accumulates fuel from partial refills between consecutive full-tank readings.
  /// Distance = (endingFullTankOdo - startingFullTankOdo).
  /// Fuel used = accumulated partial refills + ending full-tank refill.
  /// Mileage = Distance / Fuel used.
  static List<FuelEntry> computeIntervalMetrics(List<FuelEntry> entries) {
    if (entries.isEmpty) return [];

    // Chronological ascending sort for calculation
    final sorted = List<FuelEntry>.from(entries)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final List<FuelEntry> result = [];
    int? lastFullTankOdo;
    double accumulatedFuel = 0.0;

    for (int i = 0; i < sorted.length; i++) {
      final entry = sorted[i];
      if (entry.isFullTank) {
        if (lastFullTankOdo != null && entry.odometerKm > lastFullTankOdo) {
          final dist = entry.odometerKm - lastFullTankOdo;
          final totalFuel = accumulatedFuel + entry.quantityLitres;
          final mileage = totalFuel > 0 ? (dist / totalFuel) : null;

          result.add(entry.copyWith(
            calculatedMileage: mileage != null ? double.parse(mileage.toStringAsFixed(1)) : null,
            previousFullTankOdo: lastFullTankOdo,
            distanceTravelled: dist,
            fuelUsedInInterval: double.parse(totalFuel.toStringAsFixed(2)),
          ));
        } else {
          // Baseline full-tank or backward odo
          result.add(entry.copyWith(
            calculatedMileage: null,
            previousFullTankOdo: null,
            distanceTravelled: null,
            fuelUsedInInterval: null,
          ));
        }
        lastFullTankOdo = entry.odometerKm;
        accumulatedFuel = 0.0;
      } else {
        // Partial refill accumulates toward next full tank
        accumulatedFuel += entry.quantityLitres;
        result.add(entry.copyWith(
          calculatedMileage: null,
          previousFullTankOdo: lastFullTankOdo,
          distanceTravelled: null,
          fuelUsedInInterval: null,
        ));
      }
    }

    // Newest first for UI presentation
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// Total Fuel Cost for active bike
  double get totalFuelCost {
    final list = activeBikeFuelEntries;
    return list.fold(0.0, (sum, e) => sum + e.totalAmount);
  }

  /// Total Fuel Litres for active bike
  double get totalFuelLitres {
    final list = activeBikeFuelEntries;
    return list.fold(0.0, (sum, e) => sum + e.quantityLitres);
  }

  /// Overall Average Mileage for active bike (from valid full-tank intervals only)
  double? get averageMileage {
    final list = activeBikeFuelEntries;
    final valid = list.where((e) => e.calculatedMileage != null && (e.distanceTravelled ?? 0) > 0).toList();
    if (valid.isEmpty) return null;
    int totalDist = 0;
    double totalFuel = 0.0;
    for (final e in valid) {
      totalDist += e.distanceTravelled ?? 0;
      totalFuel += e.fuelUsedInInterval ?? 0.0;
    }
    if (totalFuel <= 0) return null;
    return double.parse((totalDist / totalFuel).toStringAsFixed(1));
  }

  /// Total Maintenance Expenses for active bike
  double get totalMaintenanceExpenses {
    final list = activeBikeMaintenanceEntries;
    return list.fold(0.0, (sum, m) => sum + m.amount);
  }

  /// Total General Expenses for active bike
  double get totalGeneralExpenses {
    final list = activeBikeExpenseEntries;
    return list.fold(0.0, (sum, e) => sum + e.amount);
  }

  /// Total Other Expenses for active bike (General Expenses + Maintenance without double counting)
  double get totalOtherExpenses {
    return totalGeneralExpenses + totalMaintenanceExpenses;
  }

  /// Total Ownership Spending for active bike (Fuel + Other Expenses)
  double get totalOwnershipSpending => totalFuelCost + totalOtherExpenses;

  /// Monthly Fuel Usage (Litres)
  double getMonthlyFuelUsage(DateTime month) {
    final list = activeBikeFuelEntries.where(
      (e) => e.createdAt.year == month.year && e.createdAt.month == month.month
    );
    return list.fold(0.0, (sum, e) => sum + e.quantityLitres);
  }

  /// Monthly Fuel Cost (₹)
  double getMonthlyFuelCost(DateTime month) {
    final list = activeBikeFuelEntries.where(
      (e) => e.createdAt.year == month.year && e.createdAt.month == month.month
    );
    return list.fold(0.0, (sum, e) => sum + e.totalAmount);
  }

  /// Monthly Average Mileage
  double? getMonthlyMileage(DateTime month) {
    final list = activeBikeFuelEntries.where(
      (e) => e.createdAt.year == month.year && e.createdAt.month == month.month && e.calculatedMileage != null
    ).toList();
    if (list.isEmpty) return null;
    int dist = 0;
    double fuel = 0.0;
    for (final e in list) {
      dist += e.distanceTravelled ?? 0;
      fuel += e.fuelUsedInInterval ?? 0.0;
    }
    if (fuel <= 0) return null;
    return double.parse((dist / fuel).toStringAsFixed(1));
  }

  /// Monthly Maintenance Expenses (₹)
  double getMonthlyMaintenanceExpenses(DateTime month) {
    final list = activeBikeMaintenanceEntries.where(
      (m) => m.date.year == month.year && m.date.month == month.month
    );
    return list.fold(0.0, (sum, m) => sum + m.amount);
  }

  /// Monthly General Expenses (₹)
  double getMonthlyGeneralExpenses(DateTime month) {
    final list = activeBikeExpenseEntries.where(
      (e) => e.createdAt.year == month.year && e.createdAt.month == month.month
    );
    return list.fold(0.0, (sum, e) => sum + e.amount);
  }

  /// Monthly Other Expenses (₹) = General Expenses + Maintenance
  double getMonthlyOtherExpenses(DateTime month) {
    return getMonthlyGeneralExpenses(month) + getMonthlyMaintenanceExpenses(month);
  }

  /// Monthly Total Spending
  double getMonthlyTotalSpending(DateTime month) {
    return getMonthlyFuelCost(month) + getMonthlyOtherExpenses(month);
  }

  /// Yearly Fuel Cost (₹)
  double getYearlyFuelCost(int year) {
    final list = activeBikeFuelEntries.where((e) => e.createdAt.year == year);
    return list.fold(0.0, (sum, e) => sum + e.totalAmount);
  }

  /// Yearly Fuel Litres
  double getYearlyFuelLitres(int year) {
    final list = activeBikeFuelEntries.where((e) => e.createdAt.year == year);
    return list.fold(0.0, (sum, e) => sum + e.quantityLitres);
  }

  /// Yearly Maintenance Expenses (₹)
  double getYearlyMaintenanceCost(int year) {
    final list = activeBikeMaintenanceEntries.where((m) => m.date.year == year);
    return list.fold(0.0, (sum, m) => sum + m.amount);
  }

  /// Yearly General Expenses (₹)
  double getYearlyGeneralExpenses(int year) {
    final list = activeBikeExpenseEntries.where((e) => e.createdAt.year == year);
    return list.fold(0.0, (sum, e) => sum + e.amount);
  }

  /// Yearly Total Spending (₹)
  double getYearlyTotalSpending(int year) {
    return getYearlyFuelCost(year) + getYearlyMaintenanceCost(year) + getYearlyGeneralExpenses(year);
  }

  /// Monthly Spending Trend Bar Data (Fuel, Maintenance, Other) for 6 months ending at selectedMonth
  List<Map<String, dynamic>> getMonthlySpendingTrendBarData() {
    const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final List<Map<String, dynamic>> result = [];

    for (int i = 5; i >= 0; i--) {
      int y = _selectedMonth.year;
      int m = _selectedMonth.month - i;
      while (m <= 0) {
        m += 12;
        y -= 1;
      }
      final targetDate = DateTime(y, m);
      final fuel = getMonthlyFuelCost(targetDate);
      final maint = getMonthlyMaintenanceExpenses(targetDate);
      final other = getMonthlyGeneralExpenses(targetDate);
      final total = fuel + maint + other;
      result.add({
        'month': monthNames[m - 1],
        'year': y,
        'fuel': fuel,
        'maintenance': maint,
        'other': other,
        'total': total,
        'label': '$_currencySymbol${total.round()}',
      });
    }

    double maxVal = 0.0;
    for (final item in result) {
      final t = (item['total'] as double);
      if (t > maxVal) maxVal = t;
    }

    return result.map((item) {
      final t = (item['total'] as double);
      final ratio = maxVal > 0 ? (t / maxVal).clamp(0.05, 1.0) : 0.0;
      return {
        ...item,
        'ratio': ratio,
      };
    }).toList();
  }

  /// 12-Month Yearly Spending Breakdown Data for given year
  List<Map<String, dynamic>> getYearlyMonthlySpendingBarData(int year) {
    const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final List<Map<String, dynamic>> result = [];

    for (int m = 1; m <= 12; m++) {
      final targetDate = DateTime(year, m);
      final fuel = getMonthlyFuelCost(targetDate);
      final maint = getMonthlyMaintenanceExpenses(targetDate);
      final other = getMonthlyGeneralExpenses(targetDate);
      final total = fuel + maint + other;
      result.add({
        'month': monthNames[m - 1],
        'monthNum': m,
        'year': year,
        'fuel': fuel,
        'maintenance': maint,
        'other': other,
        'total': total,
      });
    }

    double maxVal = 0.0;
    for (final item in result) {
      final t = (item['total'] as double);
      if (t > maxVal) maxVal = t;
    }

    return result.map((item) {
      final t = (item['total'] as double);
      final ratio = maxVal > 0 ? (t / maxVal).clamp(0.05, 1.0) : 0.0;
      return {
        ...item,
        'ratio': ratio,
      };
    }).toList();
  }

  /// Monthly Fuel Usage Bar Chart data (for 6 months ending at selectedMonth)
  List<Map<String, dynamic>> getMonthlyFuelUsageBarData() {
    const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final List<Map<String, dynamic>> result = [];

    for (int i = 5; i >= 0; i--) {
      int y = _selectedMonth.year;
      int m = _selectedMonth.month - i;
      while (m <= 0) {
        m += 12;
        y -= 1;
      }
      final targetDate = DateTime(y, m);
      final usage = getMonthlyFuelUsage(targetDate);
      result.add({
        'month': monthNames[m - 1],
        'year': y,
        'litres': usage,
        'label': '${usage.toStringAsFixed(1)}L',
      });
    }

    double maxL = 0.0;
    for (final item in result) {
      final l = (item['litres'] as double);
      if (l > maxL) maxL = l;
    }

    return result.map((item) {
      final l = (item['litres'] as double);
      final ratio = maxL > 0 ? (l / maxL).clamp(0.08, 1.0) : 0.0;
      return {
        ...item,
        'ratio': ratio,
      };
    }).toList();
  }

  /// Expense Breakdown by Category (includes general expenses + maintenance)
  Map<String, Map<String, dynamic>> getExpenseCategoryBreakdown([DateTime? month, int? year]) {
    Iterable<ExpenseEntry> expList = activeBikeExpenseEntries;
    Iterable<MaintenanceEntry> maintList = activeBikeMaintenanceEntries;

    if (month != null) {
      expList = expList.where((e) => e.createdAt.year == month.year && e.createdAt.month == month.month);
      maintList = maintList.where((m) => m.date.year == month.year && m.date.month == month.month);
    } else if (year != null) {
      expList = expList.where((e) => e.createdAt.year == year);
      maintList = maintList.where((m) => m.date.year == year);
    }

    final total = expList.fold(0.0, (sum, e) => sum + e.amount) + maintList.fold(0.0, (sum, m) => sum + m.amount);
    final Map<String, double> categorySums = {};
    for (final e in expList) {
      categorySums[e.category] = (categorySums[e.category] ?? 0.0) + e.amount;
    }
    for (final m in maintList) {
      categorySums[m.maintenanceType] = (categorySums[m.maintenanceType] ?? 0.0) + m.amount;
    }

    final Map<String, Map<String, dynamic>> breakdown = {};
    categorySums.forEach((cat, amt) {
      final pct = total > 0 ? (amt / total * 100).round() : 0;
      breakdown[cat] = {
        'amount': amt,
        'percentage': pct,
      };
    });
    return breakdown;
  }

  // Persistent Storage for Fuel & Expenses
  Future<void> _loadPersistedFuelAndExpenses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final fuelJson = prefs.getString(_userKey('ktm_fuel_entries_v2'));
      if (fuelJson != null && fuelJson.isNotEmpty) {
        final decoded = jsonDecode(fuelJson) as List<dynamic>;
        _fuelEntries = decoded.map((item) => FuelEntry.fromJson(item as Map<String, dynamic>)).toList();
      }

      final expenseJson = prefs.getString(_userKey('ktm_expense_entries_v2'));
      if (expenseJson != null && expenseJson.isNotEmpty) {
        final decoded = jsonDecode(expenseJson) as List<dynamic>;
        _expenseEntries = decoded.map((item) => ExpenseEntry.fromJson(item as Map<String, dynamic>)).toList();
      }

      final maintJson = prefs.getString(_userKey('ktm_maintenance_entries_v1'));
      if (maintJson != null && maintJson.isNotEmpty) {
        final decoded = jsonDecode(maintJson) as List<dynamic>;
        _maintenanceEntries = decoded.map((item) => MaintenanceEntry.fromJson(item as Map<String, dynamic>)).toList();
      }

      final srvJson = prefs.getString(_userKey('ktm_service_reminders_v2'));
      if (srvJson != null && srvJson.isNotEmpty) {
        final decoded = jsonDecode(srvJson) as List<dynamic>;
        _serviceReminders = decoded.map((item) => ServiceReminder.fromJson(item as Map<String, dynamic>)).toList();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading fuel/expense entries: $e');
    }
  }

  Future<void> _saveFuelEntries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_fuelEntries.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_fuel_entries_v2'), data);
    } catch (e) {
      debugPrint('Error saving fuel entries: $e');
    }
  }

  Future<void> _saveExpenseEntries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_expenseEntries.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_expense_entries_v2'), data);
    } catch (e) {
      debugPrint('Error saving expense entries: $e');
    }
  }

  // CRUD Operations
  Future<void> addFuelEntry({
    required double quantityLitres,
    required double totalAmount,
    required int odometerKm,
    required bool isFullTank,
    required DateTime createdAt,
    String stationName = '',
    String notes = '',
  }) async {
    final ppl = quantityLitres > 0 ? (totalAmount / quantityLitres) : 0.0;
    final entry = FuelEntry(
      id: 'fuel-${DateTime.now().millisecondsSinceEpoch}',
      bikeId: _activeBike.id,
      quantityLitres: quantityLitres,
      totalAmount: totalAmount,
      pricePerLitre: double.parse(ppl.toStringAsFixed(2)),
      odometerKm: odometerKm,
      isFullTank: isFullTank,
      stationName: stationName,
      notes: notes,
      createdAt: createdAt,
    );

    _fuelEntries.add(entry);

    if (odometerKm > _activeBike.odometer) {
      updateOdometer(odometerKm);
    }

    await _saveFuelEntries();
    notifyListeners();
  }

  Future<void> updateFuelEntry(FuelEntry updated) async {
    final idx = _fuelEntries.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _fuelEntries[idx] = updated.copyWith(updatedAt: DateTime.now());
      if (updated.odometerKm > _activeBike.odometer) {
        updateOdometer(updated.odometerKm);
      }
      await _saveFuelEntries();
      notifyListeners();
    }
  }

  Future<void> deleteFuelEntry(String id) async {
    _fuelEntries.removeWhere((e) => e.id == id);
    await _saveFuelEntries();
    notifyListeners();
  }

  Future<void> addExpenseEntry({
    required String category,
    required double amount,
    required int odometerKm,
    required DateTime createdAt,
    String description = '',
    String vendor = '',
  }) async {
    final entry = ExpenseEntry(
      id: 'exp-${DateTime.now().millisecondsSinceEpoch}',
      bikeId: _activeBike.id,
      category: category,
      amount: amount,
      odometerKm: odometerKm,
      description: description,
      vendor: vendor,
      createdAt: createdAt,
    );

    _expenseEntries.add(entry);

    if (odometerKm > _activeBike.odometer) {
      updateOdometer(odometerKm);
    }

    await _saveExpenseEntries();
    notifyListeners();
  }

  Future<void> updateExpenseEntry(ExpenseEntry updated) async {
    final idx = _expenseEntries.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      _expenseEntries[idx] = updated.copyWith(updatedAt: DateTime.now());
      if (updated.odometerKm > _activeBike.odometer) {
        updateOdometer(updated.odometerKm);
      }
      await _saveExpenseEntries();
      notifyListeners();
    }
  }

  Future<void> deleteExpenseEntry(String id) async {
    _expenseEntries.removeWhere((e) => e.id == id);
    await _saveExpenseEntries();
    notifyListeners();
  }

  Future<void> _saveMaintenanceEntries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_maintenanceEntries.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_maintenance_entries_v1'), data);
    } catch (e) {
      debugPrint('Error saving maintenance entries: $e');
    }
  }

  Future<void> addMaintenanceEntry({
    required String maintenanceType,
    required double amount,
    required int odometerKm,
    required DateTime date,
    String serviceCenter = '',
    String description = '',
    int? nextServiceOdo,
  }) async {
    final entry = MaintenanceEntry(
      id: 'maint-${DateTime.now().millisecondsSinceEpoch}',
      bikeId: _activeBike.id,
      maintenanceType: maintenanceType,
      amount: amount,
      odometerKm: odometerKm,
      date: date,
      serviceCenter: serviceCenter,
      description: description,
      nextServiceOdo: nextServiceOdo,
      createdAt: DateTime.now(),
    );

    _maintenanceEntries.add(entry);

    if (odometerKm > _activeBike.odometer) {
      updateOdometer(odometerKm);
    }

    if (maintenanceType.toLowerCase().contains('engine oil')) {
      resetServiceReminder('service-3');
    } else if (maintenanceType.toLowerCase().contains('chain')) {
      resetServiceReminder('service-2');
    } else if (maintenanceType.toLowerCase().contains('general service')) {
      resetServiceReminder('service-1');
    }

    await _saveMaintenanceEntries();
    notifyListeners();
  }

  Future<void> updateMaintenanceEntry(MaintenanceEntry updated) async {
    final idx = _maintenanceEntries.indexWhere((m) => m.id == updated.id);
    if (idx != -1) {
      _maintenanceEntries[idx] = updated.copyWith(updatedAt: DateTime.now());
      if (updated.odometerKm > _activeBike.odometer) {
        updateOdometer(updated.odometerKm);
      }
      await _saveMaintenanceEntries();
      notifyListeners();
    }
  }

  Future<void> deleteMaintenanceEntry(String id) async {
    _maintenanceEntries.removeWhere((m) => m.id == id);
    await _saveMaintenanceEntries();
    notifyListeners();
  }

  @visibleForTesting
  void seedTestDataForVerification() {
    _fuelEntries = [
      FuelEntry(
        id: 'test-fuel-1',
        bikeId: _activeBike.id,
        quantityLitres: 9.8,
        totalAmount: 1010.0,
        pricePerLitre: 103.06,
        odometerKm: 13860,
        isFullTank: true,
        stationName: 'IndianOil',
        notes: 'Highway refill',
        createdAt: DateTime(2026, 10, 18, 9, 30),
      ),
      FuelEntry(
        id: 'test-fuel-2',
        bikeId: _activeBike.id,
        quantityLitres: 10.2,
        totalAmount: 1050.0,
        pricePerLitre: 102.94,
        odometerKm: 14200,
        isFullTank: true,
        stationName: 'HP Fuel Station',
        notes: 'Coimbatore trip',
        createdAt: DateTime(2026, 10, 25, 11, 3),
      ),
    ];
    _expenseEntries = [
      ExpenseEntry(
        id: 'test-exp-1',
        bikeId: _activeBike.id,
        category: 'Insurance',
        amount: 2150.0,
        odometerKm: 14200,
        description: 'Comprehensive 1-Year Policy',
        vendor: 'Acko General Insurance',
        createdAt: DateTime(2026, 10, 25, 11, 3),
      ),
    ];
    _maintenanceEntries = [
      MaintenanceEntry(
        id: 'test-maint-1',
        bikeId: _activeBike.id,
        maintenanceType: 'Engine Oil Change',
        amount: 1250.0,
        odometerKm: 14200,
        date: DateTime(2026, 10, 25, 11, 3),
        serviceCenter: 'KTM Service Center',
        description: 'Motul 7100 10W50 Full Synthetic',
        nextServiceOdo: 19200,
        createdAt: DateTime(2026, 10, 25, 11, 3),
      ),
      MaintenanceEntry(
        id: 'test-maint-2',
        bikeId: _activeBike.id,
        maintenanceType: 'Chain Cleaning & Lubrication',
        amount: 350.0,
        odometerKm: 13950,
        date: DateTime(2026, 10, 20, 16, 0),
        serviceCenter: 'KTM Service',
        description: 'Chain cleaning & lube',
        nextServiceOdo: 14450,
        createdAt: DateTime(2026, 10, 20, 16, 0),
      ),
    ];
    notifyListeners();
  }
  bool get isSosActive => _isSosActive;
  int get sosCountdown => _sosCountdown;

  // Actions
  Future<void> _syncActiveBikeToNative(String bikeId) async {
    final synced = await navigationService.setActiveBike(bikeId);
    if (!synced) {
      debugPrint('AppStateProvider: Native active bike synchronization failed for bikeId=$bikeId');
    }
  }

  void setActiveBike(BikeProfile bike) {
    final previousId = _activeBike.id;
    _activeBikeSetInMemory = true;
    _activeBike = bike;
    _syncServiceRemindersWithOdo(bike.odometer);
    _saveBikes();
    if (previousId != bike.id ||
        navigationService.bikeId != bike.id ||
        !navigationService.lastBikeSyncSucceeded) {
      unawaited(_syncActiveBikeToNative(bike.id));
    }
    final isSessionActive = isBtConnected ||
        (navigationService.bccuState != 'DISCONNECTED' &&
         navigationService.bccuState != 'NOT_CONFIGURED');
    if (previousId != bike.id && isSessionActive) {
      // Disconnect previous bike session when user switches bike profile to ensure per-bike isolation,
      // including when registration or handshake was still pending.
      disconnectDevice();
    }
    notifyListeners();
  }

  void addBike(BikeProfile bike) {
    if (_bikes.any((b) => b.id == bike.id)) {
      debugPrint('AppStateProvider: Duplicate bike ID ignored (${bike.id})');
      return;
    }
    _bikes.add(bike);
    if (_bikes.length == 1 || _activeBike.id == 'unregistered') {
      setActiveBike(bike);
    } else {
      _saveBikes();
      notifyListeners();
    }
  }

  void updateBike(BikeProfile updated) {
    final idx = _bikes.indexWhere((b) => b.id == updated.id);
    if (idx != -1) {
      _bikes[idx] = updated;
      if (_activeBike.id == updated.id) {
        _activeBike = updated;
        _syncServiceRemindersWithOdo(updated.odometer);
      }
      _saveBikes();
      notifyListeners();
    }
  }

  bool deleteBike(String bikeId) {
    final idx = _bikes.indexWhere((b) => b.id == bikeId);
    if (idx == -1) return false;
    _bikes.removeAt(idx);
    final wasActive = _activeBike.id == bikeId;
    if (_bikes.isNotEmpty) {
      if (wasActive) {
        _activeBike = _bikes.first;
        _syncServiceRemindersWithOdo(_activeBike.odometer);
        unawaited(_syncActiveBikeToNative(_activeBike.id));
      }
    } else {
      _activeBike = BikeProfile.empty();
      if (wasActive) {
        unawaited(_syncActiveBikeToNative('unregistered'));
      }
    }
    if (wasActive) {
      if (isNavigationSessionActive) {
        unawaited(stopNavigationSession());
      }
      if (rideTrackingService.isRecording) {
        rideTrackingService.cancelRecording();
      }
      final isSessionActive = isBtConnected ||
          (navigationService.bccuState != 'DISCONNECTED' &&
           navigationService.bccuState != 'NOT_CONFIGURED');
      if (isSessionActive) {
        disconnectDevice();
      }
    }
    _saveBikes();
    notifyListeners();
    return true;
  }

  void updateOdometer(int newOdo) {
    if (_activeBike.id == 'unregistered' || newOdo < 0) return;
    _activeBike = _activeBike.copyWith(odometer: newOdo);
    final idx = _bikes.indexWhere((b) => b.id == _activeBike.id);
    if (idx != -1) {
      _bikes[idx] = _activeBike;
    }
    _syncServiceRemindersWithOdo(newOdo);
    _saveBikes();
    notifyListeners();
  }

  void _syncServiceRemindersWithOdo(int newOdo) {
    _serviceReminders = _serviceReminders.map((s) {
      final remaining = s.dueOdometer - newOdo;
      final isUrgent = remaining <= _reminderThresholdKm;
      final status = remaining > 0 ? 'Due in $remaining km${isUrgent ? ' (Urgent)' : ''}' : 'Overdue by ${remaining.abs()} km';
      final interval = s.intervalKm > 0 ? s.intervalKm : 5000;
      final percentage = (1.0 - (remaining / interval.toDouble())).clamp(0.0, 1.0);
      final updated = s.copyWith(
        status: status,
        urgent: isUrgent,
        percentage: percentage,
      );

      // Check if due and trigger local reminder notification if not recently notified
      if (remaining <= 0 || (s.nextDueDate != null && DateTime.now().isAfter(s.nextDueDate!))) {
        if (s.lastNotifiedOdo == null || newOdo >= (s.lastNotifiedOdo! + 50)) {
          MaintenanceNotificationService().triggerDueNotification(updated);
          addNotification(
            id: 'maint-${s.id}-${s.dueOdometer}',
            title: 'Maintenance: ${s.title}',
            message: s.status,
            category: NotificationCategory.maintenance,
            actionPayload: s.id,
          );
        }
      }

      return updated;
    }).toList();
  }

  /// Marks a maintenance task as completed, logs history, and recalculates next due reminder
  Future<void> markMaintenanceTaskCompleted(
    String taskIdOrType, {
    int? atOdometer,
    DateTime? atDate,
    double? cost,
    String? notes,
  }) async {
    final compOdo = atOdometer ?? _activeBike.odometer;
    final compDate = atDate ?? DateTime.now();

    final idx = _serviceReminders.indexWhere((s) =>
        s.id == taskIdOrType ||
        s.taskType == taskIdOrType ||
        s.title.toLowerCase().contains(taskIdOrType.toLowerCase()));

    if (idx != -1) {
      final old = _serviceReminders[idx];
      final newDueOdo = compOdo + (old.intervalKm > 0 ? old.intervalKm : 5000);
      final newDueDate = old.intervalDays != null
          ? compDate.add(Duration(days: old.intervalDays!))
          : null;

      _serviceReminders[idx] = old.copyWith(
        lastCompletedOdo: compOdo,
        lastCompletedDate: compDate,
        dueOdometer: newDueOdo,
        nextDueDate: newDueDate,
        isCompleted: true,
        urgent: false,
        status: 'Due in ${newDueOdo - compOdo} km',
        percentage: 0.05,
      );

      // Record in Maintenance history without double-counting
      await addMaintenanceEntry(
        maintenanceType: old.title,
        amount: cost ?? 0.0,
        odometerKm: compOdo,
        date: compDate,
        description: notes ?? 'Completed via Voice / Smart Maintenance',
        nextServiceOdo: newDueOdo,
      );

      MaintenanceNotificationService().markDone(old.id);
      await _saveServiceReminders();
      notifyListeners();
    }
  }

  /// Snoozes maintenance task notification (rider tapped 'Not Done')
  Future<void> snoozeMaintenanceTask(String taskId) async {
    MaintenanceNotificationService().markNotDone(taskId);
    final idx = _serviceReminders.indexWhere((s) => s.id == taskId);
    if (idx != -1) {
      final old = _serviceReminders[idx];
      _serviceReminders[idx] = old.copyWith(
        lastNotifiedOdo: _activeBike.odometer + 50,
      );
      await _saveServiceReminders();
      notifyListeners();
    }
  }

  /// Rider-configurable interval for specific task
  Future<void> updateMaintenanceInterval(String taskId, {int? intervalKm, int? intervalDays}) async {
    final idx = _serviceReminders.indexWhere((s) => s.id == taskId);
    if (idx != -1) {
      final old = _serviceReminders[idx];
      final newIntervalKm = intervalKm ?? old.intervalKm;
      final newIntervalDays = intervalDays ?? old.intervalDays;
      final baseOdo = old.lastCompletedOdo ?? _activeBike.odometer;
      final newDueOdo = baseOdo + newIntervalKm;
      final remaining = newDueOdo - _activeBike.odometer;

      _serviceReminders[idx] = old.copyWith(
        intervalKm: newIntervalKm,
        intervalDays: newIntervalDays,
        dueOdometer: newDueOdo,
        status: remaining > 0 ? 'Due in $remaining km' : 'Overdue by ${remaining.abs()} km',
        urgent: remaining <= 250,
      );

      await _saveServiceReminders();
      notifyListeners();
    }
  }

  /// Adds a custom maintenance task with custom interval
  Future<void> addCustomMaintenanceTask({
    required String title,
    required int intervalKm,
    int? intervalDays,
  }) async {
    final id = 'srv-custom-${DateTime.now().millisecondsSinceEpoch}';
    final dueOdo = _activeBike.odometer + intervalKm;
    final newReminder = ServiceReminder(
      id: id,
      title: title,
      dueOdometer: dueOdo,
      intervalKm: intervalKm,
      intervalDays: intervalDays,
      taskType: 'custom',
      status: 'Due in $intervalKm km',
      urgent: false,
      percentage: 0.1,
    );
    _serviceReminders.add(newReminder);
    await _saveServiceReminders();
    notifyListeners();
  }

  Future<void> _saveServiceReminders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final data = jsonEncode(_serviceReminders.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_service_reminders_v2'), data);
    } catch (e) {
      debugPrint('Error saving service reminders: $e');
    }
  }

  // Theme & Appearance Setters
  Future<void> setAccentColor(Color color) async {
    _accentColor = color;
    KtmTheme.orange = color;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_accent_color_hex', KtmTheme.colorToHex(color));
    } catch (e) {
      debugPrint('Error saving accent color: $e');
    }
  }

  Future<void> resetAccentColor() async {
    await setAccentColor(KtmTheme.orange);
  }

  Future<void> setDisplayMode(ThemeMode mode) async {
    _displayMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_display_mode', mode == ThemeMode.system ? 'system' : 'dark');
    } catch (e) {
      debugPrint('Error saving display mode: $e');
    }
  }

  // App Preferences Setters
  Future<void> setSpeedUnit(String unit) async {
    _speedUnit = unit;
    _distanceUnit = unit == 'mph' ? 'mi' : 'km';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_speed_unit', unit);
      await prefs.setString('ktm_distance_unit', _distanceUnit);
    } catch (e) {
      debugPrint('Error saving speed unit: $e');
    }
  }

  Future<void> setDistanceUnit(String unit) async {
    _distanceUnit = unit;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_distance_unit', _distanceUnit);
    } catch (e) {
      debugPrint('Error saving distance unit: $e');
    }
  }

  Future<void> setTempUnit(String unit) async {
    _tempUnit = unit;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_temp_unit', unit);
    } catch (e) {
      debugPrint('Error saving temp unit: $e');
    }
  }

  Future<void> setSoundAlerts(bool enabled) async {
    _soundAlertsEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ktm_sound_alerts', enabled);
    } catch (e) {
      debugPrint('Error saving sound alerts: $e');
    }
  }

  Future<void> setHaptics(bool enabled) async {
    _hapticsEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ktm_haptics_enabled', enabled);
    } catch (e) {
      debugPrint('Error saving haptics: $e');
    }
  }

  Future<void> setAutoRideRecording(bool enabled) async {
    _autoRideRecording = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ktm_auto_ride_recording', enabled);
    } catch (e) {
      debugPrint('Error saving auto ride recording: $e');
    }
  }

  Future<void> setMinSpeedThreshold(double speed) async {
    _minSpeedThresholdKmh = speed;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('ktm_min_speed_threshold', speed);
    } catch (e) {
      debugPrint('Error saving min speed threshold: $e');
    }
  }

  Future<void> setAutoStopDelayMinutes(int minutes) async {
    _autoStopDelayMinutes = minutes;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('ktm_auto_stop_delay_minutes', minutes);
    } catch (e) {
      debugPrint('Error saving auto stop delay: $e');
    }
  }

  Future<void> setCurrencySymbol(String symbol) async {
    _currencySymbol = symbol;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ktm_currency_symbol', symbol);
    } catch (e) {
      debugPrint('Error saving currency symbol: $e');
    }
  }

  Future<void> setReminderThreshold(int km) async {
    _reminderThresholdKm = km;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('ktm_reminder_threshold_km', km);
    } catch (e) {
      debugPrint('Error saving reminder threshold: $e');
    }
  }

  // Map Feature Interest Getters & Actions
  bool get isMapInterestRegistered => _isMapInterestRegistered;
  int get mapInterestedRidersCount => _mapInterestedRidersCount;

  Future<bool> registerMapInterest() async {
    if (_isMapInterestRegistered) return false;
    _isMapInterestRegistered = true;
    _mapInterestedRidersCount += 1;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return true;
      await prefs.setBool(_userKey('ktm_map_interest_registered'), true);
      await prefs.setInt(_userKey('ktm_map_interest_count'), _mapInterestedRidersCount);
    } catch (e) {
      debugPrint('Error saving map interest: $e');
    }
    return true;
  }

  // Navigation Session Getters & Actions (Powers Automatic Ride Recording)
  bool get isMapNavigationActive => _isMapNavigationActive;
  String get activeDestination => _activeDestination;
  bool get isNavigationSessionActive =>
      _isMapNavigationActive || navigationService.isNavigationActive;

  /// Starts a navigation session to a destination (e.g. 'Kallakurichi to Chennai').
  /// Automatically triggers ride recording if motorcycle Bluetooth is active.
  /// Also transmits active turn-by-turn maneuvers directly to the motorcycle TFT display.
  Future<void> startNavigationSession(String destination, {RouteInfo? route}) async {
    if (destination.trim().isEmpty) return;
    _isMapNavigationActive = true;
    _activeDestination = destination.trim();
    _activeRoute = route;
    _activeRouteSteps = route?.steps ?? [];
    _currentStepIndex = 0;

    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.navigation,
      eventType: 'NAVIGATION_STARTED',
      details: {
        'destination': _activeDestination,
        'stepsCount': _activeRouteSteps.length,
      },
    );
    TelemetryService.instance.logEvent(
      'nav_session_started',
      parameters: {'navigation_mode': 'in_app'},
    );

    // Start background navigation tracking in native Android Foreground Service
    // Ensures GPS location updates, remaining distance, and TFT synchronization continue when phone screen is OFF
    final destLat = route?.points.isNotEmpty == true ? route!.points.last.latitude : 0.0;
    final destLng = route?.points.isNotEmpty == true ? route!.points.last.longitude : 0.0;
    final initialDist = route?.formattedDistance ?? '';
    final initialEta = route?.formattedDuration ?? '';

    final serializedSteps = _activeRouteSteps.map((s) => {
      'lat': s.location.latitude,
      'lng': s.location.longitude,
      'instruction': s.instruction,
      'road': s.roadName,
      'direction': s.directionToken,
      'distanceMeters': s.distanceMeters,
    }).toList();

    // 1. Immediately dispatch initial maneuver to motorcycle TFT display and notify UI listeners
    // Eliminates UI and TFT latency so navigation HUD and dash update with zero lag
    _dispatchActiveNavigationToTft();
    notifyListeners();

    // 2. Start background navigation tracking in native Android Foreground Service and check auto-recording concurrently
    await Future.wait([
      navigationService.startBackgroundNavigation(
        destination: _activeDestination,
        destLat: destLat,
        destLng: destLng,
        steps: serializedSteps,
        initialDistance: initialDist,
        initialEta: initialEta,
      ),
      _checkAutomaticRideRecordingTrigger(),
    ]);
  }

  /// Ends the active navigation session. Automatically finalizes ride and clears motorcycle TFT.
  Future<void> stopNavigationSession() async {
    final wasActive = _isMapNavigationActive || navigationService.isNavigationActive;
    _isMapNavigationActive = false;
    _activeRoute = null;
    _activeRouteSteps = [];
    _currentStepIndex = 0;

    if (wasActive) {
      TelemetryService.instance.logEvent(
        'nav_session_ended',
        parameters: {'end_reason': 'stopped'},
      );
    }

    // Stop native background navigation service and clear TFT (fire-and-forget to avoid blocking UI)
    unawaited(navigationService.stopBackgroundNavigation());
    unawaited(navigationService.clearTftMediaNavigation());
    unawaited(navigationService.clearBccuTurn());

    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.navigation,
      eventType: 'NAVIGATION_STOPPED',
    );
    notifyListeners();
    await _checkAutomaticRideRecordingTrigger();
  }

  /// Calculates geodesic distance between two GPS coordinates in meters
  static double _calculateDistanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final dLat = (lat2 - lat1) * (pi / 180.0);
    final dLon = (lon2 - lon1) * (pi / 180.0);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * (pi / 180.0)) * cos(lat2 * (pi / 180.0)) *
        sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  /// Dispatches active turn-by-turn guidance to motorcycle TFT display via AVRCP & BCCU BLE
  void _dispatchActiveNavigationToTft() {
    if (!_isMapNavigationActive) return;

    if (_activeRouteSteps.isEmpty) {
      final dest = _activeDestination;
      navigationService.updateTftMediaNavigation('Heading to $dest', 'READY TO NAVIGATE');
      navigationService.sendBccuTurn(
        instruction: 'Head to $dest',
        distance: '',
        road: dest,
        direction: 'straight',
      );
      return;
    }

    final step = currentRouteStep;
    if (step == null) return;

    String distStr = step.formattedDistance;
    if (hasValidGpsLocation && step.location.latitude != 0.0 && step.location.longitude != 0.0) {
      final meters = _calculateDistanceMeters(
        currentLatitude!,
        currentLongitude!,
        step.location.latitude,
        step.location.longitude,
      );
      distStr = meters < 1000 ? '${meters.round()} m' : '${(meters / 1000.0).toStringAsFixed(1)} km';
    }

    // Dynamic destination remaining distance and ETA computed in real time from current GPS fix
    String remainingDistanceStr = _activeRoute?.formattedDistance ?? '';
    String remainingEtaStr = _activeRoute?.formattedDuration ?? '';
    if (hasValidGpsLocation && _activeRoute?.points.isNotEmpty == true) {
      final destPt = _activeRoute!.points.last;
      final distToDest = _calculateDistanceMeters(
        currentLatitude!,
        currentLongitude!,
        destPt.latitude,
        destPt.longitude,
      );
      remainingDistanceStr = distToDest < 1000 ? '${distToDest.round()} m' : '${(distToDest / 1000.0).toStringAsFixed(1)} km';
    }

    final symbol = getManeuverSymbol(step.directionToken);
    final symbolPrefix = symbol.isNotEmpty ? '$symbol ' : '';
    final title = '$symbolPrefix In $distStr ${step.instruction}'.trim();
    final subtitle = step.roadName.isNotEmpty ? step.roadName : _activeDestination;

    // 1. Dispatch to Bluetooth AVRCP / MediaSession for all KTM TFT displays
    navigationService.updateTftMediaNavigation(title, subtitle);

    // 2. Dispatch to AES-encrypted BCCU BLE characteristics for KTM Gen-3 TFT displays
    navigationService.sendBccuTurn(
      instruction: step.instruction,
      distance: distStr,
      road: step.roadName.isNotEmpty ? step.roadName : _activeDestination,
      direction: step.directionToken,
      destinationEta: remainingEtaStr,
      destinationDistance: remainingDistanceStr,
    );
  }

  /// Evaluates GPS progress against active route steps and advances maneuver as rider progresses
  void _onGpsLocationUpdated(double lat, double lon) {
    if (!_isMapNavigationActive) return;

    // Destination arrival detection (within 35 meters)
    final destLat = _activeRoute?.points.isNotEmpty == true ? _activeRoute!.points.last.latitude : 0.0;
    final destLon = _activeRoute?.points.isNotEmpty == true ? _activeRoute!.points.last.longitude : 0.0;
    if (destLat != 0.0 && destLon != 0.0) {
      final distToDest = _calculateDistanceMeters(lat, lon, destLat, destLon);
      if (distToDest <= 35.0) {
        debugPrint('Flutter: Destination arrival detected ($distToDest m)');
        navigationService.sendBccuTurn(
          instruction: 'Arrived',
          distance: '',
          road: _activeDestination,
          direction: 'arrive',
          destinationEta: '',
          destinationDistance: '',
        );
        navigationService.updateTftMediaNavigation('Arrived at $_activeDestination', 'Destination Reached');
      TelemetryService.instance.logEvent(
        'nav_session_ended',
        parameters: {'end_reason': 'completed'},
      );
        return;
      }
    }

    if (_activeRouteSteps.isNotEmpty && _currentStepIndex < _activeRouteSteps.length) {
      final targetStep = _activeRouteSteps[_currentStepIndex];
      final distToStep = _calculateDistanceMeters(
        lat,
        lon,
        targetStep.location.latitude,
        targetStep.location.longitude,
      );

      // If within 30 meters of this maneuver waypoint, advance to next step
      if (distToStep < 30.0 && _currentStepIndex < _activeRouteSteps.length - 1) {
        _currentStepIndex++;
        DiagnosticService.instance.logEvent(
          category: DiagnosticCategory.navigation,
          eventType: 'STEP_ADVANCED',
          details: {
            'newIndex': _currentStepIndex,
            'totalSteps': _activeRouteSteps.length,
            'nextInstruction': currentRouteStep?.instruction ?? '',
          },
        );
      }
    }

    _dispatchActiveNavigationToTft();
  }

  // Permission Health System
  Future<Map<String, bool>> refreshPermissionHealth() async {
    final ble = bluetoothService.permissionsGranted || bluetoothService.isConnected;
    final notifAccess = await navigationService.checkNotificationAccess();
    final loc = await navigationService.checkLocationPermission();
    final bgLoc = await navigationService.checkBackgroundLocationPermission();
    final nearby = await navigationService.checkNearbyDevicesPermission();
    final notifPost = await navigationService.checkNotificationPermission();
    final batteryOpt = await navigationService.checkBatteryOptimizationIgnored();

    _permissionHealth = {
      'bluetooth': ble,
      'location': loc,
      'background_location': bgLoc,
      'notification_access': notifAccess,
      'notification_permission': notifPost,
      'battery_optimization': batteryOpt,
      'nearby_devices': nearby,
    };
    notifyListeners();
    return _permissionHealth;
  }

  Future<void> openLocationSettings() async {
    await navigationService.openLocationSettings();
  }

  Future<void> openBatteryOptimizationSettings() async {
    await navigationService.openBatteryOptimizationSettings();
  }

  // Data Export & Storage Calculations
  String exportRidesAsJson() {
    return const JsonEncoder.withIndent('  ').convert(_savedRides.map((r) => r.toJson()).toList());
  }

  String exportCostsAsJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'fuel': _fuelEntries.map((f) => f.toJson()).toList(),
      'expenses': _expenseEntries.map((e) => e.toJson()).toList(),
      'maintenance': _maintenanceEntries.map((m) => m.toJson()).toList(),
    });
  }

  String exportAllDataAsJson() {
    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.databaseStorage,
      eventType: 'EXPORT_ALL_DATA',
      details: {'bikesCount': _bikes.length, 'ridesCount': _savedRides.length},
    );
    return const JsonEncoder.withIndent('  ').convert({
      'exportDate': DateTime.now().toIso8601String(),
      'appVersion': '1.0.0',
      'profile': {
        'riderName': _riderName,
        'riderPhone': _riderPhone,
      },
      'bikes': _bikes.map((b) => b.toJson()).toList(),
      'activeBikeId': _activeBike.id,
      'rides': _savedRides.map((r) => r.toJson()).toList(),
      'fuel': _fuelEntries.map((f) => f.toJson()).toList(),
      'expenses': _expenseEntries.map((e) => e.toJson()).toList(),
      'maintenance': _maintenanceEntries.map((m) => m.toJson()).toList(),
      'savedPlaces': PlacesService().savedPlaces.map((p) => p.toJson()).toList(),
      'preferences': {
        'accentColor': KtmTheme.colorToHex(_accentColor),
        'displayMode': _displayMode.name,
        'speedUnit': _speedUnit,
        'distanceUnit': _distanceUnit,
        'tempUnit': _tempUnit,
        'soundAlerts': _soundAlertsEnabled,
        'haptics': _hapticsEnabled,
        'autoRideRecording': _autoRideRecording,
        'currencySymbol': _currencySymbol,
      }
    });
  }

  int calculateLocalStorageBytes() {
    final ridesStr = jsonEncode(_savedRides.map((r) => r.toJson()).toList());
    final fuelStr = jsonEncode(_fuelEntries.map((f) => f.toJson()).toList());
    final expStr = jsonEncode(_expenseEntries.map((e) => e.toJson()).toList());
    final maintStr = jsonEncode(_maintenanceEntries.map((m) => m.toJson()).toList());
    final bikesStr = jsonEncode(_bikes.map((b) => b.toJson()).toList());
    final placesStr = jsonEncode(PlacesService().savedPlaces.map((p) => p.toJson()).toList());
    return ridesStr.length + fuelStr.length + expStr.length + maintStr.length + bikesStr.length + placesStr.length;
  }

  /// Imports and restores datasets from a JSON string (full backup, costs, or rides).
  /// [mode] controls whether records are safely merged into the existing database (default)
  /// or cleanly replace the matching categories present in the backup.
  /// Uses staged validation before committing so neither in-memory state nor SharedPreferences
  /// are partially mutated on invalid/failing imports.
  Map<String, int> importDatasetFromJson(
    String jsonString, {
    BackupImportMode mode = BackupImportMode.merge,
  }) {
    // 1. Capture complete pre-import snapshots for rollback safety
    final snapshotRides = List<RideRecord>.from(_savedRides);
    final snapshotFuel = List<FuelEntry>.from(_fuelEntries);
    final snapshotExpenses = List<ExpenseEntry>.from(_expenseEntries);
    final snapshotMaint = List<MaintenanceEntry>.from(_maintenanceEntries);
    final snapshotBikes = List<BikeProfile>.from(_bikes);
    final snapshotActiveBike = _activeBike;
    final snapshotRiderName = _riderName;
    final snapshotRiderPhone = _riderPhone;
    final snapshotPlaces = List<MapPlace>.from(PlacesService().savedPlaces);

    int importedRides = 0;
    int importedFuel = 0;
    int importedExpenses = 0;
    int importedMaint = 0;
    int importedBikes = 0;
    int importedSavedPlaces = 0;

    bool touchedRides = false;
    bool touchedFuel = false;
    bool touchedExpenses = false;
    bool touchedMaint = false;
    bool touchedBikes = false;
    bool touchedPlaces = false;
    bool touchedProfile = false;

    try {
      final dynamic decoded;
      try {
        decoded = jsonDecode(jsonString);
      } catch (e) {
        throw FormatException('Failed to parse backup JSON: $e');
      }

      if (decoded is! List && decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid backup dataset: root must be a JSON object or array');
      }

      // Stage 1: Parse and validate all sections into local staged collections without mutating state or prefs
      final stagedRides = List<RideRecord>.from(_savedRides);
      final stagedFuel = List<FuelEntry>.from(_fuelEntries);
      final stagedExpenses = List<ExpenseEntry>.from(_expenseEntries);
      final stagedMaint = List<MaintenanceEntry>.from(_maintenanceEntries);
      final stagedBikes = List<BikeProfile>.from(_bikes);
      BikeProfile stagedActiveBike = _activeBike;
      bool stagedActiveBikeNeedsSync = false;
      String? stagedRiderName;
      String? stagedRiderPhone;
      List<dynamic>? stagedSavedPlacesRaw;
      Map? stagedPrefs;

      if (decoded is List) {
        touchedRides = true;
        if (mode == BackupImportMode.overwrite) {
          stagedRides.clear();
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              stagedRides.add(RideRecord.fromJson(item));
              importedRides++;
            }
          }
        } else {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final ride = RideRecord.fromJson(item);
              final idx = stagedRides.indexWhere((r) => r.id == ride.id);
              if (idx >= 0) {
                stagedRides[idx] = ride;
              } else {
                stagedRides.add(ride);
                importedRides++;
              }
            }
          }
        }
      } else if (decoded is Map<String, dynamic>) {
        if (decoded.containsKey('profile') && decoded['profile'] is Map) {
          final profile = decoded['profile'] as Map;
          if (profile['riderName'] != null && profile['riderName'].toString().trim().isNotEmpty) {
            stagedRiderName = profile['riderName'].toString();
            touchedProfile = true;
          }
          if (profile['riderPhone'] != null && profile['riderPhone'].toString().trim().isNotEmpty) {
            stagedRiderPhone = profile['riderPhone'].toString();
            touchedProfile = true;
          }
        }

        if (decoded.containsKey('rides') && decoded['rides'] is List) {
          touchedRides = true;
          if (mode == BackupImportMode.overwrite) {
            stagedRides.clear();
            for (final item in decoded['rides']) {
              if (item is Map<String, dynamic>) {
                stagedRides.add(RideRecord.fromJson(item));
                importedRides++;
              }
            }
          } else {
            for (final item in decoded['rides']) {
              if (item is Map<String, dynamic>) {
                final ride = RideRecord.fromJson(item);
                final idx = stagedRides.indexWhere((r) => r.id == ride.id);
                if (idx >= 0) {
                  stagedRides[idx] = ride;
                } else {
                  stagedRides.add(ride);
                  importedRides++;
                }
              }
            }
          }
        }

        if (decoded.containsKey('fuel') && decoded['fuel'] is List) {
          touchedFuel = true;
          if (mode == BackupImportMode.overwrite) {
            stagedFuel.clear();
            for (final item in decoded['fuel']) {
              if (item is Map<String, dynamic>) {
                stagedFuel.add(FuelEntry.fromJson(item));
                importedFuel++;
              }
            }
          } else {
            for (final item in decoded['fuel']) {
              if (item is Map<String, dynamic>) {
                final fuel = FuelEntry.fromJson(item);
                final idx = stagedFuel.indexWhere((f) => f.id == fuel.id);
                if (idx >= 0) {
                  stagedFuel[idx] = fuel;
                } else {
                  stagedFuel.add(fuel);
                  importedFuel++;
                }
              }
            }
          }
        }

        if (decoded.containsKey('expenses') && decoded['expenses'] is List) {
          touchedExpenses = true;
          if (mode == BackupImportMode.overwrite) {
            stagedExpenses.clear();
            for (final item in decoded['expenses']) {
              if (item is Map<String, dynamic>) {
                stagedExpenses.add(ExpenseEntry.fromJson(item));
                importedExpenses++;
              }
            }
          } else {
            for (final item in decoded['expenses']) {
              if (item is Map<String, dynamic>) {
                final exp = ExpenseEntry.fromJson(item);
                final idx = stagedExpenses.indexWhere((e) => e.id == exp.id);
                if (idx >= 0) {
                  stagedExpenses[idx] = exp;
                } else {
                  stagedExpenses.add(exp);
                  importedExpenses++;
                }
              }
            }
          }
        }

        if (decoded.containsKey('maintenance') && decoded['maintenance'] is List) {
          touchedMaint = true;
          if (mode == BackupImportMode.overwrite) {
            stagedMaint.clear();
            for (final item in decoded['maintenance']) {
              if (item is Map<String, dynamic>) {
                stagedMaint.add(MaintenanceEntry.fromJson(item));
                importedMaint++;
              }
            }
          } else {
            for (final item in decoded['maintenance']) {
              if (item is Map<String, dynamic>) {
                final maint = MaintenanceEntry.fromJson(item);
                final idx = stagedMaint.indexWhere((m) => m.id == maint.id);
                if (idx >= 0) {
                  stagedMaint[idx] = maint;
                } else {
                  stagedMaint.add(maint);
                  importedMaint++;
                }
              }
            }
          }
        }

        if (decoded.containsKey('bikes') && decoded['bikes'] is List) {
          touchedBikes = true;
          if (mode == BackupImportMode.overwrite) {
            stagedBikes.clear();
            for (final item in decoded['bikes']) {
              if (item is Map<String, dynamic>) {
                stagedBikes.add(BikeProfile.fromJson(item));
                importedBikes++;
              }
            }
            final activeId = decoded['activeBikeId'] as String?;
            if (stagedBikes.isNotEmpty) {
              if (activeId != null && stagedBikes.any((b) => b.id == activeId)) {
                stagedActiveBike = stagedBikes.firstWhere((b) => b.id == activeId);
              } else {
                stagedActiveBike = stagedBikes.first;
              }
              stagedActiveBikeNeedsSync = true;
            } else {
              stagedActiveBike = BikeProfile.empty();
            }
          } else {
            for (final item in decoded['bikes']) {
              if (item is Map<String, dynamic>) {
                final bike = BikeProfile.fromJson(item);
                final idx = stagedBikes.indexWhere((b) => b.id == bike.id);
                if (idx >= 0) {
                  stagedBikes[idx] = bike;
                } else {
                  stagedBikes.add(bike);
                  importedBikes++;
                }
              }
            }
            if (stagedBikes.isNotEmpty && stagedActiveBike.id == 'unregistered') {
              stagedActiveBike = stagedBikes.first;
              stagedActiveBikeNeedsSync = true;
            }
          }
        }

        if (decoded.containsKey('savedPlaces') && decoded['savedPlaces'] is List) {
          stagedSavedPlacesRaw = decoded['savedPlaces'] as List<dynamic>;
          for (final item in stagedSavedPlacesRaw) {
            if (item is Map<String, dynamic>) {
              MapPlace.fromJson(item);
            }
          }
          touchedPlaces = true;
        }

        if (decoded.containsKey('preferences') && decoded['preferences'] is Map) {
          stagedPrefs = decoded['preferences'] as Map;
        }
      }

      // Stage 2: All sections validated — commit in-memory and persist cleanly
      if (stagedRiderName != null) {
        setRiderName(stagedRiderName);
      }
      if (stagedRiderPhone != null) {
        setRiderPhone(stagedRiderPhone);
      }
      if (touchedRides) {
        _savedRides = stagedRides;
        _saveRides();
      }
      if (touchedFuel) {
        _fuelEntries = stagedFuel;
        _saveFuelEntries();
      }
      if (touchedExpenses) {
        _expenseEntries = stagedExpenses;
        _saveExpenseEntries();
      }
      if (touchedMaint) {
        _maintenanceEntries = stagedMaint;
        _saveMaintenanceEntries();
      }
      if (touchedBikes) {
        _bikes = stagedBikes;
        _activeBike = stagedActiveBike;
        if (stagedActiveBikeNeedsSync) {
          navigationService.setActiveBike(_activeBike.id);
        }
        _saveBikes();
      }
      if (touchedPlaces && stagedSavedPlacesRaw != null) {
        importedSavedPlaces = PlacesService().restoreSavedPlaces(
          stagedSavedPlacesRaw,
          overwrite: mode == BackupImportMode.overwrite,
        );
      }
      if (stagedPrefs != null) {
        if (stagedPrefs['accentColor'] != null) {
          setAccentColor(KtmTheme.hexToColor(stagedPrefs['accentColor'].toString()));
        }
        if (stagedPrefs['displayMode'] != null) {
          final modeStr = stagedPrefs['displayMode'].toString();
          setDisplayMode(modeStr == 'system' ? ThemeMode.system : ThemeMode.dark);
        }
        if (stagedPrefs['speedUnit'] != null) {
          setSpeedUnit(stagedPrefs['speedUnit'].toString());
        }
        if (stagedPrefs['distanceUnit'] != null) {
          setDistanceUnit(stagedPrefs['distanceUnit'].toString());
        }
        if (stagedPrefs['tempUnit'] != null) {
          setTempUnit(stagedPrefs['tempUnit'].toString());
        }
        if (stagedPrefs['soundAlerts'] != null && stagedPrefs['soundAlerts'] is bool) {
          setSoundAlerts(stagedPrefs['soundAlerts'] as bool);
        }
        if (stagedPrefs['haptics'] != null && stagedPrefs['haptics'] is bool) {
          setHaptics(stagedPrefs['haptics'] as bool);
        }
        if (stagedPrefs['autoRideRecording'] != null && stagedPrefs['autoRideRecording'] is bool) {
          setAutoRideRecording(stagedPrefs['autoRideRecording'] as bool);
        }
        if (stagedPrefs['currencySymbol'] != null) {
          setCurrencySymbol(stagedPrefs['currencySymbol'].toString());
        }
      }

      DiagnosticService.instance.logEvent(
        category: DiagnosticCategory.databaseStorage,
        eventType: mode == BackupImportMode.overwrite ? 'IMPORT_DATASET_OVERWRITE' : 'IMPORT_DATASET_MERGE',
        details: {
          'mode': mode.name,
          'rides': importedRides,
          'fuel': importedFuel,
          'expenses': importedExpenses,
          'maintenance': importedMaint,
          'bikes': importedBikes,
          'savedPlaces': importedSavedPlaces,
        },
      );

      notifyListeners();
    } catch (e) {
      // Rollback both in-memory state and any touched SharedPreferences keys
      _savedRides = snapshotRides;
      _fuelEntries = snapshotFuel;
      _expenseEntries = snapshotExpenses;
      _maintenanceEntries = snapshotMaint;
      _bikes = snapshotBikes;
      _activeBike = snapshotActiveBike;
      _riderName = snapshotRiderName;
      _riderPhone = snapshotRiderPhone;
      if (touchedRides) _saveRides();
      if (touchedFuel) _saveFuelEntries();
      if (touchedExpenses) _saveExpenseEntries();
      if (touchedMaint) _saveMaintenanceEntries();
      if (touchedBikes) _saveBikes();
      if (touchedProfile) {
        setRiderName(snapshotRiderName);
        setRiderPhone(snapshotRiderPhone);
      }
      if (touchedPlaces) {
        PlacesService().restoreFromSnapshot(snapshotPlaces);
      }

      DiagnosticService.instance.logEvent(
        category: DiagnosticCategory.databaseStorage,
        eventType: 'IMPORT_DATASET_ERROR',
        details: {'mode': mode.name, 'error': e.toString()},
        severity: DiagnosticSeverity.error,
      );
      rethrow;
    }

    return {
      'rides': importedRides,
      'fuel': importedFuel,
      'expenses': importedExpenses,
      'maintenance': importedMaint,
      'bikes': importedBikes,
      'savedPlaces': importedSavedPlaces,
    };
  }

  Future<void> startScan() async {
    await bluetoothService.startScan();
  }

  Future<void> stopScan() async {
    await bluetoothService.stopScan();
  }

  Future<void> refreshBondedDevices() async {
    await bluetoothService.refreshBondedDevices();
  }

  Future<bool> connectBondedDevice(BondedDeviceInfo info) async {
    // 0. Registration Guard: Never attempt Bluetooth connection without a verified, registered bike
    if (!hasRegisteredBike || _activeBike.id == 'unregistered') {
      debugPrint('[AppState] connectBondedDevice blocked: No registered bike selected');
      return false;
    }

    // 1. Immediately stop any in-flight scan so the BLE radio is 100% dedicated to GATT connect & MTU exchange
    await bluetoothService.stopScan();

    _activeBike = _activeBike.copyWith(
      deviceName: info.name,
    );
    // Connect directly via proprietary KTM BCCU BLE (Native manages connection, handshake & auto-reconnect)
    await navigationService.connectBccu(info.address, info.name, _activeBike.id);
    notifyListeners();
    return true;
  }

  Future<void> reconnectBike() async {
    // 0. Registration Guard: Never attempt Bluetooth connection without a verified, registered bike
    if (!hasRegisteredBike || _activeBike.id == 'unregistered') {
      debugPrint('[AppState] reconnectBike blocked: No registered bike selected');
      return;
    }

    await bluetoothService.stopScan();
    final addr = navigationService.connectedDeviceAddress ?? ktmBondedDevice?.address;
    final name = navigationService.connectedDeviceName ?? ktmBondedDevice?.name ?? _activeBike.deviceName;
    if (addr != null && addr.isNotEmpty) {
      await navigationService.connectBccu(addr, name, _activeBike.id);
    } else {
      await refreshBondedDevices();
      final ktm = ktmBondedDevice;
      if (ktm != null) {
        await navigationService.connectBccu(ktm.address, ktm.name, _activeBike.id);
      }
    }
    notifyListeners();
  }

  Future<bool> connectDevice(BluetoothDevice device) async {
    // 0. Registration Guard: Never attempt Bluetooth connection without a verified, registered bike
    if (!hasRegisteredBike || _activeBike.id == 'unregistered') {
      debugPrint('[AppState] connectDevice blocked: No registered bike selected');
      return false;
    }

    // 1. Immediately stop any in-flight scan
    await bluetoothService.stopScan();

    final devName = device.platformName.isNotEmpty ? device.platformName : device.remoteId.str;
    _activeBike = _activeBike.copyWith(
      deviceName: devName,
    );

    // Prevent dual-connection collisions: disconnect any generic FlutterBluePlus GATT handle
    if (bluetoothService.connectedDevice != null) {
      await bluetoothService.disconnect();
    }

    // Native KtmBccuBleManager is the single authoritative GATT owner for KTM BCCU communication
    await navigationService.connectBccu(device.remoteId.str, devName, _activeBike.id);
    notifyListeners();
    return true;
  }

  Future<void> disconnectDevice() async {
    _hasSentWelcomeThisSession = false;
    await navigationService.disconnectBccu();
    await navigationService.clearTftMediaNavigation();
    await navigationService.clearBccuTurn();
    await bluetoothService.disconnect();
    notifyListeners();
  }

  Future<void> turnOnBluetooth() async {
    await bluetoothService.turnOnBluetooth();
  }

  Future<void> openBluetoothSettings() async {
    await bluetoothService.openBluetoothSettings();
  }

  bool get isBluetoothPermanentlyDenied => bluetoothService.isPermanentlyDenied;

  Future<bool> openBluetoothAppSettings() async {
    return await bluetoothService.openAppSettingsPage();
  }

  Future<bool> requestBluetoothPermissions() async {
    return await bluetoothService.requestPermissions();
  }

  Future<bool> launchNavigation(String destination) async {
    return await navigationService.launchGoogleMaps(destination);
  }

  Future<void> openNotificationSettings() async {
    await navigationService.openNotificationSettings();
  }

  Future<void> openAppDetailsSettings() async {
    await navigationService.openAppDetailsSettings();
  }

  Future<void> checkNotificationAccess() async {
    await navigationService.checkNotificationAccess();
  }

  bool _isSimulationActive = false;
  bool get isSimulationActive => _isSimulationActive;

  void simulateTestTurnOnTft() {
    _isSimulationActive = true;
    final testNav = const NavigationData(
      navigationActive: true,
      turnDirection: 'left',
      distanceFormatted: '100 m',
      distanceMeters: 100,
      roadName: 'Anna Salai (KTM Duke Test)',
      instruction: 'Turn Left onto Anna Salai',
      tftTransmissionStatus: 'Transmitting to Duke TFT Display via AVRCP & BLE',
      dataAvailable: true,
    );
    navigationService.setSimulatedNavigation(testNav);
    bluetoothService.sendNavigationToTft(testNav);
    navigationService.updateTftMediaNavigation('↰ In 100m Turn Left', 'Anna Salai • KTM TFT Test');
    navigationService.sendBccuTurn(
      instruction: testNav.conciseInstruction,
      distance: testNav.distanceFormatted ?? '',
      road: testNav.roadName,
      direction: testNav.turnDirection,
    );
    notifyListeners();
  }

  void clearTestTurnOnTft() {
    _isSimulationActive = false;
    navigationService.clearTftMediaNavigation();
    navigationService.clearBccuTurn();
    navigationService.queryActiveNavigation();
    notifyListeners();
  }

  void resetServiceReminder(String id) {
    _serviceReminders = _serviceReminders.map((s) {
      if (s.id == id) {
        return s.copyWith(
          status: 'Serviced • Next due in 5,000 km',
          urgent: false,
          percentage: 0.1,
          dueOdometer: _activeBike.odometer + 5000,
        );
      }
      return s;
    }).toList();
    notifyListeners();
  }

  void addFuelLog(double litres, double cost, int odo) {
    addFuelEntry(
      quantityLitres: litres,
      totalAmount: cost,
      odometerKm: odo,
      isFullTank: true,
      createdAt: DateTime.now(),
      stationName: 'IndianOil',
      notes: 'Fuel Refill',
    );
  }

  void triggerEmergencySos() {
    _isSosActive = true;
    _sosCountdown = 10;
    notifyListeners();

    _sosTimer?.cancel();
    _sosTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_sosCountdown > 1) {
        _sosCountdown--;
        notifyListeners();
      } else {
        _isSosActive = false;
        _sosCountdown = 10;
        timer.cancel();
        notifyListeners();
      }
    });
  }

  void cancelEmergencySos() {
    _sosTimer?.cancel();
    _isSosActive = false;
    _sosCountdown = 10;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // RIDE HISTORY PERSISTENCE & MANAGEMENT
  // ---------------------------------------------------------------------------

  Future<void> _loadPersistedRides() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final jsonStr = prefs.getString(_userKey('ktm_saved_rides_v1'));
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final List<dynamic> list = jsonDecode(jsonStr);
        _savedRides = list.map((e) => RideRecord.fromJson(e as Map<String, dynamic>)).toList();
        notifyListeners();
      }

      // Recover any interrupted active ride checkpoint
      final checkpoint = await rideTrackingService.getActiveRideCheckpoint();
      if (checkpoint != null) {
        final dist = (checkpoint['distanceKm'] as num?)?.toDouble() ?? 0.0;
        final dur = (checkpoint['durationSeconds'] as num?)?.toInt() ?? 0;
        final startMs = (checkpoint['startTimeMs'] as num?)?.toInt() ?? 0;
        final dest = (checkpoint['destination'] as String?) ?? '';
        final bikeId = (checkpoint['bikeId'] as String?) ?? _activeBike.id;
        final checkpointRideId = 'ride_$startMs';

        // Check if not already saved
        if (dist >= 0.05 && startMs > 0 && !_savedRides.any((r) => r.id == checkpointRideId)) {
          final recoveredRide = RideRecord(
            id: checkpointRideId,
            bikeId: bikeId,
            startTimestamp: DateTime.fromMillisecondsSinceEpoch(startMs),
            endTimestamp: DateTime.now(),
            startLatitude: 0.0,
            startLongitude: 0.0,
            endLatitude: 0.0,
            endLongitude: 0.0,
            startLocationName: 'Start Point',
            endLocationName: dest.isNotEmpty ? dest : 'Auto Recovered Trip',
            distanceKm: dist,
            durationSeconds: dur,
            avgSpeedKmh: dur > 0 ? double.parse((dist / (dur / 3600.0)).toStringAsFixed(1)) : 0.0,
            topSpeedKmh: (checkpoint['topSpeedKmh'] as num?)?.toDouble() ?? 0.0,
            recordingType: 'automatic',
            routePoints: const [],
          );
          _savedRides.insert(0, recoveredRide);
          await _saveRides();
          notifyListeners();
        }
        rideTrackingService.cancelRecording();
      }
    } catch (e) {
      debugPrint('Error loading saved rides: $e');
    }
  }

  Future<void> _saveRides() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await _ensureAuthScopeReady(prefs)) return;
      final jsonStr = jsonEncode(_savedRides.map((e) => e.toJson()).toList());
      await prefs.setString(_userKey('ktm_saved_rides_v1'), jsonStr);
    } catch (e) {
      debugPrint('Error saving rides: $e');
    }
  }

  Future<void> saveRideRecord(RideRecord ride) async {
    _savedRides.removeWhere((r) => r.id == ride.id);
    _savedRides.insert(0, ride);
    await _saveRides();
    notifyListeners();
  }

  Future<void> deleteRideRecord(String rideId) async {
    _savedRides.removeWhere((r) => r.id == rideId);
    await _saveRides();
    notifyListeners();
  }

  Future<bool> startManualRide() async {
    await startNativeGpsTracking();
    final ok = rideTrackingService.startManualRecording(bikeId: _activeBike.id);
    notifyListeners();
    return ok;
  }

  Future<RideRecord?> stopManualRide({
    String? startLocationName,
    String? endLocationName,
  }) async {
    final ride = rideTrackingService.stopAndFinalizeRide(
      startLocationName: startLocationName,
      endLocationName: endLocationName,
    );
    if (ride != null) {
      await saveRideRecord(ride);
    }
    if (!isBtConnected) {
      await stopNativeGpsTracking();
    }
    notifyListeners();
    return ride;
  }

  void cancelManualRide() {
    rideTrackingService.cancelRecording();
    notifyListeners();
  }

  @visibleForTesting
  void feedGpsLocationForTesting(GpsPoint sample, {bool skipFreshnessCheck = true}) {
    _processIncomingLocation(
      lat: sample.latitude,
      lon: sample.longitude,
      alt: sample.altitude,
      speed: sample.speedKmh,
      accuracy: sample.accuracyMeters,
      timestampMs: sample.timestamp.millisecondsSinceEpoch,
      provider: 'test',
      skipFreshnessCheck: skipFreshnessCheck,
    );
  }

  @visibleForTesting
  void seedSampleRidesForTesting() {
    _savedRides = [
      RideRecord(
        id: 'test-ride-1',
        bikeId: 'bike-1',
        startTimestamp: DateTime(2026, 4, 12, 10, 0),
        endTimestamp: DateTime(2026, 4, 12, 12, 15),
        distanceKm: 120.0,
        durationSeconds: 8100, // 2h 15m
        avgSpeedKmh: 53.3,
        topSpeedKmh: 110.0,
        startLocationName: 'Chennai',
        endLocationName: 'Pondicherry',
        recordingType: 'automatic',
      ),
      RideRecord(
        id: 'test-ride-2',
        bikeId: 'bike-1',
        startTimestamp: DateTime(2026, 4, 5, 8, 0),
        endTimestamp: DateTime(2026, 4, 5, 11, 40),
        distanceKm: 210.0,
        durationSeconds: 13200, // 3h 40m
        avgSpeedKmh: 57.2,
        topSpeedKmh: 124.0,
        startLocationName: 'Coimbatore',
        endLocationName: 'Ooty',
        recordingType: 'manual',
      ),
    ];
    notifyListeners();
  }

  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    AuthService.instance.removeListener(_onAuthServiceChanged);
    _sosTimer?.cancel();
    _gpsSubscription?.cancel();
    rideTrackingService.removeListener(_onRideTrackerChanged);
    rideTrackingService.dispose();
    bluetoothService.removeListener(_onServiceChanged);
    navigationService.removeListener(_onServiceChanged);
    voiceAssistant.removeListener(notifyListeners);
    bluetoothService.dispose();
    navigationService.dispose();
    voiceAssistant.dispose();
    super.dispose();
  }
}
