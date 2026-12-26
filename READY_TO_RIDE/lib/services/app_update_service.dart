import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_version_model.dart';

/// Service managing application version policies, mandatory update enforcement,
/// and Google Play Core In-App Updates.
class AppUpdateService extends ChangeNotifier {
  static const String _methodChannelName = 'com.readytonavigate.app/app_update';
  static const MethodChannel _channel = MethodChannel(_methodChannelName);

  static const String _prefLastCheckTimestamp = 'ktm_app_version_last_check';

  // Singleton instance
  static AppUpdateService _instance = AppUpdateService._internal();
  static AppUpdateService get instance => _instance;

  @visibleForTesting
  static void setMockInstance(AppUpdateService mock) {
    _instance = mock;
  }

  AppSemanticVersion _installedVersion = const AppSemanticVersion(
    major: 1,
    minor: 0,
    patch: 0,
    buildNumber: 1,
    raw: '1.0.0+1',
  );

  AppVersionPolicy _policy = const AppVersionPolicy(
    minimumSupportedVersion: '1.0.0',
    minimumSupportedBuildNumber: 1,
    latestVersion: '1.0.0',
    latestBuildNumber: 1,
    isMandatory: false,
  );

  AppUpdateStatus _status = AppUpdateStatus.upToDate;
  InstallationSource _installationSource = InstallationSource.unknown;
  bool _isChecking = false;
  String? _lastError;
  bool _isPlayStoreUpdateAvailable = false;
  int _availablePlayStoreVersionCode = 0;
  bool _isImmediateAllowedOnPlayStore = false;
  bool _isFlexibleAllowedOnPlayStore = false;

  AppSemanticVersion get installedVersion => _installedVersion;
  AppVersionPolicy get policy => _policy;
  AppUpdateStatus get status => _status;
  InstallationSource get installationSource => _installationSource;
  bool get isChecking => _isChecking;
  String? get lastError => _lastError;
  bool get isPlayStoreUpdateAvailable => _isPlayStoreUpdateAvailable;
  int get availablePlayStoreVersionCode => _availablePlayStoreVersionCode;
  bool get isImmediateAllowedOnPlayStore => _isImmediateAllowedOnPlayStore;
  bool get isFlexibleAllowedOnPlayStore => _isFlexibleAllowedOnPlayStore;

  bool get isMandatoryUpdateRequired => _status == AppUpdateStatus.mandatoryUpdateRequired;
  bool get isOptionalUpdateAvailable => _status == AppUpdateStatus.optionalUpdateAvailable;

  AppUpdateService._internal() {
    _initPlatformInfo();
  }

  @visibleForTesting
  AppUpdateService.testing({
    AppSemanticVersion? installedVersion,
    AppVersionPolicy? policy,
    InstallationSource? installationSource,
  }) {
    if (installedVersion != null) _installedVersion = installedVersion;
    if (policy != null) _policy = policy;
    if (installationSource != null) _installationSource = installationSource;
  }

  Future<void> _initPlatformInfo() async {
    try {
      final source = await _channel.invokeMethod<String>('getInstallationSource');
      if (source == 'google_play') {
        _installationSource = InstallationSource.googlePlay;
      } else if (source != null && source.contains('sideload')) {
        _installationSource = InstallationSource.sideload;
      } else {
        _installationSource = InstallationSource.unknown;
      }
    } catch (_) {
      _installationSource = InstallationSource.unknown;
    }
  }

  /// Updates configured policy (e.g. from release owner configuration or remote endpoint).
  void setPolicy(AppVersionPolicy newPolicy) {
    _policy = newPolicy;
    _evaluateVersionAgainstPolicy();
    notifyListeners();
  }

  /// Sets installed version (useful for automated testing or environment overrides).
  void setInstalledVersion(String versionStr) {
    _installedVersion = AppSemanticVersion.parse(versionStr);
    _evaluateVersionAgainstPolicy();
    notifyListeners();
  }

