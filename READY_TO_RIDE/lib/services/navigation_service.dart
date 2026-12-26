import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/navigation_data.dart';
import 'diagnostic_service.dart';

class NavigationService extends ChangeNotifier {
  static const MethodChannel _methodChannel = MethodChannel('com.readytonavigate.app/navigation');
  static const EventChannel _eventChannel = EventChannel('com.readytonavigate.app/navigation_events');
  static const EventChannel _bccuEventChannel = EventChannel('com.readytonavigate.app/bccu_events');

  bool _isNotificationAccessGranted = false;
  NavigationData _currentNavigation = const NavigationData();
  StreamSubscription? _navigationSubscription;
  StreamSubscription? _bccuSubscription;

  String _bccuState = 'DISCONNECTED';
  String _bccuMessage = '';
  String? _connectedDeviceAddress;
  String? _connectedDeviceName;
  String? _stableIdentity;
  String? _bikeId;
  bool _lastBikeSyncSucceeded = true;
  bool _explicitDisconnect = false;
  bool _isDisposed = false;

  bool get isNotificationAccessGranted => _isNotificationAccessGranted;
  NavigationData get currentNavigation => _currentNavigation;

  @visibleForTesting
  void setNotificationAccessGrantedForTesting(bool granted) {
    _isNotificationAccessGranted = granted;
    notifyListeners();
  }

  @visibleForTesting
  void setBccuStateForTesting(String state, [String? address, String? name, String? stableId, String? bikeId]) {
    _bccuState = state;
    if (address != null) _connectedDeviceAddress = address;
    if (name != null) _connectedDeviceName = name;
    if (stableId != null) _stableIdentity = stableId;
    if (bikeId != null) _bikeId = bikeId;
    notifyListeners();
  }
  @visibleForTesting
  void setExplicitDisconnectForTesting(bool value) {
    _explicitDisconnect = value;
    notifyListeners();
  }

  bool get isNavigationActive => _currentNavigation.navigationActive;
  bool get explicitDisconnect => _explicitDisconnect;
  String get bccuState => _bccuState;
  String get bccuMessage => _bccuMessage;
  String? get connectedDeviceAddress => _connectedDeviceAddress;
  String? get connectedDeviceName => _connectedDeviceName;
  String? get stableIdentity => _stableIdentity;
  String? get bikeId => _bikeId;
  bool get lastBikeSyncSucceeded => _lastBikeSyncSucceeded;
  bool get isBccuAuthenticated => _bccuState == 'AUTHENTICATED' || _bccuState == 'CONNECTED';
  bool get isBccuConnected => _bccuState == 'CONNECTED' || _bccuState == 'AUTHENTICATED';
  bool get isBccuWaitingUser =>
      _bccuState == 'REGISTRATION_PENDING' ||
      _bccuState == 'HANDSHAKE_WAITING_FOR_DASH_CONFIRMATION' ||
      _bccuState == 'WAITING_USER';
  bool get isBccuReconnecting => _bccuState == 'RECONNECTING';
  bool get isBccuConnecting =>
      _bccuState == 'CONNECTING' ||
      _bccuState == 'DISCOVERING_SERVICES' ||
      _bccuState == 'AUTHENTICATING';
  bool get isBccuError => _bccuState == 'ERROR';

  NavigationService() {
    _init();
  }

  Future<void> _init() async {
    await checkNotificationAccess();
    _startListening();
    _startBccuListening();
    await queryBccuState();
    await queryActiveNavigation();
  }

