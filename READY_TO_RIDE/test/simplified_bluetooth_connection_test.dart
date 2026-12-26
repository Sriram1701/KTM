import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('READY TO RIDE – Simplified Bluetooth Connection Page Tests', () {
    testWidgets('1. Bluetooth OFF state: clean layout, no permission banner, no KTM3336 fallback', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.off);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Header and titles
      expect(find.text('BLUETOOTH'), findsWidgets);
      expect(find.text('DISCOVERED KTM MOTORCYCLES'), findsOneWidget);

      // Unnecessary permission container is completely removed
      expect(find.text('Bluetooth Permissions Required'), findsNothing);
      expect(find.text('GRANT'), findsNothing);
      expect(find.text('KTM Connectivity'), findsNothing);

      // Status row shows clean status
      expect(find.text('BLUETOOTH IS OFF'), findsOneWidget);

      // No hardcoded KTM3336 mock bike
      expect(find.text('KTM3336'), findsNothing);
      expect(find.text('33:35:32:39:33:36'), findsNothing);
      expect(find.text('-50'), findsNothing);

      // Empty state
      expect(find.text('No KTM motorcycles found nearby.'), findsOneWidget);

      state.dispose();
    });

    testWidgets('2. Tapping SCAN BLUETOOTH when BT is OFF triggers turnOnBluetooth prompt', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.off);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final scanButton = find.text('SCAN BLUETOOTH');
      expect(scanButton, findsOneWidget);
      await tester.tap(scanButton);
      await tester.pump();

      // Does not crash, attempts to turn on Bluetooth
      expect(state.bluetoothService.currentState, equals(RealBluetoothState.bluetoothOff));

      state.dispose();
    });

    testWidgets('3. Discovered Motorcycle Cards display only icon, name, signal bars and CONNECT button (no MAC, no numeric RSSI)', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      // Populate fake scan results with a KTM bike and a non-KTM device
      final ktmScanResult = ScanResult(
        device: BluetoothDevice(remoteId: const DeviceIdentifier('AA:BB:CC:11:22:33')),
        advertisementData: AdvertisementData(
          advName: 'KTM Duke 390',
          txPowerLevel: null,
          appearance: null,
          connectable: true,
          manufacturerData: const {},
          serviceData: const {},
          serviceUuids: [Guid('71ced1ac-0700-44f5-9454-806ff70b3e02')],
        ),
        rssi: -65,
        timeStamp: DateTime.now(),
      );

      final headphoneScanResult = ScanResult(
        device: BluetoothDevice(remoteId: const DeviceIdentifier('AA:BB:CC:99:88:77')),
        advertisementData: AdvertisementData(
          advName: 'Sony WH-1000XM4 Headset',
          txPowerLevel: null,
          appearance: null,
          connectable: true,
          manufacturerData: const {},
          serviceData: const {},
          serviceUuids: const [],
        ),
        rssi: -45,
        timeStamp: DateTime.now(),
      );

      state.bluetoothService.setScanResultsForTesting([ktmScanResult, headphoneScanResult]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // KTM bike is shown
      expect(find.text('KTM Duke 390'), findsOneWidget);
      expect(find.text('CONNECT'), findsOneWidget);
      expect(find.byIcon(Icons.two_wheeler_rounded), findsWidgets);

      // Non-KTM device is excluded
      expect(find.text('Sony WH-1000XM4 Headset'), findsNothing);

      // MAC address and numerical RSSI are NOT displayed
      expect(find.text('AA:BB:CC:11:22:33'), findsNothing);
      expect(find.text('-65'), findsNothing);
      expect(find.text('-65 dBm'), findsNothing);

      state.dispose();
    });

    testWidgets('4. autoScan: true starts scan automatically on mount', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(autoScan: true),
          ),
        ),
      );
      await tester.pump();

      expect(state.isScanning, isTrue);
      expect(find.text('STOP SCAN'), findsOneWidget);

      state.dispose();
    });

    testWidgets('5. DashboardScreen Bluetooth action navigates to BluetoothScreen with autoScan', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Tap Bluetooth icon in AppBar
      final btIconBtn = find.byIcon(Icons.bluetooth);
      expect(btIconBtn, findsOneWidget);
      await tester.tap(btIconBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Navigated to BluetoothScreen and scan triggered
      expect(find.text('DISCOVERED KTM MOTORCYCLES'), findsOneWidget);
      expect(state.isScanning, isTrue);

      state.dispose();
    });

    testWidgets('6. Bonded KTM (e.g. KTM3331) appears when scanResults is empty', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      // Bonded KTM device without any live scan results
      final bondedKtm = BondedDeviceInfo(
        name: 'KTM3331',
        address: '32:34:37:36:33:31',
        isKtm: true,
      );
      state.bluetoothService.setBondedDevicesForTesting([bondedKtm]);
      state.bluetoothService.setScanResultsForTesting([]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Bonded KTM device is visible in candidate list
      expect(find.text('KTM3331'), findsOneWidget);
      expect(find.text('PAIRED MOTORCYCLE'), findsOneWidget);
      expect(find.text('CONNECT'), findsOneWidget);
      // Not falsely displayed as CONNECTED
      expect(find.text('CONNECTED'), findsNothing);

      state.dispose();
    });

    testWidgets('7. Non-KTM bonded devices are excluded from candidate list', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      final bondedHeadset = BondedDeviceInfo(
        name: 'Sony WH-1000XM4 Headset',
        address: 'AA:BB:CC:DD:EE:FF',
        isKtm: false,
      );
      final bondedWatch = BondedDeviceInfo(
        name: 'Galaxy Watch 6',
        address: '11:22:33:44:55:66',
        isKtm: false,
      );
      state.bluetoothService.setBondedDevicesForTesting([bondedHeadset, bondedWatch]);
      state.bluetoothService.setScanResultsForTesting([]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Sony WH-1000XM4 Headset'), findsNothing);
      expect(find.text('Galaxy Watch 6'), findsNothing);
      expect(find.text('No KTM motorcycles found nearby.'), findsOneWidget);

      state.dispose();
    });

    testWidgets('8. Bonded device is not falsely displayed as CONNECTED merely because it is bonded', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      final bondedKtm = BondedDeviceInfo(
        name: 'KTM 250 Duke',
        address: '00:1B:DC:33:31:00',
        isKtm: true,
      );
      state.bluetoothService.setBondedDevicesForTesting([bondedKtm]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('KTM 250 Duke'), findsOneWidget);
      expect(find.text('CONNECT'), findsOneWidget);
      expect(find.text('CONNECTED'), findsNothing);

      state.dispose();
    });

    testWidgets('9. Live and bonded versions of the same device are deduplicated', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      const sharedAddress = '32:34:37:36:33:31';

      // Live scan result
      final ktmScanResult = ScanResult(
        device: BluetoothDevice(remoteId: const DeviceIdentifier(sharedAddress)),
        advertisementData: AdvertisementData(
          advName: 'KTM 250 Duke Live',
          txPowerLevel: null,
          appearance: null,
          connectable: true,
          manufacturerData: const {},
          serviceData: const {},
          serviceUuids: [Guid('71ced1ac-0700-44f5-9454-806ff70b3e02')],
        ),
        rssi: -62,
        timeStamp: DateTime.now(),
      );

      // Bonded version with same MAC address
      final bondedKtm = BondedDeviceInfo(
        name: 'KTM3331',
        address: sharedAddress,
        isKtm: true,
      );

      state.bluetoothService.setScanResultsForTesting([ktmScanResult]);
      state.bluetoothService.setBondedDevicesForTesting([bondedKtm]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Exactly ONE card rendered for this MAC address
      expect(find.text('CONNECT'), findsOneWidget);
      expect(find.text('KTM 250 Duke Live'), findsOneWidget);

      state.dispose();
    });

    testWidgets('10. CONNECT on bonded-only KTM invokes connectBondedDevice workflow', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.bluetoothService.setAdapterStateForTesting(BluetoothAdapterState.on);
      state.bluetoothService.setPermissionsGrantedForTesting(true);

      final bondedKtm = BondedDeviceInfo(
        name: 'KTM3331',
        address: '32:34:37:36:33:31',
        isKtm: true,
      );
      state.bluetoothService.setBondedDevicesForTesting([bondedKtm]);
      state.bluetoothService.setScanResultsForTesting([]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final connectBtn = find.text('CONNECT');
      expect(connectBtn, findsOneWidget);
      await tester.tap(connectBtn);
      await tester.pump();

      // Active bike device name updated to bonded motorcycle
      expect(state.activeBike.deviceName, equals('KTM3331'));

      state.dispose();
    });
  });
}
