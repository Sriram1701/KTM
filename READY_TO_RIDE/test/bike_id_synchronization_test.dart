import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE – Phase 5B: Bike ID Synchronization Tests', () {
    const MethodChannel navChannel = MethodChannel('com.readytonavigate.app/navigation');
    final List<MethodCall> methodChannelCalls = [];

    setUp(() {
      methodChannelCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        methodChannelCalls.add(call);
        switch (call.method) {
          case 'getBccuState':
            return {
              'state': 'DISCONNECTED',
              'deviceAddress': '',
              'deviceName': '',
              'stableIdentity': '',
            };
          case 'setActiveBike':
          case 'connectBccu':
          case 'disconnectBccu':
            return true;
          default:
            return true;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, null);
    });

    test('1. addBike() synchronization: when newly added bike becomes active, native Android receives setActiveBike', () async {
      SharedPreferences.setMockInitialValues({});
      // Start in empty state
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      methodChannelCalls.clear();

      final newBike = BikeProfile(
        id: 'bike-new-12345',
        model: 'KTM 390 Duke',
        year: '2025',
        nickname: 'The Beast',
        odometer: 0,
        fuelLevel: 100,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: false,
        deviceName: 'KTM_390_DUKE_BT',
      );

      // Adding to empty garage makes it active
      state.addBike(newBike);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.activeBike.id, equals('bike-new-12345'));

      // Verify native setActiveBike was dispatched exactly once for this bike
      final calls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      expect(calls, isNotEmpty);
      expect(calls.last.arguments['bikeId'], equals('bike-new-12345'));

      state.dispose();
    });

    test('2. deleteBike() synchronization: when active bike is deleted, replacement bike is synchronized with native Android', () async {
      final bike1 = BikeProfile(
        id: 'bike-alpha',
        model: 'KTM 250 Duke',
        year: '2024',
        nickname: 'Alpha',
        odometer: 1000,
        fuelLevel: 80,
        batteryVoltage: 12.6,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 250 Duke',
      );
      final bike2 = BikeProfile(
        id: 'bike-beta',
        model: 'KTM 390 Adventure',
        year: '2024',
        nickname: 'Beta',
        odometer: 2000,
        fuelLevel: 90,
        batteryVoltage: 12.7,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 390 Adv',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([bike1.toJson(), bike2.toJson()]),
        'ktm_active_bike_id_v1': 'bike-alpha',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.activeBike.id, equals('bike-alpha'));

      methodChannelCalls.clear();

      // Delete the currently active bike (bike-alpha)
      final deleted = state.deleteBike('bike-alpha');
      expect(deleted, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Active bike must now be bike-beta
      expect(state.activeBike.id, equals('bike-beta'));

      // Verify native Android received setActiveBike with bike-beta
      final calls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      expect(calls, isNotEmpty);
      expect(calls.last.arguments['bikeId'], equals('bike-beta'));

      state.dispose();
    });

    test('3. deleteBike() to empty garage: synchronizes unregistered state with native Android and disconnects', () async {
      final onlyBike = BikeProfile(
        id: 'bike-only-one',
        model: 'KTM 390 Duke',
        year: '2024',
        nickname: 'Solo',
        odometer: 500,
        fuelLevel: 70,
        batteryVoltage: 12.5,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM Duke',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([onlyBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-only-one',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.activeBike.id, equals('bike-only-one'));

      methodChannelCalls.clear();

      // Delete the only bike
      state.deleteBike('bike-only-one');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Active bike should now be empty / unregistered
      expect(state.activeBike.id, equals('unregistered'));
      expect(state.bikes, isEmpty);

      // Verify native Android received setActiveBike with 'unregistered'
      final calls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      expect(calls, isNotEmpty);
      expect(calls.last.arguments['bikeId'], equals('unregistered'));

      state.dispose();
    });

    test('4. _loadPersistedBikes() startup synchronization: restored active bike ID is synchronized with native Android on startup', () async {
      final persistedBike = BikeProfile(
        id: 'bike-persisted-999',
        model: 'KTM 890 Duke',
        year: '2024',
        nickname: 'Scalpel',
        odometer: 3200,
        fuelLevel: 85,
        batteryVoltage: 12.7,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 890 Duke',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([persistedBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-persisted-999',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.activeBike.id, equals('bike-persisted-999'));

      // Verify native Android received setActiveBike with 'bike-persisted-999' on startup
      final calls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      expect(calls, isNotEmpty);
      expect(calls.any((c) => c.arguments['bikeId'] == 'bike-persisted-999'), isTrue);

      state.dispose();
    });

    test('5. Duplicate addBike() with same ID is ignored and preserves existing bike data', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final original = BikeProfile(
        id: 'bike-dup-1',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'Original Nickname',
        odometer: 1200,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM3331',
      );
      final duplicate = original.copyWith(nickname: 'Overwritten Nickname', odometer: 9999);

      state.addBike(original);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      methodChannelCalls.clear();

      // Attempt duplicate add
      state.addBike(duplicate);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.bikes.length, equals(1));
      expect(state.bikes.first.nickname, equals('Original Nickname'));
      expect(state.bikes.first.odometer, equals(1200));
      expect(state.activeBike.id, equals('bike-dup-1'));
      expect(state.navigationService.bikeId, equals('bike-dup-1'));
      // No redundant native setActiveBike call
      expect(methodChannelCalls.where((c) => c.method == 'setActiveBike'), isEmpty);

      state.dispose();
    });

    test('6. Adding two different bikes keeps first active and deleting non-active keeps active unchanged', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final bike1 = BikeProfile(
        id: 'bike-1',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'First',
        odometer: 100,
        fuelLevel: 90,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_1',
      );
      final bike2 = BikeProfile(
        id: 'bike-2',
        model: 'KTM 390 Duke',
        year: '2025',
        nickname: 'Second',
        odometer: 200,
        fuelLevel: 85,
        batteryVoltage: 12.7,
        tftStatus: 'DISCONNECTED',
        tftVerified: false,
        deviceName: 'KTM_2',
      );

      state.addBike(bike1);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      methodChannelCalls.clear();

      state.addBike(bike2);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.bikes.length, equals(2));
      expect(state.activeBike.id, equals('bike-1'));
      expect(state.navigationService.bikeId, equals('bike-1'));
      expect(methodChannelCalls.where((c) => c.method == 'setActiveBike'), isEmpty);

      // Delete non-active bike-2
      final removed = state.deleteBike('bike-2');
      expect(removed, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.bikes.length, equals(1));
      expect(state.activeBike.id, equals('bike-1'));
      expect(state.navigationService.bikeId, equals('bike-1'));
      expect(methodChannelCalls.where((c) => c.method == 'setActiveBike'), isEmpty);

      state.dispose();
    });

    test('7. setActiveBike() avoids duplicate native updates when already synchronized', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final bike = BikeProfile(
        id: 'bike-sync-check',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'Sync',
        odometer: 500,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_SYNC',
      );

      state.addBike(bike);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.navigationService.bikeId, equals('bike-sync-check'));
      expect(state.navigationService.lastBikeSyncSucceeded, isTrue);

      methodChannelCalls.clear();
      // Re-select same already-synced bike
      state.setActiveBike(bike);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(methodChannelCalls.where((c) => c.method == 'setActiveBike'), isEmpty);

      state.dispose();
    });

    test('8. MethodChannel failure handling: does not falsely update bikeId or report sync success', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final bikeA = BikeProfile(
        id: 'bike-a',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'A',
        odometer: 100,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_A',
      );
      state.addBike(bikeA);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(state.navigationService.bikeId, equals('bike-a'));
      expect(state.navigationService.lastBikeSyncSucceeded, isTrue);

      // Simulate native MethodChannel failure on next setActiveBike
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        if (call.method == 'setActiveBike') {
          throw PlatformException(code: 'NATIVE_ERROR', message: 'Channel unavailable');
        }
        return true;
      });

      final bikeB = BikeProfile(
        id: 'bike-b',
        model: 'KTM 390 Duke',
        year: '2026',
        nickname: 'B',
        odometer: 200,
        fuelLevel: 90,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_B',
      );
      state.setActiveBike(bikeB);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Native sync must be marked failed and NavigationService._bikeId must NOT falsely report bike-b
      expect(state.navigationService.lastBikeSyncSucceeded, isFalse);
      expect(state.navigationService.bikeId, equals('bike-a'));

      state.dispose();
    });

    test('9. Delete active connected bike A (with B remaining): switches to B, syncs Native, disconnects cleanly with no stale A', () async {
      final bikeA = BikeProfile(
        id: 'bike-a',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'Alpha',
        odometer: 1000,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'CONNECTED',
        tftVerified: true,
        deviceName: 'KTM3331',
      );
      final bikeB = BikeProfile(
        id: 'bike-b',
        model: 'KTM 390 Duke',
        year: '2025',
        nickname: 'Beta',
        odometer: 2000,
        fuelLevel: 90,
        batteryVoltage: 12.7,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_390',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([bikeA.toJson(), bikeB.toJson()]),
        'ktm_active_bike_id_v1': 'bike-a',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        'AA:BB:CC:DD:EE:FF',
        'KTM3331',
        'BIKE_bike-a',
        'bike-a',
      );
      expect(state.activeBike.id, equals('bike-a'));
      methodChannelCalls.clear();

      // Delete active connected bike A
      final deleted = state.deleteBike('bike-a');
      expect(deleted, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Verify B is active in Flutter and NavigationService, no stale A
      expect(state.bikes.length, equals(1));
      expect(state.activeBike.id, equals('bike-b'));
      expect(state.navigationService.bikeId, equals('bike-b'));
      expect(state.navigationService.lastBikeSyncSucceeded, isTrue);

      // Verify Native received setActiveBike('bike-b') and disconnectBccu, with no connectBccu
      final setCalls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      final disconnectCalls = methodChannelCalls.where((c) => c.method == 'disconnectBccu').toList();
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(setCalls.length, equals(1));
      expect(setCalls.single.arguments['bikeId'], equals('bike-b'));
      expect(disconnectCalls, isNotEmpty);
      expect(connectCalls, isEmpty);

      // Verify MethodChannel ordering: setActiveBike('bike-b') before disconnectBccu
      final setIdx = methodChannelCalls.indexWhere((c) => c.method == 'setActiveBike');
      final discIdx = methodChannelCalls.indexWhere((c) => c.method == 'disconnectBccu');
      expect(setIdx, lessThan(discIdx));

      state.dispose();
    });

    test('10. Delete last remaining connected bike A: resets to BikeProfile.empty(), syncs unregistered, disconnects, no BLE connect', () async {
      final onlyBike = BikeProfile(
        id: 'bike-last',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'LastBike',
        odometer: 500,
        fuelLevel: 75,
        batteryVoltage: 12.8,
        tftStatus: 'CONNECTED',
        tftVerified: true,
        deviceName: 'KTM3331',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([onlyBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-last',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        'AA:BB:CC:DD:EE:FF',
        'KTM3331',
        'BIKE_bike-last',
        'bike-last',
      );
      methodChannelCalls.clear();

      // Delete the last remaining bike
      final deleted = state.deleteBike('bike-last');
      expect(deleted, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.bikes, isEmpty);
      expect(state.activeBike.id, equals(BikeProfile.empty().id));
      expect(state.activeBike.id, equals('unregistered'));
      expect(state.navigationService.bikeId, equals('unregistered'));
      expect(state.navigationService.lastBikeSyncSucceeded, isTrue);

      final setCalls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      final disconnectCalls = methodChannelCalls.where((c) => c.method == 'disconnectBccu').toList();
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(setCalls.length, equals(1));
      expect(setCalls.single.arguments['bikeId'], equals('unregistered'));
      expect(disconnectCalls, isNotEmpty);
      expect(connectCalls, isEmpty);

      state.dispose();
    });
  });

  group('READY TO NAVIGATE – Phase 3 Change 3: Startup Restoration Ordering Tests', () {
    const MethodChannel navChannel = MethodChannel('com.readytonavigate.app/navigation');
    final List<MethodCall> methodChannelCalls = [];

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, null);
    });

    test('11. Persisted valid bike is restored and synced to Native BEFORE connectBccu, blocking premature auto-connect', () async {
      methodChannelCalls.clear();
      final connectGate = Completer<void>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        methodChannelCalls.add(call);
        switch (call.method) {
          case 'getBccuState':
            return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': '', 'stableIdentity': ''};
          case 'getBondedDevices':
            return [
              {'name': 'KTM 250 Duke', 'address': '00:1B:DC:11:33:31', 'type': 1, 'bondState': 12},
            ];
          case 'connectBccu':
            await connectGate.future;
            return true;
          default:
            return true;
        }
      });

      final persistedBike = BikeProfile(
        id: 'bike-startup-250',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'Gen-3',
        odometer: 1200,
        fuelLevel: 85,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 250 Duke',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([persistedBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-startup-250',
      });

      final state = AppStateProvider(enableNativeGps: false);
      state.setPermissionsGrantedForTesting(true);

      // Immediately invoke _checkAutoConnect BEFORE _loadPersistedBikes() completes
      expect(state.isBikesLoaded, isFalse);
      state.checkAutoConnectForTesting();
      expect(methodChannelCalls.where((c) => c.method == 'connectBccu'), isEmpty);

      // Deterministically await restoration & Native sync + bonded devices
      await state.refreshBondedDevices();
      await state.bikesLoadedForTesting;
      expect(state.isBikesLoaded, isTrue);
      expect(state.activeBike.id, equals('bike-startup-250'));

      // Ensure permissions flag is set after async BluetoothService.checkPermissions() completes,
      // then trigger auto-connect now that restoration & sync are complete.
      state.setPermissionsGrantedForTesting(true);
      state.checkAutoConnectForTesting();
      await Future<void>.value();

      final setIdx = methodChannelCalls.indexWhere(
        (c) => c.method == 'setActiveBike' && c.arguments['bikeId'] == 'bike-startup-250',
      );
      final connectIdx = methodChannelCalls.indexWhere((c) => c.method == 'connectBccu');
      expect(setIdx, greaterThanOrEqualTo(0));
      expect(connectIdx, greaterThan(setIdx));
      expect(methodChannelCalls[connectIdx].arguments['bikeId'], equals('bike-startup-250'));

      // Calling _checkAutoConnect again while connectBccu is in-flight must NOT trigger duplicates
      state.checkAutoConnectForTesting();
      expect(methodChannelCalls.where((c) => c.method == 'connectBccu').length, equals(1));

      connectGate.complete();
      await Future<void>.value();
      state.dispose();
    });

    test('12. Empty garage and unregistered bike ID never trigger connectBccu', () async {
      methodChannelCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        methodChannelCalls.add(call);
        switch (call.method) {
          case 'getBccuState':
            return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': '', 'stableIdentity': ''};
          case 'getBondedDevices':
            return [
              {'name': 'KTM 250 Duke', 'address': '00:1B:DC:11:33:31', 'type': 1, 'bondState': 12},
            ];
          default:
            return true;
        }
      });

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });

      final state = AppStateProvider(enableNativeGps: false);
      state.setPermissionsGrantedForTesting(true);
      await state.refreshBondedDevices();
      await state.bikesLoadedForTesting;

      expect(state.isBikesLoaded, isTrue);
      expect(state.activeBike.id, equals('unregistered'));

      state.checkAutoConnectForTesting();
      expect(methodChannelCalls.where((c) => c.method == 'connectBccu'), isEmpty);

      state.dispose();
    });

    test('13. Failed Native setActiveBike sync prevents auto-connect with stale state', () async {
      methodChannelCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        methodChannelCalls.add(call);
        switch (call.method) {
          case 'getBccuState':
            return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': '', 'stableIdentity': ''};
          case 'getBondedDevices':
            return [
              {'name': 'KTM 250 Duke', 'address': '00:1B:DC:11:33:31', 'type': 1, 'bondState': 12},
            ];
          case 'setActiveBike':
            throw PlatformException(code: 'SYNC_FAILED', message: 'Native bridge down');
          default:
            return true;
        }
      });

      final persistedBike = BikeProfile(
        id: 'bike-sync-fail',
        model: 'KTM 250 Duke',
        year: '2026',
        nickname: 'Duke',
        odometer: 500,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 250 Duke',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([persistedBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-sync-fail',
      });

      final state = AppStateProvider(enableNativeGps: false);
      state.setPermissionsGrantedForTesting(true);
      await state.refreshBondedDevices();
      await state.bikesLoadedForTesting;

      expect(state.navigationService.lastBikeSyncSucceeded, isFalse);
      state.checkAutoConnectForTesting();

      // Auto-connect must NOT proceed when Native sync failed
      expect(methodChannelCalls.where((c) => c.method == 'connectBccu'), isEmpty);

      state.dispose();
    });
  });
}
