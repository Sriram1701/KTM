import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/google_login_screen.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/screens/rider_setup_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/app_permission_service.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  bool get isLoading => false;

  @override
  String? get lastErrorMessage => null;

  @override
  void clearError() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall call) async {
        if (call.method == 'getBccuState') {
          return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': ''};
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
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('1. GoogleLoginScreen removes Firebase/auth marketing copy and keeps Google Sign-In', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GoogleLoginScreen(authService: _FakeAuthService()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('READY TO NAVIGATE'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('AUTHENTICATION REQUIRED'), findsNothing);
    expect(find.text('Protected by Firebase Authentication'), findsNothing);
    expect(find.text('Secured with Firebase Authentication'), findsNothing);
    expect(find.text('Your motorcycle data and personal records remain private.'), findsNothing);
  });

  testWidgets('2. RiderSetupScreen removes explanatory subtitle and keeps Rider Name + Continue', (tester) async {
    final appState = AppStateProvider(enableNativeGps: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: const MaterialApp(home: RiderSetupScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RIDER SETUP'), findsOneWidget);
    expect(find.text('RIDER NAME'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(
      find.text('Enter your rider name to personalize your KTM Gen-3 TFT welcome greeting and riding profile.'),
      findsNothing,
    );

    appState.dispose();
  });

  testWidgets('3. DashboardScreen shows clean empty ride history instead of hardcoded 1,248 km / 12 Rides', (tester) async {
    final appState = AppStateProvider(enableNativeGps: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: MaterialApp(
          home: DashboardScreen(onNavigateToTab: (_) {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.scrollUntilVisible(find.text('Ride History'), 200);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('No rides recorded'), findsOneWidget);
    expect(find.text('1,248 km • 12 Rides'), findsNothing);

    await appState.saveRideRecord(
      RideRecord(
        id: 'ride_1',
        bikeId: 'bike_1',
        startTimestamp: DateTime(2026, 12, 1, 8, 0),
        endTimestamp: DateTime(2026, 12, 1, 8, 45),
        distanceKm: 24.5,
        durationSeconds: 2700,
        startLocationName: 'Home',
        endLocationName: 'Office',
        avgSpeedKmh: 32.7,
        topSpeedKmh: 65.0,
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('24.5 km • 1 Ride'), findsOneWidget);
    expect(find.text('No rides recorded'), findsNothing);

    appState.dispose();
  });

  testWidgets('4. AppearanceSettingsScreen shows neutral empty preview when no bike is registered, and active bike when registered', (tester) async {
    SharedPreferences.setMockInitialValues({'ktm_garage_bikes_v1': '[]'});
    final appState = AppStateProvider(enableNativeGps: false);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: const MaterialApp(home: AppearanceSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Motorcycle Registered'), findsOneWidget);
    expect(find.text('KTM DUKE 160'), findsNothing);

    appState.addBike(
      BikeProfile(
        id: 'bike_390',
        model: 'KTM Duke 390',
        year: '2025',
        nickname: 'Duke',
        odometer: 1000,
        fuelLevel: 80,
        batteryVoltage: 12.6,
        tftStatus: 'CONNECTED',
        tftVerified: true,
        deviceName: 'KTM Duke 390',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('KTM DUKE 390'), findsOneWidget);
    expect(find.text('No Motorcycle Registered'), findsNothing);

    appState.dispose();
  });

  testWidgets('5. TFT Navigation Sync dialog shows concise title, description, and buttons', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  AppPermissionService().showNotificationListenerConsentDialog(
                    context,
                    onConsentGranted: () {},
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('TFT NAVIGATION SYNC'), findsOneWidget);
    expect(
      find.text('Connect your READY TO NAVIGATE dongle to sync navigation with your KTM TFT.'),
      findsOneWidget,
    );
    expect(find.text('NOT NOW'), findsOneWidget);
    expect(find.text('PROCEED TO SETTINGS'), findsOneWidget);
  });

  test('6. NavigationScreen.buildGoogleMapsLaunchUris handles no-destination and selected-destination', () {
    final noDest = NavigationScreen.buildGoogleMapsLaunchUris(
      userLat: 13.0827,
      userLng: 80.2707,
    );
    expect(noDest.primary.toString(), equals('geo:13.0827,80.2707'));
    expect(noDest.fallback.toString(), equals('https://www.google.com/maps'));

    final withDest = NavigationScreen.buildGoogleMapsLaunchUris(
      destLat: 12.9716,
      destLng: 77.5946,
      destName: 'Bengaluru',
      userLat: 13.0827,
      userLng: 80.2707,
    );
    expect(withDest.primary.toString(), equals('google.navigation:q=12.9716,77.5946&mode=d'));
    expect(withDest.fallback.toString(), contains('destination=12.9716,77.5946'));
  });

  test('7. PlacesService.searchPlaces falls back to Open-Meteo geocoding when OSM/Photon fail', () async {
    final mockClient = MockClient((request) async {
      if (request.url.host == 'nominatim.openstreetmap.org' ||
          request.url.host == 'photon.komoot.io') {
        return http.Response('Service Unavailable', 503);
      }
      if (request.url.host == 'geocoding-api.open-meteo.com') {
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 1264527,
                'name': 'Chennai',
                'latitude': 13.08784,
                'longitude': 80.27847,
                'admin1': 'Tamil Nadu',
                'country': 'India',
                'feature_code': 'PPLA',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final results = await PlacesService().searchPlaces(
      'Chennai_fallback_test',
      client: mockClient,
    );
    expect(results, isNotEmpty);
    expect(results.first.name, equals('Chennai'));
    expect(results.first.latitude, closeTo(13.08784, 0.001));
  });

  test('8. PlacesService.searchPlaces handles API failures, empty results, and malformed JSON safely', () async {
    // 1. All APIs return HTTP 500
    final errorClient = MockClient((_) async => http.Response('Internal Server Error', 500));
    final errorRes = await PlacesService().searchPlaces('UnknownPlaceXyz1', client: errorClient);
    expect(errorRes, isEmpty);
    expect(PlacesService().lastSearchError, isNotNull);

    // 2. All APIs return valid empty JSON structures
    final emptyClient = MockClient((request) async {
      if (request.url.host == 'nominatim.openstreetmap.org') {
        return http.Response('[]', 200);
      }
      if (request.url.host == 'photon.komoot.io') {
        return http.Response('{"features": []}', 200);
      }
      return http.Response('{"results": []}', 200);
    });
    final emptyRes = await PlacesService().searchPlaces('UnknownPlaceXyz2', client: emptyClient);
    expect(emptyRes, isEmpty);
    expect(PlacesService().lastSearchError, contains('No matching places found'));

    // 3. All APIs return malformed JSON (must not throw)
    final malformedClient = MockClient((_) async => http.Response('{not valid json', 200));
    final malformedRes = await PlacesService().searchPlaces('UnknownPlaceXyz3', client: malformedClient);
    expect(malformedRes, isEmpty);
    expect(PlacesService().lastSearchError, isNotNull);
  });

  test('9. PlacesService.searchPlaces follows Nominatim -> Photon -> Open-Meteo fallback order', () async {
    PlacesService().resetNetworkStateForTesting();
    final calledHosts = <String>[];
    final orderClient = MockClient((request) async {
      calledHosts.add(request.url.host);
      if (request.url.host == 'nominatim.openstreetmap.org') {
        return http.Response('[]', 200);
      }
      if (request.url.host == 'photon.komoot.io') {
        return http.Response(
          jsonEncode({
            'features': [
              {
                'properties': {'name': 'Coimbatore', 'city': 'Coimbatore', 'country': 'India', 'osm_id': 999},
                'geometry': {
                  'coordinates': [76.9558, 11.0168],
                },
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"results": []}', 200);
    });

    final res = await PlacesService().searchPlaces('Coimbatore_order_test', client: orderClient);
    expect(res, isNotEmpty);
    expect(res.first.name, equals('Coimbatore'));
    expect(calledHosts, equals(['nominatim.openstreetmap.org', 'photon.komoot.io']));
  });
}
