import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/screens/support_dashboard_screen.dart';
import 'package:ktm_vibe/services/live_diagnostic_engine.dart';
import 'package:ktm_vibe/services/remote_support_service.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RemoteSupportService Tests', () {
    late RemoteSupportService service;
    late AppStateProvider appState;
    late LiveDiagnosticEngine engine;

    setUp(() async {
      service = RemoteSupportService();
      await service.resetToDefaults();
      appState = AppStateProvider();
      engine = LiveDiagnosticEngine();
    });

    test('1. Service initializes with realistic pre-seeded test reports', () {
      expect(service.allTickets.isNotEmpty, isTrue);
      expect(service.testTickets.isNotEmpty, isTrue);

      final tftTicket = service.allTickets.firstWhere((t) => t.ticketId == 'KTM-SUP-849102');
      expect(tftTicket.bikeModel, 'KTM 390 Duke');
      expect(tftTicket.isTestReport, isTrue);
      expect(tftTicket.status, SupportStatus.troubleshootingSuggested);
      expect(tftTicket.auditTrail.isNotEmpty, isTrue);
    });

    test('2. Submission requires explicit user consent', () async {
      expect(
        () => service.submitDiagnosticReport(
          appState: appState,
          diagnosticEngine: engine,
          riderNotes: 'TFT not showing turn icons',
          riderContact: 'rider@example.com',
          userConsentGiven: false,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('3. Successful report submission logs structured ticket and audit trail', () async {
      final ticket = await service.submitDiagnosticReport(
        appState: appState,
        diagnosticEngine: engine,
        riderNotes: 'Bluetooth drops repeatedly on highway rides',
        riderContact: '+91 9876543210',
        userConsentGiven: true,
      );

      expect(ticket.ticketId.startsWith('KTM-SUP-'), isTrue);
      expect(ticket.status, isNotNull);
      expect(ticket.auditTrail.length, greaterThanOrEqualTo(2));
      expect(ticket.auditTrail.first.actor, 'Rider');
      expect(ticket.auditTrail.first.action.contains('consent'), isTrue);

      // Verify ticket appears in service list
      expect(service.allTickets.any((t) => t.ticketId == ticket.ticketId), isTrue);
    });

    test('4. Status transition records authorized support audit log', () async {
      final ticket = await service.submitDiagnosticReport(
        appState: appState,
        diagnosticEngine: engine,
        riderNotes: 'Low voltage battery warning',
        riderContact: 'rider2@example.com',
        userConsentGiven: true,
      );

      await service.updateTicketStatus(
        ticketId: ticket.ticketId,
        newStatus: SupportStatus.physicalInspectionRequired,
        engineerName: 'KTM Master Tech #007',
        note: 'Stator coil failure detected. Battery voltage 10.8V.',
        updatedGuidance: 'Visit authorized KTM workshop for battery replacement.',
      );

      final updated = service.allTickets.firstWhere((t) => t.ticketId == ticket.ticketId);
      expect(updated.status, SupportStatus.physicalInspectionRequired);
      expect(updated.requiresPhysicalInspection, isTrue);
      expect(updated.troubleshootingGuidance?.contains('battery replacement'), isTrue);
      expect(updated.auditTrail.last.actor, 'KTM Master Tech #007');
      expect(updated.auditTrail.last.action.contains('Physical Inspection Required'), isTrue);
    });
  });

  group('Support UI Screen Tests', () {
    testWidgets('5. SupportDashboardScreen renders cross-fleet metrics and ticket cards', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SupportDashboardScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUPPORT SPECIALIST DASHBOARD'), findsOneWidget);
      expect(find.text('AUTHORIZED SUPPORT PORTAL ACTIVE'), findsOneWidget);
      expect(find.text('CROSS-FLEET RECURRING ISSUE METRICS'), findsOneWidget);
      expect(find.text('TOTAL REPORTS'), findsOneWidget);

      // Filter chips
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Duke 390'), findsOneWidget);
      expect(find.text('Duke 160'), findsOneWidget);
      expect(find.text('250 Adventure'), findsOneWidget);

      // Verify at least one test ticket is rendered
      expect(find.text('KTM-SUP-849102'), findsOneWidget);
      expect(find.text('KTM 390 Duke (2024) • 6420 km'), findsOneWidget);
    });

    testWidgets('6. DiagnosticsScreen renders 3 Segmented Tabs including Remote Support', (WidgetTester tester) async {
      final appState = AppStateProvider();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check Segmented Tabs
      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Remote Support Tab Components
      expect(find.text('SEND REPORT'), findsOneWidget);
      expect(find.text('CONTACT SUPPORT'), findsOneWidget);
      expect(find.text('SUPPORT DASHBOARD'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('AUTHORIZED SUPPORT DASHBOARD'), findsNothing);
      expect(find.text('SIMPLE TROUBLESHOOTING INSTRUCTIONS'), findsNothing);

      appState.dispose();
    });
  });
}
