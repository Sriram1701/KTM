import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:ktm_vibe/services/routing_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedPlacesService extends ChangeNotifier implements PlacesService {
  static final MapPlace _place = MapPlace(
    id: 'marina_test',
    name: 'Marina Beach',
    address: 'Chennai, Tamil Nadu',
    latitude: 13.0500,
    longitude: 80.2824,
  );

  @override
  String? get lastSearchError => null;

  @override
  List<MapPlace> get savedPlaces => const [];

  @override
  bool get isLoadingSaved => false;

  @override
  bool isPlaceSaved(MapPlace place) => false;

  @override
  Future<List<MapPlace>> searchPlaces(
    String query, {
    double? userLat,
    double? userLon,
    http.Client? client,
  }) async {
    return [_place];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestAppStateProvider extends AppStateProvider {
  _TestAppStateProvider({bool btConnected = true})
      : _btConnectedOverride = btConnected,
        super(enableNativeGps: false);

  final bool _btConnectedOverride;
  bool forceActive = false;
  int startSessionCallCount = 0;

  @override
  bool get isBtConnected => _btConnectedOverride;

  @override
  bool get isMapNavigationActive => forceActive || super.isMapNavigationActive;

  @override
  Future<void> startNavigationSession(String destination, {RouteInfo? route}) async {
    startSessionCallCount++;
    await super.startNavigationSession(destination, route: route);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const navChannel = MethodChannel('com.readytonavigate.app/navigation');

  late bool batteryExempt;
  late Completer<bool>? pendingBatteryCheck;
  late int batteryCheckCalls;
  late int openBatterySettingsCalls;
  late _TestAppStateProvider appState;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    batteryExempt = true;
    pendingBatteryCheck = null;
    batteryCheckCalls = 0;
    openBatterySettingsCalls = 0;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, (call) async {
      switch (call.method) {
        case 'isBatteryOptimizationIgnored':
          batteryCheckCalls++;
          if (pendingBatteryCheck != null) {
            return pendingBatteryCheck!.future;
          }
          return batteryExempt;
        case 'openBatteryOptimizationSettings':
          openBatterySettingsCalls++;
          return true;
        case 'isLocationPermissionGranted':
          return true;
        case 'isLocationServiceEnabled':
          return false;
        case 'isNotificationAccessGranted':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, null);
    appState.dispose();
  });

  Widget buildScreen(_TestAppStateProvider state) {
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: state,
      child: MaterialApp(
        home: NavigationScreen(placesService: _FixedPlacesService()),
      ),
    );
  }

  Future<void> selectDestination(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(buildScreen(appState));
    await tester.pump();

    final searchField = find.byType(TextField);
    await tester.enterText(searchField, 'Marina');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    await tester.tap(find.text('Marina Beach').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    batteryCheckCalls = 0;
    openBatterySettingsCalls = 0;

    expect(find.text('Start Navigation'), findsOneWidget);
  }

  group('Change 13 – Battery Optimization Guidance', () {
    testWidgets('1. Battery exemption true -> no guidance; navigation starts once',
        (tester) async {
      batteryExempt = true;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsNothing);
      expect(batteryCheckCalls, equals(1));
      expect(openBatterySettingsCalls, equals(0));
      expect(appState.startSessionCallCount, equals(1));
      expect(appState.isMapNavigationActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('2. Exemption false + Continue -> navigation starts once; settings not opened',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Open Battery Settings'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsNothing);
      expect(appState.startSessionCallCount, equals(1));
      expect(openBatterySettingsCalls, equals(0));
      expect(appState.isMapNavigationActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('3. Exemption false + Open Battery Settings -> navigation starts once; settings open once',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsOneWidget);
      await tester.tap(find.text('Open Battery Settings'));
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(1));
      expect(openBatterySettingsCalls, equals(1));
      expect(appState.isMapNavigationActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('4. Returning from Settings -> no duplicate navigation start',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Battery Settings'));
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(1));
      expect(openBatterySettingsCalls, equals(1));
      expect(appState.isMapNavigationActive, isTrue);
      expect(appState.activeDestination, equals('Marina Beach'));

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('5. Rapid repeated taps -> only one navigation start',
        (tester) async {
      pendingBatteryCheck = Completer<bool>();
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.tap(find.text('Start Navigation'));
      await tester.tap(find.text('Start Navigation'));
      await tester.pump();

      expect(batteryCheckCalls, equals(1));

      pendingBatteryCheck!.complete(true);
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(1));
      expect(appState.isMapNavigationActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('6. Already-active navigation -> no duplicate start or guidance',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      // Simulate an already-active navigation session before the button tap.
      appState.forceActive = true;

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsNothing);
      expect(batteryCheckCalls, equals(0));
      expect(appState.startSessionCallCount, equals(0));
    });

    testWidgets('7. Dismissing the sheet -> navigation does not unexpectedly start',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();
      expect(find.text('Background Battery Check'), findsOneWidget);

      // Dismiss modal bottom sheet by tapping the barrier above it.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsNothing);
      expect(appState.startSessionCallCount, equals(0));
      expect(appState.isMapNavigationActive, isFalse);
      expect(openBatterySettingsCalls, equals(0));
    });

    testWidgets('8. Stopping navigation resets the session guidance guard',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: true);
      await selectDestination(tester);

      // First session
      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(appState.startSessionCallCount, equals(1));
      expect(appState.isMapNavigationActive, isTrue);

      // Stop navigation via search bar close icon
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(tester.element(find.byType(NavigationScreen))).clearSnackBars();
      await tester.pumpAndSettle();
      expect(appState.isMapNavigationActive, isFalse);

      // Select destination again and start a second session -> guidance must show again
      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'Marina');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.tap(find.text('Marina Beach').first);
      await tester.pump();

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      expect(find.text('Background Battery Check'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(2));
      expect(batteryCheckCalls, equals(2));

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('9. Existing Bluetooth reminder flow remains unaffected',
        (tester) async {
      batteryExempt = false;
      appState = _TestAppStateProvider(btConnected: false);
      await selectDestination(tester);

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      // Bluetooth reminder appears first when disconnected
      expect(find.text('Motorcycle Bluetooth'), findsOneWidget);
      expect(find.text('Continue Without Bluetooth'), findsOneWidget);
      expect(find.text('Background Battery Check'), findsNothing);
      expect(appState.startSessionCallCount, equals(0));

      await tester.tap(find.text('Continue Without Bluetooth'));
      await tester.pumpAndSettle();

      // Battery guidance follows smoothly after Continue Without Bluetooth
      expect(find.text('Background Battery Check'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(appState.startSessionCallCount, equals(1));
      expect(appState.isMapNavigationActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
