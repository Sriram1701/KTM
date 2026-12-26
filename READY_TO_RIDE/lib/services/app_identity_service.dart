import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Unique and Persistent User/Application Identity Service
/// Generates and securely persists a non-sensitive unique App ID
/// (e.g., RTR-USER-8F29A61C) during first install/setup.
/// Reused across all diagnostic submissions, bug reports, and telemetry.
class AppIdentityService extends ChangeNotifier {
  static final AppIdentityService _instance = AppIdentityService._internal();
  static AppIdentityService get instance => _instance;
  factory AppIdentityService() => _instance;
  AppIdentityService._internal();

  static const String _prefKeyAppId = 'ktm_persistent_app_id';
  static const String _prefKeyFirstInstalled = 'ktm_first_installed_timestamp';

  String _appId = '';
  DateTime? _firstInstalledAt;
  bool _isInitialized = false;

  String get appId {
    if (_appId.isEmpty) {
      _appId = _generatePersistentAppId();
    }
    return _appId;
  }

  DateTime? get firstInstalledAt => _firstInstalledAt;
  bool get isInitialized => _isInitialized;

  /// Initializes persistent App ID from SharedPreferences
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      var storedId = prefs.getString(_prefKeyAppId);
      if (storedId == null || storedId.trim().isEmpty) {
        storedId = _generatePersistentAppId();
        await prefs.setString(_prefKeyAppId, storedId);
      }
      _appId = storedId;

      final installedStr = prefs.getString(_prefKeyFirstInstalled);
      if (installedStr == null) {
        _firstInstalledAt = DateTime.now();
        await prefs.setString(_prefKeyFirstInstalled, _firstInstalledAt!.toIso8601String());
      } else {
        _firstInstalledAt = DateTime.tryParse(installedStr) ?? DateTime.now();
      }

      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      if (_appId.isEmpty) {
        _appId = _generatePersistentAppId();
      }
      _isInitialized = true;
    }
  }

  /// Generates non-sensitive unique hex identifier (8 hex characters)
  String _generatePersistentAppId() {
    final rand = Random();
    final bytes = List<int>.generate(4, (_) => rand.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join();
    return 'RTR-USER-$hex';
  }

  @visibleForTesting
  void setAppIdForTesting(String id) {
    _appId = id;
    _isInitialized = true;
  }
}
