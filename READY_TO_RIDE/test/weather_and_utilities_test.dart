import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/utilities_screen.dart';
import 'package:ktm_vibe/screens/weather_screen.dart';
import 'package:ktm_vibe/services/weather_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleOpenMeteoJson = '''
  {
    "latitude": 11.75,
    "longitude": 79.77,
    "generationtime_ms": 0.05,
    "utc_offset_seconds": 19800,
    "timezone": "Asia/Kolkata",
    "timezone_abbreviation": "IST",
    "elevation": 12.0,
    "current": {
      "time": "2026-11-16T18:00",
      "interval": 900,
      "temperature_2m": 28.5,
      "relative_humidity_2m": 78,
      "apparent_temperature": 31.2,
      "is_day": 0,
      "precipitation": 0.0,
      "rain": 0.0,
      "weather_code": 2,
      "wind_speed_10m": 14.5
    },
    "hourly": {
      "time": ["2026-11-16T18:00", "2026-11-16T19:00", "2026-11-16T20:00"],
      "temperature_2m": [28.5, 27.8, 27.2],
      "precipitation_probability": [10, 15, 20],
      "weather_code": [2, 1, 0]
    }
  }
  ''';

  const sampleRainMeteoJson = '''
  {
    "latitude": 11.75,
    "longitude": 79.77,
    "current": {
      "time": "2026-11-16T18:00",
      "temperature_2m": 24.0,
      "relative_humidity_2m": 92,
      "apparent_temperature": 25.5,
      "is_day": 1,
      "precipitation": 3.5,
      "rain": 3.5,
      "weather_code": 63,
      "wind_speed_10m": 22.0
    },
    "hourly": {
      "time": ["2026-11-16T18:00"],
      "temperature_2m": [24.0],
      "precipitation_probability": [85],
      "weather_code": [63]
    }
  }
  ''';

  group('Item 11: Weather Service & Live Open-Meteo Tests', () {
    test('1. WeatherService successfully parses Open-Meteo response into WeatherData', () async {
      int requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        expect(request.url.host, equals('api.open-meteo.com'));
        expect(request.url.queryParameters['latitude'], equals('11.75'));
        expect(request.url.queryParameters['longitude'], equals('79.77'));
        return http.Response(sampleOpenMeteoJson, 200);
      });

      final service = WeatherService.withClient(mockClient);
      final weather = await service.fetchWeather(
        latitude: 11.75,
        longitude: 79.77,
        locationName: 'Cuddalore Coastal Port',
      );

      expect(requestCount, equals(1));
      expect(weather.temperature, equals(28.5));
      expect(weather.apparentTemperature, equals(31.2));
      expect(weather.humidity, equals(78));
      expect(weather.windSpeed, equals(14.5));
      expect(weather.weatherCode, equals(2));
      expect(weather.condition, equals('Partly Cloudy'));
      expect(weather.isRainWarning, isFalse);
      expect(weather.safetyAdvisory, contains('Optimal Riding Conditions'));
      expect(weather.locationName, equals('Cuddalore Coastal Port'));
      expect(weather.hourlyForecast.isNotEmpty, isTrue);
    });

    test('2. WeatherService detects rain and generates wet asphalt safety advisory', () async {
      final mockClient = MockClient((request) async {
        return http.Response(sampleRainMeteoJson, 200);
      });

      final service = WeatherService.withClient(mockClient);
      final weather = await service.fetchWeather(
        latitude: 11.75,
        longitude: 79.77,
      );

      expect(weather.weatherCode, equals(63));
      expect(weather.condition, equals('Moderate Rain'));
      expect(weather.isRainWarning, isTrue);
      expect(weather.safetyAdvisory, contains('Wet asphalt reduces braking grip'));
    });

    test('3. WeatherService caching prevents redundant API calls within TTL', () async {
      int requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        return http.Response(sampleOpenMeteoJson, 200);
      });

      final service = WeatherService.withClient(mockClient);

      // Call 1: Miss -> queries network
      final res1 = await service.fetchWeather(latitude: 11.75, longitude: 79.77);
      expect(requestCount, equals(1));
      expect(res1.isCached, isFalse);

      // Call 2: Hit -> returns cached result without network request
      final res2 = await service.fetchWeather(latitude: 11.75, longitude: 79.77);
      expect(requestCount, equals(1));
      expect(res2.isCached, isTrue);

      // Call 3: forceRefresh bypasses cache -> queries network
      final res3 = await service.fetchWeather(latitude: 11.75, longitude: 79.77, forceRefresh: true);
      expect(requestCount, equals(2));
      expect(res3.isCached, isFalse);
    });

    test('4. WeatherService handles API and network failures gracefully', () async {
      final mockClient = MockClient((request) async {
        return http.Response('Internal Server Error', 500);
      });

      final service = WeatherService.withClient(mockClient);

      expect(
        () => service.fetchWeather(latitude: 11.75, longitude: 79.77),
        throwsA(isA<http.ClientException>()),
      );
    });
  });

  group('Item 11: WeatherScreen Widget Integration Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('5. WeatherScreen renders location prompt and never silently defaults to Chennai/Pondicherry when location is missing', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: WeatherScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Verify that missing location explanation is displayed
      expect(find.text('WEATHER & RIDING RADAR'), findsOneWidget);
      expect(find.text('Location Needed for Live Weather'), findsOneWidget);
      expect(find.text('ENABLE GPS / REFRESH LOCATION'), findsOneWidget);
      expect(find.text('CHOOSE CITY MANUALLY'), findsOneWidget);

      // Verify that neither Chennai nor Pondicherry was silently faked
      expect(find.text('Chennai'), findsNothing);
      expect(find.text('Pondicherry'), findsNothing);

      state.dispose();
    });

    testWidgets('6. WeatherScreen displays live weather data when coordinates are available', (tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(sampleOpenMeteoJson, 200);
      });
      final weatherService = WeatherService.withClient(mockClient);
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            home: WeatherScreen(
              weatherService: weatherService,
              initialLat: 11.7480,
              initialLon: 79.7714,
              initialLocationName: 'Cuddalore Port',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify live weather cards and data
      expect(find.text('Cuddalore Port'), findsOneWidget);
      expect(find.text('MANUAL'), findsOneWidget);
      expect(find.text('29°C'), findsAtLeastNWidgets(1));
      expect(find.text('Partly Cloudy'), findsOneWidget);
      expect(find.text('78%'), findsOneWidget);
      expect(find.text('15 km/h'), findsOneWidget);
      expect(find.text('Open-Meteo'), findsOneWidget);
      expect(find.text('HOURLY FORECAST (OPEN-METEO)'), findsOneWidget);

      state.dispose();
    });

    testWidgets('7. WeatherScreen displays error state with retry on network error', (tester) async {
      final mockClient = MockClient((request) async {
        return http.Response('Gateway Timeout', 504);
      });
      final weatherService = WeatherService.withClient(mockClient);
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            home: WeatherScreen(
              weatherService: weatherService,
              initialLat: 11.7480,
              initialLon: 79.7714,
              initialLocationName: 'Cuddalore',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Error message and retry button should be visible
      expect(find.textContaining('Unable to fetch weather forecast'), findsOneWidget);
      expect(find.text('RETRY'), findsOneWidget);
      expect(find.text('CHOOSE LOCATION MANUALLY'), findsOneWidget);

      state.dispose();
    });

    testWidgets('8. WeatherScreen respects temperature unit conversion (°F)', (tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(sampleOpenMeteoJson, 200);
      });
      final weatherService = WeatherService.withClient(mockClient);
      final state = AppStateProvider(enableNativeGps: false);
      await state.setTempUnit('F');

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            home: WeatherScreen(
              weatherService: weatherService,
              initialLat: 11.7480,
              initialLon: 79.7714,
              initialLocationName: 'Cuddalore',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 28.5°C converted to °F = 83°F
      expect(find.text('83°F'), findsAtLeastNWidgets(1));

      state.dispose();
    });
  });

  group('Item 11: Utilities Screen & Tools Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('9. UtilitiesScreen renders Rider Tools tab with tire calculator and unit converter', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: UtilitiesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Rider Tools Tab
      expect(find.text('RIDER UTILITIES'), findsOneWidget);
      expect(find.text('RIDER TOOLS'), findsOneWidget);
      expect(find.text('KTM TIRE PRESSURE SPECIFICATION'), findsOneWidget);
      expect(find.text('29 PSI'), findsOneWidget);
      expect(find.text('32 PSI'), findsOneWidget);

      // Switch to 'With Pillion' mode
      await tester.tap(find.text('With Pillion'));
      await tester.pumpAndSettle();
      expect(find.text('34 PSI'), findsOneWidget);

      // Verify Unit Converter
      expect(find.text('MOTORCYCLE UNIT CONVERTER'), findsOneWidget);
      expect(find.textContaining('62.14 mph'), findsOneWidget);

      // Verify Pre-Ride T-CLOCS checklist
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('PRE-RIDE T-CLOCS CHECKLIST'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(6));

      state.dispose();
    });

    testWidgets('10. UtilitiesScreen Maintenance Tab displays reminders with working Mark Done action', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: UtilitiesScreen(initialTab: 1)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BIKE SERVICE REMINDERS'), findsOneWidget);
      expect(find.text('ADD LOG'), findsOneWidget);

      if (state.serviceReminders.isNotEmpty) {
        expect(find.text('Mark Done'), findsWidgets);
        await tester.tap(find.text('Mark Done').first);
        await tester.pumpAndSettle();
      }

      await tester.drag(find.byKey(const Key('maintenance_list_view')), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('VIEW FULL EXPENSES & MAINTENANCE HISTORY'), findsOneWidget);

      state.dispose();
    });

    testWidgets('11. UtilitiesScreen Fuel Tab displays calculated economy and fuel action button', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: UtilitiesScreen(initialTab: 2)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ESTIMATED ECONOMY'), findsOneWidget);
      expect(find.text('ADD FUEL LOG'), findsOneWidget);
      expect(find.text('VIEW ALL FUEL ANALYTICS & LOGS'), findsOneWidget);

      state.dispose();
    });

    testWidgets('12. UtilitiesScreen Emergency Tab displays distress beacon and trigger SOS', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(home: UtilitiesScreen(initialTab: 3)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('EMERGENCY SOS & ROADSIDE SAFETY'), findsOneWidget);
      expect(find.text('TRIGGER EMERGENCY SOS'), findsOneWidget);
      expect(find.text('Roadside Distress Beacon'), findsOneWidget);
      expect(find.text('ACTIVATE'), findsOneWidget);

      // Activate Beacon
      await tester.tap(find.text('ACTIVATE'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('STOP BEACON'), findsOneWidget);
      expect(find.text('DISTRESS BEACON ACTIVE'), findsOneWidget);

      // Deactivate Beacon
      await tester.tap(find.text('STOP BEACON'));
      await tester.pumpAndSettle();
      expect(find.text('ACTIVATE'), findsOneWidget);

      state.dispose();
    });

    testWidgets('13. DashboardScreen integrates Weather and Rider Utilities navigation cards', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('RIDER FEATURES'), findsOneWidget);
      expect(find.text('Ride History'), findsOneWidget);
      expect(find.text('Saved Places'), findsOneWidget);
      expect(find.text('Live Weather'), findsOneWidget);
      expect(find.text('Rider Utilities'), findsOneWidget);
      expect(find.text('Expenses & Ownership'), findsOneWidget);

      state.dispose();
    });
  });
}
