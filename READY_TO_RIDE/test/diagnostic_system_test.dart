import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/diagnostic_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('READY TO NAVIGATE Diagnostic Logging System Tests', () {
    test('1. Independent 7 categories maintain separate log storage and counts', () {
      final service = DiagnosticService.instance;
      service.clearAllLogs();

      // Log into Bluetooth category
      service.logEvent(
        category: DiagnosticCategory.bluetooth,
        eventType: 'CONNECTED',
        severity: DiagnosticSeverity.info,
        details: {'device': 'KTM Duke 390'},
      );
      service.logEvent(
        category: DiagnosticCategory.bluetooth,
        eventType: 'PAIRING_FAILED',
        severity: DiagnosticSeverity.error,
        details: {'reason': 'Auth Timeout'},
      );

      // Log into GPS category
      service.logEvent(
        category: DiagnosticCategory.gps,
        eventType: 'GPS_SIGNAL_LOST',
        severity: DiagnosticSeverity.warning,
      );

      // Log into Ride Recording category
      service.logEvent(
        category: DiagnosticCategory.rideRecording,
        eventType: 'RECORDING_COMPLETED',
        severity: DiagnosticSeverity.info,
        details: {'distanceKm': 42.5},
      );

      // Verify strict isolation between categories
      expect(service.getEventCount(DiagnosticCategory.bluetooth), equals(2));
      expect(service.getErrorCount(DiagnosticCategory.bluetooth), equals(1));
      expect(service.getWarningCount(DiagnosticCategory.bluetooth), equals(0));

      expect(service.getEventCount(DiagnosticCategory.gps), equals(1));
      expect(service.getWarningCount(DiagnosticCategory.gps), equals(1));
      expect(service.getErrorCount(DiagnosticCategory.gps), equals(0));

      expect(service.getEventCount(DiagnosticCategory.rideRecording), equals(1));
      expect(service.getEventCount(DiagnosticCategory.navigation), equals(0));
      expect(service.getEventCount(DiagnosticCategory.tftGatt), equals(0));
      expect(service.getEventCount(DiagnosticCategory.appSystem), equals(0));
      expect(service.getEventCount(DiagnosticCategory.databaseStorage), equals(0));

      expect(service.getTotalEventCount(), equals(4));
    });

    test('2. Retention auto-pruning caps category events at 1,000 max', () {
      final service = DiagnosticService.instance;
      service.clearCategoryLogs(DiagnosticCategory.appSystem);

      // Seed events up to max + 5
      for (int i = 0; i < 1005; i++) {
        service.seedTestEventForTesting(
          DiagnosticCategory.appSystem,
          'SYSTEM_EVENT_$i',
          DiagnosticSeverity.info,
        );
      }

      // Assert retention limit enforced
      expect(service.getEventCount(DiagnosticCategory.appSystem), lessThanOrEqualTo(1000));
    });

    test('3. Privacy protection filters sensitive auth tokens and passwords', () {
      final service = DiagnosticService.instance;
      service.clearCategoryLogs(DiagnosticCategory.databaseStorage);

      service.logEvent(
        category: DiagnosticCategory.databaseStorage,
        eventType: 'TEST_SANITIZATION',
        severity: DiagnosticSeverity.info,
        details: {
          'safeMetric': 'sync_ok',
          'authToken': 'secret_123',
          'userPassword': 'password_abc',
          'apiKey': 'key_xyz',
        },
      );

      final logs = service.getLogsForCategory(DiagnosticCategory.databaseStorage);
      expect(logs.isNotEmpty, isTrue);
      final details = logs.first.details;

      expect(details.containsKey('safeMetric'), isTrue);
      expect(details.containsKey('authToken'), isFalse);
      expect(details.containsKey('userPassword'), isFalse);
      expect(details.containsKey('apiKey'), isFalse);
    });

    test('4. Weekly Diagnostic Report generator creates structured JSON with category breakdowns', () {
      final service = DiagnosticService.instance;
      service.clearAllLogs();

      service.logEvent(
        category: DiagnosticCategory.bluetooth,
        eventType: 'GATT_DISCOVERY',
        severity: DiagnosticSeverity.info,
      );
      service.logEvent(
        category: DiagnosticCategory.navigation,
        eventType: 'TURN_MISSED',
        severity: DiagnosticSeverity.warning,
      );
      service.logEvent(
        category: DiagnosticCategory.tftGatt,
        eventType: 'PACKET_TIMEOUT',
        severity: DiagnosticSeverity.error,
      );

      final report = service.generateWeeklyReport();
      expect(report['reportTitle'], equals('READY TO NAVIGATE Diagnostic Report'));
      expect(report['summary']['totalEvents'], equals(3));
      expect(report['summary']['errors'], equals(1));
      expect(report['summary']['warnings'], equals(1));
      expect(report['categories']['bluetooth']['totalEvents'], equals(1));
      expect(report['categories']['navigation']['warningsCount'], equals(1));
      expect(report['categories']['tftGatt']['errorsCount'], equals(1));

      final jsonStr = service.generateWeeklyReportJson();
      expect(jsonStr, contains('READY TO NAVIGATE Diagnostic Report'));
      expect(jsonStr, contains('PACKET_TIMEOUT'));
    });

    test('5. Weekly Diagnostic Reminder setting toggle and review timestamp', () async {
      final service = DiagnosticService.instance;
      expect(service.isWeeklyReminderEnabled, isTrue);

      await service.setWeeklyReminderEnabled(false);
      expect(service.isWeeklyReminderEnabled, isFalse);
      expect(service.isWeeklyReportReady, isFalse);

      await service.setWeeklyReminderEnabled(true);
      expect(service.isWeeklyReminderEnabled, isTrue);

      await service.markWeeklyReportReviewed();
      expect(service.lastWeeklyReportDate, isNotNull);
    });
  });

  group('Diagnostic UI Screen Tests', () {
    testWidgets('6. SettingsScreen renders Diagnostics & Logs tile at bottom and navigates to DiagnosticsScreen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify title and subtitle at bottom
      expect(find.text('Diagnostics & Logs'), findsOneWidget);
      // Subtitle removed per UI cleanliness redesign
      expect(find.text('Diagnostics & Logs'), findsOneWidget);

      // Tap to open DiagnosticsScreen
      await tester.tap(find.text('Diagnostics & Logs'));
      await tester.pumpAndSettle();

      // Verify Master Diagnostics screen
      expect(find.text('DIAGNOSTICS & LOGS'), findsOneWidget);
      expect(find.text('WEEKLY DIAGNOSTIC REPORT'), findsOneWidget);
      expect(find.text('SEND DIAGNOSTIC REPORT'), findsOneWidget);
      expect(find.text('Weekly Diagnostic Reminder'), findsNothing);
      expect(find.text('INDEPENDENT LOG CATEGORIES (7)'), findsOneWidget);

      // Verify all 7 categories are listed
      expect(find.text('Bluetooth Logs'), findsOneWidget);
      expect(find.text('GPS Logs'), findsOneWidget);
      expect(find.text('Navigation Logs'), findsOneWidget);
      expect(find.text('Ride Recording Logs'), findsOneWidget);
      expect(find.text('TFT / GATT Communication Logs'), findsOneWidget);
      expect(find.text('App System Logs'), findsOneWidget);
      expect(find.text('Database & Storage Logs'), findsOneWidget);

      state.dispose();
    });

    testWidgets('7. CategoryLogsScreen renders filtered event history and clear button', (WidgetTester tester) async {
      final service = DiagnosticService.instance;
      service.clearCategoryLogs(DiagnosticCategory.bluetooth);

      service.seedTestEventForTesting(
        DiagnosticCategory.bluetooth,
        'BLE_CONNECTED',
        DiagnosticSeverity.info,
        {'device': 'KTM_390'},
      );
      service.seedTestEventForTesting(
        DiagnosticCategory.bluetooth,
        'GATT_TIMEOUT',
        DiagnosticSeverity.error,
        {'service': '0x71CE'},
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CategoryLogsScreen(category: DiagnosticCategory.bluetooth),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BLUETOOTH LOGS'), findsOneWidget);
      expect(find.text('BLE_CONNECTED'), findsOneWidget);
      expect(find.text('GATT_TIMEOUT'), findsOneWidget);
      expect(find.text('ERROR'), findsOneWidget);
      expect(find.text('INFO'), findsOneWidget);

      // Filter by ERRORS
      await tester.tap(find.text('Errors (1)'));
      await tester.pumpAndSettle();

      expect(find.text('GATT_TIMEOUT'), findsOneWidget);
      expect(find.text('BLE_CONNECTED'), findsNothing);
    });
  });
}

