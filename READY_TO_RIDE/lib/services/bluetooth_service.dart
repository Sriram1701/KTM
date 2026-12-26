import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'app_permission_service.dart';
import '../models/navigation_data.dart';
import 'diagnostic_service.dart';
import 'telemetry_service.dart';

enum RealBluetoothState {
  bluetoothOff,
  permissionRequired,
  bluetoothOn,
  scanning,
  noDevicesFound,
  deviceFound,
  pairing,
  connecting,
  connected,
  unsupportedDevice,
  error,
  disconnected,
}

class DiagnosticLogEntry {
  final DateTime timestamp;
  final String level; // 'INFO', 'WARN', 'ERROR', 'GATT'
  final String message;

  DiagnosticLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class BondedDeviceInfo {
  final String name;
  final String address;
  final bool isKtm;
  final BluetoothDevice? bleDevice;
  final int type;
  final int bondState;

  BondedDeviceInfo({
    required this.name,
    required this.address,
    required this.isKtm,
    this.bleDevice,
    this.type = 0,
    this.bondState = 12,
  });

  static bool isKtmName(String rawName) {
    if (rawName.trim().isEmpty) return false;
    final lower = rawName.toLowerCase().trim();
    final clean = lower.replaceAll(RegExp(r'[\s\-_]+'), '');

    return lower.contains('ktm') ||
        lower.contains('duke') ||
        lower.contains('rc') ||
        lower.contains('adventure') ||
        lower.contains('my ride') ||
        lower.contains('sdr') ||
        lower.contains('jodu') ||
        RegExp(r'^ktm\w*', caseSensitive: false).hasMatch(clean) ||
        RegExp(r'^jodu\w*', caseSensitive: false).hasMatch(clean);
  }
}

class KtmBluetoothManager extends ChangeNotifier {
  static const MethodChannel _navChannel = MethodChannel('com.readytonavigate.app/navigation');

  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _isScanning = false;
  bool _isConnecting = false;
  List<ScanResult> _scanResults = [];
  List<BondedDeviceInfo> _bondedDevices = [];
  BluetoothDevice? _connectedDevice;
  String? _connectedDeviceCustomName;
  BluetoothConnectionState _deviceConnectionState = BluetoothConnectionState.disconnected;
  List<BluetoothService> _discoveredServices = [];

  bool _permissionsGranted = false;
  bool _isPermanentlyDenied = false;
  bool _isInitialized = false;
  String? _lastError;
  final List<DiagnosticLogEntry> _diagnosticLogs = [];
  StreamSubscription? _adapterStateSubscription;
  StreamSubscription? _scanResultsSubscription;
  Timer? _webScanTimer;
  StreamSubscription? _isScanningSubscription;
  StreamSubscription? _connectionStateSubscription;

  // Getters
  BluetoothAdapterState get adapterState => _adapterState;
  bool get isScanning => _isScanning;
  bool get isConnecting => _isConnecting;
  List<ScanResult> get scanResults => _scanResults;
  List<BondedDeviceInfo> get bondedDevices => List.unmodifiable(_bondedDevices);
  BluetoothDevice? get connectedDevice => _connectedDevice;
  BluetoothConnectionState get deviceConnectionState => _deviceConnectionState;
  List<BluetoothService> get discoveredServices => _discoveredServices;
  bool get permissionsGranted => _permissionsGranted;
  bool get isPermanentlyDenied => _isPermanentlyDenied;
  bool get isInitialized => _isInitialized;
  String? get lastError => _lastError;
  List<DiagnosticLogEntry> get diagnosticLogs => List.unmodifiable(_diagnosticLogs);

  @visibleForTesting
  void setPermissionsGrantedForTesting(bool granted) {
    _permissionsGranted = granted;
    notifyListeners();
  }

  @visibleForTesting
  void setPermanentlyDeniedForTesting(bool permanentlyDenied) {
    _isPermanentlyDenied = permanentlyDenied;
    notifyListeners();
  }

