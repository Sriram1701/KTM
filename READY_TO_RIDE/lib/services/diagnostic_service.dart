import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import 'app_health_service.dart';
import 'device_compatibility_service.dart';
import 'error_reporting_service.dart';

/// 7 Independent Diagnostic Categories as required by READY TO NAVIGATE Specification
enum DiagnosticCategory {
  bluetooth,
  gps,
  navigation,
  rideRecording,
  tftGatt,
  appSystem,
  databaseStorage,
}

enum DiagnosticSeverity {
  info,
  warning,
  error,
}

extension DiagnosticCategoryExtension on DiagnosticCategory {
  String get displayName {
    switch (this) {
      case DiagnosticCategory.bluetooth:
        return 'Bluetooth Logs';
      case DiagnosticCategory.gps:
        return 'GPS Logs';
      case DiagnosticCategory.navigation:
        return 'Navigation Logs';
      case DiagnosticCategory.rideRecording:
        return 'Ride Recording Logs';
      case DiagnosticCategory.tftGatt:
        return 'TFT / GATT Communication Logs';
      case DiagnosticCategory.appSystem:
        return 'App System Logs';
      case DiagnosticCategory.databaseStorage:
        return 'Database & Storage Logs';
    }
  }

  String get shortName {
    switch (this) {
      case DiagnosticCategory.bluetooth:
        return 'Bluetooth';
      case DiagnosticCategory.gps:
        return 'GPS';
      case DiagnosticCategory.navigation:
        return 'Navigation';
      case DiagnosticCategory.rideRecording:
        return 'Ride Recording';
      case DiagnosticCategory.tftGatt:
        return 'TFT / GATT';
      case DiagnosticCategory.appSystem:
        return 'App System';
      case DiagnosticCategory.databaseStorage:
        return 'Storage & DB';
    }
  }

  IconData get icon {
    switch (this) {
      case DiagnosticCategory.bluetooth:
        return Icons.bluetooth_searching_rounded;
      case DiagnosticCategory.gps:
        return Icons.gps_fixed_rounded;
      case DiagnosticCategory.navigation:
        return Icons.navigation_rounded;
      case DiagnosticCategory.rideRecording:
        return Icons.sports_motorsports_rounded;
      case DiagnosticCategory.tftGatt:
        return Icons.memory_rounded;
      case DiagnosticCategory.appSystem:
        return Icons.terminal_rounded;
      case DiagnosticCategory.databaseStorage:
        return Icons.storage_rounded;
    }
  }
}

/// Structured Diagnostic Event model
class DiagnosticEvent {
  final String id;
  final DiagnosticCategory category;
  final DateTime timestamp;
  final String eventType;
  final DiagnosticSeverity severity;
  final Map<String, dynamic> details;

  DiagnosticEvent({
    String? id,
    required this.category,
    required this.timestamp,
    required this.eventType,
    required this.severity,
    this.details = const {},
  }) : id = id ?? 'evt_${timestamp.millisecondsSinceEpoch}_${category.name}_${eventType.hashCode.abs()}';

  String get formattedTime {
    final y = timestamp.year.toString().padLeft(4, '0');
    final m = timestamp.month.toString().padLeft(2, '0');
    final d = timestamp.day.toString().padLeft(2, '0');
    final h = timestamp.hour.toString().padLeft(2, '0');
    final min = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min:$s';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category.name,
    'timestamp': timestamp.toIso8601String(),
    'eventType': eventType,
    'severity': severity.name,
    'details': details,
  };

  factory DiagnosticEvent.fromJson(Map<String, dynamic> json) {
    return DiagnosticEvent(
      id: json['id'] as String?,
      category: DiagnosticCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => DiagnosticCategory.appSystem,
      ),
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      eventType: json['eventType'] as String? ?? 'UNKNOWN',
      severity: DiagnosticSeverity.values.firstWhere(
        (s) => s.name == json['severity'],
        orElse: () => DiagnosticSeverity.info,
      ),
      details: json['details'] is Map ? Map<String, dynamic>.from(json['details'] as Map) : {},
    );
  }
}

