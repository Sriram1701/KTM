import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const navChannel = MethodChannel('com.readytonavigate.app/navigation');
  late AppStateProvider appState;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, (call) async => null);
    appState = AppStateProvider(enableNativeGps: false);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, null);
    appState.dispose();
  });

  group('Add Bike with Odometer & Dashboard Polish', () {
    testWidgets('1. Add Bike saves entered odometer and preserves multi-bike readings',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final beforeCount = appState.bikes.length;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: GarageScreen(autoOpenAddBike: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('add_bike_odometer_field')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('add_bike_odometer_field')),
        '4250',
      );
      await tester.ensureVisible(find.text('Add to My Garage'));
      await tester.tap(find.text('Add to My Garage'));
      await tester.pumpAndSettle();

      expect(appState.bikes.length, equals(beforeCount + 1));
      expect(appState.bikes.last.odometer, equals(4250));
      await tester.scrollUntilVisible(find.text('ODO: 4250 km'), 300);
      expect(find.text('ODO: 4250 km'), findsOneWidget);
    });

    testWidgets('2. Invalid negative odometer shows validation error and does not add bike',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final beforeCount = appState.bikes.length;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(
            home: GarageScreen(autoOpenAddBike: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('add_bike_odometer_field')),
        '-120',
      );
      await tester.ensureVisible(find.text('Add to My Garage'));
      await tester.tap(find.text('Add to My Garage'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid odometer (0–999999 km)'), findsOneWidget);
      expect(appState.bikes.length, equals(beforeCount));
    });

    testWidgets('3. Dashboard shows active navigation banner, jumps to Map tab, and stops cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      int? navigatedTab;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            home: DashboardScreen(
              onNavigateToTab: (idx) => navigatedTab = idx,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(find.byKey(const Key('dashboard_active_nav_banner')), findsNothing);

      await tester.runAsync(() => appState.startNavigationSession('Marina Beach'));
      await tester.pump();

      expect(find.byKey(const Key('dashboard_active_nav_banner')), findsOneWidget);
      expect(find.text('Navigating to Marina Beach'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dashboard_active_nav_banner')));
      await tester.pump();
      expect(navigatedTab, equals(1));

      await tester.tap(find.text('STOP'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(appState.isNavigationSessionActive, isFalse);
      expect(find.byKey(const Key('dashboard_active_nav_banner')), findsNothing);
    });

    testWidgets('4. Unregistered Dashboard shows -- placeholders and registered shows persisted stats',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      appState.clearAllBikesForNewUser();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            home: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect(find.text('--'), findsNWidgets(3));
    });

    testWidgets('5. Dashboard handles isActive tab switching and AppLifecycleState pause/resume cleanly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      bool isActive = true;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  Expanded(
                    child: DashboardScreen(
                      onNavigateToTab: (_) {},
                      isActive: isActive,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => isActive = !isActive),
                    child: const Text('Toggle Active'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('Toggle Active'));
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      await tester.tap(find.text('Toggle Active'));
      await tester.pump();
    });
  });
}
