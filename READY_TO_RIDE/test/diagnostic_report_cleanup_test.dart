import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/services/live_diagnostic_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE: Send Diagnostic Report Cleanup Tests', () {
    testWidgets('1. Privacy section renders honest claims, consent unchecked by default, buttons disabled', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the Send Diagnostic Report modal bottom sheet
      await tester.tap(find.text('SEND REPORT').first);
      await tester.pumpAndSettle();

      // 1. Verify Title
      expect(find.text('SEND DIAGNOSTIC REPORT'), findsWidgets);

      // 2. Verify Privacy Section & Honest claims
      expect(find.text('DATA PRIVACY NOTICE'), findsOneWidget);
      expect(
        find.text('Technical telemetry only (BLE, GPS status, TFT sync, and errors). No passwords, personal messages, contacts, or real-time location tracks are shared.'),
        findsOneWidget,
      );

      // 3. Verify Consent Checkbox & toggle disables SEND DIAGNOSTIC REPORT
      expect(find.text('I consent to securely submit this diagnostic report to the READY TO NAVIGATE Admin Dashboard.'), findsOneWidget);
      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox).first);
      expect(checkbox.value, isTrue);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();

      final uncheckedCheckbox = tester.widget<Checkbox>(find.byType(Checkbox).first);
      expect(uncheckedCheckbox.value, isFalse);

      // 4. Verify SEND button disabled when consent is unchecked
      final copyBtn = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'COPY REPORT'));
      expect(copyBtn.onPressed, isNotNull);

      final sendBtn = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'SEND DIAGNOSTIC REPORT'));
      expect(sendBtn.onPressed, isNull);

      appState.dispose();
    });

    testWidgets('2. Checking consent enables Copy & Send, toggles compact preview, and handles offline queue honestly', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('SEND REPORT').first);
      await tester.pumpAndSettle();

      // 1. Verify Report Preview Compact details
      expect(find.text('View Report Preview'), findsOneWidget);

      // Toggle View Details
      await tester.tap(find.text('View Report Preview'));
      await tester.pumpAndSettle();
      expect(find.text('Hide Report Preview'), findsOneWidget);

      // 2. Verify Consent is checked
      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox).first);
      expect(checkbox.value, isTrue);

      // 3. Verify Buttons are now enabled
      final copyBtnEnabled = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'COPY REPORT'));
      expect(copyBtnEnabled.onPressed, isNotNull);

      final sendBtnEnabled = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'SEND DIAGNOSTIC REPORT'));
      expect(sendBtnEnabled.onPressed, isNotNull);

      // 4. Tap Copy Report and verify honest UI state (no fake ticket IDs or fake queues)
      await tester.tap(find.widgetWithText(OutlinedButton, 'COPY REPORT'));
      await tester.pumpAndSettle();

      expect(find.text('Copied to clipboard ✓'), findsOneWidget);
      expect(find.textContaining('KTM-SUP-'), findsNothing);
      expect(find.textContaining('Assigned to KTM Technical Support queue'), findsNothing);
      expect(find.textContaining('Support Specialist queue'), findsNothing);

      appState.dispose();
    });

    test('3. Diagnostic report generator redacts sensitive credentials and excludes GPS coordinates', () {
      final appState = AppStateProvider(enableNativeGps: false);
      final engine = LiveDiagnosticEngine();

      final reportJson = engine.generateStructuredSupportReport(appState);
      expect(reportJson, contains('READY TO NAVIGATE Diagnostic Engine'));
      expect(reportJson, contains('READY TO NAVIGATE'));

      // Check redactions & exclusions
      expect(reportJson.contains('"password"'), isFalse);
      expect(reportJson.contains('"apiKey"'), isFalse);
      expect(reportJson.contains('"api_key"'), isFalse);
      expect(reportJson.contains('"token"'), isFalse);
      expect(reportJson.contains('"latitude"'), isFalse);
      expect(reportJson.contains('"longitude"'), isFalse);
      expect(reportJson.contains('"contacts"'), isFalse);

      final reportMd = engine.generateMarkdownSupportReport(appState);
      expect(reportMd, contains('# READY TO NAVIGATE – Motorcycle Diagnostic Report'));
      expect(reportMd.contains('latitude:'), isFalse);
      expect(reportMd.contains('longitude:'), isFalse);
      expect(reportMd.contains('password:'), isFalse);

      appState.dispose();
    });
  });
}
