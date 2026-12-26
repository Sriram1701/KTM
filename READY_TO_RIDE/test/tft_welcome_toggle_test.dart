import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/services/routing_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> navCalls = [];
  String mockBccuState = 'CONNECTED';

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall call) async {
        navCalls.add(call);
        if (call.method == 'getBccuState') {
          return {
            'state': mockBccuState,
            'deviceAddress': 'AA:BB:CC:DD:EE:02',
            'deviceName': 'KTM Duke 390',
            'bikeId': 'bike-duke-390',
            'explicitDisconnect': false,
          };
        }
        if (call.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        return true;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.readytonavigate.app/navigation_events'),
      MockStreamHandler.inline(onListen: (args, sink) {}),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.readytonavigate.app/bccu_events'),
      MockStreamHandler.inline(onListen: (args, sink) {}),
    );
  });

  setUp(() {
    mockBccuState = 'CONNECTED';
    navCalls.clear();
    SharedPreferences.setMockInitialValues({});
  });

  Future<AppStateProvider> buildReadyState({Map<String, Object>? initialPrefs}) async {
    SharedPreferences.setMockInitialValues({
      'ktm_rider_name': 'Sriram',
      ...?initialPrefs,
    });
    final state = AppStateProvider(enableNativeGps: false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return state;
  }

  Widget wrapDashboard(AppStateProvider state) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppStateProvider>.value(value: state),
        ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: DashboardScreen(onNavigateToTab: (_) {}),
        ),
      ),
    );
  }

  test('Default preference is enabled and persists false/true across reload', () async {
    final s1 = await buildReadyState();
    expect(s1.showTftRiderName, isTrue);

    await s1.setTftShowRiderName(false);
    expect(s1.showTftRiderName, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppStateProvider.tftShowRiderNameKey), isFalse);
    s1.dispose();

    // Reload new AppStateProvider without resetting mock prefs
    final s2 = AppStateProvider(enableNativeGps: false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(s2.showTftRiderName, isFalse);
    s2.dispose();
  });

  testWidgets('Dashboard tap toggles rider name in both directions and long-press opens AccountSettingsScreen', (tester) async {
    final state = (await tester.runAsync(() => buildReadyState()))!;
    await tester.pumpWidget(wrapDashboard(state));
    await tester.pump(const Duration(milliseconds: 100));

    final card = find.byKey(const Key('rider_greeting_card'));
    final cardHeading = find.descendant(of: card, matching: find.text('READY TO NAVIGATE'));
    expect(card, findsOneWidget);
    expect(cardHeading, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('WELCOME, SRIRAM')), findsOneWidget);
    expect(find.text('TFT ON'), findsOneWidget);

    // Tap 1: hide rider name while retaining READY TO NAVIGATE
    navCalls.clear();
    await tester.tap(card);
    await tester.pump(const Duration(milliseconds: 100));

    expect(state.showTftRiderName, isFalse);
    expect(cardHeading, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('WELCOME, SRIRAM')), findsNothing);
    expect(find.text('NAME OFF'), findsOneWidget);
    final offCall = navCalls.firstWhere((c) => c.method == 'setTftWelcomeVisibility');
    expect((offCall.arguments as Map)['showRiderName'], isFalse);

    // Tap 2: restore rider name
    navCalls.clear();
    await tester.tap(card);
    await tester.pump(const Duration(milliseconds: 100));

    expect(state.showTftRiderName, isTrue);
    expect(cardHeading, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('WELCOME, SRIRAM')), findsOneWidget);
    expect(find.text('TFT ON'), findsOneWidget);
    final onCall = navCalls.firstWhere((c) => c.method == 'setTftWelcomeVisibility');
    expect((onCall.arguments as Map)['showRiderName'], isTrue);

    // Long press still opens AccountSettingsScreen
    await tester.longPress(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AccountSettingsScreen), findsOneWidget);

    state.dispose();
  });

  test('Toggle during active navigation persists preference without interrupting navigation and reconnect respects saved setting', () async {
    final state = await buildReadyState();
    const route = RouteInfo(
      points: [LatLng(13.0827, 80.2707), LatLng(13.0900, 80.2800)],
      distanceKm: 5.0,
      durationMinutes: 10,
      summary: 'Via MG Rd',
      steps: [
        RouteStep(
          location: LatLng(13.0827, 80.2707),
          instruction: 'Continue on MG Rd',
          roadName: 'MG Rd',
          maneuverType: 'depart',
          modifier: 'straight',
          distanceMeters: 5000,
        ),
      ],
    );
    await state.startNavigationSession('Bengaluru', route: route);
    expect(state.isNavigationSessionActive, isTrue);

    navCalls.clear();
    await state.setTftShowRiderName(false);
    expect(state.showTftRiderName, isFalse);
    expect(state.isNavigationSessionActive, isTrue);
    // Must not clear or overwrite active navigation
    expect(navCalls.any((c) => c.method == 'clearBccuTurn'), isFalse);
    expect(navCalls.any((c) => c.method == 'sendTftWelcomeMessage'), isFalse);

    await state.stopNavigationSession();

    // Simulate BLE reconnect welcome check -> respects saved hidden preference
    navCalls.clear();
    await state.sendTftWelcomeMessage(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final welcomeCall = navCalls.firstWhere((c) => c.method == 'sendTftWelcomeMessage');
    expect((welcomeCall.arguments as Map)['showRiderName'], isFalse);

    state.dispose();
  });
}
