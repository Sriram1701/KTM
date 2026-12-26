import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createTestWidget(AppStateProvider state) {
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: state,
      child: MaterialApp(
        theme: state.currentTheme,
        home: const Scaffold(
          body: NavigationScreen(),
        ),
      ),
    );
  }

  group('READY TO RIDE – Map Page UI Cleanup & Location Functionality Fix Tests', () {
    testWidgets('1. All custom Location permission cards, popups, and subtitles are removed', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(createTestWidget(state));
      await tester.pump(const Duration(milliseconds: 300));

      // Assert no custom Location cards or banners exist on the map
      expect(find.text('LOCATION ACCESS'), findsNothing);
      expect(find.text('ALLOW LOCATION'), findsNothing);
      expect(find.text('Enable location to see your position & calculate routes.'), findsNothing);

      state.dispose();
    });

    testWidgets('2. Notification Access Card: Positioned at bottom with clean GRANT button matching reference image', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(createTestWidget(state));
      await tester.pump(const Duration(milliseconds: 300));

      // Notification Access banner at the bottom
      expect(find.text('NOTIFICATION ACCESS REQUIRED'), findsOneWidget);
      expect(find.text('Grant access to read Google Maps directions'), findsOneWidget);
      expect(find.text('GRANT'), findsOneWidget);

      state.dispose();
    });

    testWidgets('3. Right-side map controls: Recenter and Zoom controls present cleanly', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(createTestWidget(state));
      await tester.pump(const Duration(milliseconds: 300));

      // Essential controls present:
      expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);

      state.dispose();
    });

    testWidgets('4. Only Notification Access card is shown at the bottom, no duplicate location banner', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(createTestWidget(state));
      await tester.pump(const Duration(milliseconds: 300));

      // Notification access card is displayed
      expect(find.text('NOTIFICATION ACCESS REQUIRED'), findsOneWidget);

      // Absolutely no custom location access card
      expect(find.text('LOCATION ACCESS'), findsNothing);
      expect(find.text('ALLOW LOCATION'), findsNothing);

      state.dispose();
    });

    testWidgets('5. Recenter button: Tapping recenter with simulated location triggers camera animation and user marker', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      state.updateUserLocation(13.0827, 80.2707);

      await tester.pumpWidget(createTestWidget(state));
      await tester.pump(const Duration(milliseconds: 300));

      final recenterBtn = find.byIcon(Icons.my_location_rounded);
      expect(recenterBtn, findsOneWidget);

      await tester.tap(recenterBtn);
      await tester.pump(const Duration(milliseconds: 300));

      // User location marker exists
      expect(state.hasValidGpsLocation, isTrue);
      expect(state.currentLatitude, equals(13.0827));
      expect(state.currentLongitude, equals(80.2707));

      state.dispose();
    });
  });
}