  @visibleForTesting
  void setConnectedForTesting(bool connected) {
    _deviceConnectionState = connected ? BluetoothConnectionState.connected : BluetoothConnectionState.disconnected;
    if (connected) {
      _connectedDevice = BluetoothDevice.fromId('C4:4F:33:11:22:33');
    } else {
      _connectedDevice = null;
    }
    notifyListeners();
  }

  @visibleForTesting
  void setAdapterStateForTesting(BluetoothAdapterState state) {
    _adapterState = state;
    notifyListeners();
  }

  @visibleForTesting
  void setScanResultsForTesting(List<ScanResult> results) {
    _scanResults = results;
    notifyListeners();
  }

  @visibleForTesting
  void setBondedDevicesForTesting(List<BondedDeviceInfo> devices) {
    _bondedDevices = devices;
    notifyListeners();
  }

  BondedDeviceInfo? get ktmBondedDevice {
    for (final d in _bondedDevices) {
      if (d.isKtm) return d;
    }
    return null;
  }

  bool get isConnected =>
      _deviceConnectionState == BluetoothConnectionState.connected && _connectedDevice != null;

  String get connectedDeviceDisplayName {
    if (_connectedDevice != null) {
      return _connectedDevice!.platformName.isNotEmpty
          ? _connectedDevice!.platformName
          : (_connectedDeviceCustomName ?? _connectedDevice!.remoteId.str);
    }
    if (_connectedDeviceCustomName != null) {
      return _connectedDeviceCustomName!;
    }
    return 'Disconnected';
  }

  RealBluetoothState get currentState {
    if (!_permissionsGranted) {
      return RealBluetoothState.permissionRequired;
    }
    if (_adapterState != BluetoothAdapterState.on) {
      return RealBluetoothState.bluetoothOff;
    }
    if (_isConnecting) {
      return RealBluetoothState.connecting;
    }
    if (isConnected) {
      return RealBluetoothState.connected;
    }
    if (_isScanning) {
      return RealBluetoothState.scanning;
    }
    if (_scanResults.isEmpty && _bondedDevices.isEmpty) {
      return RealBluetoothState.bluetoothOn;
    }
    return RealBluetoothState.deviceFound;
  }

  String get statusDisplayString {
    switch (currentState) {
      case RealBluetoothState.permissionRequired:
        return 'Permission Required';
      case RealBluetoothState.bluetoothOff:
        return 'Bluetooth Off';
      case RealBluetoothState.scanning:
        return 'Scanning for Devices...';
      case RealBluetoothState.noDevicesFound:
        return 'No Devices Found';
      case RealBluetoothState.deviceFound:
        final count = _scanResults.length + _bondedDevices.length;
        return 'Devices Available ($count)';
      case RealBluetoothState.pairing:
        return 'Pairing...';
      case RealBluetoothState.connecting:
        return 'Connecting...';
      case RealBluetoothState.connected:
        return 'Connected: $connectedDeviceDisplayName';
      case RealBluetoothState.unsupportedDevice:
        return 'Unsupported Device';
      case RealBluetoothState.error:
        return 'Error: ${_lastError ?? "Unknown"}';
      case RealBluetoothState.disconnected:
        return 'Disconnected';
      case RealBluetoothState.bluetoothOn:
        return 'Bluetooth Ready (Tap Scan)';
    }
  }

  KtmBluetoothManager() {
    _init();
  }

  void log(String level, String message) {
    final entry = DiagnosticLogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: message,
    );
    _diagnosticLogs.insert(0, entry);
    if (_diagnosticLogs.length > 100) {
      _diagnosticLogs.removeLast();
    }
    notifyListeners();

    // Route to READY TO NAVIGATE Central Diagnostic System
    final severity = level == 'ERROR'
        ? DiagnosticSeverity.error
        : (level == 'WARN' ? DiagnosticSeverity.warning : DiagnosticSeverity.info);
    final category = level == 'GATT'
        ? DiagnosticCategory.tftGatt
        : DiagnosticCategory.bluetooth;

