import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/map_place.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/add_fuel_screen.dart';
import 'package:ktm_vibe/services/ai_riding_companion.dart';
import 'package:ktm_vibe/services/places_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Priority 2 Step 2D Regression Tests', () {
    test('AppStateProvider selectedMonth defaults to current month and year', () {
      final state = AppStateProvider(enableNativeGps: false);
      final now = DateTime.now();

      expect(state.selectedMonth.year, equals(now.year));
      expect(state.selectedMonth.month, equals(now.month));

      state.dispose();
    });

    testWidgets('AddFuelScreen displays Full Tank Refill toggle', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: state,
          child: const MaterialApp(
            home: AddFuelScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const Key('add_fuel_full_tank_switch'));
      expect(toggleFinder, findsOneWidget);
      expect(find.text('Full Tank Refill'), findsOneWidget);

      state.dispose();
    });

    test('PlacesService.isPlaceSaved distinguishes same name in different cities', () async {
      final placesService = PlacesService();
      final chennaiHospital = MapPlace(
        id: 'apollo-chn',
        name: 'Apollo Hospital',
        address: 'Greams Road, Chennai',
        latitude: 13.0631,
        longitude: 80.2516,
      );
      final maduraiHospital = MapPlace(
        id: 'apollo-mdu',
        name: 'Apollo Hospital',
        address: 'KK Nagar, Madurai',
        latitude: 9.9301,
        longitude: 78.1462,
      );

      await placesService.savePlace(chennaiHospital);

      expect(placesService.isPlaceSaved(chennaiHospital), isTrue);
      expect(placesService.isPlaceSaved(maduraiHospital), isFalse);
    });

    test('AiRidingCompanionEngine does not mutate serviceReminders order', () {
      final state = AppStateProvider(enableNativeGps: false);
      final originalIds = state.serviceReminders.map((r) => r.id).toList();

      final answer = AiRidingCompanionEngine.generateAnswer(
        query: 'When is my next service due?',
        lowerQuery: 'when is my next service due?',
        language: 'English',
        state: state,
      );

      expect(answer, isNotEmpty);
      expect(state.serviceReminders.map((r) => r.id).toList(), equals(originalIds));

      state.dispose();
    });
  });
}
