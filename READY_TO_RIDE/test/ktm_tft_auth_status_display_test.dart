import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';

void main() {
  group('READY TO NAVIGATE – KTM TFT Authentication Status Display Tests', () {
    testWidgets('1. AUTHENTICATED: Shows green "TFT Connected" only when isBccuAuthenticated is true; generic BLE alone does not show "TFT Connected"', (WidgetTester tester) async {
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

      // Initial state: Disconnected
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('TFT Connected'), findsNothing);

      // Scenario A: Generic BLE connected, but BCCU is still DISCONNECTED (not authenticated)
      state.bluetoothService.setConnectedForTesting(true);
      state.navigationService.setBccuStateForTesting('DISCONNECTED');
      await tester.pump(const Duration(milliseconds: 300));

      // Must NOT show TFT Connected because BCCU is not authenticated!
      expect(find.text('TFT Connected'), findsNothing);
      expect(find.text('Disconnected'), findsOneWidget);

      // Scenario B: Genuine BCCU Authentication succeeds (AUTHENTICATED)
      state.navigationService.setBccuStateForTesting('AUTHENTICATED');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('TFT Connected'), findsOneWidget);
      expect(find.text('Disconnected'), findsNothing);

      final textWidget = tester.widget<Text>(find.text('TFT Connected'));
      expect(textWidget.style?.color, equals(const Color(0xFF00E676))); // Green (KtmTheme.success)

      // Scenario C: Genuine BCCU state is CONNECTED (equivalent to authenticated)
      state.navigationService.setBccuStateForTesting('CONNECTED');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('TFT Connected'), findsOneWidget);

      state.dispose();
    });

    testWidgets('2. REGISTRATION_PENDING: Shows amber "Registration Required" and explicit rider guidance banner', (WidgetTester tester) async {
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

      // Transition to REGISTRATION_PENDING (cluster sent CMD_HELLO waiting for rider confirmation)
      state.bluetoothService.setConnectedForTesting(true);
      state.navigationService.setBccuStateForTesting('REGISTRATION_PENDING');
      await tester.pump(const Duration(milliseconds: 300));

      // Verify status pill displays Registration Required in amber
      expect(find.text('Registration Required'), findsWidgets);
      final pillText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('dashboard_connection_status_pill')),
          matching: find.text('Registration Required'),
        ),
      );
      expect(pillText.style?.color, equals(const Color(0xFFFFB300))); // Amber

      // Verify explicit guidance banner is rendered
      expect(find.byKey(const Key('tft_registration_guidance_banner')), findsOneWidget);
      expect(
        find.text('Open TFT Settings → Bluetooth and confirm using the RIGHT handlebar button.'),
        findsOneWidget,
      );

      // Verify tapping the guidance banner navigates to BluetoothScreen
      await tester.tap(find.byKey(const Key('tft_registration_guidance_banner')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BluetoothScreen), findsOneWidget);

      state.dispose();
    });

    testWidgets('3. CONNECTING & RECONNECTING: Shows appropriate connecting status in orange/amber', (WidgetTester tester) async {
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

      // Scenario A: CONNECTING
      state.navigationService.setBccuStateForTesting('CONNECTING');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Connecting'), findsOneWidget);
      final connectingText = tester.widget<Text>(find.text('Connecting'));
      expect(connectingText.style?.color, equals(const Color(0xFFFF6600))); // KtmTheme.orange

      // Scenario B: RECONNECTING
      state.navigationService.setBccuStateForTesting('RECONNECTING');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Reconnecting'), findsOneWidget);
      final reconnectingText = tester.widget<Text>(find.text('Reconnecting'));
      expect(reconnectingText.style?.color, equals(const Color(0xFFFFB300))); // Amber

      state.dispose();
    });

    testWidgets('4. DISCONNECTED: Shows grey "Disconnected"', (WidgetTester tester) async {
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

      state.navigationService.setBccuStateForTesting('DISCONNECTED');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Disconnected'), findsOneWidget);
      final disconnectedText = tester.widget<Text>(find.text('Disconnected'));
      expect(disconnectedText.style?.color, equals(const Color(0xFF8E95A5))); // Grey

      // Guidance banner must NOT be visible when disconnected
      expect(find.byKey(const Key('tft_registration_guidance_banner')), findsNothing);

      state.dispose();
    });
  });
}
