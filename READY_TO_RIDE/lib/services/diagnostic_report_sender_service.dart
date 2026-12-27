import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_state.dart';
import 'app_identity_service.dart';
import 'device_compatibility_service.dart';
import 'diagnostic_service.dart';
import 'error_reporting_service.dart';

/// 5 Accurate Diagnostic Submission Statuses as specified in requirements
enum DiagnosticSubmissionStatus {
  readyToSubmit,
  submitting,
  submittedSuccessfully,
  pendingRetry,
  submissionFailed,
}

extension DiagnosticSubmissionStatusExtension on DiagnosticSubmissionStatus {
  String get displayName {
    switch (this) {
      case DiagnosticSubmissionStatus.readyToSubmit:
        return 'Ready to Submit';
      case DiagnosticSubmissionStatus.submitting:
        return 'Submitting...';
      case DiagnosticSubmissionStatus.submittedSuccessfully:
        return 'Submitted Successfully';
      case DiagnosticSubmissionStatus.pendingRetry:
        return 'Pending Retry';
      case DiagnosticSubmissionStatus.submissionFailed:
        return 'Submission Failed';
    }
  }
}

/// Structured Diagnostic Submission Result
class DiagnosticSubmissionResult {
  final DiagnosticSubmissionStatus status;
  final String? reportId;
  final String message;
  final DateTime timestamp;

  const DiagnosticSubmissionResult({
    required this.status,
    this.reportId,
    required this.message,
    required this.timestamp,
  });
}

/// Centralized Diagnostic Report Sender Service
/// Connects READY TO RIDE diagnostic logging directly to the Admin Dashboard
class DiagnosticReportSenderService extends ChangeNotifier {
  static final DiagnosticReportSenderService _instance = DiagnosticReportSenderService._internal();
  static DiagnosticReportSenderService get instance => _instance;
  factory DiagnosticReportSenderService() => _instance;
  DiagnosticReportSenderService._internal();

  static const String _prefPendingPayloadKey = 'ktm_pending_diag_report_payload';
  static const String _prefLastReportIdKey = 'ktm_last_diag_submitted_report_id';
  static const String _prefLastReportDateKey = 'ktm_last_diag_submitted_report_date';

  String? _lastSubmittedReportId;
  DateTime? _lastSubmittedDate;
  bool _hasPendingSubmission = false;

  String? get lastSubmittedReportId => _lastSubmittedReportId;
  DateTime? get lastSubmittedDate => _lastSubmittedDate;
  bool get hasPendingSubmission => _hasPendingSubmission;

  http.Client? _testHttpClient;

