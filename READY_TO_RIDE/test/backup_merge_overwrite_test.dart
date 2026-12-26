import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/services/places_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Item 12: Backup Import Merge vs Overwrite & Rollback Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'last_connected_device_address': 'CC:88:26:A1:B2:C3',
        'stable_motorcycle_identity': 'ktm_duke_250_gen3_verified_123',
        'session_keys_duke_250': 'AES_GCM_ENCRYPTED_KEY_MATERIAL_7788',
      });
      await PlacesService().loadSavedPlaces();
    });

    test('1. Safe Merge preserves existing data and adds new records', () async {
      final state = AppStateProvider(enableNativeGps: false);

      // Pre-existing ride
      final initialRidesCount = state.rideRecords.length;

      final backupData = jsonEncode({
        'appVersion': '1.0.0',
        'exportDate': '2026-11-16T00:00:00.000',
        'rides': [
          {
            'id': 'merge_ride_new_1',
            'title': 'Cuddalore Coastal Run',
            'startLocationName': 'Silver Beach',
            'endLocationName': 'Pondicherry Rock Beach',
            'startTime': '2026-11-16T06:00:00.000',
            'endTime': '2026-11-16T07:15:00.000',
            'durationSeconds': 4500,
            'distanceKm': 28.5,
            'avgSpeedKmh': 38.0,
            'maxSpeedKmh': 72.0,
            'routePoints': [],
          }
        ],
        'fuel': [
          {
            'id': 'merge_fuel_new_1',
            'liters': 9.2,
            'cost': 960.0,
            'odometerKm': 3500.0,
            'date': '2026-11-16T06:00:00.000',
          }
        ],
        'expenses': [
          {
            'id': 'merge_expense_new_1',
            'category': 'Chain Wax',
            'amount': 380.0,
            'date': '2026-11-16T06:00:00.000',
          }
        ],
        'savedPlaces': [
          {
            'id': 'merge_place_new_1',
            'name': 'Silver Beach Cuddalore',
            'address': 'Cuddalore, Tamil Nadu',
            'latitude': 11.7500,
            'longitude': 79.7700,
            'category': 'Beach Point',
          }
        ],
      });

      final result = state.importDatasetFromJson(backupData, mode: BackupImportMode.merge);

      expect(result['rides'], equals(1));
      expect(result['fuel'], equals(1));
      expect(result['expenses'], equals(1));
      expect(result['savedPlaces'], equals(1));

      // Existing records preserved and new added
      expect(state.rideRecords.length, equals(initialRidesCount + 1));
      expect(state.rideRecords.any((r) => r.id == 'merge_ride_new_1'), isTrue);
      expect(state.fuelEntries.any((f) => f.id == 'merge_fuel_new_1'), isTrue);
      expect(state.expenseEntries.any((e) => e.id == 'merge_expense_new_1'), isTrue);
      expect(PlacesService().savedPlaces.any((p) => p.id == 'merge_place_new_1'), isTrue);
    });

    test('2. Safe Merge updates matching record by stable ID without creating duplicates', () async {
      final state = AppStateProvider(enableNativeGps: false);

      // Add a ride first
      final originalBackup = jsonEncode({
        'rides': [
          {
            'id': 'stable_ride_100',
            'title': 'Original Morning Ride',
            'startLocationName': 'Origin A',
            'endLocationName': 'Destination B',
            'startTime': '2026-11-10T08:00:00.000',
            'endTime': '2026-11-10T09:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 20.0,
            'avgSpeedKmh': 20.0,
            'topSpeedKmh': 50.0,
            'routePoints': [],
          }
        ],
      });
      state.importDatasetFromJson(originalBackup, mode: BackupImportMode.merge);

      final countBefore = state.rideRecords.length;

      // Now import same ID with updated title and distance
      final updatedBackup = jsonEncode({
        'rides': [
          {
            'id': 'stable_ride_100',
            'title': 'Updated High-Speed Ride',
            'startLocationName': 'Origin A',
            'endLocationName': 'Destination B',
            'startTime': '2026-11-10T08:00:00.000',
            'endTime': '2026-11-10T09:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 45.0,
            'avgSpeedKmh': 45.0,
            'topSpeedKmh': 95.0,
            'routePoints': [],
          }
        ],
      });
      state.importDatasetFromJson(updatedBackup, mode: BackupImportMode.merge);

      // Total count did not increase
      expect(state.rideRecords.length, equals(countBefore));
      // Attribute was updated
      final updatedRide = state.rideRecords.firstWhere((r) => r.id == 'stable_ride_100');
      expect(updatedRide.distanceKm, equals(45.0));
      expect(updatedRide.topSpeedKmh, equals(95.0));
    });

    test('3. Clean Replace (Overwrite) completely replaces present categories', () async {
      final state = AppStateProvider(enableNativeGps: false);

      // Pre-fill initial state
      state.importDatasetFromJson(jsonEncode({
        'rides': [
          {
            'id': 'old_ride_to_replace',
            'title': 'Old Ride',
            'startLocationName': 'A',
            'endLocationName': 'B',
            'startTime': '2026-11-01T10:00:00.000',
            'endTime': '2026-11-01T11:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 10.0,
            'avgSpeedKmh': 10.0,
            'maxSpeedKmh': 20.0,
            'routePoints': [],
          }
        ],
        'fuel': [
          {
            'id': 'old_fuel_to_replace',
            'liters': 5.0,
            'cost': 500.0,
            'odometerKm': 1000.0,
            'date': '2026-11-01T10:00:00.000',
          }
        ],
      }), mode: BackupImportMode.merge);

      expect(state.rideRecords.any((r) => r.id == 'old_ride_to_replace'), isTrue);
      expect(state.fuelEntries.any((f) => f.id == 'old_fuel_to_replace'), isTrue);

      // Now Clean Replace with completely new dataset
      final cleanReplaceJson = jsonEncode({
        'rides': [
          {
            'id': 'fresh_new_ride_1',
            'title': 'Fresh Track Ride',
            'startLocationName': 'Track Entry',
            'endLocationName': 'Pit Lane',
            'startTime': '2026-11-16T10:00:00.000',
            'endTime': '2026-11-16T11:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 60.0,
            'avgSpeedKmh': 60.0,
            'maxSpeedKmh': 125.0,
            'routePoints': [],
          }
        ],
        'fuel': [
          {
            'id': 'fresh_new_fuel_1',
            'liters': 11.5,
            'cost': 1200.0,
            'odometerKm': 4800.0,
            'date': '2026-11-16T10:00:00.000',
          }
        ],
      });

      state.importDatasetFromJson(cleanReplaceJson, mode: BackupImportMode.overwrite);

      // Old records are gone
      expect(state.rideRecords.any((r) => r.id == 'old_ride_to_replace'), isFalse);
      expect(state.fuelEntries.any((f) => f.id == 'old_fuel_to_replace'), isFalse);

      // Fresh records are present
      expect(state.rideRecords.length, equals(1));
      expect(state.rideRecords.first.id, equals('fresh_new_ride_1'));
      expect(state.fuelEntries.length, equals(1));
      expect(state.fuelEntries.first.id, equals('fresh_new_fuel_1'));
    });

    test('4. Clean Replace strictly preserves categories NOT present in backup', () async {
      final state = AppStateProvider(enableNativeGps: false);

      // Set up pre-existing expense and saved place
      state.importDatasetFromJson(jsonEncode({
        'expenses': [
          {
            'id': 'preserved_expense_entry',
            'category': 'Engine Oil Motul 7100',
            'amount': 1450.0,
            'date': '2026-11-10T10:00:00.000',
          }
        ],
        'savedPlaces': [
          {
            'id': 'preserved_place_entry',
            'name': 'Gingee Fort Historic Pass',
            'address': 'Villupuram, Tamil Nadu',
            'latitude': 12.2530,
            'longitude': 79.4180,
            'category': 'Historical Route',
          }
        ],
      }), mode: BackupImportMode.merge);

      expect(state.expenseEntries.any((e) => e.id == 'preserved_expense_entry'), isTrue);
      expect(PlacesService().savedPlaces.any((p) => p.id == 'preserved_place_entry'), isTrue);

      // Now import a backup containing ONLY rides in OVERWRITE mode
      final ridesOnlyBackup = jsonEncode({
        'rides': [
          {
            'id': 'rides_only_item',
            'title': 'Quick Sunset Lap',
            'startLocationName': 'Point 1',
            'endLocationName': 'Point 2',
            'startTime': '2026-11-16T17:00:00.000',
            'endTime': '2026-11-16T17:30:00.000',
            'durationSeconds': 1800,
            'distanceKm': 15.0,
            'avgSpeedKmh': 30.0,
            'maxSpeedKmh': 60.0,
            'routePoints': [],
          }
        ],
      });

      state.importDatasetFromJson(ridesOnlyBackup, mode: BackupImportMode.overwrite);

      // Rides category was updated
      expect(state.rideRecords.any((r) => r.id == 'rides_only_item'), isTrue);

      // UNRELATED categories (expenses and savedPlaces) were NOT erased or altered!
      expect(state.expenseEntries.any((e) => e.id == 'preserved_expense_entry'), isTrue);
      expect(PlacesService().savedPlaces.any((p) => p.id == 'preserved_place_entry'), isTrue);
    });

    test('5. Clean Replace strictly preserves BLE pairing, hardware session keys & identity', () async {
      final state = AppStateProvider(enableNativeGps: false);
      final prefs = await SharedPreferences.getInstance();

      // Verify initial BLE hardware keys
      expect(prefs.getString('last_connected_device_address'), equals('CC:88:26:A1:B2:C3'));
      expect(prefs.getString('stable_motorcycle_identity'), equals('ktm_duke_250_gen3_verified_123'));
      expect(prefs.getString('session_keys_duke_250'), equals('AES_GCM_ENCRYPTED_KEY_MATERIAL_7788'));

      // Perform a clean replace with arbitrary user rides & fuel
      final userBackup = jsonEncode({
        'rides': [
          {
            'id': 'user_ride_xyz',
            'title': 'Highway Run',
            'startLocationName': 'Start',
            'endLocationName': 'End',
            'startTime': '2026-11-16T12:00:00.000',
            'endTime': '2026-11-16T13:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 50.0,
            'avgSpeedKmh': 50.0,
            'maxSpeedKmh': 90.0,
            'routePoints': [],
          }
        ],
      });

      state.importDatasetFromJson(userBackup, mode: BackupImportMode.overwrite);

      // Verify that BLE credentials and session keys remain 100% untouched
      expect(prefs.getString('last_connected_device_address'), equals('CC:88:26:A1:B2:C3'));
      expect(prefs.getString('stable_motorcycle_identity'), equals('ktm_duke_250_gen3_verified_123'));
      expect(prefs.getString('session_keys_duke_250'), equals('AES_GCM_ENCRYPTED_KEY_MATERIAL_7788'));
    });

    test('6. Rollback safety: Malformed JSON throws FormatException and leaves state 100% untouched', () async {
      final state = AppStateProvider(enableNativeGps: false);

      // Pre-seed known state
      state.importDatasetFromJson(jsonEncode({
        'rides': [
          {
            'id': 'safe_ride_1',
            'title': 'Safe Ride Before Crash',
            'startLocationName': 'Start',
            'endLocationName': 'End',
            'startTime': '2026-11-16T08:00:00.000',
            'endTime': '2026-11-16T09:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 25.0,
            'avgSpeedKmh': 25.0,
            'maxSpeedKmh': 60.0,
            'routePoints': [],
          }
        ],
      }), mode: BackupImportMode.merge);

      final ridesCountBefore = state.rideRecords.length;

      // Malformed JSON (syntax error)
      const malformedJson = '{"rides": [{"id": "corrupted", "title": incomplete json...';

      expect(
        () => state.importDatasetFromJson(malformedJson, mode: BackupImportMode.overwrite),
        throwsA(isA<FormatException>()),
      );

      // State is completely intact and rolled back
      expect(state.rideRecords.length, equals(ridesCountBefore));
      expect(state.rideRecords.any((r) => r.id == 'safe_ride_1'), isTrue);
    });

    test('7. Rollback safety: Non-object or non-array root throws FormatException and rolls back', () async {
      final state = AppStateProvider(enableNativeGps: false);

      const invalidRootJson = '"just a plain string, not a valid backup root"';

      expect(
        () => state.importDatasetFromJson(invalidRootJson, mode: BackupImportMode.overwrite),
        throwsA(isA<FormatException>()),
      );
    });

    testWidgets('8. UI: Clean Replace requires explicit confirmation dialog before executing', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const DataBackupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap PASTE JSON
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PASTE JSON'));
      await tester.pumpAndSettle();

      expect(find.text('Paste JSON Dataset'), findsOneWidget);
      expect(find.text('RESTORE MODE'), findsOneWidget);
      expect(find.text('Merge with Existing (Safe)'), findsOneWidget);
      expect(find.text('Clean Replace / Overwrite'), findsOneWidget);

      // Select Clean Replace / Overwrite
      await tester.tap(find.text('Clean Replace / Overwrite'));
      await tester.pumpAndSettle();

      // Warning banner is visible
      expect(find.textContaining('Warning: Existing records in matching categories will be replaced'), findsOneWidget);

      // Enter backup data
      final backupJson = jsonEncode({
        'rides': [
          {
            'id': 'ui_test_ride_1',
            'title': 'UI Test Ride',
            'startLocationName': 'Start',
            'endLocationName': 'End',
            'startTime': '2026-11-16T14:00:00.000',
            'endTime': '2026-11-16T15:00:00.000',
            'durationSeconds': 3600,
            'distanceKm': 30.0,
            'avgSpeedKmh': 30.0,
            'maxSpeedKmh': 70.0,
            'routePoints': [],
          }
        ],
      });
      await tester.enterText(find.byType(TextField), backupJson);

      // Tap RESTORE DATA
      await tester.tap(find.text('RESTORE DATA'));
      await tester.pumpAndSettle();

      // Explicit confirmation dialog MUST appear
      expect(find.text('Confirm Clean Replace'), findsOneWidget);
      expect(find.text('CONFIRM OVERWRITE'), findsOneWidget);
      expect(find.text('CANCEL'), findsWidgets);

      // Test CANCEL first: tapping cancel dismisses confirmation without modifying state
      await tester.tap(find.text('CANCEL').last);
      await tester.pumpAndSettle();

      // Ride was NOT imported
      expect(state.rideRecords.any((r) => r.id == 'ui_test_ride_1'), isFalse);

      // Tap RESTORE DATA again
      await tester.tap(find.text('RESTORE DATA'));
      await tester.pumpAndSettle();

      // Tap CONFIRM OVERWRITE
      await tester.tap(find.text('CONFIRM OVERWRITE'));
      await tester.pumpAndSettle();

      // Now data is imported via overwrite!
      expect(state.rideRecords.any((r) => r.id == 'ui_test_ride_1'), isTrue);

      state.dispose();
    });

    testWidgets('9. UI: Cancel option in Paste dialog exits cleanly with 0 changes', (tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      final initialCount = state.rideRecords.length;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const DataBackupScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PASTE JSON'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '{"rides": [{"id": "never_imported"}]}');
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();

      // Dialog is closed
      expect(find.text('Paste JSON Dataset'), findsNothing);
      // Zero changes
      expect(state.rideRecords.length, equals(initialCount));

      state.dispose();
    });
  });
}
