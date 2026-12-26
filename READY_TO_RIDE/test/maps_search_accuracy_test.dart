import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/services/places_service.dart';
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
      (MethodCall methodCall) async => null,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (MethodCall methodCall) async => 0, // PermissionStatus.denied
    );
  });

  group('PlacesService Unit Tests – Maps Search Accuracy & Location Bias', () {
    test('1. Haversine distance calculation is accurate', () {
      // Chennai (13.0827, 80.2707) to Villupuram (11.9401, 79.4861) is ~150 km
      final dist = PlacesService.calculateDistanceKm(13.0827, 80.2707, 11.9401, 79.4861);
      expect(dist, greaterThan(140.0));
      expect(dist, lessThan(160.0));

      // Same location is 0 km
      final zeroDist = PlacesService.calculateDistanceKm(13.0827, 80.2707, 13.0827, 80.2707);
      expect(zeroDist, closeTo(0.0, 0.001));
    });

    test('2. Generic search correctly prioritizes places near user location', () {
      final service = PlacesService();

      // Rider is located in Chennai Central (13.0827, 80.2707)
      const userLat = 13.0827;
      const userLon = 80.2707;

      final candidates = [
        MapPlace(
          id: 'villupuram_fuel',
          name: 'Petrol Bunk Villupuram',
          address: 'NH 45, Villupuram, Tamil Nadu',
          latitude: 11.9401,
          longitude: 79.4861,
          category: 'FUEL',
        ),
        MapPlace(
          id: 'chennai_fuel',
          name: 'HP Petrol Bunk Anna Salai',
          address: 'Anna Salai, Chennai, Tamil Nadu',
          latitude: 13.0600,
          longitude: 80.2600,
          category: 'FUEL',
        ),
        MapPlace(
          id: 'madurai_fuel',
          name: 'Bharat Petroleum Madurai',
          address: 'Ring Road, Madurai, Tamil Nadu',
          latitude: 9.9200,
          longitude: 78.1200,
          category: 'FUEL',
        ),
      ];

      final ranked = service.rankPlaces(
        candidates,
        'petrol bunk',
        userLat: userLat,
        userLon: userLon,
      );

      // Chennai petrol bunk (~2.7 km away) must be ranked first!
      expect(ranked.first.id, equals('chennai_fuel'));
      expect(ranked.first.distanceKm, isNotNull);
      expect(ranked.first.distanceKm!, lessThan(5.0));

      // Villupuram (~150 km away) is ranked after Chennai
      expect(ranked[1].id, equals('villupuram_fuel'));
      expect(ranked[1].distanceKm!, greaterThan(140.0));

      // Madurai (~420 km away) is ranked last
      expect(ranked.last.id, equals('madurai_fuel'));
    });

    test('3. Explicit city/address search retains requested distant location', () {
      final service = PlacesService();

      // Rider is in Chennai (13.0827, 80.2707), but explicitly searching for "Ooty Doddabetta"
      const userLat = 13.0827;
      const userLon = 80.2707;

      final candidates = [
        MapPlace(
          id: 'chennai_tea',
          name: 'Chennai Ooty Tea Stall',
          address: 'Mylapore, Chennai, Tamil Nadu',
          latitude: 13.0400,
          longitude: 80.2700,
        ),
        MapPlace(
          id: 'ooty_peak',
          name: 'Ooty Doddabetta Peak',
          address: 'Doddabetta, Nilgiris, Tamil Nadu',
          latitude: 11.4014,
          longitude: 76.7360,
          category: 'Hill Station',
        ),
      ];

      final ranked = service.rankPlaces(
        candidates,
        'Ooty Doddabetta Peak',
        userLat: userLat,
        userLon: userLon,
      );

      // The exact named destination (Ooty Doddabetta Peak) must rank FIRST despite being ~500 km away!
      expect(ranked.first.id, equals('ooty_peak'));
      expect(ranked.first.name, equals('Ooty Doddabetta Peak'));
    });

    test('4. No hardcoded Villupuram fallback for generic queries when not in Villupuram', () async {
      // Create a mock HTTP client that returns empty list to trigger offline fallback
      final mockClient = MockClient((request) async {
        return http.Response('[]', 200);
      });

      final service = PlacesService();

      // User is in Bangalore / Bengaluru (12.9716, 77.5946)
      final results = await service.searchPlaces(
        'transit hub',
        userLat: 12.9716,
        userLon: 77.5946,
        client: mockClient,
      );

      // Must NOT return Villupuram for a generic search like "transit hub" in Bangalore!
      final hasVillupuram = results.any((r) => r.name.toLowerCase().contains('villupuram'));
      expect(hasVillupuram, isFalse, reason: 'Villupuram must never be injected for generic searches in Bangalore');
    });

    test('5. Explicit search for "Villupuram" still returns Villupuram', () async {
      final mockClient = MockClient((request) async {
        return http.Response('[]', 200); // Online returns empty, falls back to offline
      });

      final service = PlacesService();

      // Searching explicitly for "Villupuram"
      final results = await service.searchPlaces(
        'Villupuram',
        userLat: 13.0827,
        userLon: 80.2707,
        client: mockClient,
      );

      expect(results.isNotEmpty, isTrue);
      expect(results.first.name, contains('Villupuram'));
    });

    test('6. Location bias parameters are passed to Nominatim and Photon', () async {
      PlacesService().resetNetworkStateForTesting();
      Uri? capturedNominatimUri;
      Uri? capturedPhotonUri;

      final mockClient = MockClient((request) async {
        if (request.url.host.contains('nominatim')) {
          capturedNominatimUri = request.url;
          // Return empty so Photon is invoked next
          return http.Response('[]', 200);
        } else if (request.url.host.contains('photon')) {
          capturedPhotonUri = request.url;
          return http.Response('{"features":[]}', 200);
        }
        return http.Response('[]', 404);
      });

      final service = PlacesService();
      await service.searchPlaces(
        'hotel',
        userLat: 13.0827,
        userLon: 80.2707,
        client: mockClient,
      );

      // Verify Nominatim had viewbox and bounded=0
      expect(capturedNominatimUri, isNotNull);
      expect(capturedNominatimUri!.queryParameters.containsKey('viewbox'), isTrue);
      expect(capturedNominatimUri!.queryParameters['bounded'], equals('0'));

      // Verify Photon had lat and lon
      expect(capturedPhotonUri, isNotNull);
      expect(capturedPhotonUri!.queryParameters['lat'], startsWith('13.08'));
      expect(capturedPhotonUri!.queryParameters['lon'], startsWith('80.27'));
    });

    test('7. When GPS is unavailable, search does NOT inject fake Villupuram or Nilgiris coordinates', () async {
      final mockClient = MockClient((request) async {
        return http.Response('[]', 200);
      });

      final service = PlacesService();

      // userLat & userLon are null
      final results = await service.searchPlaces(
        'petrol',
        userLat: null,
        userLon: null,
        client: mockClient,
      );

      // Must not return fake Villupuram
      final hasVillupuram = results.any((r) => r.name.toLowerCase().contains('villupuram'));
      expect(hasVillupuram, isFalse);
    });
  });

  group('NavigationScreen UI & Search Integration Widget Tests', () {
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

    testWidgets('1. Displays location banner when GPS location is unavailable', (WidgetTester tester) async {
      // appState has no valid GPS location by default
      expect(appState.hasValidGpsLocation, isFalse);

      await tester.pumpWidget(createTestWidget());
      await tester.pump();

      // Enter search text
      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'petrol');
      await tester.pump(const Duration(milliseconds: 350));

      // Check that location warning banner is displayed explaining general results
      expect(find.textContaining('Location off. Showing general results. Enable GPS for nearby places.'), findsOneWidget);
      expect(find.text('ENABLE'), findsWidgets);
    });

    testWidgets('2. Submitting empty search does NOT navigate to fake Nilgiris coordinates', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'non_existent_xyz_place');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      // Verify no fake place was selected: Start Navigation button is NOT displayed
      expect(find.text('Start Navigation'), findsNothing);
      // SnackBar explaining no destination found is displayed
      expect(find.textContaining('No destination found for "non_existent_xyz_place"'), findsOneWidget);
    });

    testWidgets('3. Selecting a result displays destination and enables navigation', (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget());
      await tester.pump();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'Yelagiri');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      // Suggestion for Yelagiri Hills should appear
      final suggestion = find.text('Yelagiri Hills Viewpoint');
      expect(suggestion, findsOneWidget);

      await tester.tap(suggestion);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Selected place card is now visible with destination details and navigation action
      expect(find.text('Yelagiri Hills Viewpoint'), findsWidgets);
      expect(find.text('Start Navigation'), findsOneWidget);
    });
  });

  group('GPS Location Tracking & Quality Arbitration Unit Tests', () {
    late AppStateProvider appState;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appState = AppStateProvider(enableNativeGps: false);
    });

    tearDown(() {
      appState.dispose();
    });

    test('1. Valid GPS sample updates coordinates, quality to accurate, and notifies listeners', () {
      bool listenerNotified = false;
      appState.addListener(() {
        listenerNotified = true;
      });

      final accurateGps = GpsPoint(
        latitude: 13.0827,
        longitude: 80.2707,
        altitude: 10.0,
        speedKmh: 25.0,
        accuracyMeters: 8.5,
        timestamp: DateTime.now(),
      );

      appState.feedGpsLocationForTesting(accurateGps, skipFreshnessCheck: false);

      expect(appState.hasValidGpsLocation, isTrue);
      expect(appState.currentLatitude, equals(13.0827));
      expect(appState.currentLongitude, equals(80.2707));
      expect(appState.currentAccuracyMeters, equals(8.5));
      expect(appState.locationQuality, equals(LocationQuality.accurate));
      expect(appState.isGpsAccurate, isTrue);
      expect(listenerNotified, isTrue);
    });

    test('2. Poor accuracy sample (>150m) does NOT overwrite an existing accurate GPS fix', () {
      // First, establish an accurate fix in Chennai
      final accurateGps = GpsPoint(
        latitude: 13.0827,
        longitude: 80.2707,
        altitude: 10.0,
        speedKmh: 15.0,
        accuracyMeters: 10.0,
        timestamp: DateTime.now(),
      );
      appState.feedGpsLocationForTesting(accurateGps, skipFreshnessCheck: false);
      expect(appState.currentLatitude, equals(13.0827));
      expect(appState.isGpsAccurate, isTrue);

      // Now incoming sample from a distant cell tower with poor accuracy (800m)
      final poorCellFix = GpsPoint(
        latitude: 11.9401, // Villupuram coordinate jump
        longitude: 79.4861,
        altitude: 50.0,
        speedKmh: 0.0,
        accuracyMeters: 800.0, // Cell tower triangulation inaccuracy
        timestamp: DateTime.now(),
      );
      appState.feedGpsLocationForTesting(poorCellFix, skipFreshnessCheck: false);

      // The accurate Chennai coordinate must be preserved; Villupuram jump suppressed
      expect(appState.currentLatitude, equals(13.0827));
      expect(appState.currentLongitude, equals(80.2707));
      expect(appState.locationQuality, equals(LocationQuality.accurate));
    });

    test('3. Stale timestamp older than 3 minutes is dropped', () {
      final staleGps = GpsPoint(
        latitude: 12.9716,
        longitude: 77.5946,
        altitude: 900.0,
        speedKmh: 0.0,
        accuracyMeters: 5.0,
        timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
      );

      appState.feedGpsLocationForTesting(staleGps, skipFreshnessCheck: false);

      // Coordinate should not be adopted
      expect(appState.hasValidGpsLocation, isFalse);
      expect(appState.currentLatitude, isNull);
    });

    test('4. Stationary micro-jitter (<2.5m at <1km/h) is suppressed', () {
      final initialGps = GpsPoint(
        latitude: 13.082700,
        longitude: 80.270700,
        altitude: 10.0,
        speedKmh: 0.0,
        accuracyMeters: 5.0,
        timestamp: DateTime.now(),
      );
      appState.feedGpsLocationForTesting(initialGps, skipFreshnessCheck: false);
      expect(appState.currentLatitude, equals(13.082700));

      int notificationCount = 0;
      appState.addListener(() {
        notificationCount++;
      });

      // Micro-jitter: 0.00001 deg is ~1.1 meters movement while stationary
      final jitterGps = GpsPoint(
        latitude: 13.082710,
        longitude: 80.270705,
        altitude: 10.0,
        speedKmh: 0.2, // practically 0 km/h
        accuracyMeters: 5.0,
        timestamp: DateTime.now(),
      );
      appState.feedGpsLocationForTesting(jitterGps, skipFreshnessCheck: false);

      // Coordinates remain stable, preventing camera jitter and route re-renders
      expect(appState.currentLatitude, equals(13.082700));
      expect(appState.currentLongitude, equals(80.270700));
      expect(notificationCount, equals(0));
    });

    test('5. updateUserLocation updates state and sets valid location', () {
      appState.updateUserLocation(13.0400, 80.2500, accuracy: 12.0);

      expect(appState.hasValidGpsLocation, isTrue);
      expect(appState.currentLatitude, equals(13.0400));
      expect(appState.currentLongitude, equals(80.2500));
      expect(appState.currentAccuracyMeters, equals(12.0));
      expect(appState.isGpsAccurate, isTrue);
    });
  });

  group('Change 11 Step 1 – Smart Matching, Ranking, Saved Places & Deduplication', () {
    setUp(() {
      PlacesService().resetNetworkStateForTesting();
    });

    test('1. Exact and prefix matching outrank substring and typo matches', () {
      final service = PlacesService();
      final candidates = [
        MapPlace(id: 'sub', name: 'New Chennai Express', address: 'Road 1', latitude: 13.01, longitude: 80.21),
        MapPlace(id: 'prefix', name: 'Chennai Central Station', address: 'Park Town', latitude: 13.08, longitude: 80.27),
        MapPlace(id: 'exact', name: 'Chennai', address: 'Tamil Nadu', latitude: 13.0827, longitude: 80.2707),
      ];

      final ranked = service.rankPlaces(candidates, 'Chennai');
      expect(ranked.map((e) => e.id).toList(), equals(['exact', 'prefix', 'sub']));
    });

    test('2. Typo matching resolves Chidambarm -> Chidambaram in offline fallback', () async {
      final mockClient = MockClient((_) async => http.Response('[]', 200));
      final service = PlacesService();

      final results = await service.searchPlaces('Chidambarm', client: mockClient);
      expect(results.any((p) => p.name.contains('Chidambaram')), isTrue);
    });

    test('3. Alias matching resolves Trichy, Kovai, Madras, and Pondicherry', () async {
      final mockClient = MockClient((_) async => http.Response('[]', 200));
      final service = PlacesService();

      final trichy = await service.searchPlaces('Trichy', client: mockClient);
      expect(trichy.any((p) => p.name.contains('Tiruchirappalli')), isTrue);

      final kovai = await service.searchPlaces('Kovai', client: mockClient);
      expect(kovai.any((p) => p.name.contains('Coimbatore')), isTrue);

      final madras = await service.searchPlaces('Madras', client: mockClient);
      expect(madras.any((p) => p.name.contains('Chennai')), isTrue);

      final pondy = await service.searchPlaces('Pondicherry', client: mockClient);
      expect(pondy.any((p) => p.name.contains('Puducherry')), isTrue);
    });

    test('4. Search expansion matches Steve Jobs -> Steve Jobs Theater when present and never fabricates', () async {
      final service = PlacesService();
      expect(PlacesService.expandQueryAliases('Steve Jobs'), contains('steve jobs theater'));

      final ranked = service.rankPlaces([
        MapPlace(id: 'other', name: 'Steve Cafe', address: 'Local Street', latitude: 13.05, longitude: 80.25),
        MapPlace(id: 'sjt', name: 'Steve Jobs Theater', address: 'Apple Park Way, Cupertino, CA', latitude: 37.3308, longitude: -122.0074),
      ], 'Steve Jobs', userLat: 13.0827, userLon: 80.2707);
      expect(ranked.first.id, equals('sjt'));

      final emptyClient = MockClient((_) async => http.Response('[]', 200));
      final noData = await service.searchPlaces('Steve Jobs', client: emptyClient);
      expect(noData, isEmpty);
    });

    test('5. Pure category queries use distance-first ranking', () {
      expect(PlacesService.isGenericCategoryQuery('hospital'), isTrue);
      expect(PlacesService.isGenericCategoryQuery('petrol bunk'), isTrue);

      final service = PlacesService();
      final ranked = service.rankPlaces([
        MapPlace(id: 'far_hosp', name: 'Hospital', address: 'Far City', latitude: 12.90, longitude: 80.10),
        MapPlace(id: 'near_hosp', name: 'City Clinic', address: 'Nearby Road', latitude: 13.0820, longitude: 80.2700),
      ], 'hospital', userLat: 13.0827, userLon: 80.2707);
      expect(ranked.first.id, equals('near_hosp'));
    });

    test('6. Named + category queries (Apollo Hospital Chennai) prioritize name relevance over distance', () {
      expect(PlacesService.isGenericCategoryQuery('Apollo Hospital Chennai'), isFalse);
      expect(PlacesService.isGenericCategoryQuery('Meenakshi Temple Madurai'), isFalse);

      final service = PlacesService();
      final ranked = service.rankPlaces([
        MapPlace(id: 'near_clinic', name: 'Green Clinic', address: 'Anna Nagar', latitude: 13.0820, longitude: 80.2700),
        MapPlace(id: 'apollo', name: 'Apollo Hospital Chennai', address: 'Greams Road, Chennai', latitude: 13.0630, longitude: 80.2515),
      ], 'Apollo Hospital Chennai', userLat: 13.0827, userLon: 80.2707);
      expect(ranked.first.id, equals('apollo'));
    });

    test('7. Saved-place search returns matching saved places without duplicating provider results', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PlacesService();
      await service.loadSavedPlaces();
      final savedPlace = MapPlace(
        id: 'saved_garage_1',
        name: 'Sriram Custom Garage',
        address: 'OMR, Chennai',
        latitude: 12.9500,
        longitude: 80.2400,
        placeId: 'osm_999111',
      );
      await service.savePlace(savedPlace);

      final mockClient = MockClient((request) async {
        if (request.url.host.contains('nominatim')) {
          return http.Response(
            '[{"place_id":999111,"lat":"12.9500","lon":"80.2400","name":"Sriram Custom Garage","display_name":"OMR, Chennai","type":"shop"}]',
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final results = await service.searchPlaces('Sriram Custom Garage', client: mockClient);
      expect(results.where((p) => p.name == 'Sriram Custom Garage').length, equals(1));
      await service.removeSavedPlace('saved_garage_1');
    });

    test('8. Distinct branches of the same business are not merged by name alone', () {
      final service = PlacesService();
      final list = <MapPlace>[];

      service.addUniquePlaceForTesting(
        list,
        MapPlace(id: 'b1', name: 'Indian Oil', address: 'Branch 1', latitude: 13.0800, longitude: 80.2700, placeId: 'p1'),
      );
      service.addUniquePlaceForTesting(
        list,
        MapPlace(id: 'b2', name: 'Indian Oil', address: 'Branch 2', latitude: 13.0920, longitude: 80.2700, placeId: 'p2'),
      );
      expect(list.length, equals(2));
    });

    test('9. Invalid coordinates are rejected while legitimate international coordinates are accepted', () {
      expect(PlacesService.isValidCoordinates(0.0, 0.0), isFalse);
      expect(PlacesService.isValidCoordinates(double.nan, 80.0), isFalse);
      expect(PlacesService.isValidCoordinates(95.0, 80.0), isFalse);
      expect(PlacesService.isValidCoordinates(13.0, 185.0), isFalse);
      expect(PlacesService.isValidCoordinates(37.3308, -122.0074), isTrue);
      expect(PlacesService.isValidCoordinates(51.5074, -0.1278), isTrue);

      final service = PlacesService();
      final list = <MapPlace>[];
      service.addUniquePlaceForTesting(
        list,
        MapPlace(id: 'bad', name: 'Null Island', address: 'Nowhere', latitude: 0.0, longitude: 0.0),
      );
      service.addUniquePlaceForTesting(
        list,
        MapPlace(id: 'cupertino', name: 'Apple Park', address: 'Cupertino, CA', latitude: 37.3346, longitude: -122.0090),
      );
      expect(list.length, equals(1));
      expect(list.first.id, equals('cupertino'));
    });
  });

  group('Change 11 Step 2 – Multi-Provider Search, Categories, Tamil & Rate Limiter', () {
    setUp(() {
      PlacesService().resetNetworkStateForTesting();
    });

    test('1. Nominatim returning 1 weak result queries Photon and merges useful results', () async {
      final calledHosts = <String>[];
      final mockClient = MockClient((request) async {
        calledHosts.add(request.url.host);
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response(
            jsonEncode([
              {
                'place_id': 1,
                'osm_type': 'node',
                'osm_id': 101,
                'lat': '13.0500',
                'lon': '80.2500',
                'name': 'Steve Cafe',
                'display_name': 'Steve Cafe, Chennai',
                'type': 'cafe',
              },
            ]),
            200,
          );
        }
        if (request.url.host == 'photon.komoot.io') {
          return http.Response(
            jsonEncode({
              'features': [
                {
                  'properties': {'name': 'Steve Jobs Theater', 'city': 'Cupertino', 'country': 'USA', 'osm_type': 'way', 'osm_id': 202},
                  'geometry': {
                    'coordinates': [-122.0074, 37.3308],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final results = await PlacesService().searchPlaces('Steve Jobs', client: mockClient);
      expect(calledHosts, equals(['nominatim.openstreetmap.org', 'photon.komoot.io']));
      expect(results.length, equals(2));
      expect(results.first.name, equals('Steve Jobs Theater'));
    });

    test('2. Nominatim returning >= 5 results with strong match skips Photon', () async {
      final calledHosts = <String>[];
      final mockClient = MockClient((request) async {
        calledHosts.add(request.url.host);
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response(
            jsonEncode(List.generate(5, (i) => {
              'place_id': 100 + i,
              'osm_type': 'node',
              'osm_id': 1000 + i,
              'lat': (13.0 + i * 0.01).toString(),
              'lon': '80.2700',
              'name': i == 0 ? 'Madurai' : 'Madurai Road $i',
              'display_name': 'Madurai, Tamil Nadu',
              'type': 'city',
            })),
            200,
          );
        }
        return http.Response('{"features": []}', 200);
      });

      final results = await PlacesService().searchPlaces('Madurai', client: mockClient);
      expect(results.length, equals(5));
      expect(calledHosts, equals(['nominatim.openstreetmap.org']));
    });

    test('3. Duplicate results from Nominatim and Photon are deduplicated', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response(
            jsonEncode([
              {
                'place_id': 501,
                'osm_type': 'node',
                'osm_id': 7777,
                'lat': '13.0827',
                'lon': '80.2707',
                'name': 'Chennai Central',
                'display_name': 'Chennai Central, Tamil Nadu',
                'type': 'station',
              },
            ]),
            200,
          );
        }
        if (request.url.host == 'photon.komoot.io') {
          return http.Response(
            jsonEncode({
              'features': [
                {
                  'properties': {'name': 'Chennai Central', 'city': 'Chennai', 'osm_type': 'node', 'osm_id': 7777},
                  'geometry': {
                    'coordinates': [80.2707, 13.0827],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final results = await PlacesService().searchPlaces('Chennai Central', client: mockClient);
      expect(results.length, equals(1));
    });

    test('4. Provider consensus boost breaks ties without overriding exact-name ranking', () {
      final service = PlacesService();
      final exactOnly = MapPlace(id: 'exact_1', name: 'Salem', address: 'Tamil Nadu', latitude: 11.6643, longitude: 78.1460);
      final substringBoth = MapPlace(id: 'sub_both', name: 'Salem Highway Bypass', address: 'NH 44', latitude: 11.6700, longitude: 78.1500);
      final substringSingle = MapPlace(id: 'sub_one', name: 'Salem Junction Road', address: 'NH 44', latitude: 11.6700, longitude: 78.1500);

      final ranked = service.rankPlaces(
        [substringSingle, substringBoth, exactOnly],
        'Salem',
        consensusIds: {'sub_both'},
      );
      // Exact match (100) still beats consensus substring (60 + 12 = 72), while consensus beats non-consensus substring (60)
      expect(ranked.map((e) => e.id).toList(), equals(['exact_1', 'sub_both', 'sub_one']));
    });

    test('5. All 13 category mappings resolve to valid OSM tags and pass osm_tag to Photon', () async {
      final expected = <String, String>{
        'temple': 'amenity:place_of_worship',
        'mosque': 'amenity:place_of_worship',
        'church': 'amenity:place_of_worship',
        'restaurant': 'amenity:restaurant',
        'hospital': 'amenity:hospital',
        'pharmacy': 'amenity:pharmacy',
        'petrol bunk': 'amenity:fuel',
        'atm': 'amenity:atm',
        'bank': 'amenity:bank',
        'hotel': 'tourism:hotel',
        'bus stand': 'amenity:bus_station',
        'railway station': 'railway:station',
        'shopping mall': 'shop:mall',
        'tourist attraction': 'tourism:attraction',
      };

      for (final entry in expected.entries) {
        expect(PlacesService.getCategoryOsmTags(entry.key), equals([entry.value]));
      }

      Uri? capturedPhotonUri;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response('[]', 200);
        }
        if (request.url.host == 'photon.komoot.io') {
          capturedPhotonUri = request.url;
          return http.Response('{"features":[]}', 200);
        }
        return http.Response('{"results":[]}', 200);
      });

      await PlacesService().searchPlaces('petrol bunk', userLat: 13.0827, userLon: 80.2707, client: mockClient);
      expect(capturedPhotonUri, isNotNull);
      expect(capturedPhotonUri!.queryParameters['osm_tag'], equals('amenity:fuel'));
    });

    test('6. Tamil Unicode query is preserved and does not force language=en', () async {
      Uri? nomUri;
      Uri? photonUri;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          nomUri = request.url;
          return http.Response('[]', 200);
        }
        if (request.url.host == 'photon.komoot.io') {
          photonUri = request.url;
          return http.Response('{"features":[]}', 200);
        }
        return http.Response('{"results":[]}', 200);
      });

      await PlacesService().searchPlaces('மதுரை கோவில்', client: mockClient);
      expect(nomUri, isNotNull);
      expect(nomUri!.queryParameters['q'], equals('மதுரை கோவில்'));
      expect(nomUri!.queryParameters.containsKey('accept-language'), isFalse);
      expect(photonUri, isNotNull);
      expect(photonUri!.queryParameters['q'], equals('மதுரை கோவில்'));
      expect(photonUri!.queryParameters.containsKey('lang'), isFalse);
    });

    test('7. Nominatim includes namedetails=1 and extracts localized name fields', () async {
      Uri? nomUri;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          nomUri = request.url;
          return http.Response(
            jsonEncode([
              {
                'place_id': 91,
                'osm_type': 'node',
                'osm_id': 910,
                'lat': '9.9195',
                'lon': '78.1193',
                'name': 'Meenakshi Amman Temple',
                'namedetails': {'name:ta': 'மீனாட்சி அம்மன் கோவில்', 'name:en': 'Meenakshi Amman Temple'},
                'display_name': 'Madurai, Tamil Nadu',
                'type': 'place_of_worship',
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{"features":[]}', 200);
      });

      final results = await PlacesService().searchPlaces('மீனாட்சி', client: mockClient);
      expect(nomUri!.queryParameters['namedetails'], equals('1'));
      expect(results.first.name, equals('மீனாட்சி அம்மன் கோவில்'));
    });

    test('8. Nominatim HTTP 429 falls back to Photon immediately without retry storm', () async {
      int nomCalls = 0;
      int photonCalls = 0;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          nomCalls++;
          return http.Response('Too Many Requests', 429);
        }
        if (request.url.host == 'photon.komoot.io') {
          photonCalls++;
          return http.Response(
            jsonEncode({
              'features': [
                {
                  'properties': {'name': 'Trichy Rockfort', 'city': 'Tiruchirappalli', 'osm_id': 429},
                  'geometry': {
                    'coordinates': [78.6970, 10.8270],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final res1 = await PlacesService().searchPlaces('Trichy Rockfort', client: mockClient);
      expect(res1.first.name, equals('Trichy Rockfort'));
      expect(nomCalls, equals(1));
      expect(photonCalls, equals(1));

      // Second query during 429 backoff skips Nominatim without retrying it
      await PlacesService().searchPlaces('Another Place', client: mockClient);
      expect(nomCalls, equals(1));
      expect(photonCalls, equals(2));
    });

    test('9. Non-blocking 1000ms Nominatim rate limiter skips within cooldown, runs Photon/offline immediately, and allows after 1000ms', () async {
      final nomTimestamps = <DateTime>[];
      int photonCalls = 0;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          nomTimestamps.add(DateTime.now());
          return http.Response('[]', 200);
        }
        if (request.url.host == 'photon.komoot.io') {
          photonCalls++;
          return http.Response(
            jsonEncode({
              'features': [
                {
                  'properties': {'name': 'Immediate Photon Place', 'city': 'Chennai', 'osm_id': 900 + photonCalls},
                  'geometry': {'coordinates': [80.2707, 13.0827]},
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{"results":[]}', 200);
      });

      final service = PlacesService();

      // 1. First eligible request hits Nominatim
      await service.searchPlaces('CooldownFirst', client: mockClient);
      expect(nomTimestamps.length, equals(1));

      // 2. Concurrent non-identical searches within 1000ms: only at most 1 additional Nominatim call is impossible; skipped immediately -> Photon runs immediately
      final sw = Stopwatch()..start();
      final concurrent = await Future.wait([
        service.searchPlaces('CooldownSecond', client: mockClient),
        service.searchPlaces('CooldownThird', client: mockClient),
      ]);
      sw.stop();
      expect(nomTimestamps.length, equals(1));
      expect(photonCalls, equals(3));
      expect(concurrent[0].first.name, equals('Immediate Photon Place'));
      expect(concurrent[1].first.name, equals('Immediate Photon Place'));
      expect(sw.elapsedMilliseconds, lessThan(500));

      // 3. Offline fallback is also immediate during Nominatim cooldown
      final offlineClient = MockClient((_) async => http.Response('[]', 200));
      final offlineSw = Stopwatch()..start();
      final offlineRes = await service.searchPlaces('Villupuram', client: offlineClient);
      offlineSw.stop();
      expect(offlineRes.any((p) => p.name.contains('Villupuram')), isTrue);
      expect(offlineSw.elapsedMilliseconds, lessThan(300));

      // 4. After 1000ms cooldown elapses, Nominatim is allowed again
      await Future<void>.delayed(const Duration(milliseconds: 1050));
      await service.searchPlaces('CooldownAfter', client: mockClient);
      expect(nomTimestamps.length, equals(2));
      expect(nomTimestamps[1].difference(nomTimestamps[0]).inMilliseconds, greaterThanOrEqualTo(1000));
    });

    test('10. Concurrent identical queries are deduplicated into a single network roundtrip', () async {
      int nomCalls = 0;
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          nomCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response(
            jsonEncode([
              {
                'place_id': 88,
                'lat': '13.0827',
                'lon': '80.2707',
                'name': 'Concurrent Place',
                'display_name': 'Chennai',
              },
            ]),
            200,
          );
        }
        return http.Response('{"features":[]}', 200);
      });

      final service = PlacesService();
      final results = await Future.wait([
        service.searchPlaces('Concurrent Place', client: mockClient),
        service.searchPlaces('Concurrent Place', client: mockClient),
      ]);
      expect(nomCalls, equals(1));
      expect(results[0].first.name, equals('Concurrent Place'));
      expect(results[1].first.name, equals('Concurrent Place'));
    });

    test('11. Provider timeout and unavailable-provider fallback handle errors gracefully', () async {
      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          throw TimeoutException('Nominatim timed out');
        }
        if (request.url.host == 'photon.komoot.io') {
          return http.Response('Service Unavailable', 503);
        }
        if (request.url.host == 'geocoding-api.open-meteo.com') {
          return http.Response(
            jsonEncode({
              'results': [
                {'id': 55, 'name': 'Fallback Town', 'latitude': 11.5, 'longitude': 79.5, 'admin1': 'TN', 'country': 'India'},
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 404);
      });

      final results = await PlacesService().searchPlaces('Fallback Town', client: mockClient);
      expect(results.length, equals(1));
      expect(results.first.name, equals('Fallback Town'));
    });

    test('12. Saved places and international coordinates remain functional after multi-provider merge', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PlacesService();
      await service.loadSavedPlaces();
      await service.savePlace(MapPlace(
        id: 'intl_saved',
        name: 'Apple Park Visitor Center',
        address: 'Cupertino, CA, USA',
        latitude: 37.3328,
        longitude: -122.0052,
      ));

      final mockClient = MockClient((request) async {
        if (request.url.host == 'nominatim.openstreetmap.org') {
          return http.Response(
            jsonEncode([
              {
                'place_id': 707,
                'osm_type': 'way',
                'osm_id': 7070,
                'lat': '37.3308',
                'lon': '-122.0074',
                'name': 'Steve Jobs Theater',
                'display_name': 'Cupertino, CA, USA',
              },
            ]),
            200,
          );
        }
        return http.Response('{"features":[]}', 200);
      });

      final res = await service.searchPlaces('Apple Park', client: mockClient);
      expect(res.any((p) => p.name == 'Apple Park Visitor Center'), isTrue);
      expect(res.first.latitude, closeTo(37.3328, 0.01));
      await service.removeSavedPlace('intl_saved');
    });
  });

  group('Change 11 Step 3 – Search Debounce & Coordinate Validation', () {
    late AppStateProvider appState;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      appState = AppStateProvider(enableNativeGps: false);
    });

    tearDown(() {
      appState.dispose();
    });

    Widget createWithPlacesService(PlacesService service, {Key? key}) {
      return ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          home: NavigationScreen(key: key, placesService: service),
        ),
      );
    }

    testWidgets('1 & 2 & 5. 450ms debounce, rapid typing cancels previous, and unchanged query skips duplicate search', (tester) async {
      final recorder = _RecordingPlacesService();
      await tester.pumpWidget(createWithPlacesService(recorder));
      await tester.pump();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'Che');
      await tester.pump(const Duration(milliseconds: 350));
      expect(recorder.queries, isEmpty);

      // Type again before 450ms -> cancels 'Che' timer
      await tester.enterText(searchField, 'Chennai');
      await tester.pump(const Duration(milliseconds: 350));
      expect(recorder.queries, isEmpty);

      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      expect(recorder.queries, equals(['Chennai']));

      // Unchanged query (trailing space) should not trigger a duplicate search
      await tester.enterText(searchField, 'Chennai ');
      await tester.pump(const Duration(milliseconds: 500));
      expect(recorder.queries, equals(['Chennai']));
    });

    testWidgets('3. Stale earlier search response never overwrites newer query results', (tester) async {
      final slowFirst = Completer<List<MapPlace>>();
      final fastSecond = Completer<List<MapPlace>>();
      final service = _ControlledPlacesService((q) {
        if (q == 'FirstQuery') return slowFirst.future;
        return fastSecond.future;
      });

      await tester.pumpWidget(createWithPlacesService(service));
      await tester.pump();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'FirstQuery');
      await tester.pump(const Duration(milliseconds: 460));

      await tester.enterText(searchField, 'SecondQuery');
      await tester.pump(const Duration(milliseconds: 460));

      fastSecond.complete([
        MapPlace(id: 'new_1', name: 'Newer Result', address: 'Chennai', latitude: 13.08, longitude: 80.27),
      ]);
      await tester.pump();
      expect(find.text('Newer Result'), findsOneWidget);

      slowFirst.complete([
        MapPlace(id: 'old_1', name: 'Stale Result', address: 'Old', latitude: 12.0, longitude: 79.0),
      ]);
      await tester.pump();
      expect(find.text('Stale Result'), findsNothing);
      expect(find.text('Newer Result'), findsOneWidget);
    });

    testWidgets('4. Search submission executes immediately without waiting for 450ms debounce', (tester) async {
      final recorder = _RecordingPlacesService(resultMap: {
        'Cupertino': [
          MapPlace(id: 'intl_1', name: 'Steve Jobs Theater', address: 'Cupertino, CA', latitude: 37.3308, longitude: -122.0074),
        ],
      });
      await tester.pumpWidget(createWithPlacesService(recorder));
      await tester.pump();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'Cupertino');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      expect(recorder.queries, equals(['Cupertino']));
    });

    testWidgets('6. Screen disposal cancels active debounce timer cleanly', (tester) async {
      final recorder = _RecordingPlacesService();
      await tester.pumpWidget(createWithPlacesService(recorder));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'PendingQuery');
      await tester.pump(const Duration(milliseconds: 200));

      // Dispose NavigationScreen while 450ms debounce timer is pending
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      await tester.pump(const Duration(milliseconds: 500));
      expect(recorder.queries, isEmpty);
    });

    testWidgets('7, 8, 9, 11. Invalid coordinates (NaN, Inf, out-of-range, 0,0) are rejected and cannot start navigation', (tester) async {
      final invalidCases = [
        MapPlace(id: 'nan', name: 'BadNaN', address: 'Nowhere', latitude: double.nan, longitude: 80.27),
        MapPlace(id: 'inf', name: 'BadInf', address: 'Nowhere', latitude: double.infinity, longitude: 80.27),
        MapPlace(id: 'oob_lat', name: 'BadLat', address: 'Nowhere', latitude: 91.5, longitude: 80.27),
        MapPlace(id: 'oob_lon', name: 'BadLon', address: 'Nowhere', latitude: 13.0, longitude: -181.0),
        MapPlace(id: 'zero', name: 'NullIsland', address: 'Nowhere', latitude: 0.0, longitude: 0.0),
      ];

      for (final badPlace in invalidCases) {
        final service = _RecordingPlacesService(resultMap: {
          badPlace.name: [badPlace],
        });
        await tester.pumpWidget(createWithPlacesService(service, key: ValueKey(badPlace.id)));
        await tester.pump();

        await tester.enterText(find.byType(TextField), badPlace.name);
        await tester.pump(const Duration(milliseconds: 460));
        await tester.pump();

        await tester.tap(find.text(badPlace.name).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Start Navigation'), findsNothing);
        expect(find.textContaining('Valid coordinates are not available'), findsOneWidget);
      }
    });

    testWidgets('10 & 12. Valid international coordinates and domestic destinations select cleanly', (tester) async {
      final service = _RecordingPlacesService(resultMap: {
        'Apple Park': [
          MapPlace(id: 'apple_park', name: 'Steve Jobs Theater', address: 'Cupertino, CA, USA', latitude: 37.3308, longitude: -122.0074),
        ],
      });
      await tester.pumpWidget(createWithPlacesService(service));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'Apple Park');
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pump();

      await tester.tap(find.text('Steve Jobs Theater'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Start Navigation'), findsOneWidget);
    });
  });
}

class _RecordingPlacesService extends ChangeNotifier implements PlacesService {
  final List<String> queries = [];
  final Map<String, List<MapPlace>> resultMap;

  _RecordingPlacesService({this.resultMap = const {}});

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
    queries.add(query);
    return resultMap[query] ??
        [
          MapPlace(
            id: 'rec_$query',
            name: query,
            address: 'Mock Address',
            latitude: 13.0827,
            longitude: 80.2707,
          ),
        ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ControlledPlacesService extends ChangeNotifier implements PlacesService {
  final Future<List<MapPlace>> Function(String query) handler;
  _ControlledPlacesService(this.handler);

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
  }) =>
      handler(query);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
