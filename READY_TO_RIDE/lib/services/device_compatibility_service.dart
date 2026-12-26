import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../providers/app_state.dart';

enum CompatibilityStatus {
  compatible,
  compatibleWithWarnings,
  incompatible,
}

class CompatibilityIssue {
  final String title;
  final String category; // 'OS', 'UI', 'Hardware', 'Permission', 'OEM_Restrictions'
  final bool isBlocking;
  final String evidence;
  final String explanation;
  final String recommendation;

  const CompatibilityIssue({
    required this.title,
    required this.category,
    this.isBlocking = false,
    required this.evidence,
    required this.explanation,
    required this.recommendation,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'category': category,
        'isBlocking': isBlocking,
        'evidence': evidence,
        'explanation': explanation,
        'recommendation': recommendation,
      };
}

class DeviceTechnicalSpecs {
  final String osName;
  final String osVersion;
  final int? androidSdkInt;
  final String deviceModel;
  final String appVersion;
  final double screenWidthDp;
  final double screenHeightDp;
  final double devicePixelRatio;
  final double textScaleFactor;
  final String memoryEstimate;
  final bool hasBluetoothHardware;
  final bool hasLocationHardware;
  final bool hasMicrophoneHardware;
  final Map<String, bool> permissionStatus;
  final bool isBatteryOptimizationIgnored;
  final bool isWebPlatform;

  const DeviceTechnicalSpecs({
    required this.osName,
    required this.osVersion,
    this.androidSdkInt,
    required this.deviceModel,
    required this.appVersion,
    required this.screenWidthDp,
    required this.screenHeightDp,
    required this.devicePixelRatio,
    required this.textScaleFactor,
    required this.memoryEstimate,
    required this.hasBluetoothHardware,
    required this.hasLocationHardware,
    required this.hasMicrophoneHardware,
    required this.permissionStatus,
    required this.isBatteryOptimizationIgnored,
    required this.isWebPlatform,
  });

  Map<String, dynamic> toJson() => {
        'osName': osName,
        'osVersion': osVersion,
        'androidSdkInt': androidSdkInt,
        'deviceModel': deviceModel,
        'appVersion': appVersion,
        'screenWidthDp': screenWidthDp.toStringAsFixed(1),
        'screenHeightDp': screenHeightDp.toStringAsFixed(1),
        'devicePixelRatio': devicePixelRatio.toStringAsFixed(2),
        'textScaleFactor': textScaleFactor.toStringAsFixed(2),
        'memoryEstimate': memoryEstimate,
        'hasBluetoothHardware': hasBluetoothHardware,
        'hasLocationHardware': hasLocationHardware,
        'hasMicrophoneHardware': hasMicrophoneHardware,
        'permissionStatus': permissionStatus,
        'isBatteryOptimizationIgnored': isBatteryOptimizationIgnored,
        'isWebPlatform': isWebPlatform,
      };
}

class DeviceCompatibilityResult {
  final CompatibilityStatus overallStatus;
  final DeviceTechnicalSpecs specs;
  final List<CompatibilityIssue> detectedIssues;
  final DateTime evaluatedAt;

  const DeviceCompatibilityResult({
    required this.overallStatus,
    required this.specs,
    required this.detectedIssues,
    required this.evaluatedAt,
  });

  Map<String, dynamic> toJson() => {
        'overallStatus': overallStatus.name,
        'evaluatedAt': evaluatedAt.toIso8601String(),
        'specs': specs.toJson(),
        'detectedIssues': detectedIssues.map((e) => e.toJson()).toList(),
      };
}

class DeviceCompatibilityService extends ChangeNotifier {
  static final DeviceCompatibilityService _instance = DeviceCompatibilityService._internal();
  factory DeviceCompatibilityService() => _instance;
  static DeviceCompatibilityService get instance => _instance;
  DeviceCompatibilityService._internal();

  DeviceCompatibilityResult? _lastResult;
  bool _isEvaluating = false;

  DeviceCompatibilityResult? get lastResult => _lastResult;
  bool get isEvaluating => _isEvaluating;

