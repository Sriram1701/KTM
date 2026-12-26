import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> navigationChannelCalls = [];
  String mockBccuState = 'CONNECTED';
  bool mockExplicitDisconnect = false;
  String mockBikeId = 'bike-duke-390';

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall methodCall) async {
        navigationChannelCalls.add(methodCall);
        if (methodCall.method == 'getBccuState') {
          return {
            'state': mockBccuState,
            'deviceAddress': 'AA:BB:CC:DD:EE:02',
            'deviceName': 'KTM Duke 390',
            'bikeId': mockBikeId,
            'explicitDisconnect': mockExplicitDisconnect,
          };
        }
        if (methodCall.method == 'setActiveBike') {
          final args = methodCall.arguments as Map?;
          final id = args?['bikeId']?.toString();
          if (id != null && id.isNotEmpty) {
            mockBikeId = id;
          }
          return true;
        }
        if (methodCall.method == 'connectBccu') {
          final args = methodCall.arguments as Map?;
          final auto = args?['auto'] == true;
          if (!auto) {
            mockExplicitDisconnect = false;
            mockBccuState = 'CONNECTING';
          }
          return true;
        }
        if (methodCall.method == 'disconnectBccu') {
          mockExplicitDisconnect = true;
          mockBccuState = 'DISCONNECTED';
          return true;
        }
        if (methodCall.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        return true;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall methodCall) async => null,
    );
  });

  setUp(() {
    mockBccuState = 'CONNECTED';
    mockExplicitDisconnect = false;
    mockBikeId = 'bike-duke-390';
    navigationChannelCalls.clear();
    SharedPreferences.setMockInitialValues({});
  });

  Future<AppStateProvider> createAppStateWithBondedKtm() async {
    final bike1 = BikeProfile(
      id: 'bike-duke-390',
      model: 'KTM 390 Duke',
      year: '2024',
      nickname: 'Duke',
      odometer: 1200,
      fuelLevel: 90,
      batteryVoltage: 12.8,
      tftStatus: 'Disconnected',
      tftVerified: true,
      deviceName: 'KTM Duke 390',
    );
    SharedPreferences.setMockInitialValues({
      'ktm_garage_bikes_v1': jsonEncode([bike1.toJson()]),
      'ktm_active_bike_id_v1': 'bike-duke-390',
    });
    final appState = AppStateProvider(enableNativeGps: false);
    appState.bluetoothService.setBondedDevicesForTesting([
      BondedDeviceInfo(
        name: 'KTM Duke 390',
        address: 'AA:BB:CC:DD:EE:02',
        isKtm: true,
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return appState;
  }

  test('syncBccuOnResume preserves healthy CONNECTED BLE without disconnect or duplicate connect', () async {
    final appState = AppStateProvider();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    navigationChannelCalls.clear();
    await appState.syncBccuOnResume();

    expect(navigationChannelCalls.any((c) => c.method == 'getBccuState'), isTrue);
    expect(navigationChannelCalls.any((c) => c.method == 'disconnectBccu'), isFalse);
    expect(navigationChannelCalls.any((c) => c.method == 'connectBccu'), isFalse);
    expect(appState.navigationService.isBccuConnected, isTrue);

    appState.dispose();
  });

  test('STOP -> app background -> app resume keeps BLE disconnected', () async {
    mockBccuState = 'DISCONNECTED';
    mockExplicitDisconnect = true;
    final appState = await createAppStateWithBondedKtm();
    navigationChannelCalls.clear();

    await appState.syncBccuOnResume();

    expect(appState.navigationService.explicitDisconnect, isTrue);
    expect(navigationChannelCalls.any((c) => c.method == 'connectBccu'), isFalse);

    appState.dispose();
  });

  test('STOP -> app closed -> app reopened keeps BLE disconnected', () async {
    mockBccuState = 'DISCONNECTED';
    mockExplicitDisconnect = true;
    final appState = await createAppStateWithBondedKtm();

    expect(appState.navigationService.explicitDisconnect, isTrue);
    expect(navigationChannelCalls.any((c) => c.method == 'connectBccu'), isFalse);

    appState.dispose();
  });

  test('STOP -> automatic connection callback remains blocked', () async {
    mockBccuState = 'DISCONNECTED';
    mockExplicitDisconnect = true;
    final appState = await createAppStateWithBondedKtm();
    navigationChannelCalls.clear();

    appState.checkAutoConnectForTesting();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(navigationChannelCalls.any((c) => c.method == 'connectBccu'), isFalse);

    appState.dispose();
  });

  test('STOP -> manual Connect button clears STOP state with auto=false and initiates connection', () async {
    mockBccuState = 'DISCONNECTED';
    mockExplicitDisconnect = true;
    final appState = await createAppStateWithBondedKtm();
    navigationChannelCalls.clear();

    final ok = await appState.connectBondedDevice(
      BondedDeviceInfo(
        name: 'KTM Duke 390',
        address: 'AA:BB:CC:DD:EE:02',
        isKtm: true,
      ),
    );

    expect(ok, isTrue);
    final connectCall = navigationChannelCalls.firstWhere((c) => c.method == 'connectBccu');
    expect((connectCall.arguments as Map)['auto'], isFalse);
    expect(appState.navigationService.explicitDisconnect, isFalse);

    appState.dispose();
  });

  test('Temporary BLE disconnect without STOP allows automatic reconnect with auto=true', () async {
    mockBccuState = 'DISCONNECTED';
    mockExplicitDisconnect = false;
    final appState = await createAppStateWithBondedKtm();

    final connectCalls = navigationChannelCalls.where((c) => c.method == 'connectBccu').toList();
    expect(connectCalls, isNotEmpty);
    expect((connectCalls.first.arguments as Map)['auto'], isTrue);

    appState.dispose();
  });

  test('Switching registered bikes syncs new bikeId and disconnects previous session', () async {
    mockBccuState = 'CONNECTED';
    mockExplicitDisconnect = false;
    final appState = await createAppStateWithBondedKtm();

    final bike2 = BikeProfile(
      id: 'bike-adv-390',
      model: 'KTM 390 Adventure',
      year: '2024',
      nickname: 'Adv',
      odometer: 500,
      fuelLevel: 95,
      batteryVoltage: 12.9,
      tftStatus: 'Disconnected',
      tftVerified: true,
      deviceName: 'KTM Adv 390',
    );
    appState.addBike(bike2);
    navigationChannelCalls.clear();

    appState.setActiveBike(bike2);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(navigationChannelCalls.any((c) => c.method == 'setActiveBike' && (c.arguments as Map)['bikeId'] == 'bike-adv-390'), isTrue);
    expect(navigationChannelCalls.any((c) => c.method == 'disconnectBccu'), isTrue);

    appState.dispose();
  });
}
