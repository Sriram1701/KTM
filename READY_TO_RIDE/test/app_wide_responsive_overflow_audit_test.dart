// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/add_expense_screen.dart';
import 'package:ktm_vibe/screens/add_fuel_screen.dart';
import 'package:ktm_vibe/screens/add_maintenance_screen.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/screens/costs_screen.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/diagnostics_screen.dart';
import 'package:ktm_vibe/screens/emergency_sos_screen.dart';
import 'package:ktm_vibe/screens/fuel_expenses_screen.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/main_shell.dart';
import 'package:ktm_vibe/screens/monthly_summary_screen.dart';
import 'package:ktm_vibe/screens/navigation_screen.dart';
import 'package:ktm_vibe/screens/ride_history_screen.dart';
import 'package:ktm_vibe/screens/ride_mode_screen.dart';
import 'package:ktm_vibe/screens/saved_places_screen.dart';
import 'package:ktm_vibe/screens/service_reminder_screen.dart';
import 'package:ktm_vibe/screens/settings_screen.dart';
import 'package:ktm_vibe/screens/support_dashboard_screen.dart';
import 'package:ktm_vibe/screens/utilities_screen.dart';
import 'package:ktm_vibe/screens/weather_screen.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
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

  Widget buildTestScreen(Widget child, {double textScaleFactor = 1.0}) {
    return ChangeNotifierProvider<AppStateProvider>(
      create: (_) => AppStateProvider(),
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(textScaleFactor),
            size: const Size(390, 844),
          ),
          child: child,
        ),
      ),
    );
  }

  group('READY TO NAVIGATE – CHANGE 5: Responsive Layout & Overflow Audit', () {
    final screens = <String, Widget Function()>{
      'MainShell': () => const MainShell(),
      'DashboardScreen': () => DashboardScreen(onNavigateToTab: (_) {}),
      'NavigationScreen': () => const NavigationScreen(),
      'GarageScreen': () => const GarageScreen(),
      'CostsScreen': () => const CostsScreen(),
      'SettingsScreen': () => const SettingsScreen(),
      'BluetoothScreen': () => const BluetoothScreen(),
      'DiagnosticsScreen': () => const DiagnosticsScreen(),
      'SavedPlacesScreen': () => const SavedPlacesScreen(),
      'EmergencySosScreen': () => const EmergencySosScreen(),
      'FuelExpensesScreen': () => const FuelExpensesScreen(),
      'RideHistoryScreen': () => const RideHistoryScreen(),
      'RideModeScreen': () => const RideModeScreen(),
      'ServiceReminderScreen': () => const ServiceReminderScreen(),
      'SupportDashboardScreen': () => const SupportDashboardScreen(),
      'UtilitiesScreen': () => const UtilitiesScreen(),
      'WeatherScreen': () => const WeatherScreen(),
      'MonthlySummaryScreen': () => const MonthlySummaryScreen(),
      'AddExpenseScreen': () => const AddExpenseScreen(),
      'AddFuelScreen': () => const AddFuelScreen(),
      'AddMaintenanceScreen': () => const AddMaintenanceScreen(),
    };

    final testConfigurations = <String, Size>{
      'Small (320x568)': const Size(320, 568),
      'Standard (390x844)': const Size(390, 844),
      'Large (412x915)': const Size(412, 915),
    };

    for (final config in testConfigurations.entries) {
      for (final screenEntry in screens.entries) {
        testWidgets(
          'Screen [${screenEntry.key}] at ${config.key} with 1.0x & 1.5x scale',
          (tester) async {
            await tester.binding.setSurfaceSize(config.value);

            // Test normal scaling (1.0x)
            await tester.pumpWidget(
              buildTestScreen(screenEntry.value(), textScaleFactor: 1.0),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));

            // Test large accessibility font scaling (1.5x)
            await tester.pumpWidget(
              buildTestScreen(screenEntry.value(), textScaleFactor: 1.5),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));
          },
        );
      }
    }
  });
}