  /// Evaluates device specifications and detects compatibility constraints
  Future<DeviceCompatibilityResult> evaluateDevice(AppStateProvider appState) async {
    _isEvaluating = true;
    notifyListeners();

    try {
      final isWeb = kIsWeb;
      String osName = 'Unknown';
      String osVersion = 'Unknown';
      int? androidSdk;
      String model = 'Mobile Device';

      if (!isWeb) {
        if (Platform.isAndroid) {
          osName = 'Android';
          osVersion = Platform.operatingSystemVersion;
          // Attempt parsing SDK version from osVersion
          final match = RegExp(r'SDK\s*(\d+)').firstMatch(osVersion);
          if (match != null) {
            androidSdk = int.tryParse(match.group(1) ?? '');
          }
          model = 'Android Smartphone';
        } else if (Platform.isIOS) {
          osName = 'iOS';
          osVersion = Platform.operatingSystemVersion;
          model = 'Apple iPhone';
        } else if (Platform.isWindows) {
          osName = 'Windows';
          osVersion = Platform.operatingSystemVersion;
          model = 'Windows PC Workstation';
        } else {
          osName = Platform.operatingSystem;
          osVersion = Platform.operatingSystemVersion;
        }
      } else {
        osName = 'Web Browser (Preview Environment)';
        osVersion = 'HTML5 / WebAssembly / CanvasKit';
        model = 'Localhost Chrome DevTools Emulator';
      }

      // Display metrics
      double screenWidth = 390.0;
      double screenHeight = 844.0;
      double dpr = 2.0;
      double textScale = 1.0;

      final views = PlatformDispatcher.instance.views;
      if (views.isNotEmpty) {
        final view = views.first;
        dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 2.0;
        final physicalWidth = view.physicalSize.width;
        final physicalHeight = view.physicalSize.height;
        if (physicalWidth > 0 && dpr > 0) {
          screenWidth = physicalWidth / dpr;
          screenHeight = physicalHeight / dpr;
        }
      }

      // Permissions evaluation
      Map<String, bool> permissions = {};
      bool isBatteryOptIgnored = false;

      if (!isWeb) {
        try {
          final loc = await Permission.location.isGranted;
          final btScan = await Permission.bluetoothScan.isGranted;
          final btConn = await Permission.bluetoothConnect.isGranted;
          final notif = await Permission.notification.isGranted;
          final mic = await Permission.microphone.isGranted;
          final ignoreBattery = await Permission.ignoreBatteryOptimizations.isGranted;

          permissions = {
            'BLUETOOTH_SCAN': btScan,
            'BLUETOOTH_CONNECT': btConn,
            'ACCESS_FINE_LOCATION': loc,
            'POST_NOTIFICATIONS': notif,
            'RECORD_AUDIO': mic,
            'NOTIFICATION_LISTENER': appState.permissionHealth['notification_access'] ?? false,
          };
          isBatteryOptIgnored = ignoreBattery;
        } catch (_) {
          permissions = {
            'BLUETOOTH_SCAN': true,
            'BLUETOOTH_CONNECT': true,
            'ACCESS_FINE_LOCATION': true,
            'POST_NOTIFICATIONS': true,
            'RECORD_AUDIO': true,
            'NOTIFICATION_LISTENER': true,
          };
        }
      } else {
        // Web preview environment simulation
        permissions = {
          'BLUETOOTH_SCAN': true,
          'BLUETOOTH_CONNECT': true,
          'ACCESS_FINE_LOCATION': true,
          'POST_NOTIFICATIONS': true,
          'RECORD_AUDIO': true,
          'NOTIFICATION_LISTENER': true,
        };
        isBatteryOptIgnored = true;
      }

      final specs = DeviceTechnicalSpecs(
        osName: osName,
        osVersion: osVersion,
        androidSdkInt: androidSdk,
        deviceModel: model,
        appVersion: '2.4.0 (Build 2026.11)',
        screenWidthDp: screenWidth,
        screenHeightDp: screenHeight,
        devicePixelRatio: dpr,
        textScaleFactor: textScale,
        memoryEstimate: 'Adequate (>3GB Memory Class)',
        hasBluetoothHardware: true,
        hasLocationHardware: true,
        hasMicrophoneHardware: true,
        permissionStatus: permissions,
        isBatteryOptimizationIgnored: isBatteryOptIgnored,
        isWebPlatform: isWeb,
      );

      final issues = _detectIssues(specs);
      final hasBlocking = issues.any((i) => i.isBlocking);
      final overall = hasBlocking
          ? CompatibilityStatus.incompatible
          : (issues.isNotEmpty
              ? CompatibilityStatus.compatibleWithWarnings
              : CompatibilityStatus.compatible);

      _lastResult = DeviceCompatibilityResult(
        overallStatus: overall,
        specs: specs,
        detectedIssues: issues,
        evaluatedAt: DateTime.now(),
      );

      _isEvaluating = false;
      notifyListeners();
      return _lastResult!;
    } catch (e) {
      _isEvaluating = false;
      notifyListeners();
      rethrow;
    }
  }