    DiagnosticService.instance.logEvent(
      category: category,
      eventType: level == 'GATT' ? 'GATT_COMMUNICATION' : 'BLE_$level',
      severity: severity,
      details: {'message': message},
    );
  }

  Future<void> _init() async {
    log('INFO', 'Initializing Bluetooth Service subsystem.');

    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      log('INFO', 'Web or headless test environment detected: skipping hardware BLE platform bindings.');
      _adapterState = BluetoothAdapterState.on;
      _permissionsGranted = true;
      _isInitialized = true;
      return;
    }

    try {
      final isSupported = await FlutterBluePlus.isSupported;
      if (!isSupported) {
        log('WARN', 'Bluetooth is not supported on this hardware platform.');
      }
    } catch (e) {
      log('WARN', 'Bluetooth support query: $e');
    }

    try {
      _adapterStateSubscription = FlutterBluePlus.adapterState.listen(
        (state) {
          _adapterState = state;
          log('INFO', 'Bluetooth Adapter State: ${state.name.toUpperCase()}');
          if (state == BluetoothAdapterState.on) {
            refreshBondedDevices();
          }
          notifyListeners();
        },
        onError: (dynamic error) {
          log('WARN', 'Adapter stream error: $error');
        },
      );

      _isScanningSubscription = FlutterBluePlus.isScanning.listen(
        (scanning) {
          _isScanning = scanning;
          log('INFO', scanning ? 'BLE Scan Started.' : 'BLE Scan Stopped.');
          notifyListeners();
        },
        onError: (dynamic error) {
          log('WARN', 'Scanning stream error: $error');
        },
      );

      _scanResultsSubscription = FlutterBluePlus.scanResults.listen(
        (results) {
          final Map<String, ScanResult> map = {};
          for (final r in results) {
            map[r.device.remoteId.str] = r;
          }
          _scanResults = map.values.toList();
          notifyListeners();
        },
        onError: (dynamic error) {
          log('WARN', 'Scan results stream error: $error');
        },
      );
    } catch (e) {
      log('WARN', 'BLE platform streams unavailable in current environment: $e');
    }

