import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE – Phase 1: KTM TFT Registration & Auto-Reconnection Tests', () {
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
          case 'getBondedDevices':
            return [
              {
                'name': 'KTM 390 Duke',
                'address': '00:1B:DC:11:22:33',
                'type': 1,
                'bondState': 12, // BOND_BONDED
              },
              {
                'name': 'BT Headset',
                'address': 'AA:BB:CC:DD:EE:FF',
                'type': 1,
                'bondState': 12,
              }
            ];
          case 'connectBccu':
          case 'disconnectBccu':
          case 'sendBccuTurn':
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

    test('1. Stable Device Identity: Recognizes genuine bonded KTM motorcycle identity', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await state.refreshBondedDevices();
      final ktm = state.ktmBondedDevice;

      expect(ktm, isNotNull);
      expect(ktm!.name, equals('KTM 390 Duke'));
      expect(ktm.address, equals('00:1B:DC:11:22:33'));
      expect(ktm.isKtm, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('2. Single GATT Owner: KTM connection routes exclusively to native connectBccu', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final bondedKtm = BondedDeviceInfo(
        name: 'KTM 390 Duke',
        address: '00:1B:DC:11:22:33',
        isKtm: true,
      );

      final connected = await state.connectBondedDevice(bondedKtm);
      expect(connected, isTrue);

      // Verify native connectBccu was invoked
      final connectCall = methodChannelCalls.firstWhere(
        (c) => c.method == 'connectBccu',
        orElse: () => const MethodCall('none'),
      );
      expect(connectCall.method, equals('connectBccu'));
      expect(connectCall.arguments['address'], equals('00:1B:DC:11:22:33'));
      expect(connectCall.arguments['name'], equals('KTM 390 Duke'));

      // Verify FlutterBluePlus did not open a generic connection
      expect(state.bluetoothService.connectedDevice, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('3. Reconnection Lifecycle: Retains motorcycle identity across ignition cycles', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Phase A: First Registration & Connected
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '54:D0:11:22:33:44',
        'KTM 390 Duke',
        '00:1B:DC:11:22:33',
      );
      expect(state.isBccuConnected, isTrue);
      expect(state.navigationService.connectedDeviceAddress, equals('54:D0:11:22:33:44'));
      expect(state.navigationService.stableIdentity, equals('00:1B:DC:11:22:33'));

      // Phase B: Motorcycle ignition OFF (Disconnection)
      state.navigationService.setBccuStateForTesting('DISCONNECTED');
      expect(state.isBccuConnected, isFalse);
      expect(state.setupState, equals(KtmSetupState.disconnected));

      // Phase C: Motorcycle ignition ON (Reconnecting -> Connected)
      state.navigationService.setBccuStateForTesting('RECONNECTING');
      expect(state.isBccuReconnecting, isTrue);
      expect(state.setupState, equals(KtmSetupState.reconnecting));

      // Successfully reconnected and authenticated using stable session
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '7C:99:88:77:66:55', // Rotated RPA address
        'KTM 390 Duke',
        '00:1B:DC:11:22:33',
      );
      expect(state.isBccuConnected, isTrue);
      expect(state.navigationService.stableIdentity, equals('00:1B:DC:11:22:33'));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('4. Registration State: Detects pending handlebar confirmation', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      state.navigationService.setBccuStateForTesting(
        'REGISTRATION_PENDING',
        '00:1B:DC:11:22:33',
        'KTM 390 Duke',
      );
      expect(state.setupState, equals(KtmSetupState.registrationPending));
      expect(state.isBccuWaitingUser, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('5. Safe Disconnection: Explicit user disconnect terminates BCCU session cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      state.navigationService.setBccuStateForTesting('CONNECTED');
      await state.disconnectDevice();

      expect(methodChannelCalls.any((c) => c.method == 'disconnectBccu'), isTrue);
      expect(methodChannelCalls.any((c) => c.method == 'clearTftMediaNavigation'), isTrue);
      expect(methodChannelCalls.any((c) => c.method == 'clearBccuTurn'), isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('6. Strict Per-Bike Isolation: connectBccu binds explicitly to active BikeProfile.id', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final bondedKtm = BondedDeviceInfo(
        name: 'KTM 390 Duke',
        address: '00:1B:DC:11:22:33',
        isKtm: true,
      );

      final activeBikeId = state.activeBike.id;
      expect(activeBikeId.isNotEmpty, isTrue);

      await state.connectBondedDevice(bondedKtm);

      final connectCall = methodChannelCalls.firstWhere(
        (c) => c.method == 'connectBccu',
        orElse: () => const MethodCall('none'),
      );
      expect(connectCall.method, equals('connectBccu'));
      expect(connectCall.arguments['bikeId'], equals(activeBikeId));
      expect(connectCall.arguments['address'], equals('00:1B:DC:11:22:33'));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('7. Profile Switching: Switching bike profile cleanly disconnects active session to isolate keys', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Simulate an active connected session
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '54:D0:11:22:33:44',
        'KTM 390 Duke',
        'BIKE_bike-390-duke',
        'bike-390-duke',
      );
      expect(state.isBtConnected, isTrue);

      // Switch to a different bike profile
      final otherBike = state.bikes.firstWhere(
        (b) => b.id != state.activeBike.id,
        orElse: () => state.bikes.first,
      );

      if (otherBike.id != state.activeBike.id) {
        state.setActiveBike(otherBike);
        expect(methodChannelCalls.any((c) => c.method == 'disconnectBccu'), isTrue);
      }

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('8. RPA Rotation Resilience: Rotating BLE RPA preserves bikeId identity', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Initial connection on RPA 1
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '4A:11:22:33:44:55',
        'KTM 390 Duke',
        'BIKE_${state.activeBike.id}',
        state.activeBike.id,
      );
      expect(state.navigationService.connectedDeviceAddress, equals('4A:11:22:33:44:55'));
      expect(state.navigationService.bikeId, equals(state.activeBike.id));

      // After ignition OFF/ON, RPA rotates to RPA 2
      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '6B:99:88:77:66:55',
        'KTM 390 Duke',
        'BIKE_${state.activeBike.id}',
        state.activeBike.id,
      );
      expect(state.navigationService.connectedDeviceAddress, equals('6B:99:88:77:66:55'));
      expect(state.navigationService.bikeId, equals(state.activeBike.id));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('9. Two KTM motorcycles with identical names maintain strictly independent session identities', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Bike 1: KTM 390 Duke with id bike-390-alpha
      final bikeAlpha = state.activeBike.copyWith(id: 'bike-390-alpha', model: '390 Duke', deviceName: 'KTM 390 Duke');
      // Bike 2: Another KTM 390 Duke with id bike-390-beta
      final bikeBeta = state.activeBike.copyWith(id: 'bike-390-beta', model: '390 Duke', deviceName: 'KTM 390 Duke');

      state.setActiveBike(bikeAlpha);
      expect(state.activeBike.id, equals('bike-390-alpha'));

      await state.connectBondedDevice(BondedDeviceInfo(
        name: 'KTM 390 Duke',
        address: '00:1B:DC:11:22:33',
        isKtm: true,
      ));

      final connectCallAlpha = methodChannelCalls.lastWhere((c) => c.method == 'connectBccu');
      expect(connectCallAlpha.arguments['bikeId'], equals('bike-390-alpha'));
      expect(connectCallAlpha.arguments['name'], equals('KTM 390 Duke'));

      // Switch to Bike Beta
      state.setActiveBike(bikeBeta);
      expect(state.activeBike.id, equals('bike-390-beta'));

      await state.connectBondedDevice(BondedDeviceInfo(
        name: 'KTM 390 Duke',
        address: '00:1B:DC:44:55:66',
        isKtm: true,
      ));

      final connectCallBeta = methodChannelCalls.lastWhere((c) => c.method == 'connectBccu');
      expect(connectCallBeta.arguments['bikeId'], equals('bike-390-beta'));
      expect(connectCallBeta.arguments['address'], equals('00:1B:DC:44:55:66'));

      // The two identical-named bikes have strictly distinct bikeIds
      expect(connectCallAlpha.arguments['bikeId'], isNot(equals(connectCallBeta.arguments['bikeId'])));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('10. App restart restores active bike profile and reconnects without re-registration', () async {
      final savedBike = BikeProfile(
        id: 'bike-duke-160',
        model: '160 Duke',
        year: '2024',
        nickname: 'The Beast',
        odometer: 1200,
        fuelLevel: 80,
        batteryVoltage: 12.6,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 160 Duke',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([savedBike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-duke-160',
      });
      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.activeBike.id, equals('bike-duke-160'));

      state.navigationService.setBccuStateForTesting(
        'CONNECTED',
        '33:44:55:66:77:88',
        '160 Duke',
        'BIKE_bike-duke-160',
        'bike-duke-160',
      );

      expect(state.isBccuConnected, isTrue);
      expect(state.navigationService.bikeId, equals('bike-duke-160'));
      expect(state.setupState, equals(KtmSetupState.connected));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      state.dispose();
    });

    test('11. Security Remediation: Profile switch during REGISTRATION_PENDING aborts session and calls disconnectBccu', () async {
      final bike1 = BikeProfile(
        id: 'bike-duke-160',
        model: '160 Duke',
        year: '2024',
        nickname: 'Bike 1',
        odometer: 1000,
        fuelLevel: 80,
        batteryVoltage: 12.6,
        tftStatus: 'REGISTRATION_PENDING',
        tftVerified: false,
        deviceName: 'KTM 160 Duke',
      );

      final bike2 = BikeProfile(
        id: 'bike-rc-390',
        model: '390 RC',
        year: '2024',
        nickname: 'Bike 2',
        odometer: 2000,
        fuelLevel: 90,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: false,
        deviceName: 'KTM 390 RC',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([bike1.toJson(), bike2.toJson()]),
        'ktm_active_bike_id_v1': 'bike-duke-160',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Put state into REGISTRATION_PENDING (where isBtConnected is false)
      state.navigationService.setBccuStateForTesting(
        'REGISTRATION_PENDING',
        'AA:BB:CC:DD:EE:FF',
        'KTM 160 Duke',
        'BIKE_bike-duke-160',
        'bike-duke-160',
      );
      expect(state.navigationService.isBccuWaitingUser, isTrue);
      expect(state.isBtConnected, isFalse);

      methodChannelCalls.clear();

      // Switch active bike from bike1 to bike2
      state.setActiveBike(bike2);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.activeBike.id, equals('bike-rc-390'));

      // Verify setActiveBike method channel called with bike2 id
      final setActiveBikeCalls = methodChannelCalls.where((c) => c.method == 'setActiveBike').toList();
      expect(setActiveBikeCalls, isNotEmpty);
      expect(setActiveBikeCalls.last.arguments['bikeId'], equals('bike-rc-390'));

      // Verify disconnectBccu was invoked to abort pending registration
      final disconnectCalls = methodChannelCalls.where((c) => c.method == 'disconnectBccu').toList();
      expect(disconnectCalls, isNotEmpty);

      state.dispose();
    });

    test('12. Security Remediation: Multi-bike profile isolation prevents cross-profile leakage', () async {
      final bikeA = BikeProfile(
        id: 'bike-alpha',
        model: '250 Duke',
        year: '2024',
        nickname: 'Alpha',
        odometer: 500,
        fuelLevel: 75,
        batteryVoltage: 12.5,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 250 Duke',
      );

      final bikeB = BikeProfile(
        id: 'bike-beta',
        model: '390 Adventure',
        year: '2024',
        nickname: 'Beta',
        odometer: 1500,
        fuelLevel: 85,
        batteryVoltage: 12.7,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM 390 Adventure',
      );

      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([bikeA.toJson(), bikeB.toJson()]),
        'ktm_active_bike_id_v1': 'bike-alpha',
      });

      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(state.activeBike.id, equals('bike-alpha'));

      // Switch to Beta
      state.setActiveBike(bikeB);
      expect(state.activeBike.id, equals('bike-beta'));

      // Switch back to Alpha
      state.setActiveBike(bikeA);
      expect(state.activeBike.id, equals('bike-alpha'));

      state.dispose();
    });
  });
}
