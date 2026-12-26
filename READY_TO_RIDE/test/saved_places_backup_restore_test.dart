import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/places_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Saved Places Backup & Restore Verification Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      // Reset places service internal list to starter places
      await PlacesService().loadSavedPlaces();
    });

    test('1. Full exportAllDataAsJson includes all saved places with complete attributes', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final placesService = PlacesService();

      // Add a custom place
      final customPlace = MapPlace(
        id: 'test_place_001',
        name: 'Kolli Hills 70 Hairpin Bends',
        address: 'Namakkal, Tamil Nadu',
        latitude: 11.2485,
        longitude: 78.3387,
        category: 'Mountain Pass',
        placeId: 'google_place_kolli_123',
      );
      await placesService.savePlace(customPlace);

      final jsonString = state.exportAllDataAsJson();
      final Map<String, dynamic> decoded = jsonDecode(jsonString) as Map<String, dynamic>;

      expect(decoded.containsKey('savedPlaces'), isTrue);
      final savedPlacesList = decoded['savedPlaces'] as List<dynamic>;
      expect(savedPlacesList.isNotEmpty, isTrue);

      final exportedCustom = savedPlacesList.firstWhere(
        (p) => p['id'] == 'test_place_001',
        orElse: () => null,
      );
      expect(exportedCustom, isNotNull);
      expect(exportedCustom['name'], equals('Kolli Hills 70 Hairpin Bends'));
      expect(exportedCustom['address'], equals('Namakkal, Tamil Nadu'));
      expect(exportedCustom['latitude'], equals(11.2485));
      expect(exportedCustom['longitude'], equals(78.3387));
      expect(exportedCustom['category'], equals('Mountain Pass'));
      expect(exportedCustom['placeId'], equals('google_place_kolli_123'));
      expect(exportedCustom['savedAt'], isNotNull);
    });

    test('2. importDatasetFromJson restores saved places and preserves all identifiers', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final placesService = PlacesService();
      final initialCount = placesService.savedPlaces.length;

      final backupJson = jsonEncode({
        'appVersion': '1.0.0',
        'exportDate': '2026-11-03T00:00:00.000',
        'profile': {'riderName': 'Vikram', 'riderPhone': '+91 98765 43210'},
        'rides': [],
        'fuel': [],
        'expenses': [],
        'maintenance': [],
        'bikes': [],
        'savedPlaces': [
          {
            'id': 'restored_valparai',
            'name': 'Valparai Ghat Road',
            'address': 'Coimbatore, Tamil Nadu',
            'latitude': 10.3262,
            'longitude': 76.9554,
            'category': 'Tea Estate Curves',
            'placeId': 'valparai_ghat_40_hairpins',
            'savedAt': '2026-10-15T08:30:00.000',
          },
          {
            'id': 'restored_dhanushkodi',
            'name': 'Dhanushkodi Old Point',
            'address': 'Rameswaram, Tamil Nadu',
            'latitude': 9.1764,
            'longitude': 79.4189,
            'category': 'Coastal Ocean Highway',
            'placeId': 'dhanushkodi_tip',
            'savedAt': '2026-10-20T14:45:00.000',
          }
        ],
      });

      final result = state.importDatasetFromJson(backupJson);

      expect(result['savedPlaces'], equals(2));
      expect(placesService.savedPlaces.length, equals(initialCount + 2));

      final valparai = placesService.savedPlaces.firstWhere((p) => p.id == 'restored_valparai');
      expect(valparai.name, equals('Valparai Ghat Road'));
      expect(valparai.address, equals('Coimbatore, Tamil Nadu'));
      expect(valparai.latitude, equals(10.3262));
      expect(valparai.longitude, equals(76.9554));
      expect(valparai.category, equals('Tea Estate Curves'));
      expect(valparai.placeId, equals('valparai_ghat_40_hairpins'));
      expect(valparai.savedAt.toIso8601String(), contains('2026-10-15'));
    });

    test('3. Duplicate prevention: Identical ID, placeId, or name & coords are not duplicated', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final placesService = PlacesService();

      final seedPlace = MapPlace(
        id: 'existing_spot_1',
        name: 'Yelagiri Hills Viewpoint',
        address: 'Tirupattur District, Tamil Nadu',
        latitude: 12.5893,
        longitude: 78.6324,
        category: 'Hills & Curves',
      );
      await placesService.savePlace(seedPlace);

      final existingCount = placesService.savedPlaces.length;

      // Create a backup with places that already exist or are duplicates
      final starterPlace = placesService.savedPlaces.first;
      final duplicateBackup = jsonEncode({
        'savedPlaces': [
          // Exact duplicate by ID
          starterPlace.toJson(),
          // Duplicate by exact name & nearby coordinates
          {
            'id': 'random_new_id_999',
            'name': starterPlace.name,
            'address': 'Any address',
            'latitude': starterPlace.latitude,
            'longitude': starterPlace.longitude,
          },
          // Genuinely new place
          {
            'id': 'brand_new_unique_spot',
            'name': 'Kodaikanal Pine Forest',
            'address': 'Dindigul, Tamil Nadu',
            'latitude': 10.2381,
            'longitude': 77.4892,
          }
        ],
      });

      final result = state.importDatasetFromJson(duplicateBackup);

      // Only the brand new unique spot should be imported
      expect(result['savedPlaces'], equals(1));
      expect(placesService.savedPlaces.length, equals(existingCount + 1));
      expect(placesService.savedPlaces.any((p) => p.id == 'brand_new_unique_spot'), isTrue);
    });

    test('4. Backward compatibility: Older backup files without savedPlaces restore cleanly without crashing', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final placesService = PlacesService();
      final placesCountBefore = placesService.savedPlaces.length;

      // Legacy backup format with only rides and fuel (no savedPlaces key)
      final legacyBackup = jsonEncode({
        'exportDate': '2026-09-01T00:00:00.000',
        'appVersion': '0.9.0',
        'profile': {'riderName': 'Karthik', 'riderPhone': '+91 91234 56789'},
        'rides': [
          {
            'id': 'legacy_ride_1',
            'title': 'Chennai OMR Ride',
            'startLocationName': 'Chennai',
            'endLocationName': 'Kovalam',
            'startTime': '2026-09-01T07:00:00.000',
            'endTime': '2026-09-01T08:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 32.5,
            'avgSpeedKmh': 32.5,
            'maxSpeedKmh': 75.0,
            'routePoints': [],
          }
        ],
        'fuel': [
          {
            'id': 'legacy_fuel_1',
            'liters': 8.5,
            'cost': 880.0,
            'odometerKm': 4500.0,
            'date': '2026-09-01T07:00:00.000',
          }
        ],
        'expenses': [
          {
            'id': 'legacy_exp_1',
            'category': 'Chain Lube',
            'amount': 250.0,
            'date': '2026-09-01T07:00:00.000',
          }
        ],
        'bikes': [
          {
            'id': 'legacy_bike_1',
            'model': 'KTM 390 Duke',
            'nickname': 'Orange Monster',
            'color': 'Electric Orange',
            'totalOdoKm': 4500.0,
          }
        ],
      });

      // Must execute cleanly without exception
      final result = state.importDatasetFromJson(legacyBackup);

      expect(result['rides'], equals(1));
      expect(result['fuel'], equals(1));
      expect(result['expenses'], equals(1));
      expect(result['bikes'], equals(1));
      expect(result['savedPlaces'], equals(0));

      // Verify that existing saved places were NOT erased or altered
      expect(placesService.savedPlaces.length, equals(placesCountBefore));

      // Verify profile and entities were restored
      expect(state.riderName, equals('Karthik'));
      expect(state.rideRecords.any((r) => r.id == 'legacy_ride_1'), isTrue);
      expect(state.fuelEntries.any((f) => f.id == 'legacy_fuel_1'), isTrue);
      expect(state.expenseEntries.any((e) => e.id == 'legacy_exp_1'), isTrue);
      expect(state.bikes.any((b) => b.id == 'legacy_bike_1'), isTrue);
    });

    test('5. Data integrity: calculateLocalStorageBytes includes saved places bytes', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final bytesBefore = state.calculateLocalStorageBytes();

      await PlacesService().savePlace(
        MapPlace(
          id: 'byte_test_place',
          name: 'Meghamalai Highwavys',
          address: 'Theni, Tamil Nadu',
          latitude: 9.7123,
          longitude: 77.4123,
        ),
      );

      final bytesAfter = state.calculateLocalStorageBytes();
      expect(bytesAfter, greaterThan(bytesBefore));
    });
  });
}