  /// Primary update check.
  /// Evaluates installed version against release policy and queries Google Play Core.
  Future<AppUpdateStatus> checkUpdateStatus({
    bool forceRefresh = false,
    AppVersionPolicy? mockPolicy,
    String? mockInstalledVersion,
    http.Client? httpClient,
  }) async {
    _isChecking = true;
    _lastError = null;
    notifyListeners();

    if (mockInstalledVersion != null) {
      _installedVersion = AppSemanticVersion.parse(mockInstalledVersion);
    }
    if (mockPolicy != null) {
      _policy = mockPolicy;
    }

    try {
      // Step 1: Query remote JSON policy if configured
      if (_policy.remoteConfigEndpoint != null && _policy.remoteConfigEndpoint!.isNotEmpty) {
        await _fetchRemotePolicy(httpClient);
      }

      // Step 2: Query Google Play Core In-App Update API if on Android
      await _queryPlayCore();

      // Step 3: Evaluate installed version against policy
      _evaluateVersionAgainstPolicy();

      // Save last check timestamp
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_prefLastCheckTimestamp, DateTime.now().millisecondsSinceEpoch);
      } catch (_) {}
    } catch (e) {
      _lastError = e.toString();
      // Fail open: Never lock the user out if network or remote check fails
      if (_status != AppUpdateStatus.mandatoryUpdateRequired) {
        _status = AppUpdateStatus.checkFailed;
      }
    } finally {
      _isChecking = false;
      notifyListeners();
    }

    return _status;
  }

  Future<void> _fetchRemotePolicy(http.Client? client) async {
    final endpoint = _policy.remoteConfigEndpoint;
    if (endpoint == null || endpoint.isEmpty) return;

    try {
      final clientToUse = client ?? http.Client();
      final uri = Uri.parse(endpoint);
      final response = await clientToUse.get(uri).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body) as Map<String, dynamic>;
        _policy = AppVersionPolicy.fromJson(data);
      }
    } catch (e) {
      // Remote fetch error logged internally, fallback to current policy
      _lastError = 'Remote config unreachable: $e';
    }
  }

  Future<void> _queryPlayCore() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('checkForPlayStoreUpdate');
      if (result != null) {
        final isAvailable = result['isPlayStoreAvailable'] as bool? ?? false;
        final availabilityCode = result['updateAvailability'] as int? ?? 0;
        _isPlayStoreUpdateAvailable = isAvailable && (availabilityCode == 2 || availabilityCode == 3);
        _availablePlayStoreVersionCode = result['availableVersionCode'] as int? ?? 0;
        _isImmediateAllowedOnPlayStore = result['isImmediateAllowed'] as bool? ?? false;
        _isFlexibleAllowedOnPlayStore = result['isFlexibleAllowed'] as bool? ?? false;

        final sourceStr = result['installationSource'] as String?;
        if (sourceStr == 'google_play') {
          _installationSource = InstallationSource.googlePlay;
        } else if (sourceStr != null && sourceStr.contains('sideload')) {
          _installationSource = InstallationSource.sideload;
        }
      }
    } catch (e) {
      // Play Store unavailable or method not implemented (e.g. test environment / web)
      _isPlayStoreUpdateAvailable = false;
    }
  }

  /// Evaluates installed version against policy rules.
  void _evaluateVersionAgainstPolicy() {
    final minVer = _policy.minimumVersion;
    final targetVer = _policy.targetVersion;

    if (_installedVersion.isLessThan(minVer)) {
      // Below minimum supported version: MANDATORY UPDATE
      _status = AppUpdateStatus.mandatoryUpdateRequired;
    } else if (_installedVersion.isLessThan(targetVer) || _isPlayStoreUpdateAvailable) {
      // Satisfies minimum version, but newer version is available: OPTIONAL UPDATE
      _status = AppUpdateStatus.optionalUpdateAvailable;
    } else {
      // At or above target version: UP TO DATE
      _status = AppUpdateStatus.upToDate;
    }
  }

  /// Initiates the update flow.
  /// 1. Tries Google Play Immediate In-App Update.
  /// 2. If unavailable or not allowed, opens Google Play Store listing via market:// or web URL.
  /// 3. If sideloaded and direct download URL exists, opens direct download link.
  Future<bool> startUpdateFlow() async {
    try {
      // Try Play Core Immediate Update first if available
      if (_isImmediateAllowedOnPlayStore) {
        try {
          final res = await _channel.invokeMapMethod<String, dynamic>('startImmediateUpdate');
          if (res != null && res['status'] == 'SUCCESS') {
            return true;
          }
        } catch (_) {
          // Fall through to store listing
        }
      }

      // Try opening Google Play app via native method channel
      try {
        final opened = await _channel.invokeMethod<bool>('openPlayStoreListing');
        if (opened == true) return true;
      } catch (_) {}

      // Try url_launcher with market URI
      final marketUri = Uri.parse(_policy.playStoreUrl);
      if (await canLaunchUrl(marketUri)) {
        return await launchUrl(marketUri, mode: LaunchMode.externalApplication);
      }

      // Web fallback (Google Play Store listing)
      final webUri = Uri.parse(_policy.fallbackWebUrl);
      if (await canLaunchUrl(webUri)) {
        return await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }

      return false;
    } catch (e) {
      _lastError = 'Could not launch update: $e';
      return false;
    }
  }

  /// Called when the application resumes from background (e.g. after user returns from Play Store).
  /// Re-evaluates version to unlock the app if updated.
  Future<void> recheckOnResume() async {
    await checkUpdateStatus(forceRefresh: true);
  }
}