  /// Checks if notification access permission is granted on Android
  Future<bool> checkNotificationAccess() async {
    try {
      final bool granted = await _methodChannel.invokeMethod('isNotificationAccessGranted') ?? false;
      _isNotificationAccessGranted = granted;
      notifyListeners();
      if (granted && !_currentNavigation.navigationActive) {
        await queryActiveNavigation();
      }
      return granted;
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error checking notification access: $e');
      _isNotificationAccessGranted = false;
      notifyListeners();
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Directs user to Android Notification Access Settings
  Future<void> openNotificationSettings() async {
    try {
      await _methodChannel.invokeMethod('openNotificationSettings');
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error opening notification settings: $e');
    }
  }

  /// Directs user to Android Location Settings
  Future<void> openLocationSettings() async {
    try {
      await _methodChannel.invokeMethod('openLocationSettings');
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error opening location settings: $e');
    }
  }

  /// Checks if battery optimization is ignored on Android (exempt from Doze mode)
  Future<bool> checkBatteryOptimizationIgnored() async {
    try {
      final bool ignored = await _methodChannel.invokeMethod('isBatteryOptimizationIgnored') ?? false;
      return ignored;
    } catch (_) {
      return true;
    }
  }

  /// Directs user to Android Battery Optimization Settings
  Future<void> openBatteryOptimizationSettings() async {
    try {
      await _methodChannel.invokeMethod('openBatteryOptimizationSettings');
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error opening battery settings: $e');
    }
  }

  /// Directs user to Android Bluetooth Settings
  Future<void> openBluetoothSettings() async {
    try {
      await _methodChannel.invokeMethod('openBluetoothSettings');
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error opening bluetooth settings: $e');
    }
  }

  /// Checks if location permission (fine or coarse) is granted
  Future<bool> checkLocationPermission() async {
    try {
      final bool granted = await _methodChannel.invokeMethod('isLocationPermissionGranted') ?? false;
      return granted;
    } catch (_) {
      return false;
    }
  }

  /// Checks if background location is granted
  Future<bool> checkBackgroundLocationPermission() async {
    try {
      final bool granted = await _methodChannel.invokeMethod('isBackgroundLocationGranted') ?? false;
      return granted;
    } catch (_) {
      return false;
    }
  }

  /// Checks if nearby devices (BLUETOOTH_SCAN, CONNECT) is granted
  Future<bool> checkNearbyDevicesPermission() async {
    try {
      final bool granted = await _methodChannel.invokeMethod('isNearbyDevicesGranted') ?? false;
      return granted;
    } catch (_) {
      return false;
    }
  }

  /// Checks if Android 13+ POST_NOTIFICATIONS is granted
  Future<bool> checkNotificationPermission() async {
    try {
      final bool granted = await _methodChannel.invokeMethod('isNotificationPermissionGranted') ?? false;
      return granted;
    } catch (_) {
      return false;
    }
  }

  /// Opens App Details Settings (useful when Android 13+ restricts Notification Access)
  Future<void> openAppDetailsSettings() async {
    try {
      await _methodChannel.invokeMethod('openAppDetailsSettings');
    } on PlatformException catch (e) {
      debugPrint('NavigationService: error opening app details settings: $e');
    }
  }

  /// Queries current state of BCCU BLE manager
  Future<void> queryBccuState() async {
    try {
      final dynamic raw = await _methodChannel.invokeMethod('getBccuState');
      if (raw is Map) {
        _bccuState = (raw['state'] ?? 'DISCONNECTED').toString();
        _connectedDeviceAddress = (raw['deviceAddress'] ?? '').toString();
        _connectedDeviceName = (raw['deviceName'] ?? '').toString();
        _stableIdentity = (raw['stableIdentity'] ?? '').toString();
        final nativeBikeId = (raw['bikeId'] ?? '').toString();
        if (nativeBikeId.isNotEmpty) {
          _bikeId = nativeBikeId;
        }
        _explicitDisconnect = raw['explicitDisconnect'] == true;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('NavigationService: queryBccuState error: $e');
    }
  }

  /// Queries if Google Maps navigation is already actively running
  Future<void> queryActiveNavigation() async {
    try {
      final dynamic raw = await _methodChannel.invokeMethod('queryActiveNavigation');
      if (raw is Map) {
        final navData = NavigationData.fromGoogleMapsNotification(raw);
        _currentNavigation = navData;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('NavigationService: queryActiveNavigation error: $e');
    }
  }

  /// Updates KTM TFT display via Bluetooth AVRCP / MediaSession
  Future<void> updateTftMediaNavigation(String title, String subtitle) async {
    try {
      await _methodChannel.invokeMethod('updateTftMediaNavigation', {
        'title': title,
        'subtitle': subtitle,
      });
    } catch (e) {
      debugPrint('NavigationService: updateTftMediaNavigation error: $e');
    }
  }

  /// Sets simulated navigation data for instant TFT testing
  void setSimulatedNavigation(NavigationData data) {
    _currentNavigation = data;
    notifyListeners();
  }

  /// Clears navigation on the motorcycle TFT display
  Future<void> clearTftMediaNavigation() async {
    try {
      await _methodChannel.invokeMethod('clearTftMediaNavigation');
    } catch (e) {
      debugPrint('NavigationService: clearTftMediaNavigation error: $e');
    }
  }

  /// Sends personalized welcome message to motorcycle TFT display via AVRCP & BCCU BLE
  Future<void> sendTftWelcomeMessage(String riderName, {bool showRiderName = true}) async {
    try {
      await _methodChannel.invokeMethod('sendTftWelcomeMessage', {
        'riderName': riderName.trim(),
        'showRiderName': showRiderName,
      });
      DiagnosticService.instance.logEvent(
        category: DiagnosticCategory.bluetooth,
        eventType: 'TFT_WELCOME_SENT',
        details: {
          'riderName': riderName.trim().isNotEmpty ? riderName.trim() : 'Rider',
          'showRiderName': showRiderName,
        },
      );
    } catch (e) {
      debugPrint('NavigationService: sendTftWelcomeMessage error: $e');
    }
  }

  /// Updates whether the rider name is displayed on the TFT standby welcome screen
  Future<void> setTftWelcomeVisibility(bool showRiderName, String riderName) async {
    try {
      await _methodChannel.invokeMethod('setTftWelcomeVisibility', {
        'showRiderName': showRiderName,
        'riderName': riderName.trim(),
      });
    } catch (e) {
      debugPrint('NavigationService: setTftWelcomeVisibility error: $e');
    }
  }

  /// Listens to Google Maps notification events relayed from KtmNavListenerService
  void _startListening() {
    try {
      _navigationSubscription = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map) {
            final navData = NavigationData.fromGoogleMapsNotification(event);
            _currentNavigation = navData;
            notifyListeners();
            if (navData.navigationActive) {
              DiagnosticService.instance.logEvent(
                category: DiagnosticCategory.navigation,
                eventType: 'TURN_UPDATE',
                details: {'direction': navData.turnDirection, 'distance': navData.distanceFormatted ?? ''},
              );
            }
          }
        },
        onError: (dynamic error) {
          debugPrint('NavigationService stream error: $error');
        },
      );
    } catch (e) {
      debugPrint('NavigationService: EventChannel not available in current environment: $e');
    }
  }

  /// Connects to KTM Gen-3 BCCU BLE service (UUID 71ced1ac-0700-44f5-9454-806ff70b3e02)
  Future<void> connectBccu(String address, [String? name, String? bikeId, bool auto = false]) async {
    try {
      if (!auto) {
        _explicitDisconnect = false;
      }
      await _methodChannel.invokeMethod('connectBccu', {
        'address': address,
        if (name != null && name.isNotEmpty) 'name': name,
        if (bikeId != null && bikeId.isNotEmpty) 'bikeId': bikeId,
        'auto': auto,
      });
    } catch (e) {
      debugPrint('NavigationService: connectBccu error: $e');
    }
  }

  /// Disconnects from KTM Gen-3 BCCU BLE
  Future<void> disconnectBccu() async {
    try {
      _explicitDisconnect = true;
      await _methodChannel.invokeMethod('disconnectBccu');
    } catch (e) {
      debugPrint('NavigationService: disconnectBccu error: $e');
    }
  }

  /// Sets active bike profile on native side to enforce per-bike isolation.
  /// Returns true only if the native MethodChannel call succeeded.
  Future<bool> setActiveBike(String bikeId) async {
    try {
      final result = await _methodChannel.invokeMethod<dynamic>('setActiveBike', {'bikeId': bikeId});
      if (result == false) {
        _lastBikeSyncSucceeded = false;
        debugPrint('NavigationService: setActiveBike rejected by native for bikeId=$bikeId');
        if (!_isDisposed) notifyListeners();
        return false;
      }
      _bikeId = bikeId;
      _lastBikeSyncSucceeded = true;
      if (!_isDisposed) notifyListeners();
      return true;
    } catch (e) {
      _lastBikeSyncSucceeded = false;
      debugPrint('NavigationService: setActiveBike error: $e');
      if (!_isDisposed) notifyListeners();
      return false;
    }
  }

  /// Sends AES-encrypted Turn packet to KTM Duke TFT display
  Future<void> sendBccuTurn({
    required String instruction,
    required String distance,
    required String road,
    String? direction,
    String? destinationEta,
    String? destinationDistance,
  }) async {
    try {
      await _methodChannel.invokeMethod('sendBccuTurn', {
        'instruction': instruction,
        'distance': distance,
        'road': road,
        'direction': direction ?? '',
        'destinationEta': destinationEta ?? '',
        'destinationDistance': destinationDistance ?? '',
      });
    } catch (e) {
      debugPrint('NavigationService: sendBccuTurn error: $e');
    }
  }

  /// Starts native background navigation service with route parameters
  Future<void> startBackgroundNavigation({
    required String destination,
    required double destLat,
    required double destLng,
    required List<Map<String, dynamic>> steps,
    String initialDistance = '',
    String initialEta = '',
  }) async {
    try {
      await _methodChannel.invokeMethod('startBackgroundNavigation', {
        'destination': destination,
        'destLat': destLat,
        'destLng': destLng,
        'steps': steps,
        'initialDistance': initialDistance,
        'initialEta': initialEta,
      });
    } catch (e) {
      debugPrint('NavigationService: startBackgroundNavigation error: $e');
    }
  }

  /// Stops native background navigation service
  Future<void> stopBackgroundNavigation() async {
    try {
      await _methodChannel.invokeMethod('stopBackgroundNavigation');
    } catch (e) {
      debugPrint('NavigationService: stopBackgroundNavigation error: $e');
    }
  }

  /// Clears navigation on KTM Duke TFT display
  Future<void> clearBccuTurn() async {
    try {
      await _methodChannel.invokeMethod('clearBccuTurn');
    } catch (e) {
      debugPrint('NavigationService: clearBccuTurn error: $e');
    }
  }

  /// Listens to KTM Gen-3 BCCU BLE state changes (Handshake, Pairing, Ready)
  void _startBccuListening() {
    try {
      _bccuSubscription = _bccuEventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is Map) {
            _bccuState = event['state'] as String? ?? 'DISCONNECTED';
            _bccuMessage = event['message'] as String? ?? '';
            final addr = event['deviceAddress'] as String?;
            if (addr != null && addr.isNotEmpty) {
              _connectedDeviceAddress = addr;
            }
            final devName = event['deviceName'] as String?;
            if (devName != null && devName.isNotEmpty) {
              _connectedDeviceName = devName;
            }
            final stableId = event['stableIdentity'] as String?;
            if (stableId != null && stableId.isNotEmpty) {
              _stableIdentity = stableId;
            }
            final bId = event['bikeId'] as String?;
            if (bId != null && bId.isNotEmpty) {
              _bikeId = bId;
            }
            if (event.containsKey('explicitDisconnect')) {
              _explicitDisconnect = event['explicitDisconnect'] == true;
            }
            notifyListeners();
          }
        },
        onError: (dynamic error) {
          debugPrint('NavigationService bccu stream error: $error');
        },
      );
    } catch (e) {
      debugPrint('NavigationService: BCCU EventChannel not available: $e');
    }
  }

  /// Launches Google Maps navigation to a specific destination
  Future<bool> launchGoogleMaps(String destination) async {
    final query = destination.trim().isEmpty ? 'KTM Service Center' : destination.trim();
    final googleNavUri = Uri.parse('google.navigation:q=${Uri.encodeComponent(query)}&mode=d');
    final webUri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(query)}&travelmode=two_wheeler');

    try {
      if (await canLaunchUrl(googleNavUri)) {
        await launchUrl(googleNavUri, mode: LaunchMode.externalApplication);
        return true;
      } else {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
        return true;
      }
    } catch (e) {
      debugPrint('NavigationService: launchUrl failed: $e');
      try {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  /// Manual update method for testing or fixtures
  @visibleForTesting
  void updateNavigationData(NavigationData data) {
    _currentNavigation = data;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _navigationSubscription?.cancel();
    _bccuSubscription?.cancel();
    super.dispose();
  }
}
