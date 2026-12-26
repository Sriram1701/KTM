import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:ktm_vibe/main.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/screens/costs_screen.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/emergency_sos_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/fuel_expenses_screen.dart';
import 'package:ktm_vibe/screens/main_shell.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/screens/ride_history_screen.dart';
import 'package:ktm_vibe/screens/ride_mode_screen.dart';
import 'package:ktm_vibe/screens/saved_places_screen.dart';
import 'package:ktm_vibe/screens/service_reminder_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/screens/weather_screen.dart';
import 'package:ktm_vibe/services/bluetooth_service.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:ktm_vibe/services/ride_tracking_service.dart';
import 'package:ktm_vibe/services/voice_assistant_engine.dart';
import 'package:ktm_vibe/services/voice_assistant_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ktm_vibe/screens/google_login_screen.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/theme/ktm_theme.dart';
import 'package:ktm_vibe/widgets/floating_voice_mic_button.dart';
import 'package:ktm_vibe/widgets/ktm_angular_button.dart';
import 'package:ktm_vibe/widgets/ktm_angular_card.dart';
import 'package:ktm_vibe/widgets/ktm_angular_panel.dart';
import 'package:ktm_vibe/widgets/ktm_angular_section_header.dart';
import 'package:ktm_vibe/widgets/ktm_angular_shape_border.dart';
import 'package:ktm_vibe/widgets/ktm_bottom_navigation_bar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AppStateProvider(enableNativeGps: false)),
    ],
    child: MaterialApp(home: child),
  );
}