    await checkPermissions();
    await refreshBondedDevices();
    _isInitialized = true;
    notifyListeners();
  }

  /// Refreshes bonded/paired devices from both FlutterBluePlus and native Android BluetoothAdapter
  Future<void> refreshBondedDevices() async {
    final Map<String, BondedDeviceInfo> map = {};

    // 1. Query native Android BluetoothAdapter bonded devices (includes Classic audio + BLE)
    try {
      final dynamic raw = await _navChannel.invokeMethod('getBondedDevices');
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) {
            final name = (item['name'] ?? '').toString();
            final address = (item['address'] ?? '').toString();
            final type = item['type'] is int ? item['type'] as int : 0;
            final bondState = item['bondState'] is int ? item['bondState'] as int : 12;
            if (address.isNotEmpty) {
              map[address.toUpperCase()] = BondedDeviceInfo(
                name: name.isNotEmpty ? name : 'Paired Device',
                address: address,
                isKtm: BondedDeviceInfo.isKtmName(name),
                type: type,
                bondState: bondState,
              );
            }
          }
        }
      }
    } catch (e) {
      log('INFO', 'Native bonded devices query: $e');
    }

    // 2. Query FlutterBluePlus bonded devices (BLE bonded)
    try {
      final bleBonded = await FlutterBluePlus.bondedDevices;
      for (final dev in bleBonded) {
        final address = dev.remoteId.str.toUpperCase();
        final name = dev.platformName.isNotEmpty ? dev.platformName : (map[address]?.name ?? 'BLE Bonded');
        map[address] = BondedDeviceInfo(
          name: name,
          address: dev.remoteId.str,
          isKtm: BondedDeviceInfo.isKtmName(name),
          bleDevice: dev,
        );
      }
    } catch (e) {
      // Not on Android or unsupported
    }

    _bondedDevices = map.values.toList();

    final ktm = ktmBondedDevice;
    if (ktm != null) {
      log('INFO', 'Found Paired KTM Motorcycle: ${ktm.name} (${ktm.address})');
    } else if (_bondedDevices.isNotEmpty) {
      log('INFO', 'Found ${_bondedDevices.length} paired Bluetooth device(s).');
    }

    notifyListeners();
  }

  /// Checks runtime permissions for Bluetooth scanning, connecting, and location
  Future<bool> checkPermissions() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      _permissionsGranted = true;
      _isPermanentlyDenied = false;
      notifyListeners();
      return true;
    }

    try {
      int sdk = 33;
      try {
        sdk = await _navChannel.invokeMethod<int>('getAndroidSdkVersion') ?? 33;
      } catch (_) {}

      if (sdk >= 31) {
        final scanStatus = await Permission.bluetoothScan.status;
        final connectStatus = await Permission.bluetoothConnect.status;

        _isPermanentlyDenied = scanStatus.isPermanentlyDenied || connectStatus.isPermanentlyDenied;
        _permissionsGranted = (scanStatus.isGranted || scanStatus.isLimited) &&
            (connectStatus.isGranted || connectStatus.isLimited);

        log('INFO', 'Permissions Check (API $sdk): Scan=${scanStatus.name}, Connect=${connectStatus.name}, PermanentlyDenied=$_isPermanentlyDenied');
      } else {
        final locStatus = await Permission.location.status;
        _isPermanentlyDenied = locStatus.isPermanentlyDenied;
        _permissionsGranted = locStatus.isGranted || locStatus.isLimited;

        log('INFO', 'Permissions Check (API $sdk): Location=${locStatus.name}, PermanentlyDenied=$_isPermanentlyDenied');
      }

      notifyListeners();
      return _permissionsGranted;
    } catch (e) {
      log('WARN', 'Permissions check exception: $e');
      return false;
    }
  }

  /// Requests runtime permissions required by Android 12+ (Scan & Connect) or legacy Android (Location)
  Future<bool> requestPermissions() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      _permissionsGranted = true;
      _isPermanentlyDenied = false;
      notifyListeners();
      return true;
    }

    log('INFO', 'Requesting contextual Bluetooth permissions from system.');
    try {
      int sdk = 33;
      try {
        sdk = await _navChannel.invokeMethod<int>('getAndroidSdkVersion') ?? 33;
      } catch (_) {}

      if (sdk >= 31) {
        // Android 12+: Never request Location for Bluetooth. Coordinated request.
        final Map<Permission, PermissionStatus> statuses = await AppPermissionService().requestMultipleSafe([
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ]);

        final scanOk = statuses[Permission.bluetoothScan]?.isGranted == true;
        final connectOk = statuses[Permission.bluetoothConnect]?.isGranted == true;
        final scanPermDenied = statuses[Permission.bluetoothScan]?.isPermanentlyDenied == true;
        final connectPermDenied = statuses[Permission.bluetoothConnect]?.isPermanentlyDenied == true;

        _isPermanentlyDenied = scanPermDenied || connectPermDenied;
        _permissionsGranted = scanOk && connectOk;
        log('INFO', 'Permissions Result (API $sdk): Scan=$scanOk, Connect=$connectOk, PermanentlyDenied=$_isPermanentlyDenied');
      } else {
        // Legacy Android < 12 requires Location permission for Bluetooth discovery. Coordinated request.
        final status = await AppPermissionService().requestSingleSafe(Permission.location);
        _isPermanentlyDenied = status.isPermanentlyDenied;
        _permissionsGranted = status.isGranted || status.isLimited;
        log('INFO', 'Permissions Result (API $sdk): Location=${status.name}, PermanentlyDenied=$_isPermanentlyDenied');
      }

      if (_permissionsGranted) {
        await refreshBondedDevices();
      }
      notifyListeners();
      return _permissionsGranted;
    } catch (e) {
      _lastError = e.toString();
      log('ERROR', 'Permission request failed: $e');
      notifyListeners();
      return false;
    }
  }

  /// Opens application system settings when permissions are permanently denied
  Future<bool> openAppSettingsPage() async {
    log('INFO', 'Opening application system settings for permissions.');
    try {
      return await openAppSettings();
    } catch (e) {
      log('ERROR', 'Could not open app settings: $e');
      return false;
    }
  }

  /// Requests system to turn on Bluetooth
  Future<void> turnOnBluetooth() async {
    log('INFO', 'User requested Bluetooth activation.');
    try {
      await FlutterBluePlus.turnOn();
    } catch (e) {
      log('WARN', 'Direct turnOn failed ($e). Launching Android Bluetooth settings intent.');
      try {
        await _navChannel.invokeMethod('openBluetoothSettings');
      } catch (settingsError) {
        log('ERROR', 'Could not open Bluetooth settings: $settingsError');
      }
    }
  }

  /// Direct intent to open Android Bluetooth Settings
  Future<void> openBluetoothSettings() async {
    try {
      await _navChannel.invokeMethod('openBluetoothSettings');
    } catch (e) {
      log('ERROR', 'Could not open Bluetooth settings: $e');
    }
  }

  /// Starts real BLE scan with timeout and updates bonded devices
  Future<void> startScan({Duration timeout = const Duration(seconds: 15)}) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      _webScanTimer?.cancel();
      _isScanning = true;
      _lastError = null;
      notifyListeners();
      log('INFO', 'Web Live Preview BLE scan started.');
      _webScanTimer = Timer(const Duration(milliseconds: 2500), () {
        _isScanning = false;
        notifyListeners();
        log('INFO', 'Web Live Preview BLE scan completed.');
      });
      return;
    }

    final hasPerm = await checkPermissions();
    if (!hasPerm) {
      final requested = await requestPermissions();
      if (!requested) {
        _lastError = 'Bluetooth scan permissions denied.';
        log('WARN', _lastError!);
        notifyListeners();
        return;
      }
    }

    if (_adapterState != BluetoothAdapterState.on) {
      await turnOnBluetooth();
      if (_adapterState != BluetoothAdapterState.on) {
        _lastError = 'Bluetooth adapter is disabled.';
        log('WARN', _lastError!);
        notifyListeners();
        return;
      }
    }

    await refreshBondedDevices();

    // Suppress scan if KTM BCCU link is actively establishing or authenticating
    try {
      final dynamic raw = await _navChannel.invokeMethod('getBccuState');
      if (raw is Map) {
        final state = (raw['state'] ?? 'DISCONNECTED').toString();
        if (state == 'CONNECTING' ||
            state == 'DISCOVERING_SERVICES' ||
            state == 'AUTHENTICATING' ||
            state == 'REGISTRATION_PENDING') {
          log('WARN', 'BLE scan deferred: KTM BCCU link currently in progress ($state).');
          return;
        }
      }
    } catch (_) {}

    try {
      _scanResults.clear();
      log('INFO', 'Starting BLE scan (timeout: ${timeout.inSeconds}s)...');
      await FlutterBluePlus.startScan(
        timeout: timeout,
        androidUsesFineLocation: false,
      );
    } catch (e) {
      _lastError = 'Scan failed: $e';
      log('ERROR', _lastError!);
      notifyListeners();
    }
  }

  /// Stops ongoing scan
  Future<void> stopScan() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      _webScanTimer?.cancel();
      _webScanTimer = null;
      _isScanning = false;
      notifyListeners();
      return;
    }

    try {
      await FlutterBluePlus.stopScan();
      log('INFO', 'User manually stopped BLE scan.');
    } catch (e) {
      log('WARN', 'Stop scan error: $e');
    }
  }

  /// Connects to a bonded device (e.g. KTM3336)
  Future<bool> connectToBondedDevice(BondedDeviceInfo info, {String? bikeId}) async {
    await stopScan();
    log('INFO', 'Initiating connection to paired device: ${info.name} (${info.address})...');
    _lastError = null;
    _isConnecting = true;
    notifyListeners();

    if (!_permissionsGranted) {
      final granted = await requestPermissions();
      if (!granted) {
        _lastError = 'Bluetooth permissions denied.';
        _isConnecting = false;
        notifyListeners();
        return false;
      }
    }

    if (info.isKtm) {
      log('INFO', 'Target is KTM Motorcycle (${info.name}). Routing connection exclusively through native KtmBccuBleManager.');
      try {
        await _navChannel.invokeMethod('connectBccu', {
          'address': info.address,
          'name': info.name,
          if (bikeId != null && bikeId.isNotEmpty) 'bikeId': bikeId,
        });
        _connectedDeviceCustomName = info.name;
        _isConnecting = false;
        notifyListeners();
        return true;
      } catch (e) {
        log('ERROR', 'Failed to connect KTM BCCU: $e');
        _isConnecting = false;
        notifyListeners();
        return false;
      }
    }

    final device = info.bleDevice ?? BluetoothDevice.fromId(info.address);
    return await connectToDevice(device, fallbackName: info.name, bikeId: bikeId);
  }

  /// Connects to a discovered device or bonded device with graceful Bluetooth profile support
  Future<bool> connectToDevice(BluetoothDevice device, {String? fallbackName, String? bikeId}) async {
    await stopScan();
    if (!_permissionsGranted) {
      final granted = await requestPermissions();
      if (!granted) {
        _lastError = 'Bluetooth permissions denied.';
        _isConnecting = false;
        notifyListeners();
        return false;
      }
    }
    final targetName = device.platformName.isNotEmpty
        ? device.platformName
        : (fallbackName ?? device.remoteId.str);

    final isKtm = BondedDeviceInfo.isKtmName(targetName) ||
        BondedDeviceInfo.isKtmName(fallbackName ?? '') ||
        _bondedDevices.any((b) => b.address.toUpperCase() == device.remoteId.str.toUpperCase() && b.isKtm) ||
        _scanResults.any((r) => r.device.remoteId.str.toUpperCase() == device.remoteId.str.toUpperCase() &&
            (r.advertisementData.serviceUuids.any((u) => u.str.toLowerCase().contains('71ced1ac')) ||
             BondedDeviceInfo.isKtmName(r.advertisementData.advName)));

    if (isKtm) {
      log('INFO', 'Target device is KTM Motorcycle ($targetName). Routing connection exclusively through native KtmBccuBleManager (Single GATT Owner).');
      try {
        await _navChannel.invokeMethod('connectBccu', {
          'address': device.remoteId.str,
          'name': targetName,
          if (bikeId != null && bikeId.isNotEmpty) 'bikeId': bikeId,
        });
        _connectedDeviceCustomName = targetName;
        _isConnecting = false;
        notifyListeners();
        return true;
      } catch (e) {
        log('ERROR', 'Failed to connect KTM BCCU: $e');
        _isConnecting = false;
        notifyListeners();
        return false;
      }
    }

    log('INFO', 'Attempting connection to $targetName...');
    _lastError = null;
    _isConnecting = true;
    notifyListeners();

    // Disconnect existing if any
    if (_connectedDevice != null && _connectedDevice != device) {
      await disconnect();
    }

    _connectedDevice = device;
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = device.connectionState.listen((state) {
      _deviceConnectionState = state;
      log('INFO', 'Device Connection State changed to: ${state.name.toUpperCase()}');
      if (state == BluetoothConnectionState.disconnected) {
        _discoveredServices.clear();
      }
      notifyListeners();
    });

    try {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 12),
        autoConnect: false,
      );
      _isConnecting = false;
      _connectedDeviceCustomName = targetName;
      _deviceConnectionState = BluetoothConnectionState.connected;
      log('INFO', 'Connected successfully to $targetName via BLE GATT.');

      // Attempt bonding/pairing only if device is NOT already bonded.
      // Unconditionally calling createBond() on an already bonded KTM motorcycle
      // prompts Android and the bike's security manager to renegotiate/reset pairing,
      // which forces the motorcycle TFT to ask the rider to re-register the app on every reconnect!
      try {
        final isBonded = device.prevBondState == BluetoothBondState.bonded ||
            _bondedDevices.any((b) => b.address.toUpperCase() == device.remoteId.str.toUpperCase() && b.bondState == 12);
        if (!isBonded) {
          log('INFO', 'Device not yet bonded. Requesting initial Bluetooth pairing...');
          await device.createBond();
        } else {
          log('INFO', 'Device is already bonded in system ($targetName). Preserving existing bond.');
        }
      } catch (bondError) {
        log('INFO', 'Bonding status check: $bondError (proceeding with GATT discovery).');
      }

      // Discover GATT services
      await discoverServices(device);
      TelemetryService.instance.logEvent(
        'ble_connection_result',
        parameters: {
          'result': 'success',
          'connection_type': 'ble_gatt',
        },
      );
      return true;
    } on TimeoutException {
      _isConnecting = false;
      _deviceConnectionState = BluetoothConnectionState.disconnected;
      _connectedDeviceCustomName = null;
      _connectedDevice = null;
      _lastError = 'Connection timed out';
      log('WARN', 'BLE GATT direct connection timed out for $targetName.');
      TelemetryService.instance.logEvent(
        'ble_connection_result',
        parameters: {
          'result': 'failure',
          'connection_type': 'ble_gatt',
        },
      );
      notifyListeners();
      return false;
    } catch (e) {
      _isConnecting = false;
      _deviceConnectionState = BluetoothConnectionState.disconnected;
      _connectedDeviceCustomName = null;
      _connectedDevice = null;
      _lastError = e.toString();
      log('ERROR', 'BLE GATT connection failed for $targetName: $e');
      TelemetryService.instance.logEvent(
        'ble_connection_result',
        parameters: {
          'result': 'failure',
          'connection_type': 'ble_gatt',
        },
      );
      notifyListeners();
      return false;
    }
  }

  /// Discovers GATT services for connected device
  Future<void> discoverServices(BluetoothDevice device) async {
    log('GATT', 'Querying GATT services on ${device.remoteId.str}...');
    try {
      final services = await device.discoverServices();
      _discoveredServices = services;
      log('GATT', 'Discovered ${services.length} GATT services:');
      for (final s in services) {
        log('GATT', 'Service UUID: ${s.uuid.str.toUpperCase()} (${s.characteristics.length} characteristics)');
      }
      notifyListeners();
    } catch (e) {
      log('ERROR', 'GATT service discovery failed: $e');
    }
  }

  /// Note: KTM Gen-3 TFT navigation is handled via the authenticated BCCU BLE channel (KtmBccuBleManager).
  /// Generic BLE GATT services do not accept raw unencrypted turn packets.
  Future<void> sendNavigationToTft(NavigationData nav) async {
    // Protocol note: Fabricated 0xAA packets removed in Phase 1.
    // Turn routing is managed by native KtmBccuBleManager over the authenticated AES-encrypted BCCU service.
    return;
  }

  /// Genuinely disconnects the connected device
  Future<void> disconnect() async {
    if (_connectedDevice == null && _connectedDeviceCustomName == null) return;
    final devName = connectedDeviceDisplayName;
    log('INFO', 'Disconnecting from $devName...');
    try {
      if (_connectedDevice != null) {
        await _connectedDevice!.disconnect();
      }
      log('INFO', 'Successfully disconnected.');
    } catch (e) {
      log('WARN', 'Disconnect error: $e');
    } finally {
      _isConnecting = false;
      _connectedDevice = null;
      _connectedDeviceCustomName = null;
      _deviceConnectionState = BluetoothConnectionState.disconnected;
      _discoveredServices.clear();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _webScanTimer?.cancel();
    _adapterStateSubscription?.cancel();
    _scanResultsSubscription?.cancel();
    _isScanningSubscription?.cancel();
    _connectionStateSubscription?.cancel();
    super.dispose();
  }
}

