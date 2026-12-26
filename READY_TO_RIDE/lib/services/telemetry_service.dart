import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'error_reporting_service.dart';

abstract class AnalyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  });
}

abstract class CrashlyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> recordFlutterError(FlutterErrorDetails details, {bool fatal = false});
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  });
}

class _FirebaseAnalyticsBackend implements AnalyticsBackend {
  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);
  }

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseAnalytics.instance.logEvent(
      name: name,
      parameters: parameters,
    );
  }
}

class _FirebaseCrashlyticsBackend implements CrashlyticsBackend {
  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
  }

  @override
  Future<void> recordFlutterError(
    FlutterErrorDetails details, {
    bool fatal = false,
  }) async {
    if (Firebase.apps.isEmpty) return;
    if (fatal) {
      await FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    } else {
      await FirebaseCrashlytics.instance.recordFlutterError(details);
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseCrashlytics.instance.recordError(
      error,
      stack,
      reason: reason,
      fatal: fatal,
    );
  }
}

/// Opt-in privacy-first bridge for Firebase Analytics and Crashlytics.
/// Both telemetry streams default to OFF until explicitly enabled by the rider.
class TelemetryService extends ChangeNotifier {
  static final TelemetryService instance = TelemetryService._internal();

  static const String analyticsConsentKey = 'ktm_analytics_consent_v1';
  static const String crashlyticsConsentKey = 'ktm_crashlytics_consent_v1';
  static const String consentPromptShownKey = 'ktm_telemetry_prompt_shown_v1';

  static final RegExp _blockedKeyPattern = RegExp(
    r'(lat|lng|lon|coord|address|name|rider|mac|uuid|token|password|secret|key|transcript|payload|email|phone|route)',
    caseSensitive: false,
  );

  TelemetryService._internal();

  AnalyticsBackend _analytics = _FirebaseAnalyticsBackend();
  CrashlyticsBackend _crashlytics = _FirebaseCrashlyticsBackend();

  bool _initialized = false;
  bool _analyticsConsent = false;
  bool _crashlyticsConsent = false;
  bool _consentPromptShown = false;

  bool get isInitialized => _initialized;
  bool get analyticsConsent => _analyticsConsent;
  bool get crashlyticsConsent => _crashlyticsConsent;
  bool get consentPromptShown => _consentPromptShown;

  @visibleForTesting
  void setTestBackends({
    AnalyticsBackend? analytics,
    CrashlyticsBackend? crashlytics,
  }) {
    if (analytics != null) _analytics = analytics;
    if (crashlytics != null) _crashlytics = crashlytics;
  }

  @visibleForTesting
  void resetForTesting() {
    _analytics = _FirebaseAnalyticsBackend();
    _crashlytics = _FirebaseCrashlyticsBackend();
    _initialized = false;
    _analyticsConsent = false;
    _crashlyticsConsent = false;
    _consentPromptShown = false;
  }

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _analyticsConsent = prefs.getBool(analyticsConsentKey) ?? false;
      _crashlyticsConsent = prefs.getBool(crashlyticsConsentKey) ?? false;
      _consentPromptShown = prefs.getBool(consentPromptShownKey) ?? false;
    } catch (_) {
      _analyticsConsent = false;
      _crashlyticsConsent = false;
      _consentPromptShown = false;
    }

    await _applyCollectionStates();
    _initialized = true;
    notifyListeners();
  }

  Future<void> _applyCollectionStates() async {
    try {
      await _analytics.setCollectionEnabled(_analyticsConsent);
    } catch (e) {
      debugPrint('[TelemetryService] Analytics toggle notice: $e');
    }
    try {
      await _crashlytics.setCollectionEnabled(_crashlyticsConsent);
    } catch (e) {
      debugPrint('[TelemetryService] Crashlytics toggle notice: $e');
    }
  }

  Future<void> setAnalyticsConsent(bool enabled) async {
    _analyticsConsent = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(analyticsConsentKey, enabled);
    } catch (e) {
      debugPrint('[TelemetryService] Error persisting analytics consent: $e');
    }
    try {
      await _analytics.setCollectionEnabled(enabled);
    } catch (e) {
      debugPrint('[TelemetryService] Error applying analytics consent: $e');
    }
  }

  Future<void> setCrashlyticsConsent(bool enabled) async {
    _crashlyticsConsent = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(crashlyticsConsentKey, enabled);
    } catch (e) {
      debugPrint('[TelemetryService] Error persisting crashlytics consent: $e');
    }
    try {
      await _crashlytics.setCollectionEnabled(enabled);
    } catch (e) {
      debugPrint('[TelemetryService] Error applying crashlytics consent: $e');
    }
  }

  Future<void> markConsentPromptShown() async {
    _consentPromptShown = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(consentPromptShownKey, true);
    } catch (_) {}
  }

  /// Strips sensitive keys and sanitizes string values before sending Analytics parameters.
  static Map<String, Object>? sanitizeParameters(Map<String, Object?>? raw) {
    if (raw == null || raw.isEmpty) return null;
    final clean = <String, Object>{};
    raw.forEach((key, value) {
      if (value == null) return;
      if (_blockedKeyPattern.hasMatch(key)) return;
      if (value is num || value is bool) {
        clean[key] = value;
      } else {
        final sanitized = ErrorReportingService.sanitize(value.toString()).trim();
        if (sanitized.isNotEmpty) {
          clean[key] = sanitized.length > 100 ? sanitized.substring(0, 100) : sanitized;
        }
      }
    });
    return clean.isEmpty ? null : clean;
  }

  Future<void> logEvent(String name, {Map<String, Object?>? parameters}) async {
    if (!_analyticsConsent) return;
    try {
      await _analytics.logEvent(
        name: name,
        parameters: sanitizeParameters(parameters),
      );
    } catch (e) {
      debugPrint('[TelemetryService] Safe logEvent notice: $e');
    }
  }

  Future<void> recordFlutterError(
    FlutterErrorDetails details, {
    bool fatal = false,
  }) async {
    if (!_crashlyticsConsent) return;
    try {
      final safeDetails = FlutterErrorDetails(
        exception: ErrorReportingService.sanitize(details.exceptionAsString()),
        stack: details.stack,
        library: details.library,
        context: details.context != null
            ? ErrorDescription(
                ErrorReportingService.sanitize(details.context!.toDescription()),
              )
            : null,
      );
      await _crashlytics.recordFlutterError(safeDetails, fatal: fatal);
    } catch (e) {
      debugPrint('[TelemetryService] Safe recordFlutterError notice: $e');
    }
  }

  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    if (!_crashlyticsConsent) return;
    try {
      final safeReason = reason != null ? ErrorReportingService.sanitize(reason) : null;
      final safeError = ErrorReportingService.sanitize(error.toString());
      await _crashlytics.recordError(
        safeError,
        stack,
        reason: safeReason,
        fatal: fatal,
      );
    } catch (e) {
      debugPrint('[TelemetryService] Safe recordError notice: $e');
    }
  }
}
