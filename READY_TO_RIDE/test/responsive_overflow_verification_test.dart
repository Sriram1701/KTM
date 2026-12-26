// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => 1,
    );
  });

  Widget buildTestScreen(Widget child, {required Size size, double textScale = 1.0, AppStateProvider? state}) {
    final appState = state ?? AppStateProvider(enableNativeGps: false);
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: appState,
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: child,
          ),
        ),
      ),
    );
  }

  group('Responsive Layout Overflow Fix Verification', () {
    final testSizes = [
      const Size(320, 568), // Ultra small phone
      const Size(360, 740), // Standard Android compact
      const Size(390, 844), // Standard modern phone
      const Size(412, 915), // Large flagship phone
    ];

    for (final size in testSizes) {
      testWidgets('1. Bike & Connectivity (Settings Detail) at ${size.width}x${size.height} has NO overflow', (tester) async {
        await tester.binding.setSurfaceSize(size);
        final state = AppStateProvider(enableNativeGps: false);

        await tester.pumpWidget(buildTestScreen(
          const BikeConnectivityScreen(),
          size: size,
          textScale: 1.0,
          state: state,
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Must render cleanly without any Flutter exceptions or overflow
        expect(tester.takeException(), isNull);
        expect(find.byType(BikeConnectivityScreen), findsOneWidget);

        state.dispose();
      });

      testWidgets('2. DiagnosticsScreen at ${size.width}x${size.height} has NO overflow across tabs', (tester) async {
        await tester.binding.setSurfaceSize(size);
        final state = AppStateProvider(enableNativeGps: false);

        await tester.pumpWidget(buildTestScreen(
          const DiagnosticsScreen(),
          size: size,
          textScale: 1.0,
          state: state,
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(tester.takeException(), isNull);

        // Tap Logs & Reports tab if visible
        final logsTabFinder = find.text('Logs & Reports');
        if (logsTabFinder.evaluate().isNotEmpty) {
          await tester.tap(logsTabFinder.first, warnIfMissed: false);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
        }

        // Tap Remote Support tab if visible
        final remoteTabFinder = find.text('Remote Support');
        if (remoteTabFinder.evaluate().isNotEmpty) {
          await tester.tap(remoteTabFinder.first, warnIfMissed: false);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
        }

        state.dispose();
      });
    }

    testWidgets('3. Large Accessibility Font Scale (1.5x) on compact 360 width does NOT trigger overflow', (tester) async {
      const size = Size(360, 740);
      await tester.binding.setSurfaceSize(size);
      final state = AppStateProvider(enableNativeGps: false);

      // Test Bike & Connectivity with 1.5x text scaler
      await tester.pumpWidget(buildTestScreen(
        const BikeConnectivityScreen(),
        size: size,
        textScale: 1.5,
        state: state,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      // Test DiagnosticsScreen with 1.5x text scaler
      await tester.pumpWidget(buildTestScreen(
        const DiagnosticsScreen(),
        size: size,
        textScale: 1.5,
        state: state,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      final logsTabFinder = find.text('Logs & Reports');
      if (logsTabFinder.evaluate().isNotEmpty) {
        await tester.tap(logsTabFinder.first, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      }

      state.dispose();
    });
  });
}
