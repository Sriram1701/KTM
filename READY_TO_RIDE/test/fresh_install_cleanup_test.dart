import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/garage_screen.dart';
import 'package:ktm_vibe/screens/support_dashboard_screen.dart';
import 'package:ktm_vibe/services/places_service.dart';
import 'package:ktm_vibe/services/remote_support_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/navigation'),
      (MethodCall call) async {
        if (call.method == 'getBccuState') {
          return {'state': 'DISCONNECTED', 'deviceAddress': '', 'deviceName': '', 'bikeId': ''};
        }
        if (call.method == 'queryActiveNavigation') {
          return {'navigationActive': false};
        }
        return true;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.readytonavigate.app/bluetooth'),
      (MethodCall call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.readytonavigate.app/navigation_events'),
      MockStreamHandler.inline(onListen: (args, sink) {}),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('com.readytonavigate.app/bccu_events'),
      MockStreamHandler.inline(onListen: (args, sink) {}),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Fresh install has empty service reminders, zero interested-rider count, empty places, and neutral BikeProfile.fromJson', () async {
    final appState = AppStateProvider(enableNativeGps: false);
    await Future<void>.delayed(const Duration(milliseconds: 60));

    expect(appState.serviceReminders, isEmpty);
    expect(appState.mapInterestedRidersCount, equals(0));
    expect(appState.totalRidesCount, equals(0));
    expect(appState.fuelEntries, isEmpty);
    expect(appState.expenseEntries, isEmpty);
    expect(appState.maintenanceEntries, isEmpty);

    await PlacesService().loadSavedPlaces();
    expect(PlacesService().savedPlaces, isEmpty);

    final support = RemoteSupportService();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(support.allTickets, isEmpty);

    final emptyJsonBike = BikeProfile.fromJson({});
    expect(emptyJsonBike.id, equals('unregistered'));
    expect(emptyJsonBike.model, isEmpty);
    expect(emptyJsonBike.nickname, isEmpty);
    expect(emptyJsonBike.odometer, equals(0));
    expect(emptyJsonBike.batteryVoltage, equals(0.0));

    appState.dispose();
  });

  testWidgets('GarageScreen Add Bike dialog uses neutral hint instead of Trail Blazer and SupportDashboardScreen has no Reset Sample button', (tester) async {
    final appState = (await tester.runAsync(() async {
      final s = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      return s;
    }))!;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: const MaterialApp(home: GarageScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Open Add New Bike dialog
    final addButton = find.byIcon(Icons.add).first;
    await tester.tap(addButton);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Trail Blazer'), findsNothing);
    expect(find.text('Enter bike nickname'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: SupportDashboardScreen()),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Reset Sample Test Reports'), findsNothing);

    appState.dispose();
  });

  test('Existing user bikes, rider profile, reminders, saved places, and failed import rollback remain protected', () async {
    final existingBike = BikeProfile(
      id: 'bike-real-1',
      model: 'KTM 390 Duke',
      year: '2024',
      nickname: 'My Orange Rocket',
      odometer: 4321,
      fuelLevel: 85,
      batteryVoltage: 12.7,
      tftStatus: 'Connected',
      tftVerified: true,
      deviceName: 'KTM_390_DUKE',
    );
    final existingReminder = ServiceReminder(
      id: 'rem-real-1',
      title: 'Custom Chain Lube',
      taskType: 'chain_lube',
      intervalKm: 500,
      intervalDays: 15,
      dueOdometer: 4821,
      status: 'Due in 500 km',
      urgent: false,
      percentage: 0.5,
    );
    final existingPlace = MapPlace(
      id: 'place-real-1',
      name: 'Home Base',
      address: 'Chennai',
      latitude: 13.08,
      longitude: 80.27,
      category: 'Home',
    );

    SharedPreferences.setMockInitialValues({
      'ktm_rider_name': 'Sriram',
      'ktm_garage_bikes_v1': jsonEncode([existingBike.toJson()]),
      'ktm_active_bike_id_v1': 'bike-real-1',
      'ktm_service_reminders_v2': jsonEncode([existingReminder.toJson()]),
      'ktm_saved_places_v1': jsonEncode([existingPlace.toJson()]),
    });

    final appState = AppStateProvider(enableNativeGps: false);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await PlacesService().loadSavedPlaces();

    expect(appState.riderName, equals('Sriram'));
    expect(appState.bikes.length, equals(1));
    expect(appState.bikes.first.nickname, equals('My Orange Rocket'));
    expect(appState.serviceReminders.length, equals(1));
    expect(appState.serviceReminders.first.title, equals('Custom Chain Lube'));
    expect(PlacesService().savedPlaces.length, equals(1));
    expect(PlacesService().savedPlaces.first.name, equals('Home Base'));

    // Malformed import that modifies bikes first and then fails in savedPlaces (invalid latitude type)
    final failingBackup = jsonEncode({
      'profile': {'riderName': 'Corrupted'},
      'bikes': [
        {'id': 'bike-bad', 'model': 'Bad', 'nickname': 'Bad'},
      ],
      'savedPlaces': [
        {'id': 'p-bad', 'name': 'Bad', 'latitude': 'not-a-double'},
      ],
    });

    expect(
      () => appState.importDatasetFromJson(failingBackup, mode: BackupImportMode.overwrite),
      throwsA(anything),
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));

    // In-memory and SharedPreferences must both remain untouched
    expect(appState.riderName, equals('Sriram'));
    expect(appState.bikes.length, equals(1));
    expect(appState.bikes.first.id, equals('bike-real-1'));
    expect(PlacesService().savedPlaces.length, equals(1));
    expect(PlacesService().savedPlaces.first.id, equals('place-real-1'));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ktm_rider_name'), equals('Sriram'));
    expect(prefs.getString('ktm_garage_bikes_v1'), contains('bike-real-1'));
    expect(prefs.getString('ktm_garage_bikes_v1'), isNot(contains('bike-bad')));

    appState.dispose();
  });
}
