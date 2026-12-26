import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE – Phase 7 Test 4: AppState Bluetooth Registration Guards', () {
    const MethodChannel navChannel = MethodChannel('com.readytonavigate.app/navigation');
    final List<MethodCall> methodChannelCalls = [];

    setUp(() {
      methodChannelCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, (MethodCall call) async {
        methodChannelCalls.add(call);
        switch (call.method) {
          case 'getBccuState':
          case 'queryBccuState':
            return {
              'state': 'DISCONNECTED',
              'deviceAddress': '',
              'deviceName': '',
              'stableIdentity': '',
            };
          case 'queryActiveNavigation':
            return null;
          case 'getBondedDevices':
            return [
              {
                'name': 'KTM 250 Duke',
                'address': '00:1B:DC:11:22:33',
                'type': 1,
                'bondState': 12, // BOND_BONDED
              },
            ];
          case 'connectBccu':
          case 'disconnectBccu':
          case 'clearTftMediaNavigation':
          case 'clearBccuTurn':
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

    test('1. No registered bike: startup auto-connect is blocked', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();

      // Ensure Bluetooth permissions are granted and bonded device exists
      state.setPermissionsGrantedForTesting(true);
      await state.refreshBondedDevices();
      expect(state.ktmBondedDevice, isNotNull);

      // Verify unregistered state
      expect(state.hasRegisteredBike, isFalse);
      expect(state.activeBike.id, equals('unregistered'));

      // Clear calls recorded during setup
      methodChannelCalls.clear();

      // Attempt auto-connect
      state.checkAutoConnectForTesting();

      // Verify connectBccu was NEVER called
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(connectCalls, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('2. No registered bike: manual BLE connection is blocked', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();

      expect(state.hasRegisteredBike, isFalse);
      expect(state.activeBike.id, equals('unregistered'));

      methodChannelCalls.clear();

      final bleDevice = BluetoothDevice(remoteId: const DeviceIdentifier('00:1B:DC:11:22:33'));
      final result = await state.connectDevice(bleDevice);

      // Must return false
      expect(result, isFalse);

      // Native connectBccu must never be called
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(connectCalls, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('3. No registered bike: bonded-device connection is blocked', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();

      expect(state.hasRegisteredBike, isFalse);
      expect(state.activeBike.id, equals('unregistered'));

      methodChannelCalls.clear();

      final bondedInfo = BondedDeviceInfo(
        name: 'KTM 250 Duke',
        address: '00:1B:DC:11:22:33',
        isKtm: true,
      );

      final result = await state.connectBondedDevice(bondedInfo);

      // Must return false
      expect(result, isFalse);

      // Native connectBccu must never be called
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(connectCalls, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('4. No registered bike: reconnectBike is blocked', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();

      expect(state.hasRegisteredBike, isFalse);
      expect(state.activeBike.id, equals('unregistered'));

      methodChannelCalls.clear();

      await state.reconnectBike();

      // Native connectBccu must never be called
      final connectCalls = methodChannelCalls.where((c) => c.method == 'connectBccu').toList();
      expect(connectCalls, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('5. Registered bike: existing connection behavior remains unchanged', () async {
      final validBike = BikeProfile(
        id: 'bike-1794732940301',
        model: 'KTM Duke 250 (Electronic Orange)',
        year: '2026',
        nickname: 'Urban Rebel',
        odometer: 1250,
        fuelLevel: 85,
        batteryVoltage: 12.8,
        tftStatus: 'Connected',
        tftVerified: true,
        deviceName: 'KTM3331',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([validBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-1794732940301',
      });

      final state = AppStateProvider(enableNativeGps: false);
      state.setActiveBike(validBike);

      expect(state.hasRegisteredBike, isTrue);
      expect(state.activeBike.id, equals('bike-1794732940301'));

      methodChannelCalls.clear();

      final bondedInfo = BondedDeviceInfo(
        name: 'KTM3331',
        address: '00:1B:DC:11:33:31',
        isKtm: true,
      );

      final result = await state.connectBondedDevice(bondedInfo);

      // Must succeed
      expect(result, isTrue);

      // Native connectBccu must be called with the valid registered bikeId
      final connectCall = methodChannelCalls.firstWhere(
        (c) => c.method == 'connectBccu',
        orElse: () => const MethodCall('none'),
      );
      expect(connectCall.method, equals('connectBccu'));
      expect(connectCall.arguments['address'], equals('00:1B:DC:11:33:31'));
      expect(connectCall.arguments['name'], equals('KTM3331'));
      expect(connectCall.arguments['bikeId'], equals('bike-1794732940301'));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('6. Disconnect remains functional regardless of registration state', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();

      methodChannelCalls.clear();

      // Disconnect must execute cleanly without being blocked
      await state.disconnectDevice();

      final disconnectCalls = methodChannelCalls.where((c) => c.method == 'disconnectBccu').toList();
      expect(disconnectCalls, hasLength(1));

      final clearMediaCalls = methodChannelCalls.where((c) => c.method == 'clearTftMediaNavigation').toList();
      expect(clearMediaCalls, hasLength(1));

      final clearTurnCalls = methodChannelCalls.where((c) => c.method == 'clearBccuTurn').toList();
      expect(clearTurnCalls, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('7. Existing active bike ID and saved session keys remain untouched', () async {
      final validBike = BikeProfile(
        id: 'bike-1794732940301',
        model: 'KTM Duke 250 (Electronic Orange)',
        year: '2026',
        nickname: 'Urban Rebel',
        odometer: 1250,
        fuelLevel: 85,
        batteryVoltage: 12.8,
        tftStatus: 'Connected',
        tftVerified: true,
        deviceName: 'KTM3331',
      );

      final initialPrefs = {
        'ktm_garage_bikes_v1': jsonEncode([validBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-1794732940301',
        'bike_session_keys_BIKE_bike-1794732940301': '["AABBCCDDEEFF00112233445566778899"]',
      };
      SharedPreferences.setMockInitialValues(initialPrefs);

      final state = AppStateProvider(enableNativeGps: false);
      state.setActiveBike(validBike);

      expect(state.activeBike.id, equals('bike-1794732940301'));
      expect(state.hasRegisteredBike, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ktm_active_bike_id_v1'), equals('bike-1794732940301'));
      expect(prefs.getString('bike_session_keys_BIKE_bike-1794732940301'), isNotNull);

      // Verify that no operations mutate or delete the session keys
      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();

      expect(prefs.getString('ktm_active_bike_id_v1'), equals('bike-1794732940301'));
      expect(prefs.getString('bike_session_keys_BIKE_bike-1794732940301'), isNotNull);
    });
  });
}
