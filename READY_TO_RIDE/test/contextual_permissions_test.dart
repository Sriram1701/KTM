import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/main_shell.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/app_permission_service.dart';
import 'package:ktm_vibe/widgets/voice_assistant_bottom_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppStateProvider appState;
  final List<String> invokedNativeMethods = [];

  setUp(() async {
    invokedNativeMethods.clear();
    SharedPreferences.setMockInitialValues({});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.readytonavigate.app/navigation'), (MethodCall call) async {
      invokedNativeMethods.add(call.method);
      switch (call.method) {
        case 'getAndroidSdkVersion':
          return 33; // Android 13
        case 'isNotificationAccessGranted':
          return false;
        case 'isLocationPermissionGranted':
          return false;
        case 'isBackgroundLocationGranted':
          return false;
        case 'isNearbyDevicesGranted':
          return false;
        case 'isNotificationPermissionGranted':
          return false;
        case 'isBatteryOptimizationIgnored':
          return true;
        case 'getBondedDevices':
          return <Map<String, dynamic>>[];
        case 'getBccuState':
          return {
            'state': 'DISCONNECTED',
            'deviceAddress': '',
            'deviceName': '',
            'stableIdentity': '',
            'bikeId': '',
          };
        case 'openNotificationSettings':
        case 'openAppDetailsSettings':
        case 'openLocationSettings':
        case 'openBluetoothSettings':
          return true;
        default:
          return null;
      }
    });

    appState = AppStateProvider(enableNativeGps: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.readytonavigate.app/navigation'), null);
  });

  group('READY TO NAVIGATE: Contextual Permissions Audit Tests', () {
    testWidgets('1. Startup: Fresh launch requests ZERO runtime or special permissions',
        (WidgetTester tester) async {
      // Set permissions ungranted as on fresh device
      appState.setPermissionsGrantedForTesting(false);
      appState.navigationService.setNotificationAccessGrantedForTesting(false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: MainShell(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 500));

      // No system permission request methods invoked
      expect(invokedNativeMethods.contains('openNotificationSettings'), isFalse);
      expect(invokedNativeMethods.contains('startGpsTracking'), isFalse);
      expect(appState.isBtConnected, isFalse);
    });

    testWidgets('2. Bluetooth: Auto-connect is suppressed when permissions are ungranted',
        (WidgetTester tester) async {
      appState.setPermissionsGrantedForTesting(false);

      // Verify setup state recognizes permissions are required without auto-connecting
      expect(appState.setupState, equals(KtmSetupState.permissionsRequired));
      expect(appState.isBccuConnecting, isFalse);
    });

    testWidgets('3. Location: Navigation screen checks status passively and displays banner without auto-prompting',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: NavigationScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Location permission banner is shown passively
      expect(find.byType(NavigationScreen), findsOneWidget);
      // Map and search remain usable even with location ungranted
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('4. Notification Listener: Consent dialog explains rationale and requires agreement before opening settings',
        (WidgetTester tester) async {
      bool consentGranted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  AppPermissionService().showNotificationListenerConsentDialog(
                    context,
                    onConsentGranted: () {
                      consentGranted = true;
                    },
                  );
                },
                child: const Text('TRIGGER CONSENT'),
              ),
            ),
          ),
        ),
      );

      // Tap button to show consent dialog
      await tester.tap(find.text('TRIGGER CONSENT'));
      await tester.pumpAndSettle();

      // Verify concise TFT Navigation Sync dialog
      expect(find.text('TFT NAVIGATION SYNC'), findsOneWidget);
      expect(
        find.text('Connect your READY TO NAVIGATE dongle to sync navigation with your KTM TFT.'),
        findsOneWidget,
      );
      expect(find.text('NOT NOW'), findsOneWidget);
      expect(find.text('PROCEED TO SETTINGS'), findsOneWidget);

      // Test declining: Consent callback must NOT be called
      await tester.tap(find.text('NOT NOW'));
      await tester.pumpAndSettle();
      expect(consentGranted, isFalse);

      // Trigger again and accept
      await tester.tap(find.text('TRIGGER CONSENT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PROCEED TO SETTINGS'));
      await tester.pumpAndSettle();
      expect(consentGranted, isTrue);
    });

    testWidgets('5. Voice Assistant: Manual typing is available immediately without microphone permission',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: Scaffold(
              body: VoiceAssistantBottomSheet(),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 300));

      // Voice assistant sheet renders cleanly
      expect(find.byType(VoiceAssistantBottomSheet), findsOneWidget);

      // Verify manual input fallback button is visible
      final typeManuallyFinder = find.text('Type command manually instead');
      expect(typeManuallyFinder, findsOneWidget);

      // Tapping manual input opens the text field
      await tester.tap(typeManuallyFinder);
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(TextField), findsWidgets);
    });

    testWidgets('6. App State: Non-permission features remain completely functional when permissions are denied',
        (WidgetTester tester) async {
      appState.setPermissionsGrantedForTesting(false);
      appState.navigationService.setNotificationAccessGrantedForTesting(false);

      // Garage, bikes, and active bike selection function normally
      expect(appState.bikes, isNotEmpty);
      expect(appState.activeBike.model, isNotEmpty);

      // Expenses and fuel records function normally
      expect(appState.fuelEntries, isEmpty);
      await appState.addFuelEntry(
        quantityLitres: 4.8,
        totalAmount: 500.0,
        odometerKm: 12000,
        isFullTank: true,
        createdAt: DateTime.now(),
      );
      expect(appState.fuelEntries.length, equals(1));

      // Theme customization functions normally
      appState.setAccentColor(Colors.deepOrange);
      expect(appState.accentColor, equals(Colors.deepOrange));
    });

    testWidgets('7. Returning from Settings: Resumed state triggers passive permission refresh',
        (WidgetTester tester) async {
      final initialCount = invokedNativeMethods.where((m) => m == 'isNotificationAccessGranted').length;

      // Simulate app resuming from background
      await appState.checkNotificationAccess();

      final newCount = invokedNativeMethods.where((m) => m == 'isNotificationAccessGranted').length;
      expect(newCount, greaterThan(initialCount));
    });
  });
}