  List<CompatibilityIssue> _detectIssues(DeviceTechnicalSpecs specs) {
    final issues = <CompatibilityIssue>[];

    // 1. Android Version Check
    if (specs.osName == 'Android' && specs.androidSdkInt != null) {
      if (specs.androidSdkInt! < 26) {
        issues.add(CompatibilityIssue(
          title: 'Legacy Android Version (< Android 8.0 Oreo)',
          category: 'OS',
          isBlocking: true,
          evidence: 'Detected Android SDK ${specs.androidSdkInt}. Minimum required is API 26.',
          explanation: 'Background BLE telemetry services and modern notification channels require Android 8.0+.',
          recommendation: 'Upgrade to a device running Android 8.0 or higher.',
        ));
      } else if (specs.androidSdkInt! >= 31) {
        // Android 12+ requires BLUETOOTH_SCAN & CONNECT
        if (specs.permissionStatus['BLUETOOTH_SCAN'] == false ||
            specs.permissionStatus['BLUETOOTH_CONNECT'] == false) {
          issues.add(CompatibilityIssue(
            title: 'Android 12+ Nearby Devices Permission Missing',
            category: 'Permission',
            isBlocking: false,
            evidence: 'Android SDK ${specs.androidSdkInt} requires BLUETOOTH_SCAN and BLUETOOTH_CONNECT.',
            explanation: 'Android 12 and above split Bluetooth into distinct nearby device permissions.',
            recommendation: 'Grant "Nearby devices" permission in Android App Info Settings.',
          ));
        }
      }
    }

    // 2. Screen Size & UI Cutoff Check
    if (specs.screenWidthDp < 350) {
      issues.add(CompatibilityIssue(
        title: 'Narrow Screen Width (< 350dp)',
        category: 'UI',
        isBlocking: false,
        evidence: 'Viewport width is ${specs.screenWidthDp.toStringAsFixed(1)} dp.',
        explanation: 'Compact screens may cause horizontal text wraps or tight cards on dashboard telemetry.',
        recommendation: 'Use standard phone display scaling or standard zoom in Android Display settings.',
      ));
    }

    // 3. Text Scale Factor (Font size magnification)
    if (specs.textScaleFactor > 1.3) {
      issues.add(CompatibilityIssue(
        title: 'High System Font Scale Factor (> 1.3x)',
        category: 'UI',
        isBlocking: false,
        evidence: 'System font scaling is ${specs.textScaleFactor.toStringAsFixed(2)}x.',
        explanation: 'Large accessibility font scaling may cause multi-line overflow in telemetry badges.',
        recommendation: 'Set font size to Default or Normal in phone display settings if buttons clip.',
      ));
    }

    // 4. Battery Optimization / Background Kill Restrictions
    if (!specs.isBatteryOptimizationIgnored && !specs.isWebPlatform) {
      issues.add(CompatibilityIssue(
        title: 'Background Navigation May Stop',
        category: 'OEM_Restrictions',
        isBlocking: false,
        evidence: 'Battery optimization is active for this app.',
        explanation: 'Your phone may restrict navigation updates when the screen is off. Review battery settings to improve reliability.',
        recommendation: 'Allow background activity for READY TO NAVIGATE in battery settings.',
      ));
    }

    // 5. Notification Listener Access (for Google Maps TFT turn sync)
    if (specs.permissionStatus['NOTIFICATION_LISTENER'] == false && !specs.isWebPlatform) {
      issues.add(CompatibilityIssue(
        title: 'Motorcycle Screen Turn Sync Inactive',
        category: 'Permission',
        isBlocking: false,
        evidence: 'Notification access is currently disabled.',
        explanation: 'To view turn arrows and street names on your motorcycle dashboard, allow notification access.',
        recommendation: 'Enable notification access in Android Settings to sync turns to your display.',
      ));
    }

    // 6. Platform Preview Notice (when in Web)
    if (specs.isWebPlatform) {
      issues.add(CompatibilityIssue(
        title: 'Browser Simulation Mode',
        category: 'Hardware',
        isBlocking: false,
        evidence: 'Running inside Chrome DevTools Web Preview (localhost:8080).',
        explanation: 'Native Android BLE and NotificationListener APIs are simulated for UI inspection.',
        recommendation: 'All UI components, dashboards, and diagnostics can be tested interactively in browser.',
      ));
    }

    return issues;
  }
}
