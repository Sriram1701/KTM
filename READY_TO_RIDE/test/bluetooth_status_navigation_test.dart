import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';

void main() {
  group('READY TO NAVIGATE – Bluetooth Status Navigation & Indicator Tests', () {
    testWidgets('1. Disconnected state: displays grey Disconnected and clicking opens BluetoothScreen', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Initial State: Disconnected
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('Connected'), findsNothing);

      // Verify the grey indicator styling
      final textWidget = tester.widget<Text>(find.text('Disconnected'));
      expect(textWidget.style?.color, equals(const Color(0xFF8E95A5)));

      // 2. Click the status indicator
      await tester.tap(find.text('Disconnected'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 3. BluetoothScreen should open
      expect(find.byType(BluetoothScreen), findsOneWidget);

      // 4. Pop back to dashboard
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(BluetoothScreen), findsNothing);
      expect(find.text('Disconnected'), findsOneWidget);

      state.dispose();
    });

    testWidgets('2. Connected state: dynamically updates to green TFT Connected and clicking opens BluetoothScreen without disconnecting', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Start disconnected
      expect(find.text('Disconnected'), findsOneWidget);

      // Transition to CONNECTED
      state.bluetoothService.setConnectedForTesting(true);
      state.navigationService.setBccuStateForTesting('CONNECTED');
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Indicator updates dynamically to green TFT Connected
      expect(find.text('TFT Connected'), findsOneWidget);
      expect(find.text('Disconnected'), findsNothing);

      final connectedText = tester.widget<Text>(find.text('TFT Connected'));
      expect(connectedText.style?.color, equals(const Color(0xFF00E676))); // KtmTheme.success

      // 2. Click the TFT Connected status indicator
      await tester.tap(find.text('TFT Connected'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 3. BluetoothScreen opens
      expect(find.byType(BluetoothScreen), findsOneWidget);

      // 4. Must NOT disconnect BLE when clicking status indicator
      expect(state.isBluetoothConnected, isTrue);

      // 5. Pop back to dashboard
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(BluetoothScreen), findsNothing);
      expect(find.text('TFT Connected'), findsOneWidget);

      // 6. Genuine Disconnect event
      state.bluetoothService.setConnectedForTesting(false);
      state.navigationService.setBccuStateForTesting('DISCONNECTED');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('TFT Connected'), findsNothing);

      state.dispose();
    });
  });
}
