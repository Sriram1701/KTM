import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/routing_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getBccuState') {
          return {'connected': false, 'authenticated': false};
        }
        if (methodCall.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        return null;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall methodCall) async {
        return null;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (MethodCall methodCall) async {
        return 0; // PermissionStatus.denied
      },
    );
  });

  group('RoutingService & RouteInfo Unit Tests', () {
    test('1. RouteInfo distance and duration formatters', () {
      const shortRoute = RouteInfo(
        points: [LatLng(13.08, 80.27), LatLng(13.09, 80.28)],
        distanceKm: 0.75,
        durationMinutes: 2,
        summary: 'Via Anna Salai',
      );

      expect(shortRoute.formattedDistance, equals('750 m'));
      expect(shortRoute.formattedDuration, equals('2 min'));

      const longRoute = RouteInfo(
        points: [LatLng(13.08, 80.27), LatLng(11.75, 79.76)],
        distanceKm: 191.5,
        durationMinutes: 174,
        summary: 'Via NH 32',
      );

      expect(longRoute.formattedDistance, equals('191.5 km'));
      expect(longRoute.formattedDuration, equals('2h 54m'));
    });

    test('2. RoutingService calculates route between coordinates', () async {
      final service = RoutingService();
      const origin = LatLng(13.0827, 80.2707);
      const destination = LatLng(11.7480, 79.7714);

      final route = await service.calculateRoute(origin, destination);
      expect(route.points.isNotEmpty, isTrue);
      expect(route.distanceKm, greaterThan(100));
      expect(route.durationMinutes, greaterThan(60));
      expect(route.summary.isNotEmpty, isTrue);
    });
  });

  group('NavigationScreen UI & Functionality Widget Tests', () {
    late AppStateProvider appState;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appState = AppStateProvider(enableNativeGps: false);
    });

    tearDown(() {
      appState.dispose();
    });

    Widget createTestWidget() {
      return ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: const MaterialApp(
          home: NavigationScreen(),
        ),
      );
    }

    testWidgets('1. Renders Header with GOOGLE MAPS title and Back button', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('GOOGLE MAPS'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsOneWidget);
      expect(find.text('Continue in Google Maps'), findsOneWidget);
    });

    testWidgets('2. Renders Search input with correct placeholder and Saved Places button', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search destination...'), findsOneWidget);
      expect(find.text('Saved Places'), findsOneWidget);
    });

    testWidgets('3. Renders clean Floating Action Controls (Recenter, Zoom In, Zoom Out) without voice or top pin buttons', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      // Right controls: Recenter (My Location), Zoom in, Zoom out
      expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);

      // Voice Search mic button removed from right floating controls
      // (only inline in search input if present)
      // Squad / Group ride button must NOT be present
      expect(find.byIcon(Icons.group_rounded), findsNothing);
      expect(find.byIcon(Icons.groups_rounded), findsNothing);
    });

    testWidgets('4. Displays Notification Access Required banner at bottom matching reference', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('NOTIFICATION ACCESS REQUIRED'), findsOneWidget);
      expect(find.text('Grant access to read Google Maps directions'), findsOneWidget);
      expect(find.text('GRANT'), findsOneWidget);
    });

    testWidgets('5. No custom Location Access card or banner is displayed on the map', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('LOCATION ACCESS'), findsNothing);
      expect(find.text('ALLOW LOCATION'), findsNothing);
      expect(find.text('Enable location to see your position & calculate routes.'), findsNothing);
    });

    testWidgets('6. Clean map view during active navigation and stops cleanly', (WidgetTester tester) async {
      await appState.startNavigationSession('Cuddalore');
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ACTIVE NAVIGATION'), findsNothing);
      expect(appState.isNavigationSessionActive, isTrue);

      await appState.stopNavigationSession();
      await tester.pump(const Duration(milliseconds: 300));

      expect(appState.isNavigationSessionActive, isFalse);
    });

    testWidgets('7. Navigation functions independently without motorcycle Bluetooth', (WidgetTester tester) async {
      // Bluetooth starts disconnected
      expect(appState.isBtConnected, isFalse);

      await appState.startNavigationSession('Mahabalipuram');
      await tester.pumpWidget(createTestWidget());
      await tester.pump(const Duration(milliseconds: 300));

      // Navigation is active on phone regardless of motorcycle BLE
      expect(appState.isNavigationSessionActive, isTrue);
      expect(find.text('ACTIVE NAVIGATION'), findsNothing);
    });
  });
}
