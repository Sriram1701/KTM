import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/theme/ktm_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('READY TO NAVIGATE: Appearance & Theme Display Tests', () {
    testWidgets('1. Live Preview displays theme name instead of HEX code and updates on preset selection', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            theme: appState.currentTheme,
            home: const AppearanceSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initial theme is KTM Orange
      expect(find.text('LIVE PREVIEW'), findsOneWidget);
      expect(find.text('KTM Orange'), findsWidgets); // Found in Live Preview badge and preset chip
      expect(find.text('#FF6600'), findsNothing);

      // Select 'Forest Green'
      await tester.tap(find.widgetWithText(InkWell, 'Forest Green'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify Live Preview now displays 'Forest Green'
      expect(find.text('Forest Green'), findsWidgets);
      expect(find.text('#00C853'), findsNothing);

      // Verify SnackBar text uses human-readable name, not HEX code
      expect(find.text('Theme accent set to Forest Green'), findsOneWidget);
      expect(find.textContaining('#'), findsNothing);

      // Wait for first snackbar to dismiss
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // Select 'Racing Red'
      await tester.tap(find.widgetWithText(InkWell, 'Racing Red'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify Live Preview now displays 'Racing Red'
      expect(find.text('Racing Red'), findsWidgets);
      expect(find.text('#FF1E27'), findsNothing);
      expect(find.text('Theme accent set to Racing Red'), findsOneWidget);
      expect(find.textContaining('#'), findsNothing);

      // Verify no other hex codes exist in the widget tree
      expect(find.textContaining('#00A2FF'), findsNothing);
      expect(find.textContaining('#9D00FF'), findsNothing);
      expect(find.textContaining('#FFE600'), findsNothing);

      appState.dispose();
    });

    test('2. Theme selection persists across app state reload', () async {
      SharedPreferences.setMockInitialValues({});
      final state1 = AppStateProvider(enableNativeGps: false);

      // Set accent to Forest Green
      await state1.setAccentColor(KtmTheme.presets['Forest Green']!);
      expect(state1.accentColor, equals(const Color(0xFF00C853)));
      expect(KtmTheme.getThemeNameForColor(state1.accentColor), equals('Forest Green'));

      // Simulate app restart by loading new provider with same SharedPreferences
      final state2 = AppStateProvider(enableNativeGps: false);
      // Wait for async loadPreferences
      await Future.delayed(const Duration(milliseconds: 100));

      expect(state2.accentColor, equals(const Color(0xFF00C853)));
      expect(KtmTheme.getThemeNameForColor(state2.accentColor), equals('Forest Green'));

      state1.dispose();
      state2.dispose();
    });
  });
}
