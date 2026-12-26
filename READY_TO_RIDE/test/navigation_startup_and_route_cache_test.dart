import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/routing_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight mock HTTP client for deterministic routing tests
class MockRoutingHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest request) handler;
  int requestCount = 0;

  MockRoutingHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount++;
    final response = await handler(request);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleOsrmJson = '''
{
  "code": "Ok",
  "routes": [
    {
      "distance": 182450.0,
      "duration": 12600.0,
      "geometry": {
        "coordinates": [
          [80.2707, 13.0827],
          [80.1500, 12.8000],
          [79.7714, 11.7480]
        ]
      },
      "legs": [
        {
          "summary": "NH 32",
          "steps": [
            {
              "name": "Anna Salai",
              "distance": 1200.0,
              "maneuver": {
                "type": "depart",
                "modifier": "straight",
                "location": [80.2707, 13.0827]
              }
            },
            {
              "name": "GST Road",
              "distance": 45000.0,
              "maneuver": {
                "type": "turn",
                "modifier": "slight right",
                "location": [80.1500, 12.8000]
              }
            },
            {
              "name": "Cuddalore Main Rd",
              "distance": 0.0,
              "maneuver": {
                "type": "arrive",
                "modifier": "straight",
                "location": [79.7714, 11.7480]
              }
            }
          ]
        }
      ]
    }
  ]
}
''';

  final List<MethodCall> platformCalls = [];

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall methodCall) async {
        platformCalls.add(methodCall);
        if (methodCall.method == 'getBccuState') {
          return {'connected': false, 'authenticated': false};
        }
        if (methodCall.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        if (methodCall.method == 'startBackgroundNavigation' ||
            methodCall.method == 'stopBackgroundNavigation' ||
            methodCall.method == 'sendBccuTurn' ||
            methodCall.method == 'updateTftMediaNavigation' ||
            methodCall.method == 'clearTftMediaNavigation' ||
            methodCall.method == 'clearBccuTurn') {
          return true;
        }
        return null;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall methodCall) async => null,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (MethodCall methodCall) async => 1, // granted
    );
  });

  setUp(() {
    platformCalls.clear();
    RoutingService().clearCache();
    RoutingService().setClientForTesting(null);
  });

  tearDown(() {
    RoutingService().clearCache();
    RoutingService().setClientForTesting(null);
  });

  group('Item 2: RoutingService Bounded In-Memory Cache Tests', () {
    const originChennai = LatLng(13.0827, 80.2707);
    const destCuddalore = LatLng(11.7480, 79.7714);
    const destPondicherry = LatLng(11.9416, 79.8083);

    test('1. Cache Miss followed by Cache Hit (Prevents repeated network calls)', () async {
      final mockClient = MockRoutingHttpClient((request) async {
        return http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'});
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Verify initially empty
      expect(service.isCached(originChennai, destCuddalore), isFalse);
      expect(service.cacheSize, equals(0));

      // Call 1: Cache Miss -> Performs Network Request
      final route1 = await service.calculateRoute(originChennai, destCuddalore);
      expect(mockClient.requestCount, equals(1));
      expect(route1.distanceKm, closeTo(182.45, 0.1));
      expect(route1.steps.length, equals(3));
      expect(service.isCached(originChennai, destCuddalore), isTrue);
      expect(service.cacheSize, equals(1));

      // Call 2: Cache Hit -> Returns cached route with ZERO additional network calls
      final route2 = await service.calculateRoute(originChennai, destCuddalore);
      expect(mockClient.requestCount, equals(1)); // Still 1!
      expect(route2.distanceKm, equals(route1.distanceKm));
      expect(route2.durationMinutes, equals(route1.durationMinutes));
      expect(route2.summary, equals(route1.summary));
      expect(route2.points.length, equals(route1.points.length));
    });

    test('2. Cache Expiration (Expired entry triggers fresh network request)', () async {
      final mockClient = MockRoutingHttpClient((request) async {
        return http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'});
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Cache with 50 millisecond TTL
      const shortTtl = Duration(milliseconds: 50);
      await service.calculateRoute(originChennai, destCuddalore, ttl: shortTtl);
      expect(mockClient.requestCount, equals(1));
      expect(service.isCached(originChennai, destCuddalore, ttl: shortTtl), isTrue);

      // Wait 80ms to exceed TTL
      await Future.delayed(const Duration(milliseconds: 80));

      // Cache should now report expired
      expect(service.isCached(originChennai, destCuddalore, ttl: shortTtl), isFalse);

      // Subsequent call fetches fresh route
      await service.calculateRoute(originChennai, destCuddalore, ttl: shortTtl);
      expect(mockClient.requestCount, equals(2));
    });

    test('3. Different Origin / Destination combinations receive separate cache entries', () async {
      final mockClient = MockRoutingHttpClient((request) async {
        return http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'});
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Route A: Chennai -> Cuddalore
      await service.calculateRoute(originChennai, destCuddalore);
      // Route B: Chennai -> Pondicherry
      await service.calculateRoute(originChennai, destPondicherry);
      // Route C: Cuddalore -> Chennai (reverse)
      await service.calculateRoute(destCuddalore, originChennai);

      expect(mockClient.requestCount, equals(3));
      expect(service.cacheSize, equals(3));
      expect(service.isCached(originChennai, destCuddalore), isTrue);
      expect(service.isCached(originChennai, destPondicherry), isTrue);
      expect(service.isCached(destCuddalore, originChennai), isTrue);
    });

    test('4. Failed route requests are NOT cached and can be retried immediately', () async {
      bool shouldFail = true;
      final mockClient = MockRoutingHttpClient((request) async {
        if (shouldFail) {
          return http.Response('{"code":"ServiceUnavailable"}', 503);
        }
        return http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'});
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Call 1: Server failure -> Fallback route returned, NOT cached
      final fallbackRoute = await service.calculateRoute(originChennai, destCuddalore);
      expect(mockClient.requestCount, equals(1));
      expect(fallbackRoute.summary, equals('Direct GPS Guidance'));
      expect(service.isCached(originChennai, destCuddalore), isFalse);
      expect(service.cacheSize, equals(0));

      // Server recovers
      shouldFail = false;

      // Call 2: Immediate retry executes fresh request and caches the successful route
      final successfulRoute = await service.calculateRoute(originChennai, destCuddalore);
      expect(mockClient.requestCount, equals(2));
      expect(successfulRoute.summary, equals('NH 32'));
      expect(service.isCached(originChennai, destCuddalore), isTrue);
      expect(service.cacheSize, equals(1));
    });

    test('5. Slow network and in-flight request deduplication (Single-Flight)', () async {
      final completer = Completer<http.Response>();
      final mockClient = MockRoutingHttpClient((request) async {
        return completer.future;
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Launch two simultaneous calculations for the same route
      final future1 = service.calculateRoute(originChennai, destCuddalore);
      final future2 = service.calculateRoute(originChennai, destCuddalore);

      // Complete the single in-flight network response
      completer.complete(http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'}));

      final results = await Future.wait([future1, future2]);

      // Exactly ONE network request was issued across both callers!
      expect(mockClient.requestCount, equals(1));
      expect(results[0].distanceKm, equals(results[1].distanceKm));
      expect(results[0].steps.length, equals(results[1].steps.length));
    });

    test('6. Bounded memory capacity enforces eviction limit (maxCacheEntries = 50)', () async {
      final mockClient = MockRoutingHttpClient((request) async {
        return http.Response(sampleOsrmJson, 200, headers: {'content-type': 'application/json'});
      });
      final service = RoutingService();
      service.setClientForTesting(mockClient);

      // Populate 55 distinct destinations
      for (int i = 0; i < 55; i++) {
        final dest = LatLng(11.0 + (i * 0.01), 79.0 + (i * 0.01));
        await service.calculateRoute(originChennai, dest);
      }

      // Verify bounded limit is strictly respected
      expect(service.cacheSize, lessThanOrEqualTo(RoutingService.maxCacheEntries));
      expect(service.cacheSize, equals(50));
    });
  });

  group('Item 2: Navigation Startup & TFT Synchronization Tests', () {
    late AppStateProvider appState;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appState = AppStateProvider(enableNativeGps: false);
    });

    tearDown(() {
      appState.dispose();
    });

    test('1. startNavigationSession immediately notifies UI and dispatches initial TFT turn', () async {
      const origin = LatLng(13.0827, 80.2707);
      const dest = LatLng(11.7480, 79.7714);
      final testRoute = RouteInfo(
        points: const [origin, dest],
        distanceKm: 182.4,
        durationMinutes: 210,
        summary: 'NH 32',
        steps: const [
          RouteStep(
            location: origin,
            instruction: 'Head out on Anna Salai',
            roadName: 'Anna Salai',
            maneuverType: 'depart',
            modifier: 'straight',
            distanceMeters: 1200.0,
          ),
          RouteStep(
            location: dest,
            instruction: 'Arrive at destination',
            roadName: 'Cuddalore',
            maneuverType: 'arrive',
            modifier: 'straight',
            distanceMeters: 0.0,
          ),
        ],
      );

      bool notified = false;
      appState.addListener(() {
        if (appState.isNavigationSessionActive) {
          notified = true;
        }
      });

      await appState.startNavigationSession('Cuddalore Main Rd', route: testRoute);

      // UI was notified
      expect(notified, isTrue);
      expect(appState.isNavigationSessionActive, isTrue);
      expect(appState.activeDestination, equals('Cuddalore Main Rd'));
      expect(appState.activeRouteSteps.length, equals(2));

      // Verify platform calls were made for TFT display and background service
      final methodNames = platformCalls.map((c) => c.method).toList();
      expect(methodNames, contains('updateTftMediaNavigation'));
      expect(methodNames, contains('sendBccuTurn'));
      expect(methodNames, contains('startBackgroundNavigation'));

      // Verify BCCU turn data dispatched to motorcycle
      final bccuCall = platformCalls.firstWhere((c) => c.method == 'sendBccuTurn');
      expect(bccuCall.arguments['instruction'], equals('Head out on Anna Salai'));
      expect(bccuCall.arguments['road'], equals('Anna Salai'));
      expect(bccuCall.arguments['direction'], equals('straight'));

      // Verify AVRCP media title dispatched to motorcycle
      final mediaCall = platformCalls.firstWhere((c) => c.method == 'updateTftMediaNavigation');
      expect((mediaCall.arguments['title'] as String).contains('Head out on Anna Salai'), isTrue);
    });

    test('2. stopNavigationSession cleanly clears active navigation and motorcycle TFT display', () async {
      await appState.startNavigationSession('Cuddalore Main Rd');
      expect(appState.isNavigationSessionActive, isTrue);

      platformCalls.clear();
      await appState.stopNavigationSession();

      expect(appState.isNavigationSessionActive, isFalse);
      expect(appState.activeRoute, isNull);
      expect(appState.activeRouteSteps, isEmpty);

      final methodNames = platformCalls.map((c) => c.method).toList();
      expect(methodNames, contains('stopBackgroundNavigation'));
      expect(methodNames, contains('clearTftMediaNavigation'));
      expect(methodNames, contains('clearBccuTurn'));
    });
  });

  group('Item 2: NavigationScreen UI Widget Integration Tests', () {
    late AppStateProvider appState;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appState = AppStateProvider(enableNativeGps: false);
    });

    tearDown(() {
      appState.dispose();
    });

    testWidgets('1. NavigationScreen initializes without latency and renders cleanly', (WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: NavigationScreen(),
          ),
        ),
      );

      // Fast initial frame pump
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('GOOGLE MAPS'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search destination...'), findsOneWidget);
      expect(find.text('Saved Places'), findsOneWidget);
    });
  });
}
