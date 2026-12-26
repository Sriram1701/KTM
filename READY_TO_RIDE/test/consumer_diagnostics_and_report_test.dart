import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/diagnostic_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('READY TO NAVIGATE – Change 9: Consumer Diagnostics & Smart Report Tests', () {
    test('1. generateComprehensiveDiagnosticJson generates valid schema with strict privacy redactions', () async {
      final diagService = DiagnosticService.instance;
      diagService.clearAllLogs();

      // Seed test events
      diagService.logEvent(
        category: DiagnosticCategory.bluetooth,
        eventType: 'BLE_CONNECT',
        severity: DiagnosticSeverity.info,
        details: {'device': 'KTM_DUKE_390', 'address': 'AA:BB:CC:DD:EE:FF'},
      );

      final appState = AppStateProvider(enableNativeGps: false);
      appState.navigationService.setBccuStateForTesting('CONNECTED', 'AA:BB:CC:DD:EE:FF');

      final jsonString = diagService.generateComprehensiveDiagnosticJson(
        appState: appState,
      );

      // Verify valid JSON
      final Map<String, dynamic> report = jsonDecode(jsonString);
      expect(report, isA<Map<String, dynamic>>());

      // Verify required schema keys
      expect(report.containsKey('reportMetadata'), isTrue);
      expect(report.containsKey('privacyNotice'), isTrue);
      expect(report.containsKey('deviceAndEnvironment'), isTrue);
      expect(report.containsKey('permissionsStatus'), isTrue);
      expect(report.containsKey('motorcycleAndBluetooth'), isTrue);
      expect(report.containsKey('navigationAndBackground'), isTrue);
      expect(report.containsKey('voiceAssistant'), isTrue);
      expect(report.containsKey('systemHealthSummary'), isTrue);
      expect(report.containsKey('categoryBreakdown'), isTrue);

      // Verify Strict Privacy Redactions
      // 1. MAC Address masking
      final mac = report['motorcycleAndBluetooth']['maskedAddress'] as String;
      expect(mac.contains('**:**:'), isTrue);
      expect(jsonString.contains('AA:BB:CC:DD:EE:FF'), isFalse);

      // 2. Strict omission of raw GPS latitude / longitude coordinates
      expect(jsonString.toLowerCase().contains('"lat"'), isFalse);
      expect(jsonString.toLowerCase().contains('"lng"'), isFalse);
      expect(jsonString.toLowerCase().contains('"latitude"'), isFalse);
      expect(jsonString.toLowerCase().contains('"longitude"'), isFalse);

      // 3. Strict exclusion of auth keys, passwords, and tokens
      expect(jsonString.toLowerCase().contains('"password"'), isFalse);
      expect(jsonString.toLowerCase().contains('"auth_token"'), isFalse);
      expect(jsonString.toLowerCase().contains('"private_key"'), isFalse);

      // 4. Honesty in export type
      expect(report['reportMetadata']['exportType'], equals('Local User Consent Diagnostic Export'));

      await Future.delayed(const Duration(milliseconds: 100));
    });

    testWidgets('2. PermissionHealthScreen renders consumer-friendly permission descriptions', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: PermissionHealthScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify consumer friendly descriptions exist
      expect(find.text('Connects to motorcycle display to show live navigation updates'), findsOneWidget);
      expect(find.text('Syncs turn instructions from Google Maps onto your motorcycle display'), findsOneWidget);
      expect(find.text('Allows automatic ride tracking when phone screen is locked'), findsOneWidget);

      // Verify developer raw text is gone
      expect(find.textContaining('BCCU BLE GATT link & KTM TFT dash updates'), findsNothing);
      expect(find.textContaining('Intercepts turn directions from Google Maps navigation'), findsNothing);
    });

    testWidgets('3. Device Compatibility view displays friendly permission names without raw constants', (WidgetTester tester) async {
      final appState = AppStateProvider(enableNativeGps: false);
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Switch to Device Compatibility tab
      await tester.tap(find.text('Device Compatibility'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verify friendly permission names
      expect(find.text('Bluetooth Nearby Devices'), findsOneWidget);
      expect(find.text('Location & GPS'), findsOneWidget);
      expect(find.text('Rider Alerts & Notices'), findsOneWidget);
      expect(find.text('Voice Assistant Microphone'), findsOneWidget);
      expect(find.text('Motorcycle Screen Sync'), findsOneWidget);

      // Verify raw Android permission constant strings are NOT shown
      expect(find.text('ACCESS_FINE_LOCATION'), findsNothing);
      expect(find.text('RECORD_AUDIO'), findsNothing);
      expect(find.text('BLUETOOTH_SCAN & CONNECT'), findsNothing);
      expect(find.text('NOTIFICATION_LISTENER'), findsNothing);
    });

    testWidgets('4. CategoryLogsScreen formats raw turn updates into clean consumer summaries', (WidgetTester tester) async {
      final diagService = DiagnosticService.instance;
      diagService.clearCategoryLogs(DiagnosticCategory.navigation);

      diagService.seedTestEventForTesting(
        DiagnosticCategory.navigation,
        'TURN_UPDATE',
        DiagnosticSeverity.info,
        {'direction': 'unknown', 'distance': '350 m'},
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CategoryLogsScreen(category: DiagnosticCategory.navigation),
        ),
      );
      await tester.pumpAndSettle();

      // Verify event header
      expect(find.text('TURN_UPDATE'), findsOneWidget);

      // Verify friendly summary is shown instead of raw map dump
      expect(find.text('Navigation active • Distance: 350 m'), findsOneWidget);

      // Raw unexpanded monospace dump should NOT be visible by default
      expect(find.text('{direction: unknown, distance: 350 m}'), findsNothing);

      // Tapping "Details" expands raw technical data
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();

      expect(find.text('{direction: unknown, distance: 350 m}'), findsOneWidget);
      expect(find.text('Hide Raw Data'), findsOneWidget);
    });

    testWidgets('5. Export Dialog enforces honest status and clipboard export with consent', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Open export dialog
      await tester.tap(find.text('SEND REPORT').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('SEND DIAGNOSTIC REPORT'), findsWidgets);
      expect(find.text('DATA PRIVACY NOTICE'), findsOneWidget);

      // Give consent
      await tester.tap(find.text('I consent to securely submit this diagnostic report to the READY TO NAVIGATE Admin Dashboard.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Tap Copy Report and verify clipboard export confirmation
      await tester.tap(find.widgetWithText(OutlinedButton, 'COPY REPORT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Copied to clipboard ✓'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'SEND DIAGNOSTIC REPORT'), findsOneWidget);
    });
  });
}
