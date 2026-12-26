import 'package:flutter/foundation.dart';
import 'diagnostic_service.dart';
import 'telemetry_service.dart';

/// Categories for captured technical app errors
enum ErrorCategory {
  crash,
  screenLoad,
  buttonAction,
  database,
  maps,
  voice,
  bluetooth,
  notification,
  backup,
  framework,
  network,
  unknown,
}

extension ErrorCategoryExtension on ErrorCategory {
  String get displayName {
    switch (this) {
      case ErrorCategory.crash:
        return 'App Crash / Exception';
      case ErrorCategory.screenLoad:
        return 'Screen Loading Failure';
      case ErrorCategory.buttonAction:
        return 'Button / User Action';
      case ErrorCategory.database:
        return 'Database / Storage';
      case ErrorCategory.maps:
        return 'Google Maps Failure';
      case ErrorCategory.voice:
        return 'Voice Assistant Failure';
      case ErrorCategory.bluetooth:
        return 'Bluetooth / BLE Communication';
      case ErrorCategory.notification:
        return 'Notification / Reminder';
      case ErrorCategory.backup:
        return 'Backup / Restore Failure';
      case ErrorCategory.framework:
        return 'Flutter Framework Error';
      case ErrorCategory.network:
        return 'Network / API Error';
      case ErrorCategory.unknown:
        return 'System Error';
    }
  }

  DiagnosticCategory toDiagnosticCategory() {
    switch (this) {
      case ErrorCategory.bluetooth:
        return DiagnosticCategory.bluetooth;
      case ErrorCategory.maps:
        return DiagnosticCategory.navigation;
      case ErrorCategory.database:
      case ErrorCategory.backup:
        return DiagnosticCategory.databaseStorage;
      case ErrorCategory.voice:
      case ErrorCategory.notification:
      case ErrorCategory.screenLoad:
      case ErrorCategory.buttonAction:
      case ErrorCategory.crash:
      case ErrorCategory.framework:
      case ErrorCategory.network:
      case ErrorCategory.unknown:
        return DiagnosticCategory.appSystem;
    }
  }
}

/// A safe, sanitized technical error record
class SafeErrorReport {
  final String id;
  final DateTime timestamp;
  final ErrorCategory category;
  final String message;
  final String? technicalSummary;
  final String? stackTraceSummary;
  final bool isAutoDetected;
  final Map<String, dynamic> metadata;

  SafeErrorReport({
    required this.id,
    required this.timestamp,
    required this.category,
    required this.message,
    this.technicalSummary,
    this.stackTraceSummary,
    this.isAutoDetected = true,
    this.metadata = const {},
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'category': category.name,
        'categoryDisplayName': category.displayName,
        'message': message,
        'technicalSummary': technicalSummary,
        'stackTraceSummary': stackTraceSummary,
        'isAutoDetected': isAutoDetected,
        'metadata': metadata,
      };
}

/// Service that captures safe technical error information and prevents unlimited log growth
class ErrorReportingService extends ChangeNotifier {
  static final ErrorReportingService _instance = ErrorReportingService._internal();
  factory ErrorReportingService() => _instance;
  ErrorReportingService._internal();

  static ErrorReportingService get instance => _instance;

  static const int maxStoredErrors = 100;
  final List<SafeErrorReport> _errorReports = [];
  int _totalCaughtCount = 0;
  DateTime? _lastErrorTimestamp;

  List<SafeErrorReport> get errorReports => List.unmodifiable(_errorReports);
  int get totalCaughtCount => _totalCaughtCount;
  DateTime? get lastErrorTimestamp => _lastErrorTimestamp;

