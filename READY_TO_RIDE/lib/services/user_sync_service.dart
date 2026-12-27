import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Lightweight non-blocking service that syncs rider profile updates
/// to the READY TO NAVIGATE Admin Control Center (/api/v1/users/register).
class UserSyncService {
  static final UserSyncService _instance = UserSyncService._internal();
  static UserSyncService get instance => _instance;
  UserSyncService._internal();

  static const String _configuredBaseUrl = String.fromEnvironment(
    'ADMIN_SERVER_URL',
    defaultValue: 'https://ktm-sandy.vercel.app',
  );

  http.Client? _testClient;

  @visibleForTesting
  void setMockHttpClient(http.Client? client) {
    _testClient = client;
  }

  List<String> _getCandidateUrls() {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return const [];
    }
    final candidates = <String>[];
    if (_configuredBaseUrl.trim().isNotEmpty) {
      final base = _configuredBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      candidates.add('$base/api/v1/users/register');
    }
    if (kDebugMode) {
      if (!kIsWeb && Platform.isAndroid) {
        candidates.add('http://10.0.2.2:5000/api/v1/users/register');
      }
      candidates.add('http://localhost:5000/api/v1/users/register');
      candidates.add('http://127.0.0.1:5000/api/v1/users/register');
    }
    return candidates;
  }

  /// Syncs rider profile cleanly in the background; never throws or blocks offline usage.
  Future<bool> syncRiderProfile({
    String? id,
    required String riderName,
    String? email,
    String? bikeModel,
    String? bikeNickname,
    String appVersion = 'v1.0.0',
  }) async {
    final trimmedName = riderName.trim();
    if (trimmedName.isEmpty) return false;

    final urls = _testClient != null
        ? ['http://localhost:5000/api/v1/users/register']
        : _getCandidateUrls();
    if (urls.isEmpty) return false;

    final client = _testClient ?? http.Client();
    final payload = jsonEncode({
      if (id != null && id.trim().isNotEmpty) 'id': id.trim(),
      'riderName': trimmedName,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (bikeModel != null && bikeModel.trim().isNotEmpty)
        'bikeModel': bikeModel.trim(),
      if (bikeNickname != null && bikeNickname.trim().isNotEmpty)
        'bikeNickname': bikeNickname.trim(),
      'appVersion': appVersion,
    });

    try {
      for (final url in urls) {
        try {
          final res = await client
              .post(
                Uri.parse(url),
                headers: const {'Content-Type': 'application/json'},
                body: payload,
              )
              .timeout(const Duration(seconds: 4));
          if (res.statusCode == 200 || res.statusCode == 201) {
            return true;
          }
        } catch (_) {
          // Try next candidate
        }
      }
      return false;
    } finally {
      if (_testClient == null) {
        client.close();
      }
    }
  }
}