class _MockSmokeTestUser extends Fake implements User {
  @override
  final String uid = 'smoke-test-rider-001';
  @override
  final String email = 'rider@readytonavigate.com';
  @override
  final String displayName = 'Sriram KTM';
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });
  testWidgets('READY TO NAVIGATE app boot and flow smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Sriram KTM'});
    final authService = AuthService.instance;

    // 1. Unauthenticated cold boot correctly halts at GoogleLoginScreen via AuthGate
    authService.enableTestMode(initialUser: null);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider.value(value: authService),
        ],
        child: const KtmVibeApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(GoogleLoginScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);

    // 2. Authenticated boot proceeds directly into MainShell & DashboardScreen
    authService.setMockUser(_MockSmokeTestUser());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(DashboardScreen), findsOneWidget);

    authService.resetTestMode();
  });

  testWidgets('Screen 8: RideHistoryScreen renders metrics, tabs, and trips', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: RideHistoryScreen()),
      ),
    );

    expect(find.text('RIDE HISTORY'), findsOneWidget);
    expect(find.text('Total Distance'), findsOneWidget);
    expect(find.text('Total Rides'), findsOneWidget);
    expect(find.text('Avg. Speed'), findsOneWidget);
    // Automatic recording: Manual "Record New Ride" card and Start button are removed
    expect(find.text('Record New Ride'), findsNothing);
    expect(find.widgetWithText(ElevatedButton, 'Start'), findsNothing);
    expect(find.text('No Recorded Rides Yet'), findsOneWidget);

    // Seed test rides and verify card layout
    state.seedSampleRidesForTesting();
    await tester.pumpAndSettle();

    expect(find.text('Chennai → Pondicherry'), findsOneWidget);
    expect(find.text('Coimbatore → Ooty'), findsOneWidget);
    expect(find.textContaining('120.0 km'), findsOneWidget);
    // Verify NO lean angle is shown
    expect(find.textContaining('Lean'), findsNothing);
  });

  testWidgets('Screen 9: ServiceReminderScreen renders upcoming reminders and manual odometer', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = (await tester.runAsync(() async {
      final s = AppStateProvider(enableNativeGps: false);
      await s.addCustomMaintenanceTask(title: 'Engine Oil Change', intervalKm: 5000);
      await s.addCustomMaintenanceTask(title: 'Chain Maintenance', intervalKm: 500);
      await s.addCustomMaintenanceTask(title: 'Next Service', intervalKm: 5000);
      return s;
    }))!;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: ServiceReminderScreen()),
      ),
    );
    expect(find.text('SERVICE REMINDER'), findsOneWidget);
    expect(find.text('CURRENT ODOMETER (MANUAL)'), findsOneWidget);
    expect(find.text('Engine Oil Change'), findsOneWidget);
    expect(find.text('Chain Maintenance'), findsOneWidget);
    expect(find.text('Next Service'), findsOneWidget);
    state.dispose();
  });

  testWidgets('Screen 10: SavedPlacesScreen renders Home, Work, and My Places', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await PlacesService().loadSavedPlaces();
      await PlacesService().savePlace(
        MapPlace(
          id: 'widget_pondy_1',
          name: 'Pondicherry',
          address: 'Beach Road, Puducherry',
          latitude: 11.9338,
          longitude: 79.8359,
          category: 'Coastal',
        ),
      );
    });
    await tester.pumpWidget(_wrap(const SavedPlacesScreen()));
    expect(find.text('SAVED PLACES'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('My Places'), findsOneWidget);
    expect(find.text('Pondicherry'), findsOneWidget);
    expect(find.text('Add Place'), findsOneWidget);
  });

  testWidgets('Screen 11: EmergencySosScreen renders SOS trigger and contact', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const EmergencySosScreen()));
    expect(find.text('EMERGENCY SOS'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
    expect(find.text('Share Location'), findsOneWidget);
    expect(find.text('Emergency Contact'), findsOneWidget);
  });

  testWidgets('Screen 12: FuelExpensesScreen renders mileage and monthly bar chart', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const FuelExpensesScreen()));
    expect(find.text('FUEL & EXPENSES'), findsOneWidget);
    expect(find.text('Avg. Mileage'), findsOneWidget);
    expect(find.text('Total Fuel Cost'), findsOneWidget);
    expect(find.text('Fuel Usage'), findsOneWidget);
  });

  testWidgets('Screen 13: WeatherScreen renders header and location prompt when GPS is unset', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const WeatherScreen()));
    expect(find.text('WEATHER & RIDING RADAR'), findsOneWidget);
    expect(find.text('Location Needed for Live Weather'), findsOneWidget);
    expect(find.text('CHOOSE CITY MANUALLY'), findsOneWidget);
  });

  testWidgets('Screen 14: RideModeScreen renders Road/Sport/Street and focus toggles', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const RideModeScreen()));
    expect(find.text('RIDE MODE'), findsOneWidget);
    expect(find.text('Road'), findsOneWidget);
    expect(find.text('Sport'), findsOneWidget);
    expect(find.text('Street'), findsOneWidget);
    expect(find.text('Navigation Only'), findsOneWidget);
    expect(find.text('Do Not Disturb'), findsOneWidget);
  });

  testWidgets('Screen 15: DashboardScreen renders header, bike card stats, personalized greeting, model without year, and NO setup card', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
        ],
        child: MaterialApp(
          home: DashboardScreen(onNavigateToTab: (_) {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Initial Dashboard Elements & Personalized Greeting
    final greetingCard = find.byKey(const Key('rider_greeting_card'));
    expect(find.descendant(of: greetingCard, matching: find.text('READY TO NAVIGATE')), findsOneWidget);
    expect(find.descendant(of: greetingCard, matching: find.text('WELCOME, RIDER')), findsOneWidget);
    expect(find.text('TFT ON'), findsOneWidget);
    expect(find.text('The Orange Beast'), findsOneWidget);

    // Model name displayed WITHOUT year suffix
    expect(find.text('KTM Duke 160'), findsOneWidget);
    expect(find.text('KTM Duke 160 (2025)'), findsNothing);

    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('Battery'), findsOneWidget);
    expect(find.text('12.8 V'), findsOneWidget);
    expect(find.text('ODO'), findsOneWidget);

    // Verify Setup container is completely removed from Home Screen
    expect(find.text('SETUP'), findsNothing);
    expect(find.text('Configure your READY TO NAVIGATE experience'), findsNothing);

    // Personalized greeting automatically updates when rider name changes
    await state.setRiderName('Sri');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: greetingCard, matching: find.text('WELCOME, SRI')), findsOneWidget);

    // Start Navigation and Service Maintenance remain accessible
    expect(find.text('Start Navigation'), findsOneWidget);
    expect(find.text('Service Maintenance'), findsOneWidget);

    state.dispose();
  });

  testWidgets('Screen 16: GarageScreen renders My Bike Garage, clean cards, and Add New Bike popup', (WidgetTester tester) async {
    final state = AppStateProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
        ],
        child: const MaterialApp(
          home: GarageScreen(),
        ),
      ),
    );

    // 1. Header Verification
    expect(find.text('Ride'), findsNothing);
    expect(find.text('MY BIKE GALLERY'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);

    // 2. Bike Cards Verification
    expect(find.text('KTM Duke 160'), findsOneWidget);
    expect(find.text('"The Orange Beast"'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('ODO: 14280 km'), findsOneWidget);
    expect(find.text('Fuel: 78%'), findsOneWidget);
    expect(find.text('Battery: 12.8 V'), findsOneWidget);

    // 3. Confirm technical protocol messages are completely absent from cards
    expect(find.textContaining('TFT Protocol Unverified'), findsNothing);
    expect(find.textContaining('Smartphone HUD Mode'), findsNothing);
    expect(find.textContaining('KTM MY RIDE'), findsNothing);
    expect(find.textContaining('LCD / Unverified TFT Guidance'), findsNothing);

    // 4. Open "Add New Bike" Dialog
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // Verify Popup Heading
    expect(find.text('Add New Bike'), findsOneWidget);
    expect(find.text('Add New KTM Bike'), findsNothing);

    // Verify Category selection
    expect(find.text('Select Bike Type'), findsOneWidget);
    expect(find.text('DUKE'), findsOneWidget);
    expect(find.text('RC'), findsOneWidget);
    expect(find.text('ADVENTURE'), findsOneWidget);

    // Verify Model selection
    expect(find.text('Select Model'), findsOneWidget);
    expect(find.text('160'), findsOneWidget);
    expect(find.text('200'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
    expect(find.text('390'), findsOneWidget);

    // Verify Color selection
    expect(find.text('Select Color'), findsOneWidget);
    expect(find.text('Electronic Orange'), findsOneWidget);
    expect(find.text('Dark Galvano / Black'), findsOneWidget);
    expect(find.text('Atlantic Blue'), findsOneWidget);

    // Model request message removed per UI cleanup
    expect(
      find.text('Looking for another KTM model? Contact us via email to request support for your bike.'),
      findsNothing,
    );

    // Scroll to and Tap Add to My Garage
    await tester.ensureVisible(find.text('Add to My Garage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to My Garage'));
    await tester.pumpAndSettle();

    // Verify dialog closed and new bike added
    expect(find.text('Add New Bike'), findsNothing);
    expect(state.bikes.length, equals(4));
  });

  testWidgets('Screen 16: Bike deletion requires confirmation, prevents accidental deletion, and handles last bike', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
        ],
        child: const MaterialApp(
          home: GarageScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify 3 bikes initially
    expect(state.bikes.length, 3);
    expect(find.text('KTM 390 Duke'), findsOneWidget);

    // Tap delete on KTM 390 Duke
    await tester.tap(find.byKey(const Key('delete_bike_bike-2')));
    await tester.pumpAndSettle();

    // Verify confirmation dialog appears
    expect(find.text('Delete Motorcycle?'), findsOneWidget);
    expect(find.textContaining('Track Weapon'), findsOneWidget);
    expect(find.text('CANCEL'), findsOneWidget);
    expect(find.text('DELETE'), findsOneWidget);

    // Tap CANCEL -> should not delete
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(state.bikes.length, 3);
    expect(find.text('KTM 390 Duke'), findsOneWidget);

    // Tap delete again and confirm
    await tester.tap(find.byKey(const Key('delete_bike_bike-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_bike_button')));
    await tester.pumpAndSettle();

    // Verify bike removed
    expect(state.bikes.length, 2);
    expect(find.text('KTM 390 Duke'), findsNothing);

    // Delete second bike (bike-3)
    await tester.tap(find.byKey(const Key('delete_bike_bike-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_bike_button')));
    await tester.pumpAndSettle();
    expect(state.bikes.length, 1);

    // Try deleting the only remaining bike (bike-1)
    await tester.tap(find.byKey(const Key('delete_bike_bike-1')));
    await tester.pumpAndSettle();

    // Verify "Cannot Delete Bike" dialog prevents deletion
    expect(find.text('Cannot Delete Bike'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(state.bikes.length, 1);
  });

  test('Fuel & Expenses: Real full-tank to full-tank mileage calculation logic', () {
    final entries = [
      FuelEntry(
        id: 'f1',
        bikeId: 'bike-1',
        quantityLitres: 10.0,
        totalAmount: 1000.0,
        pricePerLitre: 100.0,
        odometerKm: 14000,
        isFullTank: true,
        createdAt: DateTime(2026, 5, 1, 10, 0),
      ),
      FuelEntry(
        id: 'f2',
        bikeId: 'bike-1',
        quantityLitres: 4.0,
        totalAmount: 420.0,
        pricePerLitre: 105.0,
        odometerKm: 14150,
        isFullTank: false, // partial refill
        createdAt: DateTime(2026, 5, 5, 12, 0),
      ),
      FuelEntry(
        id: 'f3',
        bikeId: 'bike-1',
        quantityLitres: 6.0,
        totalAmount: 630.0,
        pricePerLitre: 105.0,
        odometerKm: 14350,
        isFullTank: true, // full tank
        createdAt: DateTime(2026, 5, 10, 15, 0),
      ),
    ];

    final computed = AppStateProvider.computeIntervalMetrics(entries);
    expect(computed.length, equals(3));

    // Newest first:
    final f3 = computed.firstWhere((e) => e.id == 'f3');
    final f2 = computed.firstWhere((e) => e.id == 'f2');
    final f1 = computed.firstWhere((e) => e.id == 'f1');

    // f1 is baseline -> mileage pending
    expect(f1.calculatedMileage, isNull);

    // f2 is partial refill -> mileage pending
    expect(f2.calculatedMileage, isNull);

    // f3 is second full tank:
    // Distance = 14350 - 14000 = 350 km
    // Total fuel used in interval = 4.0 (partial) + 6.0 (full tank) = 10.0 L
    // Mileage = 350 / 10 = 35.0 km/L
    expect(f3.previousFullTankOdo, equals(14000));
    expect(f3.distanceTravelled, equals(350));
    expect(f3.fuelUsedInInterval, equals(10.0));
    expect(f3.calculatedMileage, equals(35.0));
  });

  testWidgets('Fuel & Expenses: Ownership spending and shared Odometer synchronization', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider();
    final initialBikeOdo = state.activeBike.odometer; // 14280
    expect(initialBikeOdo, equals(14280));

    // Add fuel entry with higher ODO
    await state.addFuelEntry(
      quantityLitres: 10.0,
      totalAmount: 1050.0,
      odometerKm: 14300,
      isFullTank: true,
      createdAt: DateTime(2026, 5, 12, 10, 0),
      stationName: 'IndianOil',
      notes: 'Test refill',
    );

    // Verify shared Bike Garage ODO updated
    expect(state.activeBike.odometer, equals(14300));
    expect(state.totalFuelCost, equals(1050.0));
    expect(state.totalFuelLitres, equals(10.0));

    // Add maintenance expense
    await state.addExpenseEntry(
      category: 'Engine Oil',
      amount: 1250.0,
      odometerKm: 14300,
      createdAt: DateTime(2026, 5, 12, 11, 0),
      description: 'Motul 7100 10W50',
      vendor: 'KTM Service Center',
    );

    expect(state.totalOtherExpenses, equals(1250.0));
    // Total Ownership Spending = Total Fuel Cost (1050) + Total Expenses (1250) = 2300
    expect(state.totalOwnershipSpending, equals(2300.0));

    // Cleanup
    await state.deleteFuelEntry(state.activeBikeFuelEntries.first.id);
    await state.deleteExpenseEntry(state.activeBikeExpenseEntries.first.id);
    expect(state.totalOwnershipSpending, equals(0.0));
  });

  testWidgets('Screen 17: FuelExpensesScreen tab toggle and empty state display', (WidgetTester tester) async {
    final state = AppStateProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: FuelExpensesScreen()),
      ),
    );

    expect(find.text('FUEL & EXPENSES'), findsOneWidget);
    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Add Fuel'), findsOneWidget);

    // Switch to Expenses Tab
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();

    expect(find.text('Total Expenses'), findsOneWidget);
    expect(find.text('Total Spending'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);
  });

  // ===========================================================================
  // BOTTOM NAVIGATION & COSTS MODULE TESTS
  // ===========================================================================

  testWidgets('Screen 18: MainShell bottom navigation has Costs in 4th position with wallet icon, Community removed', (WidgetTester tester) async {
    final state = AppStateProvider(enableNativeGps: false);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: MainShell()),
      ),
    );

    // Verify exactly 5 bottom navigation items
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Garage'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Verify Community is completely removed from bottom navigation
    expect(find.text('Community'), findsNothing);

    // Verify Wallet icon is present
    expect(find.byIcon(Icons.account_balance_wallet_outlined), findsOneWidget);

    // Tap on Expenses tab
    await tester.tap(find.text('Expenses'));
    await tester.pump(const Duration(milliseconds: 350));

    // Verify Expenses Screen opened
    expect(find.text('EXPENSES'), findsWidgets);
    expect(find.byIcon(Icons.account_balance_wallet_rounded), findsOneWidget);
  });

  testWidgets('Screen 19: CostsScreen renders 5 internal tabs, metric cards, and empty state', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: CostsScreen()),
      ),
    );

    // Verify 5 Internal Tabs
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Maintenance'), findsAtLeastNWidgets(1));

    // Verify Overview Tab content
    expect(find.text('TOTAL OWNERSHIP SPENDING'), findsOneWidget);
    expect(find.text('+ ADD FUEL'), findsOneWidget);
    expect(find.text('+ ADD EXPENSE'), findsOneWidget);
    expect(find.text('Total Fuel Cost'), findsOneWidget);
    expect(find.text('Other Expenses'), findsOneWidget);
    expect(find.text('Avg. Mileage'), findsOneWidget);

    // Switch to Maintenance Tab
    await tester.tap(find.text('Maintenance').first);
    await tester.pumpAndSettle();

    expect(find.text('Maintenance Cost'), findsOneWidget);
    expect(find.text('Services Logged'), findsOneWidget);
    expect(find.text('Add Maintenance Record'), findsOneWidget);

    // Switch to Reports Tab
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly Analytics'), findsOneWidget);
    expect(find.text('Yearly Analytics'), findsOneWidget);

    // Toggle to Yearly Analytics
    await tester.tap(find.text('Yearly Analytics'));
    await tester.pumpAndSettle();

    expect(find.text('Yearly Spending'), findsOneWidget);
    expect(find.text('MONTHLY SPENDING DISTRIBUTION (12 MONTHS)'), findsOneWidget);
  });

  testWidgets('Costs & Maintenance: Adding maintenance record updates ODO and avoids double-counting', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);
    final initialOdo = state.activeBike.odometer; // 14280
    expect(initialOdo, equals(14280));

    // Initial state: zero costs
    expect(state.totalFuelCost, equals(0.0));
    expect(state.totalGeneralExpenses, equals(0.0));
    expect(state.totalMaintenanceExpenses, equals(0.0));
    expect(state.totalOtherExpenses, equals(0.0));
    expect(state.totalOwnershipSpending, equals(0.0));

    // 1. Add Fuel Entry (₹1,050)
    await state.addFuelEntry(
      quantityLitres: 10.0,
      totalAmount: 1050.0,
      odometerKm: 14300,
      isFullTank: true,
      createdAt: DateTime(2026, 5, 12, 10, 0),
    );
    expect(state.totalFuelCost, equals(1050.0));
    expect(state.activeBike.odometer, equals(14300));

    // 2. Add General Expense (₹500 for Insurance / Parking)
    await state.addExpenseEntry(
      category: 'Insurance',
      amount: 500.0,
      odometerKm: 14300,
      createdAt: DateTime(2026, 5, 12, 11, 0),
      description: 'Policy extension',
    );
    expect(state.totalGeneralExpenses, equals(500.0));
    expect(state.totalMaintenanceExpenses, equals(0.0));
    expect(state.totalOtherExpenses, equals(500.0));
    expect(state.totalOwnershipSpending, equals(1550.0));

    // 3. Add Maintenance Record (₹1,250 for Engine Oil Change with higher ODO 14,400 km)
    await state.addMaintenanceEntry(
      maintenanceType: 'Engine Oil Change',
      amount: 1250.0,
      odometerKm: 14400,
      date: DateTime(2026, 5, 14, 15, 0),
      serviceCenter: 'KTM Service Center',
      description: 'Motul 7100 10W50 Full Synthetic',
      nextServiceOdo: 19400,
    );

    // ODO is updated to 14400
    expect(state.activeBike.odometer, equals(14400));
    expect(state.totalMaintenanceExpenses, equals(1250.0));
    expect(state.totalGeneralExpenses, equals(500.0));

    // Total Other Expenses = General Expenses (500) + Maintenance (1250) = 1750 (NO DOUBLE COUNTING!)
    expect(state.totalOtherExpenses, equals(1750.0));

    // Total Ownership Spending = Fuel (1050) + Other Expenses (1750) = 2800
    expect(state.totalOwnershipSpending, equals(2800.0));

    // Delete maintenance entry -> recalculates immediately
    final maintId = state.activeBikeMaintenanceEntries.first.id;
    await state.deleteMaintenanceEntry(maintId);

    expect(state.totalMaintenanceExpenses, equals(0.0));
    expect(state.totalOtherExpenses, equals(500.0));
    expect(state.totalOwnershipSpending, equals(1550.0));
  });

  testWidgets('Costs & Reports: Monthly and Yearly analytics, trends, and bike-wise isolation', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    // Add entries for active bike (Duke 160)
    await state.addFuelEntry(
      quantityLitres: 10.0,
      totalAmount: 1000.0,
      odometerKm: 14300,
      isFullTank: true,
      createdAt: DateTime(2026, 5, 1, 10, 0),
    );
    await state.addMaintenanceEntry(
      maintenanceType: 'Chain Cleaning & Lubrication',
      amount: 350.0,
      odometerKm: 14320,
      date: DateTime(2026, 5, 5, 10, 0),
    );

    // Verify Monthly Analytics for May 2026
    final may2026 = DateTime(2026, 5);
    expect(state.getMonthlyFuelCost(may2026), equals(1000.0));
    expect(state.getMonthlyMaintenanceExpenses(may2026), equals(350.0));
    expect(state.getMonthlyTotalSpending(may2026), equals(1350.0));

    // Verify Yearly Analytics for 2026
    expect(state.getYearlyFuelCost(2026), equals(1000.0));
    expect(state.getYearlyMaintenanceCost(2026), equals(350.0));
    expect(state.getYearlyTotalSpending(2026), equals(1350.0));

    // Bike-wise isolation: switch to Bike 2 (Duke 390)
    final bike2 = state.bikes[1];
    state.setActiveBike(bike2);

    // Bike 2 must have 0 fuel, 0 maintenance, 0 expenses
    expect(state.activeBikeFuelEntries.isEmpty, isTrue);
    expect(state.activeBikeMaintenanceEntries.isEmpty, isTrue);
    expect(state.totalFuelCost, equals(0.0));
    expect(state.totalMaintenanceExpenses, equals(0.0));
    expect(state.totalOwnershipSpending, equals(0.0));

    // Switch back to Bike 1 (Duke 160) -> records are preserved
    final bike1 = state.bikes[0];
    state.setActiveBike(bike1);
    expect(state.activeBikeFuelEntries.length, equals(1));
    expect(state.activeBikeMaintenanceEntries.length, equals(1));
    expect(state.totalOwnershipSpending, equals(1350.0));
  });

  // ===========================================================================
  // RIDE HISTORY & AUTOMATIC GPS TRACKING TESTS
  // ===========================================================================

  test('GPS Distance Calculation: Haversine formula accuracy on realistic coordinates', () {
    // Chennai (13.0827, 80.2707) to Pondicherry (11.9416, 79.8083) ~ 137.9 km
    final distKm = RideTrackingService.haversineDistanceKm(13.0827, 80.2707, 11.9416, 79.8083);
    expect(distKm, greaterThan(135.0));
    expect(distKm, lessThan(142.0));

    // Short movement: 13.0827 to 13.0836 (~100 meters)
    final shortDistKm = RideTrackingService.haversineDistanceKm(13.0827, 80.2707, 13.0836, 80.2707);
    expect(shortDistKm * 1000.0, closeTo(100.0, 5.0));
  });

  test('GPS Sample Validation & Filtering: Accuracy, stationary jitter, and impossible jumps', () {
    final now = DateTime(2026, 5, 1, 10, 0, 0);

    // 1. Accuracy check (> 30m is rejected)
    final goodAccuracy = GpsPoint(latitude: 13.08, longitude: 80.27, accuracyMeters: 8.0, timestamp: now);
    final badAccuracy = GpsPoint(latitude: 13.08, longitude: 80.27, accuracyMeters: 45.0, timestamp: now);
    final zeroAccuracy = GpsPoint(latitude: 13.08, longitude: 80.27, accuracyMeters: 0.0, timestamp: now);
    expect(RideTrackingService.isValidGpsSample(goodAccuracy), isTrue);
    expect(RideTrackingService.isValidGpsSample(badAccuracy), isFalse);
    expect(RideTrackingService.isValidGpsSample(zeroAccuracy), isFalse);

    // 2. Stationary jitter rejection (< 3 meters and speed < 3 km/h is not genuine movement)
    final p1 = GpsPoint(latitude: 13.082700, longitude: 80.270700, accuracyMeters: 5.0, timestamp: now, speedKmh: 0.5);
    // Micro-jitter: 0.00001 deg is ~1 meter
    final pJitter = GpsPoint(latitude: 13.082709, longitude: 80.270705, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 1)), speedKmh: 1.0);
    expect(RideTrackingService.isGenuineMovement(p1, pJitter), isFalse);

    // Genuine movement: moved 20 meters at 35 km/h
    final pMoving = GpsPoint(latitude: 13.082880, longitude: 80.270700, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 1)), speedKmh: 35.0);
    expect(RideTrackingService.isGenuineMovement(p1, pMoving), isTrue);

    // 3. Impossible teleportation jump (> 250 km/h)
    // Moving 10 km in 2 seconds = 18,000 km/h -> impossible jump!
    final pJump = GpsPoint(latitude: 13.182700, longitude: 80.270700, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 2)), speedKmh: 60.0);
    expect(RideTrackingService.isImpossibleJump(p1, pJump), isTrue);
  });

  test('Automatic Ride Recording: Movement detection only triggers when BLE is connected', () {
    final service = RideTrackingService();
    final now = DateTime(2026, 5, 1, 10, 0, 0);

    // Scenario A: BLE disconnected, GPS moving -> Must NOT auto-start
    service.setBleConnectionState(false);
    service.processGpsSample(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 25.0, accuracyMeters: 5.0, timestamp: now));
    service.processGpsSample(GpsPoint(latitude: 13.0832, longitude: 80.2707, speedKmh: 35.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 2))));
    expect(service.isRecording, isFalse);

    // Scenario B: BLE connected, stationary GPS -> Must NOT auto-start
    service.setBleConnectionState(true);
    service.processGpsSample(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 0.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 5))));
    service.processGpsSample(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 1.2, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 7))));
    expect(service.isRecording, isFalse);

    // Scenario C: BLE connected, real movement verified -> Auto-start ride!
    service.processGpsSample(GpsPoint(latitude: 13.0830, longitude: 80.2707, speedKmh: 12.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 9))));
    service.processGpsSample(GpsPoint(latitude: 13.0835, longitude: 80.2707, speedKmh: 24.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 11))));
    expect(service.isRecording, isTrue);
    expect(service.isAutoRecording, isTrue);
  });

  test('Automatic Ride Recording: Stop detection and auto-finalization on prolonged stop', () {
    final service = RideTrackingService();
    service.autoStopDuration = const Duration(seconds: 10); // Short timeout for test
    final now = DateTime(2026, 5, 1, 10, 0, 0);

    service.setBleConnectionState(true);
    // Start ride with motion
    service.processGpsSample(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 15.0, accuracyMeters: 5.0, timestamp: now));
    service.processGpsSample(GpsPoint(latitude: 13.0835, longitude: 80.2707, speedKmh: 25.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 2))));
    expect(service.isRecording, isTrue);

    // Add progressive distance
    service.processGpsSample(GpsPoint(latitude: 13.0900, longitude: 80.2707, speedKmh: 45.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 20))));
    expect(service.currentDistanceKm, greaterThan(0.5));

    // Vehicle stops moving at second 25
    RideRecord? autoSavedRide;
    service.onRideAutoStopped = (r) => autoSavedRide = r;

    service.processGpsSample(GpsPoint(latitude: 13.0900, longitude: 80.2707, speedKmh: 0.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 25))));
    // After 12 seconds of being stationary (past 10s autoStopDuration)
    service.processGpsSample(GpsPoint(latitude: 13.0900, longitude: 80.2707, speedKmh: 0.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 38))));

    expect(service.isRecording, isFalse);
    expect(autoSavedRide, isNotNull);
    expect(autoSavedRide!.distanceKm, greaterThan(0.5));
    expect(autoSavedRide!.recordingType, equals('automatic'));
  });

  test('BLE Disconnection Handling: Active ride is preserved during temporary BLE disconnection', () {
    final service = RideTrackingService();
    final now = DateTime(2026, 5, 1, 10, 0, 0);

    service.setBleConnectionState(true);
    service.processGpsSample(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 15.0, accuracyMeters: 5.0, timestamp: now));
    service.processGpsSample(GpsPoint(latitude: 13.0835, longitude: 80.2707, speedKmh: 25.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 2))));
    expect(service.isRecording, isTrue);

    // Motorcycle BLE temporarily drops
    service.setBleConnectionState(false);
    // Active ride must NOT be deleted or discarded
    expect(service.isRecording, isTrue);
    expect(service.isBleTemporarilyDisconnected, isTrue);

    // GPS updates continue while BLE is down
    service.processGpsSample(GpsPoint(latitude: 13.0845, longitude: 80.2707, speedKmh: 30.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 6))));
    expect(service.currentDistanceKm, greaterThan(0.1));

    // Motorcycle BLE reconnects
    service.setBleConnectionState(true);
    expect(service.isRecording, isTrue);
    expect(service.isBleTemporarilyDisconnected, isFalse);

    // Finalize cleanly
    final ride = service.stopAndFinalizeRide();
    expect(ride, isNotNull);
    expect(ride!.distanceKm, greaterThan(0.1));
  });

  testWidgets('Ride History: Total distance aggregation, deletion recalculation, and persistence', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    expect(state.totalRideDistanceKm, equals(0.0));
    expect(state.totalRidesCount, equals(0));

    // Save Ride 1 (45.5 km)
    final r1 = RideRecord(
      id: 'r1',
      startTimestamp: DateTime(2026, 5, 1, 10, 0),
      endTimestamp: DateTime(2026, 5, 1, 11, 0),
      distanceKm: 45.5,
      durationSeconds: 3600,
      avgSpeedKmh: 45.5,
      topSpeedKmh: 95.0,
      startLocationName: 'Chennai',
      endLocationName: 'Chengalpattu',
      recordingType: 'automatic',
    );
    await state.saveRideRecord(r1);

    expect(state.totalRidesCount, equals(1));
    expect(state.totalRideDistanceKm, equals(45.5));

    // Save Ride 2 (32.2 km)
    final r2 = RideRecord(
      id: 'r2',
      startTimestamp: DateTime(2026, 5, 2, 8, 0),
      endTimestamp: DateTime(2026, 5, 2, 8, 45),
      distanceKm: 32.2,
      durationSeconds: 2700,
      avgSpeedKmh: 42.9,
      topSpeedKmh: 88.0,
      startLocationName: 'Chengalpattu',
      endLocationName: 'Tindivanam',
      recordingType: 'manual',
    );
    await state.saveRideRecord(r2);

    // Total distance = 45.5 + 32.2 = 77.7 km
    expect(state.totalRidesCount, equals(2));
    expect(state.totalRideDistanceKm, closeTo(77.7, 0.01));

    // Delete Ride 1
    await state.deleteRideRecord('r1');
    expect(state.totalRidesCount, equals(1));
    expect(state.totalRideDistanceKm, equals(32.2));

    // Verify recovery / reload from SharedPreferences
    final state2 = AppStateProvider(enableNativeGps: false);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 50));
    });
    // State2 restores saved rides
    expect(state2.totalRidesCount, equals(1));
    expect(state2.totalRideDistanceKm, equals(32.2));
  });

  testWidgets('Manual Ride Recording: Prevent duplicate recording when auto active', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    // Auto recording is running
    state.rideTrackingService.setBleConnectionState(true);
    final now = DateTime(2026, 5, 1, 10, 0, 0);
    state.feedGpsLocationForTesting(GpsPoint(latitude: 13.0827, longitude: 80.2707, speedKmh: 15.0, accuracyMeters: 5.0, timestamp: now));
    state.feedGpsLocationForTesting(GpsPoint(latitude: 13.0835, longitude: 80.2707, speedKmh: 25.0, accuracyMeters: 5.0, timestamp: now.add(const Duration(seconds: 2))));

    expect(state.isRideRecordingActive, isTrue);
    expect(state.rideTrackingService.isAutoRecording, isTrue);

    // Attempting manual start must fail cleanly
    final manualStarted = await state.startManualRide();
    expect(manualStarted, isFalse);

    // Stop auto ride
    await state.stopManualRide();
    expect(state.isRideRecordingActive, isFalse);

    // Now manual start succeeds
    final manualStarted2 = await state.startManualRide();
    expect(manualStarted2, isTrue);
    expect(state.rideTrackingService.isManualRecording, isTrue);

    // Cleanup
    await state.stopManualRide();
  });

  testWidgets('Settings & Theme: Dynamic Custom Theme System & 8 Presets', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    // Initial default is KTM Orange
    expect(state.accentColor, equals(KtmTheme.orange));
    expect(state.displayMode, equals(ThemeMode.dark));

    // 1. Change to Racing Red
    const red = Color(0xFFFF1E27);
    await state.setAccentColor(red);
    expect(state.accentColor, equals(red));
    expect(state.currentTheme.primaryColor, equals(red));

    // 2. Change to Custom Hex color (Electric Blue #00A2FF)
    final customBlue = KtmTheme.hexToColor('#00A2FF');
    await state.setAccentColor(customBlue);
    expect(state.accentColor, equals(const Color(0xFF00A2FF)));

    // 3. Reset to Default KTM Orange
    await state.resetAccentColor();
    expect(state.accentColor, equals(KtmTheme.orange));

    // 4. Display mode change
    await state.setDisplayMode(ThemeMode.system);
    expect(state.displayMode, equals(ThemeMode.system));
  });

  testWidgets('Settings & Preferences: Units & System Preferences Persistence', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);
    await tester.pump(const Duration(milliseconds: 50));

    // Defaults
    expect(state.speedUnit, equals('km/h'));
    expect(state.distanceUnit, equals('km'));
    expect(state.tempUnit, equals('°C'));
    expect(state.currencySymbol, equals('₹'));

    // Switch to Imperial
    await state.setSpeedUnit('mph');
    expect(state.speedUnit, equals('mph'));
    expect(state.distanceUnit, equals('mi'));

    // Switch temperature to Fahrenheit
    await state.setTempUnit('°F');
    expect(state.tempUnit, equals('°F'));

    // Change currency and preferences
    await state.setCurrencySymbol('\$');
    expect(state.currencySymbol, equals('\$'));

    await state.setAutoRideRecording(false);
    expect(state.autoRideRecording, isFalse);

    await state.setMinSpeedThreshold(15.0);
    expect(state.minSpeedThresholdKmh, equals(15.0));

    await state.setAutoStopDelayMinutes(10);
    expect(state.autoStopDelayMinutes, equals(10));
  });

  testWidgets('Bike Garage Persistence: Serialization and active bike sync', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    expect(state.bikes.length, greaterThanOrEqualTo(3));
    final initialBike = state.activeBike;
    expect(initialBike.id, isNotEmpty);

    // Add a new custom bike
    final newBike = BikeProfile(
      id: 'bike-custom-99',
      model: 'KTM 390 Adventure',
      year: '2025',
      nickname: 'Dakar King',
      odometer: 1200,
      fuelLevel: 85,
      batteryVoltage: 12.9,
      tftStatus: 'TFT Connected',
      tftVerified: true,
      deviceName: 'KTM_ADV_99',
    );

    state.addBike(newBike);
    expect(state.bikes.any((b) => b.id == 'bike-custom-99'), isTrue);

    // Select the new bike as active
    state.setActiveBike(newBike);
    expect(state.activeBike.id, equals('bike-custom-99'));
    expect(state.activeBike.nickname, equals('Dakar King'));

    // Update Odometer
    state.updateOdometer(1500);
    expect(state.activeBike.odometer, equals(1500));

    // Verify JSON serialization round-trip
    final json = newBike.toJson();
    final deserialized = BikeProfile.fromJson(json);
    expect(deserialized.id, equals(newBike.id));
    expect(deserialized.nickname, equals(newBike.nickname));
    expect(deserialized.odometer, equals(newBike.odometer));
  });

  testWidgets('Settings UI: Renders Clean Redesigned Categories without Section Letters or Subtitles and Navigates to Child Screens', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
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
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify clean header and categories
    expect(find.text('ACCOUNT & SETTINGS'), findsOneWidget);
    expect(find.text('THEME & DISPLAY'), findsOneWidget);
    expect(find.text('BIKE & RIDING'), findsOneWidget);
    expect(find.text('EXPENSES'), findsOneWidget);
    expect(find.text('DATA & BACKUP'), findsOneWidget);
    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);

    // Verify alphabetical prefixes and old banners are completely removed
    expect(find.text('A. APPEARANCE'), findsNothing);
    expect(find.text('B. APP PREFERENCES'), findsNothing);
    expect(find.text('C. BIKE & CONNECTIVITY'), findsNothing);
    expect(find.text('READY TO RIDE • PREFERENCES'), findsNothing);
    expect(find.text('Advanced Diagnostics'), findsNothing);

    // Verify individual cards exist cleanly
    expect(find.text('Theme & Display'), findsOneWidget);
    expect(find.text('Bluetooth & TFT Connection'), findsOneWidget);
    expect(find.text('GPS & Ride Recording'), findsOneWidget);
    expect(find.text('Units & Measurements'), findsOneWidget);
    expect(find.text('Sound & Haptic Feedback'), findsOneWidget);
    expect(find.text('Expenses & Fuel Preferences'), findsOneWidget);
    expect(find.text('Full Backup & Restore'), findsOneWidget);
    expect(find.text('Profile & Rider Account'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('About App'), findsOneWidget);

    // Navigate to Theme & Display
    await tester.tap(find.text('Theme & Display'));
    await tester.pumpAndSettle();
    expect(find.text('THEME & DISPLAY'), findsWidgets);
    expect(find.text('LIVE PREVIEW'), findsOneWidget);
    expect(find.text('RACING ACCENT PRESETS'), findsOneWidget);
    expect(find.text('KTM Orange'), findsWidgets);
  });

  testWidgets('Permission Health Screen: Renders live permission status and actions', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStateProvider>.value(value: state),
        ],
        child: MaterialApp(
          theme: state.currentTheme,
          home: const PermissionHealthScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('PERMISSION HEALTH'), findsOneWidget);
    expect(find.text('Bluetooth & Nearby Devices'), findsOneWidget);
    expect(find.text('GPS Location'), findsOneWidget);
    expect(find.text('Background Location'), findsOneWidget);
    expect(find.text('Motorcycle Screen Sync'), findsOneWidget);
  });

  testWidgets('13. DashboardScreen: Permanent text-only greeting with dynamic rider name and Ready to Race.', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Alex'});
    final state = AppStateProvider(enableNativeGps: false);
    await state.setRiderName('Alex');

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
    await tester.pump(const Duration(milliseconds: 700));

    // Subtle greeting is visible and Ready to Race is removed
    expect(find.textContaining('WELCOME, '), findsOneWidget);
    expect(find.text('Ready to Race.'), findsNothing);

    // Old greeting popups and banners are completely removed
    expect(find.text('Hey, Alex! 👋'), findsNothing);
    expect(find.text('Ready for your next ride?'), findsNothing);
    expect(find.text('Hey Rider! 👋'), findsNothing);

    // Dynamic update test: changing rider name updates the greeting
    await state.setRiderName('Sriram N');
    await tester.pump();
    expect(find.textContaining('SRIRAM N'), findsOneWidget);

    state.dispose();
  });

  testWidgets('14. DashboardScreen: Header branding has RIDER and Bluetooth status pill toggles Disconnected/Connected without separate Connect button', (WidgetTester tester) async {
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
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Header branding displays READY TO NAVIGATE
    expect(find.text('READY TO NAVIGATE'), findsWidgets);

    // 2. Separate Connect button is removed
    expect(find.text('Connect'), findsNothing);

    // 3. When Disconnected: Status is Disconnected (grey indicator)
    expect(find.text('Disconnected'), findsOneWidget);

    // 4. Genuine connection transition: Status changes to TFT Connected (green indicator)
    state.bluetoothService.setConnectedForTesting(true);
    state.navigationService.setBccuStateForTesting('CONNECTED');
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('TFT Connected'), findsOneWidget);
    expect(find.text('Disconnected'), findsNothing);

    // 5. When disconnected, automatically returns to Disconnected
    state.bluetoothService.setConnectedForTesting(false);
    state.navigationService.setBccuStateForTesting('DISCONNECTED');
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Disconnected'), findsOneWidget);
    expect(find.text('TFT Connected'), findsNothing);

    state.dispose();
  });

  testWidgets('15. NavigationScreen: Header displays only MAP and feedback button with GoogleMap', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(
          home: NavigationScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Header displays GOOGLE MAPS (no READY TO RIDE)
    expect(find.text('GOOGLE MAPS'), findsOneWidget);
    expect(find.text('READY TO RIDE'), findsNothing);
    expect(find.text('VIBE'), findsNothing);

    // 2. Google Maps Continuation button
    expect(find.text('Continue in Google Maps'), findsOneWidget);

    // 3. Real GoogleMap widget is present
    expect(find.byType(GoogleMap), findsOneWidget);
  });

  testWidgets('16. KtmBottomNavigationBar: Fluid curved animated bar with jumping bubble and 5 items', (WidgetTester tester) async {
    int selectedTab = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: KtmBottomNavigationBar(
              currentIndex: selectedTab,
              onTabSelected: (idx) {
                setState(() => selectedTab = idx);
              },
              accentColor: KtmTheme.orange,
            ),
          ),
        ),
      ),
    );

    // 5 tabs present in requested order: Garage (0), Map (1), Home (2), Expenses (3), Profile (4)
    expect(find.text('Garage'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Verify icons exist with uniform 24dp size
    final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home_outlined));
    expect(homeIcon.size, equals(24));
    final mapIcon = tester.widget<Icon>(find.byIcon(Icons.map_outlined));
    expect(mapIcon.size, equals(24));

    // Custom curved painter exists
    expect(find.byType(CustomPaint), findsWidgets);

    // Tap tab 1 (Map)
    await tester.tap(find.text('Map'));
    await tester.pump();
    expect(selectedTab, equals(1));

    // Settle animation
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.map_rounded), findsOneWidget);
  });

  testWidgets('17. Antigravity Voice Assistant: Tamil default, turn prompt generation and state persistence', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final voice = VoiceAssistantService();

    expect(voice.isEnabled, isTrue);
    expect(voice.language, equals('ta-IN'));
    expect(voice.isTamil, isTrue);

    // Switch language to English
    await voice.setLanguage('en-US');
    expect(voice.language, equals('en-US'));
    expect(voice.isTamil, isFalse);

    // Switch back to Tamil
    await voice.setLanguage('ta-IN');
    expect(voice.isTamil, isTrue);

    // Speed rate
    await voice.setSpeechRate(1.2);
    expect(voice.speechRate, equals(1.2));

    // Turn prompt verification
    await voice.announceTurn(direction: 'left', distance: '100 m', road: 'MG Road');
    await voice.announceSpeedWarning(85, 70);
    await voice.announceLowFuel(12);
    await voice.announceBikeConnected('KTM Duke 160');

    // Toggle off
    await voice.setEnabled(false);
    expect(voice.isEnabled, isFalse);
    voice.dispose();
  });

  testWidgets('18. VoiceAssistantSettingsScreen: Renders clean AI Voice Companion, languages, and audio test button', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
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
          home: const VoiceAssistantSettingsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Check UI elements
    expect(find.text('VOICE ASSISTANT'), findsOneWidget);
    expect(find.text('AI VOICE ASSISTANT'), findsOneWidget);
    expect(find.text('தமிழ் (India)'), findsOneWidget);
    expect(find.text('English (International)'), findsOneWidget);
    expect(find.text('TEST VOICE AUDIO'), findsOneWidget);

    // Tap Audio Test button
    await tester.tap(find.text('TEST VOICE AUDIO'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Playing voice test audio...'), findsOneWidget);
    state.dispose();
  });

  testWidgets('19. NavigationScreen: Quick voice pill is removed from map header', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStateProvider>.value(value: state),
        ],
        child: MaterialApp(
          theme: state.currentTheme,
          home: const NavigationScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Header has GOOGLE MAPS and voice pill is removed
    expect(find.text('GOOGLE MAPS'), findsOneWidget);
    expect(find.text('தமிழ் Voice'), findsNothing);
    expect(find.text('Voice ON'), findsNothing);
    expect(find.text('Mute'), findsNothing);

    state.dispose();
  });

  testWidgets('20. Direct Startup: App launches directly into MainShell without SplashScreen', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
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
          home: const MainShell(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verify MainShell and Dashboard are active immediately
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(DashboardScreen), findsOneWidget);

    state.dispose();
  });

  test('Automatic Ride Recording: Triggers only when both Navigation and Bluetooth are active', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    // Initial state: Neither is active
    expect(state.isNavigationSessionActive, isFalse);
    expect(state.isBtConnected, isFalse);
    expect(state.rideTrackingService.isRecording, isFalse);

    // Step 1: Start navigation only (Bluetooth still disconnected)
    await state.startNavigationSession('Kallakurichi to Chennai');
    expect(state.isNavigationSessionActive, isTrue);
    expect(state.activeDestination, 'Kallakurichi to Chennai');
    // Must NOT start recording because Bluetooth is not connected
    expect(state.rideTrackingService.isRecording, isFalse);

    // Step 2: Now connect Bluetooth -> Both conditions met -> Auto-recording begins!
    state.navigationService.setBccuStateForTesting('CONNECTED');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(state.isBtConnected, isTrue);
    expect(state.rideTrackingService.isRecording, isTrue);

    // Step 3: Temporary Bluetooth disconnect must NOT erase or cancel the active ride
    state.navigationService.setBccuStateForTesting('DISCONNECTED');
    expect(state.isBtConnected, isFalse);
    expect(state.rideTrackingService.isRecording, isTrue); // Continues active recording

    // Step 4: Reconnect Bluetooth
    state.navigationService.setBccuStateForTesting('CONNECTED');
    expect(state.isBtConnected, isTrue);

    // Add GPS movement samples
    final now = DateTime.now();
    state.rideTrackingService.processGpsSample(
      GpsPoint(
        latitude: 11.7380,
        longitude: 78.9639,
        speedKmh: 45.0,
        accuracyMeters: 5.0,
        timestamp: now,
      ),
    );
    state.rideTrackingService.processGpsSample(
      GpsPoint(
        latitude: 11.7580,
        longitude: 78.9839,
        speedKmh: 52.0,
        accuracyMeters: 4.0,
        timestamp: now.add(const Duration(minutes: 5)),
      ),
    );
    expect(state.rideTrackingService.currentDistanceKm, greaterThan(0.05));

    final initialRideCount = state.rideRecords.length;

    // Step 5: Navigation ends -> Ride is finalized and saved automatically
    await state.stopNavigationSession();
    expect(state.isNavigationSessionActive, isFalse);
    expect(state.rideTrackingService.isRecording, isFalse);
    expect(state.rideRecords.length, equals(initialRideCount + 1));
    expect(state.rideRecords.first.endLocationName, 'Chennai');
  });

  test('Automatic Ride Recording: Discards trivial 0m / cancelled sessions', () async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);
    addTearDown(state.dispose);

    state.navigationService.setBccuStateForTesting('CONNECTED');
    expect(state.isBtConnected, isTrue);

    // Start navigation
    await state.startNavigationSession('Quick Cancel');
    expect(state.rideTrackingService.isRecording, isTrue);

    final initialCount = state.rideRecords.length;

    // Immediately stop navigation without any GPS movement (<0.05 km)
    await state.stopNavigationSession();

    expect(state.rideTrackingService.isRecording, isFalse);
    // Trivial session was discarded, rides count did not increase
    expect(state.rideRecords.length, equals(initialCount));
  });

  testWidgets('NavigationScreen: Search triggers navigation and displays Active Navigation banner with END button', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    const navChannel = MethodChannel('com.readytonavigate.app/navigation');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(navChannel, (call) async {
      if (call.method == 'isBatteryOptimizationIgnored') return true;
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(navChannel, null);
    });
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: const MaterialApp(home: NavigationScreen()),
      ),
    );

    expect(find.text('GOOGLE MAPS'), findsOneWidget);
    expect(find.text('Search destination...'), findsOneWidget);
    expect(find.text('Saved Places'), findsOneWidget);
    expect(find.byType(GoogleMap), findsOneWidget);
    expect(find.text('ACTIVE NAVIGATION'), findsNothing);

    // Enter destination into search field
    await tester.enterText(find.byType(TextField), 'Ooty Hills');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // Tap Start Navigation button to start active navigation
    expect(find.text('Start Navigation'), findsOneWidget);
    await tester.ensureVisible(find.text('Start Navigation'));
    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();

    expect(find.text('Continue Without Bluetooth'), findsOneWidget);
    await tester.ensureVisible(find.text('Continue Without Bluetooth'));
    await tester.tap(find.text('Continue Without Bluetooth'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Continue Without Bluetooth'), findsNothing);

    if (find.text('Continue').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    // Verify navigation is active without intrusive overlay card
    expect(state.isNavigationSessionActive, isTrue);
    expect(state.activeDestination, 'Ooty Hills');
    expect(find.text('ACTIVE NAVIGATION'), findsNothing);

    // End navigation session
    await state.stopNavigationSession();
    await tester.pumpAndSettle();

    expect(state.isNavigationSessionActive, isFalse);
    expect(find.text('ACTIVE NAVIGATION'), findsNothing);

    state.dispose();
  });

  testWidgets('21. BluetoothScreen: Simplified interface, KTM-only discovery, and clean status row', (WidgetTester tester) async {
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: MaterialApp(
          theme: state.currentTheme,
          home: const BluetoothScreen(),
        ),
      ),
    );

    // Verify Title & RETRY button
    expect(find.text('BLUETOOTH'), findsWidgets);
    expect(find.text('RETRY'), findsOneWidget);

    // Verify Primary Scan Button
    expect(find.text('SCAN BLUETOOTH'), findsOneWidget);

    // Verify Section Header
    expect(find.text('DISCOVERED KTM MOTORCYCLES'), findsOneWidget);

    // Verify no hardcoded mock bike (KTM3336), no MAC address, and no numerical RSSI
    expect(find.text('KTM3336'), findsNothing);
    expect(find.text('33:35:32:39:33:36'), findsNothing);
    expect(find.text('-50'), findsNothing);

    // Tap SCAN BLUETOOTH
    await tester.tap(find.text('SCAN BLUETOOTH'));
    await tester.pump();

    // Verify Scanning state
    expect(state.isScanning, isTrue);
    expect(find.text('STOP SCAN'), findsOneWidget);

    // Stop scan
    await tester.tap(find.text('STOP SCAN'));
    await tester.pump();
    expect(state.isScanning, isFalse);
    expect(find.text('SCAN BLUETOOTH'), findsOneWidget);

    // Verify Help dialog
    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pumpAndSettle();
    expect(find.text('KTM Pairing Guide'), findsOneWidget);
    expect(find.text('GOT IT'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pumpAndSettle();

    state.dispose();
  });

  testWidgets('22. DashboardScreen: Floating circular microphone button rendered at bottom-right above bottom nav', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
        ],
        child: MaterialApp(
          theme: state.currentTheme,
          home: Scaffold(
            body: DashboardScreen(onNavigateToTab: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify FloatingVoiceMicButton is present
    expect(find.byType(FloatingVoiceMicButton), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);

    // Tap mic button to open VoiceAssistantBottomSheet
    await tester.tap(find.byType(FloatingVoiceMicButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify compact bottom sheet opened with READY TO NAVIGATE VOICE ASSISTANT header
    expect(find.text('READY TO NAVIGATE VOICE ASSISTANT'), findsOneWidget);
    expect(find.text('Tap mic to speak'), findsOneWidget);

    state.dispose();
  });

  test('23. VoiceAssistantEngine: Multilingual NLU parsing for Fuel, Expenses, Maintenance, ODO, and Questions', () {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    // 1. Tamil Fuel Command
    final fuelTamil = VoiceAssistantEngine.parse('இன்னைக்கு 10 லிட்டர் பெட்ரோல் போட்டேன்', state);
    expect(fuelTamil.type, VoiceIntentType.fuel);
    expect(fuelTamil.litres, 10.0);
    expect(fuelTamil.confirmationItems.containsKey('Quantity'), isTrue);

    // 2. English Fuel Command
    final fuelEnglish = VoiceAssistantEngine.parse('Today I filled petrol for 1000 rupees', state);
    expect(fuelEnglish.type, VoiceIntentType.fuel);
    expect(fuelEnglish.amount, 1000.0);

    // 3. Tamil Expense Command
    final expenseTamil = VoiceAssistantEngine.parse('இன்னைக்கு engine oil change பண்ணேன். 850 ரூபாய் செலவு ஆச்சு', state);
    expect(expenseTamil.type, VoiceIntentType.expense);
    expect(expenseTamil.category, 'Engine Oil');
    expect(expenseTamil.amount, 850.0);

    // 4. Tamil Maintenance Reminder
    final maintTamil = VoiceAssistantEngine.parse('அடுத்த 500 kilometresல oil change reminder வை', state);
    expect(maintTamil.type, VoiceIntentType.maintenance);
    expect(maintTamil.odometerKm, state.activeBike.odometer + 500);

    // 5. ODO Command
    final odoCmd = VoiceAssistantEngine.parse('என்னோட current ODO 14350', state);
    expect(odoCmd.type, VoiceIntentType.odometer);
    expect(odoCmd.odometerKm, 14350);

    // 6. Query Command
    final queryCmd = VoiceAssistantEngine.parse('இந்த மாதம் எவ்வளவு fuel செலவு பண்ணியிருக்கேன்?', state);
    expect(queryCmd.type, VoiceIntentType.query);
    expect(queryCmd.answer, isNotEmpty);

    // 7. Language detection across Indian languages
    expect(VoiceAssistantEngine.detectLanguage('இன்னைக்கு பெட்ரோல்'), contains('Tamil'));
    expect(VoiceAssistantEngine.detectLanguage('आज 10 लीटर पेट्रोल डाला'), contains('Hindi'));
    expect(VoiceAssistantEngine.detectLanguage('ഇന്ന് 10 ലിറ്റർ പെട്രോൾ അടിച്ചു'), contains('Malayalam'));
    expect(VoiceAssistantEngine.detectLanguage('ಇವತ್ತು 10 ಲೀಟರ್ ಪೆಟ್ರೋಲ್ ಹಾಕಿಸಿದೆ'), contains('Kannada'));
    expect(VoiceAssistantEngine.detectLanguage('ఈరోజు 10 లీటర్ల పెట్రోల్ కొట్టించాను'), contains('Telugu'));
    expect(VoiceAssistantEngine.detectLanguage('আজ 10 লিটার পেট্রোল ভরলাম'), contains('Bengali'));

    state.dispose();
  });

  testWidgets('24. Service Reminder Advance Warning: Editable custom KM dialog and preset chips', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: state),
        ],
        child: MaterialApp(
          theme: state.currentTheme,
          home: const CostsPreferencesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SERVICE REMINDER ADVANCE WARNING'), findsOneWidget);
    expect(find.text('500 km'), findsWidgets);

    // Tap 300 km preset chip
    await tester.tap(find.text('300 km'));
    await tester.pumpAndSettle();
    expect(state.reminderThresholdKm, 300);

    // Tap the edit button to open custom numeric dialog
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(find.text('SERVICE WARNING DISTANCE'), findsOneWidget);
    expect(find.text('SAVE'), findsOneWidget);

    // Enter custom 450 km and save
    await tester.enterText(find.byType(TextField), '450');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();

    expect(state.reminderThresholdKm, 450);

    state.dispose();
  });

  testWidgets('25. KTM Angular Motorsport Design System & Strict KTM BLE Filtering', (WidgetTester tester) async {
    // 1. Verify KtmAngularShapeBorder geometry
    const border = KtmAngularShapeBorder(
      cutLength: 14.0,
      side: BorderSide(color: Colors.orange, width: 1.0),
      hasLeftAccent: true,
      leftAccentColor: Colors.orange,
    );
    final rect = const Rect.fromLTWH(0, 0, 200, 100);
    final outerPath = border.getOuterPath(rect);
    expect(outerPath, isNotNull);
    expect(border.scale(2.0), isA<KtmAngularShapeBorder>());

    // 2. Verify BondedDeviceInfo.isKtmName normalization and strict filtering
    expect(BondedDeviceInfo.isKtmName('KTM3336'), isTrue);
    expect(BondedDeviceInfo.isKtmName('ktm3336'), isTrue);
    expect(BondedDeviceInfo.isKtmName('KTM 3336'), isTrue);
    expect(BondedDeviceInfo.isKtmName('KTM Duke 390'), isTrue);
    expect(BondedDeviceInfo.isKtmName('KTM RC 200'), isTrue);
    expect(BondedDeviceInfo.isKtmName('KTM Adventure 390'), isTrue);
    expect(BondedDeviceInfo.isKtmName('JODU3336'), isTrue);
    expect(BondedDeviceInfo.isKtmName('KTM MY RIDE'), isTrue);

    // Non-KTM devices MUST return false
    expect(BondedDeviceInfo.isKtmName('Sony WH-1000XM4'), isFalse);
    expect(BondedDeviceInfo.isKtmName('AirPods Pro'), isFalse);
    expect(BondedDeviceInfo.isKtmName('Mi Smart Band 7'), isFalse);
    expect(BondedDeviceInfo.isKtmName('Living Room TV'), isFalse);
    expect(BondedDeviceInfo.isKtmName('Generic BLE Sensor'), isFalse);

    // 3. Render Angular UI Components in Widget Tree
    await tester.pumpWidget(
      MaterialApp(
        theme: KtmTheme.darkTheme,
        home: Scaffold(
          body: Column(
            children: [
              const KtmAngularSectionHeader(title: 'DISCOVERED MOTORCYCLES'),
              KtmAngularCard(
                hasLeftAccent: true,
                child: const Text('KTM3336'),
              ),
              KtmAngularButton(
                label: 'STOP SCANNING',
                icon: Icons.refresh,
                onPressed: () {},
              ),
              const KtmAngularPanel(
                child: Text('HERO BIKE PANEL'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('DISCOVERED MOTORCYCLES'), findsOneWidget);
    expect(find.text('KTM3336'), findsOneWidget);
    expect(find.text('STOP SCANNING'), findsOneWidget);
    expect(find.text('HERO BIKE PANEL'), findsOneWidget);
  });

  testWidgets('26. DataBackupScreen: Download and Upload/Import Dataset Options', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppStateProvider(enableNativeGps: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: state,
        child: MaterialApp(
          theme: state.currentTheme,
          home: const DataBackupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify backup & restore headers
    expect(find.text('USER APPLICATION DATA STATUS'), findsNothing);
    expect(find.textContaining('Complete your user data backup.'), findsOneWidget);
    expect(find.text('FULL APPLICATION BACKUP'), findsOneWidget);
    expect(find.text('RESTORE DATASET'), findsOneWidget);

    // 2. Verify Upload actions & Test Paste JSON Upload Dialog
    expect(find.text('SELECT FILE'), findsOneWidget);
    expect(find.text('PASTE JSON'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PASTE JSON'));
    await tester.pumpAndSettle();
    expect(find.text('Paste JSON Dataset'), findsOneWidget);
    expect(find.text('RESTORE DATA'), findsOneWidget);

    // Enter sample ride backup JSON
    final sampleBackup = '''
    {
      "rides": [
        {
          "id": "ride_backup_99",
          "title": "Chennai → Mahabalipuram",
          "startLocationName": "Chennai",
          "endLocationName": "Mahabalipuram",
          "startTime": "2026-11-01T10:00:00.000",
          "endTime": "2026-11-01T11:00:00.000",
          "durationSeconds": 3600,
          "distanceKm": 54.2,
          "avgSpeedKmh": 54.2,
          "maxSpeedKmh": 88.0,
          "routePoints": []
        }
      ],
      "fuel": [
        {
          "id": "fuel_backup_99",
          "liters": 10.0,
          "cost": 1050.0,
          "odometerKm": 1200.0,
          "date": "2026-11-01T10:00:00.000"
        }
      ]
    }
    ''';

    await tester.enterText(find.byType(TextField), sampleBackup);
    await tester.tap(find.text('RESTORE DATA'));
    await tester.pumpAndSettle();

    // Verify imported data reflected in state
    expect(state.rideRecords.any((r) => r.id == 'ride_backup_99'), isTrue);
    expect(state.fuelEntries.any((f) => f.id == 'fuel_backup_99'), isTrue);

    // 3. Verify Full Backup option
    expect(find.text('GENERATE FULL BACKUP (JSON)'), findsOneWidget);
    expect(find.text('COPY JSON TO CLIPBOARD'), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsWidgets);

    // Verify Download action triggers
    await tester.tap(find.text('GENERATE FULL BACKUP (JSON)'));
    await tester.pump();

    state.dispose();
  });
}