/// READY TO NAVIGATE Diagnostic Logging System
/// Handles independent category log storage, 1,000-event retention,
/// debounced recording, weekly diagnostic report generation, and sharing.
class DiagnosticService extends ChangeNotifier {
  static final DiagnosticService _instance = DiagnosticService._internal();
  static DiagnosticService get instance => _instance;

  factory DiagnosticService() => _instance;

  DiagnosticService._internal() {
    _initStorage();
  }

  static const int maxEventsPerCategory = 1000;
  static const String _weeklyReminderPrefKey = 'ktm_diag_weekly_reminder_enabled';
  static const String _lastReportDatePrefKey = 'ktm_diag_last_weekly_report_date';

  final Map<DiagnosticCategory, List<DiagnosticEvent>> _categoryLogs = {
    for (var cat in DiagnosticCategory.values) cat: [],
  };

  bool _isWeeklyReminderEnabled = true;
  DateTime? _lastWeeklyReportDate;
  DiagnosticEvent? _lastLoggedEvent;
  DateTime? _lastLoggedTime;
  bool _initialized = false;

  bool get isWeeklyReminderEnabled => _isWeeklyReminderEnabled;
  DateTime? get lastWeeklyReportDate => _lastWeeklyReportDate;
  bool get isInitialized => _initialized;

  /// Check whether 7 days have elapsed since last report review / reminder
  bool get isWeeklyReportReady {
    if (!_isWeeklyReminderEnabled) return false;
    if (_lastWeeklyReportDate == null) return true;
    return DateTime.now().difference(_lastWeeklyReportDate!).inDays >= 7;
  }

  Future<void> _initStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isWeeklyReminderEnabled = prefs.getBool(_weeklyReminderPrefKey) ?? true;
      final reportDateStr = prefs.getString(_lastReportDatePrefKey);
      if (reportDateStr != null) {
        _lastWeeklyReportDate = DateTime.tryParse(reportDateStr);
      }

      for (var cat in DiagnosticCategory.values) {
        final key = 'ktm_diag_${cat.name}_logs_v1';
        final raw = prefs.getString(key);
        if (raw != null && raw.isNotEmpty) {
          final list = jsonDecode(raw) as List<dynamic>;
          _categoryLogs[cat] = list
              .map((e) => DiagnosticEvent.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      }
      _initialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('DiagnosticService init error: $e');
    }
  }

  /// Records a diagnostic event safely with retention enforcement and duplicate debouncing
  void logEvent({
    required DiagnosticCategory category,
    required String eventType,
    DiagnosticSeverity severity = DiagnosticSeverity.info,
    Map<String, dynamic> details = const {},
  }) {
    final now = DateTime.now();

    // Debounce rapid duplicate events (within 2 seconds with identical category & eventType)
    if (_lastLoggedEvent != null &&
        _lastLoggedTime != null &&
        _lastLoggedEvent!.category == category &&
        _lastLoggedEvent!.eventType == eventType &&
        now.difference(_lastLoggedTime!).inMilliseconds < 2000) {
      return;
    }

    // Sanitize technical details: Ensure no sensitive keys, passwords, or raw tokens
    final sanitizedDetails = <String, dynamic>{};
    details.forEach((k, v) {
      final keyLower = k.toLowerCase();
      if (!keyLower.contains('token') &&
          !keyLower.contains('pass') &&
          !keyLower.contains('key') &&
          !keyLower.contains('secret') &&
          !keyLower.contains('auth')) {
        sanitizedDetails[k] = v;
      }
    });

    final event = DiagnosticEvent(
      category: category,
      timestamp: now,
      eventType: eventType,
      severity: severity,
      details: sanitizedDetails,
    );

    _lastLoggedEvent = event;
    _lastLoggedTime = now;

    final logs = _categoryLogs[category] ?? [];
    logs.insert(0, event);

    // Enforce 1,000 events retention per category
    if (logs.length > maxEventsPerCategory) {
      _categoryLogs[category] = logs.sublist(0, maxEventsPerCategory);
    }

    notifyListeners();
    _persistCategory(category);
  }