  /// Sensitive tokens regex to ensure no passwords, tokens, or API keys are ever stored
  static final RegExp _sensitivePattern = RegExp(
    r'(AIza[0-9A-Za-z-_]{35}|bearer\s+[A-Za-z0-9\-\._~\+\/]+=*|(?:password|token|secret|api_?key)[=:\s]+[^\s,;&]+)',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _macPattern = RegExp(
    r'\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b',
  );
  static final RegExp _uuidPattern = RegExp(
    r'\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b',
  );
  static final RegExp _coordPairPattern = RegExp(
    r'(?<!\d)-?(?:[0-8]?\d(?:\.\d{3,})|90(?:\.0{3,})),\s*-?(?:1[0-7]\d(?:\.\d{3,})|0?\d{1,2}(?:\.\d{3,})|180(?:\.0{3,}))(?!\d)',
  );
  static final RegExp _phonePattern = RegExp(
    r'(?<!\w)(?:\+\d{1,3}[\s\-]?)?(?:\(?\d{3,5}\)?[\s\-]?)?\d{3,5}[\s\-]?\d{4,5}(?!\w)',
  );
  static final RegExp _piiAssignmentPattern = RegExp(
    r'\b(?:rider_?name|display_?name|address)\s*[=:]\s*[^\n,;]+',
    caseSensitive: false,
  );

  /// Sanitizes text to strip sensitive credentials and PII (emails, phones, MACs, UUIDs, coordinates)
  static String sanitize(String input) {
    var out = input.replaceAllMapped(_sensitivePattern, (match) {
      final val = match.group(0) ?? '';
      if (val.toLowerCase().startsWith('aiza')) {
        return 'AIzaSy...[MASKED_KEY]';
      }
      return '[REDACTED_CREDENTIAL]';
    });
    out = out.replaceAll(_emailPattern, '[REDACTED_EMAIL]');
    out = out.replaceAll(_macPattern, '[REDACTED_MAC]');
    out = out.replaceAll(_uuidPattern, '[REDACTED_UUID]');
    out = out.replaceAll(_coordPairPattern, '[REDACTED_COORDS]');
    out = out.replaceAll(_piiAssignmentPattern, '[REDACTED_PII]');
    out = out.replaceAllMapped(_phonePattern, (match) {
      final raw = match.group(0) ?? '';
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      // Require >= 10 digits (or explicit '+' prefix with >= 8 digits) to avoid redacting timestamps/years
      if (raw.trimLeft().startsWith('+') ? digits.length >= 8 : digits.length >= 10 && digits.length <= 13) {
        return '[REDACTED_PHONE]';
      }
      return raw;
    });
    return out;
  }

  /// Handles Flutter framework errors safely
  void handleFlutterError(FlutterErrorDetails details) {
    _totalCaughtCount++;
    _lastErrorTimestamp = DateTime.now();

    final safeMessage = sanitize(details.exceptionAsString());
    final stackLines = details.stack?.toString().split('\n').take(4).join('; ');

    final report = SafeErrorReport(
      id: 'ERR-${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      category: ErrorCategory.framework,
      message: safeMessage.isNotEmpty ? safeMessage : 'Flutter Framework Error',
      technicalSummary: details.library ?? 'Flutter Core',
      stackTraceSummary: stackLines != null ? sanitize(stackLines) : null,
      isAutoDetected: true,
      metadata: {
        'context': details.context?.toString() ?? 'unknown_context',
      },
    );

    _addReport(report);

    // Also log to DiagnosticService
    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.appSystem,
      eventType: 'FLUTTER_FRAMEWORK_ERROR',
      severity: DiagnosticSeverity.error,
      details: {
        'error': safeMessage,
        'library': details.library ?? 'core',
      },
    );

    TelemetryService.instance.recordFlutterError(details, fatal: true);
  }

  /// Handles platform dispatcher errors
  bool handlePlatformError(Object error, StackTrace stack) {
    _totalCaughtCount++;
    _lastErrorTimestamp = DateTime.now();

    final safeMessage = sanitize(error.toString());
    final stackLines = stack.toString().split('\n').take(4).join('; ');

    final report = SafeErrorReport(
      id: 'ERR-${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      category: ErrorCategory.crash,
      message: safeMessage.isNotEmpty ? safeMessage : 'Unhandled Platform Error',
      technicalSummary: 'Asynchronous Platform Dispatcher',
      stackTraceSummary: sanitize(stackLines),
      isAutoDetected: true,
    );

    _addReport(report);

    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.appSystem,
      eventType: 'PLATFORM_DISPATCHER_ERROR',
      severity: DiagnosticSeverity.error,
      details: {'error': safeMessage},
    );

    TelemetryService.instance.recordError(
      error,
      stack,
      reason: 'Unhandled Platform Dispatcher Error',
      fatal: true,
    );

    return true; // Handled
  }

  /// Records an application error manually with technical context
  void recordError({
    required ErrorCategory category,
    required String message,
    Object? error,
    StackTrace? stack,
    Map<String, dynamic>? metadata,
    bool isAutoDetected = true,
  }) {
    _totalCaughtCount++;
    _lastErrorTimestamp = DateTime.now();

    final safeMessage = sanitize(message);
    final technical = error != null ? sanitize(error.toString()) : null;
    final stackLines = stack != null
        ? sanitize(stack.toString().split('\n').take(4).join('; '))
        : null;

    final cleanMetadata = <String, dynamic>{};
    metadata?.forEach((k, v) {
      if (v is String) {
        cleanMetadata[k] = sanitize(v);
      } else {
        cleanMetadata[k] = v;
      }
    });

    final report = SafeErrorReport(
      id: 'ERR-${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      category: category,
      message: safeMessage,
      technicalSummary: technical,
      stackTraceSummary: stackLines,
      isAutoDetected: isAutoDetected,
      metadata: cleanMetadata,
    );

    _addReport(report);

    DiagnosticService.instance.logEvent(
      category: category.toDiagnosticCategory(),
      eventType: 'APP_BUG_DETECTED',
      severity: DiagnosticSeverity.error,
      details: {
        'category': category.name,
        'message': safeMessage,
        ...?technical != null ? {'technical': technical} : null,
      },
    );

    TelemetryService.instance.recordError(
      error ?? safeMessage,
      stack,
      reason: '${category.name}: $safeMessage',
      fatal: false,
    );
  }

  void _addReport(SafeErrorReport report) {
    _errorReports.insert(0, report);
    // Bounded ring buffer: Cap to maxStoredErrors to prevent memory leak
    if (_errorReports.length > maxStoredErrors) {
      _errorReports.removeRange(maxStoredErrors, _errorReports.length);
    }
    notifyListeners();
  }

  void clearReports() {
    _errorReports.clear();
    notifyListeners();
  }
}
