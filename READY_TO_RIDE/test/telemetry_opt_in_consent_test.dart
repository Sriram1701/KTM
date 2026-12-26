import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/diagnostic_service.dart';
import 'package:ktm_vibe/services/error_reporting_service.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:ktm_vibe/services/telemetry_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAnalyticsBackend implements AnalyticsBackend {
  final List<bool> collectionStates = [];
  final List<({String name, Map<String, Object>? parameters})> loggedEvents = [];

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    collectionStates.add(enabled);
  }

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    loggedEvents.add((name: name, parameters: parameters));
  }
}

class _FakeCrashlyticsBackend implements CrashlyticsBackend {
  final List<bool> collectionStates = [];
  final List<FlutterErrorDetails> flutterErrors = [];
  final List<({Object error, String? reason, bool fatal})> recordedErrors = [];

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    collectionStates.add(enabled);
  }

  @override
  Future<void> recordFlutterError(
    FlutterErrorDetails details, {
    bool fatal = false,
  }) async {
    flutterErrors.add(details);
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    recordedErrors.add((error: error, reason: reason, fatal: fatal));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAnalyticsBackend fakeAnalytics;
  late _FakeCrashlyticsBackend fakeCrashlytics;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TelemetryService.instance.resetForTesting();
    ErrorReportingService.instance.clearReports();
    DiagnosticService.instance.clearAllLogs();
    fakeAnalytics = _FakeAnalyticsBackend();
    fakeCrashlytics = _FakeCrashlyticsBackend();
    TelemetryService.instance.setTestBackends(
      analytics: fakeAnalytics,
      crashlytics: fakeCrashlytics,
    );
  });

  tearDown(() {
    TelemetryService.instance.resetForTesting();
  });

  group('Change 16 – Opt-In Analytics & Crashlytics Consent', () {
    test('1. Both Analytics and Crashlytics are OFF by default and block telemetry before consent', () async {
      await TelemetryService.instance.initialize();

      expect(TelemetryService.instance.analyticsConsent, isFalse);
      expect(TelemetryService.instance.crashlyticsConsent, isFalse);
      expect(fakeAnalytics.collectionStates, equals([false]));
      expect(fakeCrashlytics.collectionStates, equals([false]));

      await TelemetryService.instance.logEvent('app_opened');
      ErrorReportingService.instance.recordError(
        category: ErrorCategory.network,
        message: 'Sample network timeout',
      );
      ErrorReportingService.instance.handleFlutterError(
        FlutterErrorDetails(exception: StateError('Test flutter error')),
      );

      expect(fakeAnalytics.loggedEvents, isEmpty);
      expect(fakeCrashlytics.recordedErrors, isEmpty);
      expect(fakeCrashlytics.flutterErrors, isEmpty);
      // Local ErrorReportingService and DiagnosticService remain functional
      expect(ErrorReportingService.instance.errorReports.length, equals(2));
      expect(DiagnosticService.instance.getLogsForCategory(DiagnosticCategory.appSystem), isNotEmpty);
    });

    test('2. Analytics consent ON/OFF controls event logging independently of Crashlytics', () async {
      await TelemetryService.instance.initialize();

      await TelemetryService.instance.setAnalyticsConsent(true);
      expect(TelemetryService.instance.analyticsConsent, isTrue);
      expect(TelemetryService.instance.crashlyticsConsent, isFalse);
      expect(fakeAnalytics.collectionStates.last, isTrue);

      await TelemetryService.instance.logEvent(
        'place_search_result',
        parameters: {'provider': 'photon', 'status': 'success'},
      );
      expect(fakeAnalytics.loggedEvents.length, equals(1));
      expect(fakeAnalytics.loggedEvents.single.name, equals('place_search_result'));

      // Crashlytics must still remain blocked
      ErrorReportingService.instance.recordError(
        category: ErrorCategory.maps,
        message: 'Should stay local',
      );
      expect(fakeCrashlytics.recordedErrors, isEmpty);

      // Disabling stops future events
      await TelemetryService.instance.setAnalyticsConsent(false);
      expect(fakeAnalytics.collectionStates.last, isFalse);
      await TelemetryService.instance.logEvent('should_not_log');
      expect(fakeAnalytics.loggedEvents.length, equals(1));
    });

    test('3. Crashlytics consent ON/OFF controls error forwarding independently of Analytics', () async {
      await TelemetryService.instance.initialize();

      await TelemetryService.instance.setCrashlyticsConsent(true);
      expect(TelemetryService.instance.crashlyticsConsent, isTrue);
      expect(TelemetryService.instance.analyticsConsent, isFalse);
      expect(fakeCrashlytics.collectionStates.last, isTrue);

      ErrorReportingService.instance.recordError(
        category: ErrorCategory.bluetooth,
        message: 'GATT write timeout',
      );
      ErrorReportingService.instance.handlePlatformError(
        Exception('Platform async error'),
        StackTrace.current,
      );

      expect(fakeCrashlytics.recordedErrors.length, equals(2));
      // Analytics must still remain blocked
      await TelemetryService.instance.logEvent('should_stay_blocked');
      expect(fakeAnalytics.loggedEvents, isEmpty);

      // Disabling stops future crash forwarding
      await TelemetryService.instance.setCrashlyticsConsent(false);
      expect(fakeCrashlytics.collectionStates.last, isFalse);
      ErrorReportingService.instance.recordError(
        category: ErrorCategory.database,
        message: 'Should stay local after disable',
      );
      expect(fakeCrashlytics.recordedErrors.length, equals(2));
    });

    test('4. Consent preferences persist across simulated app restart', () async {
      await TelemetryService.instance.initialize();
      await TelemetryService.instance.setAnalyticsConsent(true);
      await TelemetryService.instance.setCrashlyticsConsent(false);

      // Simulate cold restart
      TelemetryService.instance.resetForTesting();
      final restartedAnalytics = _FakeAnalyticsBackend();
      final restartedCrashlytics = _FakeCrashlyticsBackend();
      TelemetryService.instance.setTestBackends(
        analytics: restartedAnalytics,
        crashlytics: restartedCrashlytics,
      );

      await TelemetryService.instance.initialize();

      expect(TelemetryService.instance.analyticsConsent, isTrue);
      expect(TelemetryService.instance.crashlyticsConsent, isFalse);
      expect(restartedAnalytics.collectionStates, equals([true]));
      expect(restartedCrashlytics.collectionStates, equals([false]));
    });

    test('5. Sensitive event parameters are stripped before logging', () async {
      await TelemetryService.instance.initialize();
      await TelemetryService.instance.setAnalyticsConsent(true);

      await TelemetryService.instance.logEvent(
        'nav_session_started',
        parameters: {
          'mode': 'in_app',
          'lat': 13.0827,
          'lng': 80.2707,
          'rider_name': 'Sriram',
          'saved_address': '123 Anna Salai',
          'ble_mac_address': 'AA:BB:CC:DD:EE:FF',
          'ble_uuid': '0000070a',
          'oauth_token': 'secret-token',
          'voice_transcript': 'Take me home',
        },
      );

      expect(fakeAnalytics.loggedEvents.length, equals(1));
      final params = fakeAnalytics.loggedEvents.single.parameters;
      expect(params, equals({'mode': 'in_app'}));
    });

    testWidgets('6. SettingsScreen renders independent opt-in switches OFF by default and toggles independently',
        (tester) async {
      await TelemetryService.instance.initialize();
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pump();

      await tester.scrollUntilVisible(
        find.byKey(const Key('analytics_consent_switch')),
        300,
      );
      await tester.ensureVisible(find.byKey(const Key('analytics_consent_switch')));
      await tester.pumpAndSettle();

      final analyticsSwitch = tester.widget<SwitchListTile>(
        find.byKey(const Key('analytics_consent_switch')),
      );
      final crashlyticsSwitch = tester.widget<SwitchListTile>(
        find.byKey(const Key('crashlytics_consent_switch')),
      );
      expect(analyticsSwitch.value, isFalse);
      expect(crashlyticsSwitch.value, isFalse);

      await tester.tap(find.byKey(const Key('analytics_consent_switch')));
      await tester.pumpAndSettle();

      expect(TelemetryService.instance.analyticsConsent, isTrue);
      expect(TelemetryService.instance.crashlyticsConsent, isFalse);

      appState.dispose();
    });

    test('7. Generic-key values redact emails, phones, MACs, UUIDs, coords, and tokens', () async {
      await TelemetryService.instance.initialize();
      await TelemetryService.instance.setAnalyticsConsent(true);

      await TelemetryService.instance.logEvent(
        'voice_assistant_query',
        parameters: {
          'message': 'Contact rider@example.com or +91 98765 43210',
          'detail': 'Device AA:BB:CC:DD:EE:FF uuid 0000070a-0000-1000-8000-00805f9b34fb',
          'info': 'At 13.0827, 80.2707',
          'value': 'Bearer secretJwtToken123 and AIzaSyDummyKey1234567890123456789012345',
        },
      );

      final params = fakeAnalytics.loggedEvents.single.parameters!;
      expect(params['message'], contains('[REDACTED_EMAIL]'));
      expect(params['message'], contains('[REDACTED_PHONE]'));
      expect(params['detail'], contains('[REDACTED_MAC]'));
      expect(params['detail'], contains('[REDACTED_UUID]'));
      expect(params['info'], contains('[REDACTED_COORDS]'));
      expect(params['value'], contains('[REDACTED_CREDENTIAL]'));
      expect(params['value'], contains('AIzaSy...[MASKED_KEY]'));
    });

    test('8. FlutterError and PlatformDispatcher exceptions are sanitized before Crashlytics', () async {
      await TelemetryService.instance.initialize();
      await TelemetryService.instance.setCrashlyticsConsent(true);

      ErrorReportingService.instance.handleFlutterError(
        FlutterErrorDetails(
          exception: Exception('Failed for user@test.com at 13.0827, 80.2707 MAC AA:BB:CC:DD:EE:FF'),
        ),
      );
      ErrorReportingService.instance.handlePlatformError(
        Exception('Bearer secretToken999 at +1-555-234-5678'),
        StackTrace.current,
      );

      expect(fakeCrashlytics.flutterErrors.length, equals(1));
      final flutterMsg = fakeCrashlytics.flutterErrors.single.exceptionAsString();
      expect(flutterMsg, isNot(contains('user@test.com')));
      expect(flutterMsg, isNot(contains('13.0827')));
      expect(flutterMsg, isNot(contains('AA:BB:CC:DD:EE:FF')));
      expect(flutterMsg, contains('[REDACTED_EMAIL]'));
      expect(flutterMsg, contains('[REDACTED_COORDS]'));
      expect(flutterMsg, contains('[REDACTED_MAC]'));

      expect(fakeCrashlytics.recordedErrors.length, equals(1));
      final platformMsg = fakeCrashlytics.recordedErrors.single.error.toString();
      expect(platformMsg, isNot(contains('secretToken999')));
      expect(platformMsg, isNot(contains('555-234-5678')));
      expect(platformMsg, contains('[REDACTED_CREDENTIAL]'));
      expect(platformMsg, contains('[REDACTED_PHONE]'));
    });

    test('9. Feature events respect Analytics consent and exclude queries/destinations', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.readytonavigate.app/navigation'),
        (call) async => null,
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('com.readytonavigate.app/navigation'),
          null,
        );
      });

      final appState = AppStateProvider(enableNativeGps: false);
      final places = PlacesService();

      // With Analytics OFF -> no events logged
      await TelemetryService.instance.initialize();
      await places.searchPlaces('Chennai');
      await appState.startNavigationSession('Secret Home Address');
      await appState.stopNavigationSession();
      expect(fakeAnalytics.loggedEvents, isEmpty);

      // With Analytics ON -> approved events logged with zero PII/queries
      await TelemetryService.instance.setAnalyticsConsent(true);
      await places.searchPlaces('Madurai');
      await appState.startNavigationSession('Secret Destination Name');
      await appState.stopNavigationSession();

      final eventNames = fakeAnalytics.loggedEvents.map((e) => e.name).toList();
      expect(eventNames, containsAll(['place_search_result', 'nav_session_started', 'nav_session_ended']));
      for (final evt in fakeAnalytics.loggedEvents) {
        final serialized = evt.parameters.toString();
        expect(serialized, isNot(contains('Madurai')));
        expect(serialized, isNot(contains('Secret Destination Name')));
      }
      appState.dispose();
    });
  });
}
