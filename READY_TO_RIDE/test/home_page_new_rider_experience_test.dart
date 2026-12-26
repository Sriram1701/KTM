import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createTestWidget(AppStateProvider state) {
    return ChangeNotifierProvider<AppStateProvider>.value(
      value: state,
      child: MaterialApp(
        home: DashboardScreen(onNavigateToTab: (_) {}),
      ),
    );
  }

  testWidgets('New user without registered bike shows empty state and zero stats', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    state.clearAllBikesForNewUser();

    await tester.pumpWidget(createTestWidget(state));
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Header shows empty state titles
    expect(find.text('My Motorcycle'), findsOneWidget);
    expect(find.text('No bike registered yet'), findsOneWidget);
    expect(find.text('UNREGISTERED'), findsOneWidget);

    // 2. Action "Add Your Bike to Garage" is displayed
    expect(find.byKey(const Key('add_bike_to_garage_action')), findsOneWidget);
    expect(find.text('Add Your Bike to Garage'), findsOneWidget);

    // 3. Stats pills show '--' placeholder for unregistered state, not hardcoded sample values
    expect(find.text('--'), findsNWidgets(3));
    expect(find.text('0%'), findsNothing);
    expect(find.text('0 V'), findsNothing);
    expect(find.text('0 km'), findsNothing);

    // 4. Default motorcycle images are NOT present
    expect(find.text('The Orange Beast'), findsNothing);
    expect(find.text('78%'), findsNothing);
    expect(find.text('12.8 V'), findsNothing);
  });

  testWidgets('Tapping "Add Your Bike to Garage" opens GarageScreen and auto-opens Add Bike dialog', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    state.clearAllBikesForNewUser();

    await tester.pumpWidget(createTestWidget(state));
    await tester.pump(const Duration(milliseconds: 300));

    // Tap the Add Your Bike to Garage action
    await tester.tap(find.byKey(const Key('add_bike_to_garage_action')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Should navigate to GarageScreen
    expect(find.byType(GarageScreen), findsOneWidget);
    expect(find.text('MY BIKE GALLERY'), findsOneWidget);

    // Dialog should auto-open
    expect(find.text('Add New Bike'), findsOneWidget);
    expect(find.text('Add to My Garage'), findsOneWidget);
  });

  testWidgets('Registering a motorcycle transitions Home Page to registered view with actual stats', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    state.clearAllBikesForNewUser();

    await tester.pumpWidget(createTestWidget(state));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Add Your Bike to Garage'), findsOneWidget);

    // Register a new bike
    state.addBike(
      BikeProfile(
        id: 'bike-user-1',
        model: 'KTM 390 Duke (Electronic Orange)',
        year: '2025',
        nickname: 'My Thunder',
        odometer: 150,
        fuelLevel: 85,
        batteryVoltage: 12.9,
        tftStatus: 'DISCONNECTED',
        tftVerified: false,
        deviceName: 'KTM_390_BT',
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));

    // Now it should show registered bike details
    expect(find.text('My Thunder'), findsOneWidget);
    expect(find.text('KTM 390 Duke (Electronic Orange)'), findsOneWidget);
    expect(find.text('Add Your Bike to Garage'), findsNothing);

    // Stats show actual bike data
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('12.9 V'), findsOneWidget);
    expect(find.text('150 km'), findsOneWidget);
  });

  testWidgets('Long-pressing "Welcome, Rider!" opens AccountSettingsScreen', (tester) async {
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(createTestWidget(state));
    await tester.pump(const Duration(milliseconds: 300));

    // Long press greeting card
    await tester.longPress(find.byKey(const Key('rider_greeting_card')));
    await tester.pump(const Duration(milliseconds: 300));

    // Should open AccountSettingsScreen
    expect(find.byType(AccountSettingsScreen), findsOneWidget);
    expect(find.text('PROFILE & ACCOUNT'), findsOneWidget);
  });
}
