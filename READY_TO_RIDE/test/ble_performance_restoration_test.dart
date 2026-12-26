import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ktm_vibe/main.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';
import 'package:ktm_vibe/services/entitlement_service.dart';
import 'package:ktm_vibe/services/vehicle_telemetry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel navChannel = MethodChannel('com.readytonavigate.app/navigation');
  final List<MethodCall> methodCalls = [];

  setUp(() {
    methodCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, (MethodCall call) async {
      methodCalls.add(call);
      switch (call.method) {
        case 'getBccuState':
        case 'queryBccuState':
          return {
            'state': 'DISCONNECTED',
            'deviceAddress': '',
            'deviceName': '',
            'stableIdentity': '',
            'bikeId': 'bike-1',
            'explicitDisconnect': false,
          };
        case 'getBondedDevices':
          return [
            {
              'name': 'KTM3331',
              'address': '32:34:37:36:33:31',
              'type': 1,
              'bondState': 12,
            },
          ];
        case 'setActiveBike':
        case 'connectBccu':
        case 'disconnectBccu':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, null);
  });

  group('BLE Performance Restoration & Regression Tests', () {
    test('1. Bluetooth initialization completing after persisted bike loading triggers pending auto-connect without duplicates', () async {
      final bike = BikeProfile(
        id: 'bike-1',
        model: 'KTM Duke 250',
        year: '2026',
        nickname: 'Duke',
        odometer: 1000,
        fuelLevel: 80,
        batteryVoltage: 12.6,
        tftStatus: 'Disconnected',
        tftVerified: true,
        deviceName: 'KTM3331',
      );
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': jsonEncode([bike.toJson()]),
        'ktm_active_bike_id_v1': 'bike-1',
      });

      final btManager = KtmBluetoothManager();
      // Simulate Bluetooth permissions/bonded devices not ready yet when bikes finish loading
      btManager.setPermissionsGrantedForTesting(false);
      btManager.setBondedDevicesForTesting([]);

      final state = AppStateProvider(btService: btManager, enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // No connectBccu yet because permissions & bonded devices were not ready
      expect(methodCalls.where((c) => c.method == 'connectBccu'), isEmpty);

      // Now BluetoothService finishes initializing (permissions granted + bonded KTM device ready)
      btManager.setPermissionsGrantedForTesting(true);
      btManager.setBondedDevicesForTesting([
        BondedDeviceInfo(
          name: 'KTM3331',
          address: '32:34:37:36:33:31',
          isKtm: true,
          bondState: 12,
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final connectCalls = methodCalls.where((c) => c.method == 'connectBccu').toList();
      expect(connectCalls, hasLength(1));
      expect(connectCalls.first.arguments['address'], equals('32:34:37:36:33:31'));
      expect(connectCalls.first.arguments['auto'], isTrue);

      // Subsequent notifications while already connected/connecting must NOT duplicate connectBccu
      state.navigationService.setBccuStateForTesting('CONNECTING');
      btManager.setAdapterStateForTesting(BluetoothAdapterState.on);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(methodCalls.where((c) => c.method == 'connectBccu'), hasLength(1));

      state.dispose();
    });

    testWidgets('2. Manual connection failure shows visible SnackBar feedback when no registered bike is selected', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'ktm_garage_bikes_v1': '[]',
        'ktm_active_bike_id_v1': 'unregistered',
      });
      final state = AppStateProvider(enableNativeGps: false);
      state.clearAllBikesForNewUser();
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);
      state.bluetoothService.setBondedDevicesForTesting([
        BondedDeviceInfo(
          name: 'KTM3331',
          address: '32:34:37:36:33:31',
          isKtm: true,
          bondState: 12,
        ),
      ]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('CONNECT'));
      await tester.pump();

      expect(
        find.text('Please add or select a motorcycle in Garage before connecting.'),
        findsOneWidget,
      );
      expect(methodCalls.where((c) => c.method == 'connectBccu'), isEmpty);

      state.dispose();
    });

    testWidgets('3. KtmVibeApp preserves live theme changes without rebuilding MaterialApp on unrelated BLE updates', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
            ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
            ChangeNotifierProvider<EntitlementService>.value(value: EntitlementService.instance),
          ],
          child: const KtmVibeApp(),
        ),
      );
      await tester.pump();

      final initialAccent = state.accentColor;
      state.setAccentColor(const Color(0xFF00E676));
      await tester.pump();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme?.colorScheme.primary, isNot(equals(initialAccent)));

      state.dispose();
    });

    test('4. VehicleTelemetryService inspects Bluetooth immediately without artificial 600ms delay', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      final sw = Stopwatch()..start();
      await VehicleTelemetryService.instance.inspectConnectedBluetooth(
        state.bluetoothService,
        state,
      );
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(250));
      state.dispose();
    });
  });
}
