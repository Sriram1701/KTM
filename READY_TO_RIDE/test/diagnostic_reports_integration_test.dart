import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/app_identity_service.dart';
import 'package:ktm_vibe/services/diagnostic_report_sender_service.dart';
import 'package:ktm_vibe/services/diagnostic_service.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('1. Unique User and App Identification (AppIdentityService)', () {
    test('Generates persistent App ID with RTR-USER- prefix on initial run', () async {
      final identityService = AppIdentityService.instance;
      await identityService.init();

      final id1 = identityService.appId;
      expect(id1.startsWith('RTR-USER-'), isTrue);
      expect(id1.length, equals(17)); // RTR-USER- (9 chars) + 8 hex chars = 17

      // Re-invoking should return identical persistent ID
      final id2 = identityService.appId;
      expect(id2, equals(id1));

      // Persisted in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ktm_persistent_app_id'), equals(id1));
    });
  });

  group('2. Diagnostic Report Submission to Admin Dashboard', () {
    test('Successful server submission generates Diagnostic Report ID and returns submittedSuccessfully', () async {
      final identityService = AppIdentityService.instance;
      await identityService.init();
      identityService.setAppIdForTesting('RTR-USER-8F29A61C');

      final diagService = DiagnosticService.instance;
      diagService.seedTestEventForTesting(
        DiagnosticCategory.bluetooth,
        'TEST_BLE_DISCONNECT',
        DiagnosticSeverity.warning,
        {'rssi': -88},
      );

      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      final mockClient = MockClient((request) async {
        expect(request.url.path, contains('/api/v1/diagnostics/submit'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;

        expect(body['appId'], equals('RTR-USER-8F29A61C'));
        expect(body['riderName'], equals('Sriram'));
        expect(body['consentGiven'], isTrue);
        expect(body['appVersion'], equals('2.4.0'));

        final categorized = body['categorizedLogs'] as Map<String, dynamic>;
        expect(categorized.containsKey('bluetooth'), isTrue);
        expect(categorized.containsKey('gps'), isTrue);
        expect(categorized.containsKey('navigation'), isTrue);
        expect(categorized.containsKey('rideRecording'), isTrue);
        expect(categorized.containsKey('tftGatt'), isTrue);
        expect(categorized.containsKey('fuelExpenses'), isTrue);
        expect(categorized.containsKey('applicationErrors'), isTrue);

        return http.Response(
          jsonEncode({
            'status': 'Submitted Successfully',
            'reportId': 'RTR-DIAG-TEST-001',
            'submittedAt': DateTime.now().toIso8601String(),
            'message': 'Saved in database',
          }),
          201,
          headers: {'Content-Type': 'application/json'},
        );
      });

      final senderService = DiagnosticReportSenderService.instance;
      senderService.setMockHttpClient(mockClient);

      final result = await senderService.sendDiagnosticReport(
        appState: appState,
        diagService: diagService,
        consentGiven: true,
      );

      expect(result.status, equals(DiagnosticSubmissionStatus.submittedSuccessfully));
      expect(result.reportId, equals('RTR-DIAG-TEST-001'));
      expect(senderService.lastSubmittedReportId, equals('RTR-DIAG-TEST-001'));
      expect(senderService.hasPendingSubmission, isFalse);
    });

    test('Network failure queues report offline for retry without false success', () async {
      final identityService = AppIdentityService.instance;
      await identityService.init();

      final diagService = DiagnosticService.instance;
      final appState = AppStateProvider();

      // Mock client that simulates network failure
      final mockClient = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      final senderService = DiagnosticReportSenderService.instance;
      senderService.setMockHttpClient(mockClient);

      final result = await senderService.sendDiagnosticReport(
        appState: appState,
        diagService: diagService,
        consentGiven: true,
      );

      expect(result.status, equals(DiagnosticSubmissionStatus.pendingRetry));
      expect(senderService.hasPendingSubmission, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('ktm_pending_diag_report_payload'), isTrue);

      // Now simulate network restored and retry pending submission
      final restoredClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'Submitted Successfully',
            'reportId': 'RTR-DIAG-RETRY-999',
            'message': 'Saved after retry',
          }),
          201,
          headers: {'Content-Type': 'application/json'},
        );
      });
      senderService.setMockHttpClient(restoredClient);

      final retryResult = await senderService.retryPendingSubmission();
      expect(retryResult.status, equals(DiagnosticSubmissionStatus.submittedSuccessfully));
      expect(retryResult.reportId, equals('RTR-DIAG-RETRY-999'));
      expect(senderService.hasPendingSubmission, isFalse);
      expect(prefs.containsKey('ktm_pending_diag_report_payload'), isFalse);
    });
  });

  group('3. Send Diagnostic Report Screen UI & Sheet Verification', () {
    testWidgets('Diagnostics screen opens and displays without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final appState = AppStateProvider();
      await appState.setRiderName('Sriram');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
          ],
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // DiagnosticsScreen should render cleanly
      expect(find.byType(DiagnosticsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