  Future<void> _persistCategory(DiagnosticCategory category) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final logs = _categoryLogs[category] ?? [];
      final key = 'ktm_diag_${category.name}_logs_v1';
      final encoded = jsonEncode(logs.map((e) => e.toJson()).toList());
      await prefs.setString(key, encoded);
    } catch (e) {
      debugPrint('Error persisting diagnostic logs for ${category.name}: $e');
    }
  }

  List<DiagnosticEvent> getLogsForCategory(DiagnosticCategory category) {
    return List.unmodifiable(_categoryLogs[category] ?? []);
  }

  int getEventCount(DiagnosticCategory category) {
    return _categoryLogs[category]?.length ?? 0;
  }

  int getErrorCount(DiagnosticCategory category) {
    final logs = _categoryLogs[category] ?? [];
    return logs.where((e) => e.severity == DiagnosticSeverity.error).length;
  }

  int getWarningCount(DiagnosticCategory category) {
    final logs = _categoryLogs[category] ?? [];
    return logs.where((e) => e.severity == DiagnosticSeverity.warning).length;
  }

  int getTotalEventCount() {
    int count = 0;
    for (var list in _categoryLogs.values) {
      count += list.length;
    }
    return count;
  }

  int getTotalErrorCount() {
    int count = 0;
    for (var list in _categoryLogs.values) {
      count += list.where((e) => e.severity == DiagnosticSeverity.error).length;
    }
    return count;
  }

  int getTotalWarningCount() {
    int count = 0;
    for (var list in _categoryLogs.values) {
      count += list.where((e) => e.severity == DiagnosticSeverity.warning).length;
    }
    return count;
  }

  Future<void> clearCategoryLogs(DiagnosticCategory category) async {
    _categoryLogs[category]?.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ktm_diag_${category.name}_logs_v1');
    } catch (e) {
      debugPrint('Error clearing category ${category.name}: $e');
    }
  }

  Future<void> clearAllLogs() async {
    for (var cat in DiagnosticCategory.values) {
      _categoryLogs[cat]?.clear();
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      for (var cat in DiagnosticCategory.values) {
        await prefs.remove('ktm_diag_${cat.name}_logs_v1');
      }
    } catch (e) {
      debugPrint('Error clearing all logs: $e');
    }
  }

  Future<void> setWeeklyReminderEnabled(bool enabled) async {
    _isWeeklyReminderEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_weeklyReminderPrefKey, enabled);
    } catch (e) {
      debugPrint('Error saving weekly reminder setting: $e');
    }
  }

  Future<void> markWeeklyReportReviewed() async {
    _lastWeeklyReportDate = DateTime.now();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastReportDatePrefKey, _lastWeeklyReportDate!.toIso8601String());
    } catch (e) {
      debugPrint('Error marking report reviewed: $e');
    }
  }

  /// Generates structured weekly diagnostic summary report
  Map<String, dynamic> generateWeeklyReport() {
    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(const Duration(days: 7));

    int weeklyTotal = 0;
    int weeklyErrors = 0;
    int weeklyWarnings = 0;

    final categoryBreakdowns = <String, dynamic>{};

    for (var cat in DiagnosticCategory.values) {
      final allLogs = _categoryLogs[cat] ?? [];
      final weeklyLogs = allLogs.where((e) => e.timestamp.isAfter(sevenDaysAgo)).toList();

      final errors = weeklyLogs.where((e) => e.severity == DiagnosticSeverity.error).toList();
      final warnings = weeklyLogs.where((e) => e.severity == DiagnosticSeverity.warning).toList();

      weeklyTotal += weeklyLogs.length;
      weeklyErrors += errors.length;
      weeklyWarnings += warnings.length;

      categoryBreakdowns[cat.name] = {
        'categoryName': cat.displayName,
        'totalEvents': weeklyLogs.length,
        'errorsCount': errors.length,
        'warningsCount': warnings.length,
        'recentIssues': errors.take(5).map((e) => {
          'timestamp': e.formattedTime,
          'eventType': e.eventType,
          'details': e.details,
        }).toList(),
      };
    }

    return {
      'reportTitle': 'READY TO NAVIGATE Diagnostic Report',
      'generatedAt': now.toIso8601String(),
      'period': {
        'start': sevenDaysAgo.toIso8601String(),
        'end': now.toIso8601String(),
        'days': 7,
      },
      'systemInfo': {
        'appName': 'READY TO NAVIGATE',
        'appVersion': '1.0.0',
        'build': 1,
        'environment': 'Production Diagnostic',
      },
      'summary': {
        'totalEvents': weeklyTotal,
        'errors': weeklyErrors,
        'warnings': weeklyWarnings,
        'healthStatus': weeklyErrors == 0 ? 'HEALTHY' : (weeklyErrors > 5 ? 'NEEDS_ATTENTION' : 'FAIR'),
      },
      'categories': categoryBreakdowns,
    };
  }

  String generateWeeklyReportJson() {
    final report = generateWeeklyReport();
    return const JsonEncoder.withIndent('  ').convert(report);
  }

  /// Generates a comprehensive, privacy-redacted, structured JSON diagnostic report
  /// adhering to Change 9 requirements.
  Map<String, dynamic> generateComprehensiveDiagnosticReport({
    required AppStateProvider appState,
    DeviceCompatibilityResult? deviceComp,
    AppHealthReport? healthReport,
  }) {
    final now = DateTime.now();
    final bike = appState.activeBike;
    final navService = appState.navigationService;
    final voiceService = appState.voiceAssistant;

    // Redaction: Mask Bluetooth MAC addresses (e.g. AA:BB:CC:**:**:**)
    String maskMac(String? addr) {
      if (addr == null || addr.isEmpty) return 'None';
      final parts = addr.split(':');
      if (parts.length == 6) {
        return '${parts[0]}:${parts[1]}:${parts[2]}:**:**:**';
      }
      return addr.length > 6 ? '${addr.substring(0, 6)}***' : '***';
    }

    final totalEvents = getTotalEventCount();
    final totalErrors = getTotalErrorCount();
    final totalWarnings = getTotalWarningCount();

    return {
      'reportMetadata': {
        'generator': 'READY TO NAVIGATE Smart Diagnostic System',
        'reportFormatVersion': '3.0.0',
        'generatedAt': now.toIso8601String(),
        'appName': 'READY TO NAVIGATE',
        'appVersion': '2.4.0',
        'buildNumber': 1,
        'packageId': 'com.readytonavigate.app',
        'exportType': 'Local User Consent Diagnostic Export',
      },
      'privacyNotice': {
        'dataProtection': 'Strict Privacy Protected',
        'personalInfoExcluded': true,
        'locationCoordinatesRedacted': true,
        'authenticationKeysRedacted': true,
        'disclaimer':
            'This report contains technical diagnostic status only to assist motorcycle support specialists. No real-time GPS coordinates, passwords, contacts, or Bluetooth encryption keys are included.',
      },
      'deviceAndEnvironment': {
        'deviceModel': deviceComp?.specs.deviceModel ?? 'Android Device',
        'operatingSystem': '${deviceComp?.specs.osName ?? "Android"} ${deviceComp?.specs.osVersion ?? ""}'.trim(),
        'androidSdkLevel': deviceComp?.specs.androidSdkInt ?? 33,
        'platform': kIsWeb ? 'Web Preview' : 'Android Native',
        'batteryOptimization': deviceComp?.specs.isBatteryOptimizationIgnored == true
            ? 'Unrestricted'
            : 'Optimized (May throttle background)',
      },
      'permissionsStatus': {
        'bluetoothNearbyDevices': deviceComp?.specs.permissionStatus['BLUETOOTH_SCAN'] ?? true,
        'locationServices': deviceComp?.specs.permissionStatus['ACCESS_FINE_LOCATION'] ?? true,
        'notificationAccess': deviceComp?.specs.permissionStatus['NOTIFICATION_LISTENER'] ?? false,
        'riderAlertsNotifications': deviceComp?.specs.permissionStatus['POST_NOTIFICATIONS'] ?? true,
        'microphoneVoiceInput': deviceComp?.specs.permissionStatus['RECORD_AUDIO'] ?? true,
      },
      'motorcycleAndBluetooth': {
        'bikeModel': bike.model,
        'bikeYear': bike.year,
        'tftProtocol': bike.tftStatus,
        'connectionState': appState.bccuState,
        'deviceName': bike.deviceName.isNotEmpty ? bike.deviceName : 'None',
        'maskedAddress': maskMac(navService.connectedDeviceAddress),
        'isAuthenticated': appState.isBccuAuthenticated,
        'navigationRelaying': appState.navigationData.navigationActive,
      },
      'navigationAndBackground': {
        'isNavigating': appState.navigationData.navigationActive,
        'destinationName': (appState.navigationData.destinationName != null &&
                appState.navigationData.destinationName!.isNotEmpty)
            ? appState.navigationData.destinationName!
            : 'None',
        'isGpsTracking': appState.isRideRecordingActive,
        'backgroundServiceActive': appState.isRideRecordingActive || appState.navigationData.navigationActive,
      },
      'voiceAssistant': {
        'isEnabled': voiceService.isEnabled,
        'language': voiceService.language,
        'voiceNavigationEnabled': voiceService.voiceNavigationEnabled,
        'voiceSpeedAlertsEnabled': voiceService.voiceSpeedAlertsEnabled,
        'voiceSafetyAlertsEnabled': voiceService.voiceSafetyAlertsEnabled,
      },
      'systemHealthSummary': {
        'overallStatus': totalErrors == 0
            ? 'HEALTHY'
            : (totalErrors > 5 ? 'ACTION_REQUIRED' : 'ATTENTION_NEEDED'),
        'totalRecordedEvents': totalEvents,
        'errorCount': totalErrors,
        'warningCount': totalWarnings,
        'healthModulesSummary': healthReport != null
            ? {
                'rating': healthReport.overallRating.name.toUpperCase(),
                'passed': healthReport.passedCount,
                'warnings': healthReport.warningCount,
                'failed': healthReport.failedCount,
              }
            : null,
      },
      'categoryBreakdown': DiagnosticCategory.values.map((cat) => {
            'category': cat.shortName,
            'eventsCount': getEventCount(cat),
            'errorsCount': getErrorCount(cat),
          }).toList(),
      'recentStabilityNotices': ErrorReportingService.instance.errorReports.take(10).map((e) => {
            'category': e.category.displayName,
            'timestamp': e.timestamp.toIso8601String(),
            'message': e.message,
          }).toList(),
    };
  }

  String generateComprehensiveDiagnosticJson({
    required AppStateProvider appState,
    DeviceCompatibilityResult? deviceComp,
    AppHealthReport? healthReport,
  }) {
    final report = generateComprehensiveDiagnosticReport(
      appState: appState,
      deviceComp: deviceComp,
      healthReport: healthReport,
    );
    return const JsonEncoder.withIndent('  ').convert(report);
  }

  String generateCategoryReportJson(DiagnosticCategory category) {
    final logs = _categoryLogs[category] ?? [];
    final data = {
      'category': category.displayName,
      'exportedAt': DateTime.now().toIso8601String(),
      'count': logs.length,
      'events': logs.map((e) => e.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  @visibleForTesting
  void seedTestEventForTesting(DiagnosticCategory category, String eventType, DiagnosticSeverity severity, [Map<String, dynamic>? details]) {
    final event = DiagnosticEvent(
      category: category,
      timestamp: DateTime.now(),
      eventType: eventType,
      severity: severity,
      details: details ?? {},
    );
    final list = _categoryLogs[category];
    if (list != null) {
      list.insert(0, event);
      if (list.length > maxEventsPerCategory) {
        _categoryLogs[category] = list.sublist(0, maxEventsPerCategory);
      }
    }
    notifyListeners();
  }
}

