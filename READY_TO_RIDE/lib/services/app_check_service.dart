import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

typedef AppCheckActivateCallback = Future<void> Function({
  required bool usePlayIntegrity,
});

/// Safe wrapper around Firebase App Check initialization for Android.
///
/// Uses [AndroidPlayIntegrityProvider] in release/profile builds and
/// [AndroidDebugProvider] in debug builds without exposing debug tokens.
class AppCheckService {
  AppCheckService._internal();
  static final AppCheckService instance = AppCheckService._internal();

  bool _initialized = false;
  bool _usedPlayIntegrity = false;
  String? _lastError;
  AppCheckActivateCallback? _activateOverride;

  bool get isInitialized => _initialized;
  bool get usedPlayIntegrity => _usedPlayIntegrity;
  String? get lastError => _lastError;

  @visibleForTesting
  void configureForTesting({AppCheckActivateCallback? activateOverride}) {
    _activateOverride = activateOverride;
    _initialized = false;
    _usedPlayIntegrity = false;
    _lastError = null;
  }

  @visibleForTesting
  void resetForTesting() {
    _activateOverride = null;
    _initialized = false;
    _usedPlayIntegrity = false;
    _lastError = null;
  }

  /// Selects Play Integrity in release/profile and debug provider in debug mode.
  static bool shouldUsePlayIntegrityForMode({
    bool isRelease = kReleaseMode,
    bool isProfile = kProfileMode,
  }) {
    return isRelease || isProfile;
  }

  /// Initializes Firebase App Check safely before callable backend operations.
  /// Never throws or prints secrets/tokens so startup remains resilient offline
  /// or on emulators/tests.
  Future<bool> initialize({bool? forcePlayIntegrity}) async {
    if (_initialized) return true;

    final usePlayIntegrity =
        forcePlayIntegrity ?? shouldUsePlayIntegrityForMode();

    try {
      if (_activateOverride != null) {
        await _activateOverride!(usePlayIntegrity: usePlayIntegrity);
        _initialized = true;
        _usedPlayIntegrity = usePlayIntegrity;
        _lastError = null;
        return true;
      }

      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        return false;
      }

      if (Firebase.apps.isEmpty) {
        return false;
      }

      await FirebaseAppCheck.instance.activate(
        providerAndroid: usePlayIntegrity
            ? const AndroidPlayIntegrityProvider()
            : const AndroidDebugProvider(),
      );

      _initialized = true;
      _usedPlayIntegrity = usePlayIntegrity;
      _lastError = null;
      return true;
    } catch (e) {
      _initialized = false;
      _lastError = e.runtimeType.toString();
      debugPrint('[AppCheck] Safe initialization notice: ${e.runtimeType}');
      return false;
    }
  }
}
