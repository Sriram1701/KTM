import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ktm_vibe/models/vehicle_telemetry_model.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';
import 'package:ktm_vibe/services/vehicle_telemetry_service.dart';
import 'package:ktm_vibe/screens/vehicle_telemetry_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestWidget({
    Size screenSize = const Size(390, 844),
    double textScale = 1.0,
    AppStateProvider? customState,
    KtmBluetoothManager? customBtManager,
  }) {
    final state = customState ?? AppStateProvider();
    final btManager = customBtManager ?? KtmBluetoothManager();

    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: screenSize,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
            ChangeNotifierProvider<KtmBluetoothManager>.value(value: btManager),
          ],
          child: const VehicleTelemetryScreen(),
        ),
      ),
    );
  }

  group('READY TO NAVIGATE – Change 8: Vehicle Telemetry Prototype Tests', () {
    setUp(() {
      VehicleTelemetryService.instance.toggleDemoMode(false);
      VehicleTelemetryService.instance.selectModel(KtmMotorcycleModel.duke390Gen3);
    });

    testWidgets('1. Screen renders title, safety disclaimer, and all 7 telemetry cards cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Screen title and read-only safety disclaimer
      expect(find.text('Vehicle Telemetry – Experimental'), findsOneWidget);
      expect(find.text('READ-ONLY EXPERIMENTAL PROTOTYPE'), findsOneWidget);

      // Scroll down progressively to bring parameter cards into viewport
      await tester.drag(find.byType(ListView), const Offset(0, -220));
      await tester.pumpAndSettle();

      expect(find.text('Odometer'), findsOneWidget);
      expect(find.text('Fuel Level'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -280));
      await tester.pumpAndSettle();

      expect(find.text('Battery Voltage'), findsOneWidget);
      expect(find.text('Battery SOC'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();

      expect(find.text('Engine RPM'), findsOneWidget);
      expect(find.text('Engine Coolant Temp'), findsOneWidget);
      expect(find.text('Trip Distance'), findsOneWidget);

      // Verify Live mode defaults: UNAVAILABLE badge present for live unreceived data
      expect(find.text('UNAVAILABLE'), findsWidgets);
      expect(find.text('DEMO DATA'), findsNothing);

      expect(tester.takeException(), isNull);
    });

    testWidgets('2. Target motorcycle model selection updates cluster specs and profiles', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Default model is Duke 390 Gen 3
      expect(find.textContaining('5" Bonded Color TFT'), findsOneWidget);

      // Select Duke 160
      final duke160Chip = find.text('KTM Duke 160');
      expect(duke160Chip, findsOneWidget);
      await tester.tap(duke160Chip);
      await tester.pumpAndSettle();

      expect(VehicleTelemetryService.instance.selectedModel, KtmMotorcycleModel.duke160);
      expect(find.textContaining('Monochrome Segmented LCD'), findsOneWidget);

      // Select Duke 250 Gen 3
      final duke250Chip = find.text('KTM Duke 250 (Gen 3)');
      expect(duke250Chip, findsOneWidget);
      // Ensure visible in horizontal scrollable
      await tester.ensureVisible(duke250Chip);
      await tester.pumpAndSettle();
      await tester.tap(duke250Chip);
      await tester.pumpAndSettle();

      expect(VehicleTelemetryService.instance.selectedModel, KtmMotorcycleModel.duke250Gen3);
      expect(find.textContaining('5" Bonded LCD'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('3. Demo mode switch clearly segregates simulated data with DEMO DATA badges', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Initially in LIVE BLUETOOTH MODE
      expect(find.text('LIVE BLUETOOTH MODE'), findsOneWidget);
      expect(find.text('DEMO DATA'), findsNothing);

      // Toggle switch to enable DEMO SIMULATION
      final demoSwitch = find.byType(Switch);
      expect(demoSwitch, findsOneWidget);
      await tester.tap(demoSwitch);
      await tester.pumpAndSettle();

      // Now DEMO DATA badges must appear on parameter cards
      expect(find.text('DEMO SIMULATION ACTIVE'), findsOneWidget);

      // Scroll down to bring parameter cards into view
      await tester.drag(find.byType(ListView), const Offset(0, -320));
      await tester.pumpAndSettle();

      expect(find.text('DEMO DATA'), findsWidgets);
      expect(find.text('UNAVAILABLE'), findsNothing);

      // Simulated values must be displayed
      expect(find.text('14,280'), findsOneWidget); // Odo
      expect(find.text('74'), findsOneWidget);     // Fuel %
      expect(find.text('12.6'), findsOneWidget);   // Batt Voltage

      // Scroll back up and toggle Demo mode back OFF
      await tester.drag(find.byType(ListView), const Offset(0, 320));
      await tester.pumpAndSettle();

      await tester.tap(demoSwitch);
      await tester.pumpAndSettle();

      expect(find.text('LIVE BLUETOOTH MODE'), findsOneWidget);
      expect(find.text('DEMO DATA'), findsNothing);

      // Scroll down to verify parameter cards reverted to UNAVAILABLE
      await tester.drag(find.byType(ListView), const Offset(0, -320));
      await tester.pumpAndSettle();

      expect(find.text('UNAVAILABLE'), findsWidgets);

      expect(tester.takeException(), isNull);
    });

    testWidgets('4. Strict preservation: Prototype NEVER alters existing user data in AppState', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = AppStateProvider();
      final initialOdo = state.activeBike.odometer;
      final initialFuelEntriesCount = state.activeBikeFuelEntries.length;

      await tester.pumpWidget(buildTestWidget(customState: state));
      await tester.pumpAndSettle();

      // Enable demo mode with high simulated figures
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // Verify that real AppState values remain completely untouched
      expect(state.activeBike.odometer, equals(initialOdo));
      expect(state.activeBikeFuelEntries.length, equals(initialFuelEntriesCount));

      expect(tester.takeException(), isNull);
    });

    testWidgets('5. Responsive layout: Small Android screen (320x568) renders with NO overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(screenSize: const Size(320, 568)));
      await tester.pumpAndSettle();

      expect(find.text('Vehicle Telemetry – Experimental'), findsOneWidget);
      expect(find.text('READ-ONLY EXPERIMENTAL PROTOTYPE'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('6. High font scaling (1.5x): UI scales without clipping', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget(textScale: 1.5));
      await tester.pumpAndSettle();

      expect(find.text('Vehicle Telemetry – Experimental'), findsOneWidget);
      expect(find.text('READ-ONLY EXPERIMENTAL PROTOTYPE'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
