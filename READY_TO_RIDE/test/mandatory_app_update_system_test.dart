import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_version_model.dart';
import 'package:ktm_vibe/services/app_update_service.dart';
import 'package:ktm_vibe/widgets/app_update_gate.dart';
import 'package:ktm_vibe/widgets/optional_update_banner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'user_name': 'Rider Test',
      'user_bike_model': 'KTM Duke 390 (2024)',
      'user_bike_odometer': 12500,
    });

    const channel = MethodChannel('com.readytonavigate.app/app_update');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      switch (methodCall.method) {
        case 'getInstallationSource':
          return 'google_play';
        case 'checkForPlayStoreUpdate':
          return <String, dynamic>{
            'isPlayStoreAvailable': true,
            'updateAvailability': 1,
            'availableVersionCode': 1,
            'isImmediateAllowed': false,
            'isFlexibleAllowed': false,
            'installationSource': 'google_play',
          };
        case 'startImmediateUpdate':
          return <String, dynamic>{'status': 'SUCCESS'};
        case 'openPlayStoreListing':
          return true;
        default:
          return null;
      }
    });
  });

  Widget buildTestApp({
    required AppUpdateService service,
    required Widget child,
  }) {
    return MaterialApp(
      home: AppUpdateGate(
        updateService: service,
        child: child,
      ),
    );
  }

  group('READY TO NAVIGATE – Change 9: Mandatory App Update System Tests', () {
    test('1. Semantic version parsing and accurate comparisons', () {
      final v100_1 = AppSemanticVersion.parse('1.0.0+1');
      final v100_2 = AppSemanticVersion.parse('1.0.0+2');
      final v110_1 = AppSemanticVersion.parse('1.1.0+1');
      final v200_0 = AppSemanticVersion.parse('2.0.0');

      expect(v100_1.isLessThan(v100_2), isTrue);
      expect(v100_2.isLessThan(v110_1), isTrue);
      expect(v110_1.isLessThan(v200_0), isTrue);
      expect(v200_0.isAtLeast(v110_1), isTrue);
      expect(v100_1 == AppSemanticVersion.parse('1.0.0+1'), isTrue);
    });

    testWidgets('1. Scenario 1: Latest version installed – normal Home Screen opens directly',
        (tester) async {
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.2.0+5'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.0.0',
          minimumSupportedBuildNumber: 1,
          latestVersion: '1.2.0',
          latestBuildNumber: 5,
        ),
      );

      await service.checkUpdateStatus();
      expect(service.status, equals(AppUpdateStatus.upToDate));
      expect(service.isMandatoryUpdateRequired, isFalse);

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
      expect(find.text('Update Required'), findsNothing);
    });

    testWidgets('2. Scenario 2: Optional update available – optional update experience works',
        (tester) async {
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.1.0+3'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.0.0',
          minimumSupportedBuildNumber: 1,
          latestVersion: '1.2.0',
          latestBuildNumber: 5,
        ),
      );

      await service.checkUpdateStatus();
      expect(service.status, equals(AppUpdateStatus.optionalUpdateAvailable));
      expect(service.isOptionalUpdateAvailable, isTrue);
      expect(service.isMandatoryUpdateRequired, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                OptionalUpdateBanner(updateService: service),
                const Text('MAIN_HOME_SCREEN_ACTIVE'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Main screen is accessible
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
      // Optional banner is visible with target version
      expect(find.text('Update Available • v1.2.0'), findsOneWidget);
      expect(find.text('UPDATE'), findsOneWidget);
      expect(find.text('NOT NOW'), findsOneWidget);

      // Dismiss banner
      await tester.tap(find.text('NOT NOW'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available • v1.2.0'), findsNothing);
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
    });

    testWidgets('3. Scenario 3: Mandatory update available – Update Required screen appears & blocks main features',
        (tester) async {
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.1.0',
          minimumSupportedBuildNumber: 2,
          latestVersion: '1.2.0',
          latestBuildNumber: 5,
          isMandatory: true,
        ),
      );

      await service.checkUpdateStatus();
      expect(service.status, equals(AppUpdateStatus.mandatoryUpdateRequired));
      expect(service.isMandatoryUpdateRequired, isTrue);

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      // Main app feature is NOT accessible
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsNothing);

      // Update Required screen is shown with mandatory messaging
      expect(find.text('Update Required'), findsOneWidget);
      expect(
        find.text('A new version of READY TO NAVIGATE is available. Please update the app to continue.'),
        findsOneWidget,
      );
      expect(find.text('INSTALLED'), findsOneWidget);
      expect(find.text('v1.0.0+1'), findsOneWidget);
      expect(find.text('REQUIRED'), findsOneWidget);
      expect(find.text('v1.1.0+'), findsOneWidget);
      expect(find.text('UPDATE NOW'), findsOneWidget);

      // Data preservation assurance note is visible
      expect(
        find.text('Your saved places, bike garage, fuel logs, and rider settings will be preserved safely after updating.'),
        findsOneWidget,
      );

      // No Skip, Later, or Close button exists
      expect(find.text('Skip'), findsNothing);
      expect(find.text('Later'), findsNothing);
      expect(find.text('Close'), findsNothing);

      // PopScope blocks system back navigation
      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      expect(popScope.canPop, isFalse);
    });

    test('4. Scenario 4: Target store listing URL and fallback parameters configured correctly', () {
      final service = AppUpdateService.testing();
      expect(service.policy.playStoreUrl, equals('market://details?id=com.readytonavigate.app'));
      expect(service.policy.fallbackWebUrl, equals('https://play.google.com/store/apps/details?id=com.readytonavigate.app'));
    });

    testWidgets('5. Scenario 5: Update installation completes & new version immediately unlocks application',
        (tester) async {
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.1.0',
          minimumSupportedBuildNumber: 2,
          latestVersion: '1.1.0',
          latestBuildNumber: 2,
          isMandatory: true,
        ),
      );

      await service.checkUpdateStatus();
      expect(service.isMandatoryUpdateRequired, isTrue);

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      // Screen is blocked
      expect(find.text('Update Required'), findsOneWidget);
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsNothing);

      // Simulate update completing: app updated to v1.1.0+2
      service.setInstalledVersion('1.1.0+2');
      await tester.pumpAndSettle();

      // App is immediately unlocked
      expect(service.isMandatoryUpdateRequired, isFalse);
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
      expect(find.text('Update Required'), findsNothing);
    });

    test('6. Scenario 6: Network unavailable – safe error handling fails open without locking user',
        () async {
      final mockHttpClient = MockClient((request) async {
        throw http.ClientException('Network unreachable');
      });

      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.0.0',
          minimumSupportedBuildNumber: 1,
          remoteConfigEndpoint: 'https://example.com/version.json',
        ),
      );

      final status = await service.checkUpdateStatus(httpClient: mockHttpClient);
      expect(status, equals(AppUpdateStatus.upToDate));
      expect(service.isMandatoryUpdateRequired, isFalse);
      expect(service.lastError, isNotNull);
    });

    testWidgets('7. Scenario 7: Play Store unavailable / Sideload installation – shows safe fallback note',
        (tester) async {
      const channel = MethodChannel('com.readytonavigate.app/app_update');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
        return <String, dynamic>{
          'isPlayStoreAvailable': false,
          'updateAvailability': 0,
          'installationSource': 'sideload',
        };
      });

      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        installationSource: InstallationSource.sideload,
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.1.0',
          minimumSupportedBuildNumber: 2,
          isMandatory: true,
        ),
      );

      await service.checkUpdateStatus();

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Required'), findsOneWidget);
      expect(
        find.textContaining('Installed via Package Installer'),
        findsOneWidget,
      );
    });

    testWidgets('8. Scenario 8: App resumes after update – rechecks version automatically',
        (tester) async {
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.1.0',
          minimumSupportedBuildNumber: 2,
          isMandatory: true,
        ),
      );

      await service.checkUpdateStatus();

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Required'), findsOneWidget);

      // Simulate app update while app was backgrounded
      service.setInstalledVersion('1.1.0+2');

      // Trigger lifecycle resume
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(service.isMandatoryUpdateRequired, isFalse);
      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
    });

    testWidgets('9. Scenario 9: Existing user data remains intact', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('user_name'), equals('Rider Test'));
      expect(prefs.getString('user_bike_model'), equals('KTM Duke 390 (2024)'));
      expect(prefs.getInt('user_bike_odometer'), equals(12500));

      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.0+1'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.1.0',
          minimumSupportedBuildNumber: 2,
          isMandatory: true,
        ),
      );

      await service.checkUpdateStatus();

      // Verify user data was not cleared or mutated
      expect(prefs.getString('user_name'), equals('Rider Test'));
      expect(prefs.getString('user_bike_model'), equals('KTM Duke 390 (2024)'));
      expect(prefs.getInt('user_bike_odometer'), equals(12500));
    });

    testWidgets('10. Scenario 10: No accidental application lock occurs for a supported version',
        (tester) async {
      // Installed version is 1.0.5+3, minimum is 1.0.0+1, latest is 1.2.0+5
      final service = AppUpdateService.testing(
        installedVersion: AppSemanticVersion.parse('1.0.5+3'),
        policy: const AppVersionPolicy(
          minimumSupportedVersion: '1.0.0',
          minimumSupportedBuildNumber: 1,
          latestVersion: '1.2.0',
          latestBuildNumber: 5,
        ),
      );

      await service.checkUpdateStatus();
      expect(service.isMandatoryUpdateRequired, isFalse);

      await tester.pumpWidget(
        buildTestApp(
          service: service,
          child: const Scaffold(body: Text('MAIN_HOME_SCREEN_ACTIVE')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MAIN_HOME_SCREEN_ACTIVE'), findsOneWidget);
      expect(find.text('Update Required'), findsNothing);
    });
  });
}