  @visibleForTesting
  void setMockHttpClient(http.Client client) {
    _testHttpClient = client;
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _lastSubmittedReportId = prefs.getString(_prefLastReportIdKey);
      final dateStr = prefs.getString(_prefLastReportDateKey);
      if (dateStr != null) {
        _lastSubmittedDate = DateTime.tryParse(dateStr);
      }
      _hasPendingSubmission = prefs.containsKey(_prefPendingPayloadKey);
      notifyListeners();
    } catch (_) {}
  }

  static const String _configuredBaseUrl = String.fromEnvironment(
    'ADMIN_SERVER_URL',
    defaultValue: 'https://ktm-sandy.vercel.app',
  );

  /// Resolves candidate URLs to connect to Admin Dashboard server
  List<String> _getCandidateUrls() {
    final candidates = <String>[];
    if (_configuredBaseUrl.trim().isNotEmpty) {
      final base = _configuredBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      candidates.add('$base/api/v1/diagnostics/submit');
    }
    if (!kDebugMode) return candidates;
    // Default emulator candidate on Android
    if (!kIsWeb && Platform.isAndroid) {
      candidates.add('http://10.0.2.2:5000/api/v1/diagnostics/submit');
    }
    // Standard desktop / web candidate
    candidates.add('http://localhost:5000/api/v1/diagnostics/submit');
    candidates.add('http://127.0.0.1:5000/api/v1/diagnostics/submit');
    return candidates;
  }

  /// Prepares categorized log map from actual in-memory and persistent logs
  Map<String, dynamic> buildCategorizedLogsPayload(DiagnosticService diagService) {
    return {
      'bluetooth': diagService.getLogsForCategory(DiagnosticCategory.bluetooth).map((e) => e.toJson()).toList(),
      'gps': diagService.getLogsForCategory(DiagnosticCategory.gps).map((e) => e.toJson()).toList(),
      'navigation': diagService.getLogsForCategory(DiagnosticCategory.navigation).map((e) => e.toJson()).toList(),
      'rideRecording': diagService.getLogsForCategory(DiagnosticCategory.rideRecording).map((e) => e.toJson()).toList(),
      'tftGatt': diagService.getLogsForCategory(DiagnosticCategory.tftGatt).map((e) => e.toJson()).toList(),
      'fuelExpenses': diagService.getLogsForCategory(DiagnosticCategory.databaseStorage).map((e) => e.toJson()).toList(),
      'applicationErrors': [
        ...diagService.getLogsForCategory(DiagnosticCategory.appSystem).map((e) => e.toJson()),
        ...ErrorReportingService.instance.errorReports.map((e) => {
          'id': e.id,
          'timestamp': e.timestamp.toIso8601String(),
          'eventType': e.category.displayName,
          'severity': 'error',
          'details': {
            'message': e.message,
            'stackTrace': e.stackTraceSummary ?? '',
          }
        }),
      ],
    };
  }

  /// Sends a complete diagnostic report to the Admin Dashboard
  Future<DiagnosticSubmissionResult> sendDiagnosticReport({
    required AppStateProvider appState,
    required DiagnosticService diagService,
    DeviceCompatibilityResult? deviceComp,
    required bool consentGiven,
  }) async {
    final now = DateTime.now();

    if (!consentGiven) {
      return DiagnosticSubmissionResult(
        status: DiagnosticSubmissionStatus.submissionFailed,
        message: 'Consent Required: Please approve sharing diagnostic telemetry.',
        timestamp: now,
      );
    }

    final appId = AppIdentityService.instance.appId;
    final riderName = appState.riderDisplayName;
    final bikeModel = appState.activeBike.model;
    final totalEvents = diagService.getTotalEventCount();
    final warningsCount = diagService.getTotalWarningCount();
    final errorsCount = diagService.getTotalErrorCount();
    final categorizedLogs = buildCategorizedLogsPayload(diagService);
    final reportData = diagService.generateComprehensiveDiagnosticReport(
      appState: appState,
      deviceComp: deviceComp,
    );

    final payload = {
      'appId': appId,
      'riderName': riderName,
      'bikeModel': bikeModel,
      'appVersion': '2.4.0',
      'androidVersion': deviceComp != null
          ? '${deviceComp.specs.osName} ${deviceComp.specs.osVersion}'.trim()
          : 'Android Native',
      'consentGiven': true,
      'totalEvents': totalEvents,
      'warningsCount': warningsCount,
      'errorsCount': errorsCount,
      'bluetoothStatus': appState.bccuState,
      'mapsStatus': appState.navigationData.navigationActive ? 'Active Navigation' : 'Idle',
      'voiceStatus': appState.voiceAssistant.isEnabled ? 'Enabled' : 'Disabled',
      'storageStatus': 'OK',
      'summaryText': 'Rider-submitted technical diagnostic report ($riderName • $bikeModel)',
      'categorizedLogs': categorizedLogs,
      'reportData': reportData,
    };

    return await _executeHttpSubmission(payload);
  }

  /// Retries a pending/queued diagnostic submission
  Future<DiagnosticSubmissionResult> retryPendingSubmission() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefPendingPayloadKey);
    if (raw == null || raw.isEmpty) {
      _hasPendingSubmission = false;
      notifyListeners();
      return DiagnosticSubmissionResult(
        status: DiagnosticSubmissionStatus.readyToSubmit,
        message: 'No pending report in queue.',
        timestamp: DateTime.now(),
      );
    }

    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      return await _executeHttpSubmission(payload);
    } catch (e) {
      return DiagnosticSubmissionResult(
        status: DiagnosticSubmissionStatus.submissionFailed,
        message: 'Invalid queued payload: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  /// Internal HTTP dispatch with automatic candidate fallback and offline queueing
  Future<DiagnosticSubmissionResult> _executeHttpSubmission(Map<String, dynamic> payload) async {
    final client = _testHttpClient ?? http.Client();
    final candidateUrls = _getCandidateUrls();
    final now = DateTime.now();

    String? lastNetworkError;

    for (final url in candidateUrls) {
      try {
        final uri = Uri.parse(url);
        final response = await client.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 5));

        if (response.statusCode == 201) {
          final resData = jsonDecode(response.body) as Map<String, dynamic>;
          final reportId = resData['reportId'] as String? ?? 'RTR-DIAG-${now.millisecondsSinceEpoch}';

          // Successfully accepted by server: clear queue & record last submitted
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(_prefPendingPayloadKey);
          await prefs.setString(_prefLastReportIdKey, reportId);
          await prefs.setString(_prefLastReportDateKey, now.toIso8601String());

          _lastSubmittedReportId = reportId;
          _lastSubmittedDate = now;
          _hasPendingSubmission = false;
          notifyListeners();

          return DiagnosticSubmissionResult(
            status: DiagnosticSubmissionStatus.submittedSuccessfully,
            reportId: reportId,
            message: 'Diagnostic report saved to Admin Dashboard successfully.',
            timestamp: now,
          );
        } else {
          lastNetworkError = 'Server responded with HTTP ${response.statusCode}: ${response.body}';
        }
      } catch (e) {
        lastNetworkError = e.toString();
        // Continue to next candidate URL
      }
    }

    // Network / server unavailable: queue safely for retry
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefPendingPayloadKey, jsonEncode(payload));
      _hasPendingSubmission = true;
      notifyListeners();
    } catch (_) {}

    return DiagnosticSubmissionResult(
      status: DiagnosticSubmissionStatus.pendingRetry,
      message: 'Server unreachable ($lastNetworkError). Report safely queued for retry.',
      timestamp: now,
    );
  }
}
