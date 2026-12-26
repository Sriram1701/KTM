import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import 'ai_riding_companion.dart';

/// Secure Client-Server AI Architecture Service
///
/// Security & Architectural Principles:
/// 1. ZERO HARDCODED KEYS: Secret API keys (OpenAI / Gemini) must NEVER be stored
///    inside mobile client Dart code, compiled APKs, or public Git repositories.
/// 2. SECURE SERVER PROXY: Requests can be forwarded to a secure backend endpoint
///    (e.g., Firebase Cloud Functions, Cloud Run, AWS Lambda) which securely signs
///    and authorizes LLM calls.
/// 3. INSTANT OFFLINE HYBRID: If no backend proxy is configured, or when the rider
///    is off-grid without mobile data, the app transparently uses the built-in
///    [AiRidingCompanionEngine] with 0ms latency and ₹0 cost.
class AiBackendService extends ChangeNotifier {
  static const String _prefsServerUrlKey = 'ktm_ai_proxy_server_url';
  static const String _prefsAiEnabledKey = 'ktm_ai_cloud_backend_enabled';

  String? _proxyServerUrl;
  bool _isCloudBackendEnabled = false;
  bool _isProcessing = false;
  String? _lastError;

  String? get proxyServerUrl => _proxyServerUrl;
  bool get isCloudBackendEnabled => _isCloudBackendEnabled;
  bool get isProcessing => _isProcessing;
  String? get lastError => _lastError;

  AiBackendService() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _proxyServerUrl = prefs.getString(_prefsServerUrlKey);
      _isCloudBackendEnabled = prefs.getBool(_prefsAiEnabledKey) ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setProxyServerUrl(String? url) async {
    _proxyServerUrl = url?.trim();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_proxyServerUrl == null || _proxyServerUrl!.isEmpty) {
        await prefs.remove(_prefsServerUrlKey);
      } else {
        await prefs.setString(_prefsServerUrlKey, _proxyServerUrl!);
      }
    } catch (_) {}
  }

  Future<void> setCloudBackendEnabled(bool enabled) async {
    _isCloudBackendEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsAiEnabledKey, enabled);
    } catch (_) {}
  }

  /// Processes rider question: uses cloud proxy if enabled and configured,
  /// otherwise uses local [AiRidingCompanionEngine].
  Future<String> queryAssistant({
    required String query,
    required String language,
    required AppStateProvider state,
  }) async {
    final lower = query.toLowerCase();

    // If cloud AI backend is enabled and valid URL is set, attempt secure call
    if (_isCloudBackendEnabled &&
        _proxyServerUrl != null &&
        _proxyServerUrl!.isNotEmpty) {
      _isProcessing = true;
      _lastError = null;
      notifyListeners();

      try {
        final bike = state.activeBike;
        final payload = {
          'query': query,
          'language': language,
          'context': {
            'bikeModel': bike.displayModel,
            'odometer': bike.odometer,
            'batteryVoltage': bike.batteryVoltage,
            'fuelLevel': bike.fuelLevel,
            'isBleConnected': state.isBluetoothConnected,
          },
        };

        final response = await http
            .post(
              Uri.parse(_proxyServerUrl!),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          if (data.containsKey('answer') && data['answer'] is String) {
            _isProcessing = false;
            notifyListeners();
            return data['answer'] as String;
          }
        }
      } catch (e) {
        _lastError = 'Cloud AI error ($e), fallback to local engine';
        debugPrint('AiBackendService error: $e');
      } finally {
        _isProcessing = false;
        notifyListeners();
      }
    }

    // High-performance, offline verified answer (0ms latency, ₹0 operating cost)
    return AiRidingCompanionEngine.generateAnswer(
      query: query,
      lowerQuery: lower,
      language: language,
      state: state,
    );
  }

  /// Operating cost breakdown for documentation & transparency
  static Map<String, String> get operatingCostEstimation => const {
        'Local Engine (Default)': r'₹0.00 / $0.00 (100% offline & free)',
        'Gemini 1.5 Flash Proxy': r'~$0.075 / 1M input tokens (~$0.0001 per query)',
        'GPT-4o-mini Proxy': r'~$0.150 / 1M input tokens (~$0.0002 per query)',
        'Recommended Architecture': 'Self-hosted Firebase Cloud Function with Gemini 1.5 Flash',
      };
}
