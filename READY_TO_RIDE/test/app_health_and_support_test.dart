import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/services/app_health_service.dart';
import 'package:ktm_vibe/services/device_compatibility_service.dart';
import 'package:ktm_vibe/services/error_reporting_service.dart';
import 'package:ktm_vibe/services/google_maps_diagnostic_service.dart';
import 'package:ktm_vibe/services/support_bot_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ktm_saved_places_v1': '[]',
    });
  });

  group('READY TO NAVIGATE – Complete App Health Engine Tests', () {
    test('1. AppHealthService initializes all 22 required app modules independently', () {
      final health = AppHealthService();
      expect(health.modules.length, equals(22));

      final moduleIds = health.modules.map((m) => m.moduleId).toSet();
      expect(moduleIds.contains('mod_app_launch'), isTrue);
      expect(moduleIds.contains('mod_app_crashes'), isTrue);
      expect(moduleIds.contains('mod_screen_loading'), isTrue);
      expect(moduleIds.contains('mod_navigation_back'), isTrue);
      expect(moduleIds.contains('mod_button_interactions'), isTrue);
      expect(moduleIds.contains('mod_ui_rendering'), isTrue);
      expect(moduleIds.contains('mod_flutter_framework'), isTrue);
      expect(moduleIds.contains('mod_database_storage'), isTrue);
      expect(moduleIds.contains('mod_shared_preferences'), isTrue);
      expect(moduleIds.contains('mod_backup_restore'), isTrue);
      expect(moduleIds.contains('mod_internet_connectivity'), isTrue);
      expect(moduleIds.contains('mod_backend_connectivity'), isTrue);
      expect(moduleIds.contains('mod_google_maps'), isTrue);
      expect(moduleIds.contains('mod_location_service'), isTrue);
      expect(moduleIds.contains('mod_bluetooth_scan'), isTrue);
      expect(moduleIds.contains('mod_ble_gatt'), isTrue);
      expect(moduleIds.contains('mod_tft_comm'), isTrue);
      expect(moduleIds.contains('mod_voice_mic'), isTrue);
      expect(moduleIds.contains('mod_speech_recognition'), isTrue);
      expect(moduleIds.contains('mod_notifications'), isTrue);
      expect(moduleIds.contains('mod_profile_settings'), isTrue);
      expect(moduleIds.contains('mod_performance_memory'), isTrue);
    });

    test('2. AppHealthService runs full health check and returns comprehensive report', () async {
      final appState = AppStateProvider();
      final health = AppHealthService();

      final report = await health.runFullHealthCheck(appState);
      expect(report.modules.length, equals(22));
      expect(report.passedCount + report.warningCount + report.failedCount + report.unsupportedCount, equals(22));
      expect(report.overallRating, isNotNull);
      expect(report.generatedAt, isNotNull);

      // Verify that every module has technical evidence, explanation, and suggested action
      for (final mod in report.modules) {
        expect(mod.technicalEvidence.isNotEmpty, isTrue);
        expect(mod.explanation.isNotEmpty, isTrue);
        expect(mod.suggestedAction.isNotEmpty, isTrue);
      }
    });

    test('3. AppHealthService tests single module execution', () async {
      final appState = AppStateProvider();
      final health = AppHealthService();

      final result = await health.runSingleModuleCheck('mod_database_storage', appState);
      expect(result.moduleId, equals('mod_database_storage'));
      expect(result.status, equals(HealthStatus.passed));
      expect(result.headline, contains('Local storage'));
    });
  });

  group('Device Compatibility Check Tests', () {
    test('4. DeviceCompatibilityService gathers specs and detects compatibility constraints safely', () async {
      final appState = AppStateProvider();
      final devService = DeviceCompatibilityService();

      final result = await devService.evaluateDevice(appState);
      expect(result.specs.osName.isNotEmpty, isTrue);
      expect(result.specs.appVersion, contains('2.4.0'));
      expect(result.specs.screenWidthDp, greaterThan(0));
      expect(result.specs.permissionStatus.containsKey('BLUETOOTH_SCAN'), isTrue);
      expect(result.specs.permissionStatus.containsKey('ACCESS_FINE_LOCATION'), isTrue);
      expect(result.overallStatus, isNotNull);
    });
  });

  group('Google Maps Diagnostics Tests', () {
    test('5. GoogleMapsDiagnosticService evaluates 11 components and masks API keys', () async {
      final appState = AppStateProvider();
      final mapsService = GoogleMapsDiagnosticService();

      final report = await mapsService.runMapsDiagnostics(appState);
      expect(report.items.length, greaterThanOrEqualTo(10));
      expect(report.maskedApiKeyStatus, contains('[PROTECTED_CONFIGURED]'));
      expect(report.maskedApiKeyStatus.contains('AIzaSy'), isTrue);
      // Ensure no raw unmasked key is exposed
      expect(report.maskedApiKeyStatus.length, lessThan(35));

      final ids = report.items.map((i) => i.id).toSet();
      expect(ids.contains('maps_sdk_init'), isTrue);
      expect(ids.contains('api_configuration'), isTrue);
      expect(ids.contains('tile_loading'), isTrue);
      expect(ids.contains('camera_init'), isTrue);
      expect(ids.contains('gestures_interaction'), isTrue);
      expect(ids.contains('saved_places'), isTrue);
      expect(ids.contains('route_calculation'), isTrue);
    });
  });

  group('App Bug Detection & Error Reporting Tests', () {
    test('6. ErrorReportingService sanitizes credentials and enforces bounded storage', () {
      final errorService = ErrorReportingService.instance;
      errorService.clearReports();

      // Test sanitization of sensitive credentials
      const testSecret = 'Authorization: Bearer mySecretToken123456789 and AIzaSyD94285749285749285749285749285749';
      final sanitized = ErrorReportingService.sanitize(testSecret);
      expect(sanitized.contains('mySecretToken123456789'), isFalse);
      expect(sanitized.contains('[REDACTED_CREDENTIAL]'), isTrue);
      expect(sanitized.contains('AIzaSy...[MASKED_KEY]'), isTrue);

      // Record 120 errors to test 100-item ring buffer bound
      for (int i = 0; i < 120; i++) {
        errorService.recordError(
          category: ErrorCategory.database,
          message: 'Simulated storage failure #$i',
        );
      }

      expect(errorService.errorReports.length, equals(ErrorReportingService.maxStoredErrors));
      expect(errorService.totalCaughtCount, equals(120));
      expect(errorService.errorReports.first.message, equals('Simulated storage failure #119'));
    });
  });

  group('READY TO NAVIGATE Support Assistant Bot Tests', () {
    test('7. SupportBotService processes natural language troubleshooting queries', () async {
      final appState = AppStateProvider();
      final bot = SupportBotService();
      bot.resetChat();

      expect(bot.messages.length, equals(1));
      expect(bot.messages.first.text, contains('READY TO NAVIGATE Support Assistant'));

      // Test Bluetooth query
      await bot.sendUserMessage('Bluetooth won\'t connect to my bike', appState);
      expect(bot.messages.length, equals(3));
      expect(bot.messages.last.text, contains('Bluetooth pairing'));

      // Test TFT query
      await bot.sendUserMessage('Is turn by turn navigation supported on Duke 160?', appState);
      expect(bot.messages.last.text, contains('Cluster Compatibility Notice'));

      // Test Diagnostic Report analysis intent
      await bot.sendUserMessage('Please analyze my diagnostic report', appState);
      expect(bot.messages.last.text, contains('Diagnostic Report Analysis'));
    });
  });

  group('DiagnosticsScreen UI Widget Tests', () {
    testWidgets('8. DiagnosticsScreen renders Live Diagnostics, Remote Support, and Logs & Reports tabs', (WidgetTester tester) async {
      final appState = AppStateProvider();
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: appState,
          child: const MaterialApp(
            home: DiagnosticsScreen(initialTab: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Segmented Tabs
      expect(find.text('Live Diagnostics'), findsOneWidget);
      expect(find.text('Remote Support'), findsOneWidget);
      expect(find.text('Logs & Reports'), findsOneWidget);

      // Verify Complete App Health Check sub-tabs
      expect(find.text('App Health'), findsWidgets);
      expect(find.text('Device Compatibility'), findsOneWidget);
      expect(find.text('Bluetooth & TFT'), findsWidgets);
      expect(find.text('Google Maps'), findsWidgets);
      expect(find.text('Voice Assistant'), findsWidgets);

      // Verify action buttons
      expect(find.text('RUN COMPLETE APP HEALTH CHECK'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsOneWidget);

      // Tap on Device Compatibility sub-tab
      await tester.tap(find.text('Device Compatibility'));
      await tester.pumpAndSettle();

      expect(find.text('DEVICE TECHNICAL SPECIFICATIONS'), findsOneWidget);
      expect(find.text('REQUIRED SYSTEM PERMISSIONS'), findsOneWidget);

      // Switch to Remote Support Tab
      await tester.tap(find.text('Remote Support'));
      await tester.pumpAndSettle();

      expect(find.text('AI Support Assistant'), findsOneWidget);
      expect(find.text('Support Tickets & Status'), findsOneWidget);
      expect(find.text('SUPPORT ASSISTANT'), findsOneWidget);

      // Switch to Logs & Reports Tab
      await tester.tap(find.text('Logs & Reports'));
      await tester.pumpAndSettle();

      expect(find.text('App Bug & Error Reports'), findsOneWidget);
      expect(find.text('7 Log Categories'), findsOneWidget);
      expect(find.text('WEEKLY DIAGNOSTIC REPORT'), findsOneWidget);
    });
  });
}
