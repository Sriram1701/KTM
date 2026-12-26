import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE: Profile & Account Redesign Tests', () {
    testWidgets('1. Profile Header renders app logo, rider name, edit profile, and NO technical rider ID', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      await state.setRiderName('Sriram');
      await state.setRiderPhone('+91 9876543210');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const AccountSettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Header checks
      expect(find.text('PROFILE & ACCOUNT'), findsOneWidget);
      expect(find.text('SRIRAM'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);

      // Verify removed technical items are NOT present
      expect(find.textContaining('Rider ID:'), findsNothing);
      expect(find.textContaining('READY-RACE-2026'), findsNothing);
      expect(find.text('TFT DASHBOARD PROTOCOL NOTE'), findsNothing);
      expect(find.text('Storage Policy'), findsNothing);
      expect(find.text('RESET APP CONFIGURATION'), findsNothing);

      // Rider info checks: Rider Name present, Phone Number removed from UI
      expect(find.text('RIDER INFORMATION'), findsOneWidget);
      expect(find.text('Rider Name'), findsOneWidget);
      expect(find.text('Sriram'), findsOneWidget);
      expect(find.text('Phone Number'), findsNothing);
      expect(find.text('+91 9876543210'), findsNothing);
      // Underlying AppStateProvider riderPhone remains preserved
      expect(state.riderPhone, '+91 9876543210');

      // Verify Edit Profile dialog omits phone field and saves rider name cleanly
      await tester.tap(find.text('Edit Profile'));
      await tester.pumpAndSettle();
      expect(find.text('PHONE NUMBER (OPTIONAL)'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Arjun KTM');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(state.riderName, 'Arjun KTM');
      expect(state.riderPhone, '+91 9876543210');

      state.dispose();
    });

    testWidgets('2. MY GARAGE section displays all saved motorcycles, active indicator, and actions', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const AccountSettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Garage section header
      expect(find.text('MY GARAGE'), findsOneWidget);
      expect(find.text('ADD MOTORCYCLE'), findsOneWidget);

      // Active bike indicator
      expect(find.text('ACTIVE BIKE'), findsOneWidget);

      // First bike from default state is Duke 160
      expect(find.text(state.bikes.first.model), findsOneWidget);

      // Buttons for editing and deleting
      expect(find.text('Edit'), findsWidgets);

      state.dispose();
    });

    testWidgets('3. Can select another motorcycle as active', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const AccountSettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final initialActive = state.activeBike.id;
      final secondBike = state.bikes[1];

      // Find 'SELECT' button and tap
      final selectButtons = find.text('SELECT');
      expect(selectButtons, findsWidgets);

      await tester.tap(selectButtons.first);
      await tester.pump(const Duration(milliseconds: 300));

      // Active bike should have changed
      expect(state.activeBike.id, secondBike.id);
      expect(state.activeBike.id != initialActive, isTrue);

      state.dispose();
    });

    testWidgets('4. Deleting bike shows confirmation dialog', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const AccountSettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsWidgets);

      // Tap first delete icon
      await tester.tap(deleteButtons.first);
      await tester.pump(const Duration(milliseconds: 300));

      // Confirmation dialog should be visible
      expect(find.text('Remove Bike?'), findsOneWidget);
      expect(find.text('REMOVE'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);

      // Cancel dismissal
      await tester.tap(find.text('CANCEL'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Remove Bike?'), findsNothing);

      state.dispose();
    });
  });
}
