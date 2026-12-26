import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/bluetooth_screen.dart';
import 'package:ktm_vibe/services/ai_backend_service.dart';
import 'package:ktm_vibe/services/voice_assistant_engine.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('READY TO NAVIGATE: Home Screen & AI Companion Upgrade Tests', () {
    test('1. Model-year display formatting strips year suffix from UI display', () {
      final bike1 = BikeProfile(
        id: '1',
        model: 'KTM Duke 160',
        year: '2025',
        nickname: 'The Beast',
        odometer: 12500,
        fuelLevel: 80,
        batteryVoltage: 12.8,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_BT_1',
      );
      expect(bike1.displayModel, 'KTM Duke 160');

      final bikeWithParens = bike1.copyWith(model: 'KTM Duke 160 (2025)');
      expect(bikeWithParens.displayModel, 'KTM Duke 160');

      final bike2 = bike1.copyWith(model: 'KTM 390 Duke 2024');
      expect(bike2.displayModel, 'KTM 390 Duke');

      final bike3 = bike1.copyWith(model: 'KTM 250 Adventure');
      expect(bike3.displayModel, 'KTM 250 Adventure');
    });

    testWidgets('2. Personalized Profile Greeting on Home Screen and Tagline', (WidgetTester tester) async {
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
      await tester.pump(const Duration(milliseconds: 400));

      // 1. Header shows READY TO NAVIGATE branding
      final greetingCard = find.byKey(const Key('rider_greeting_card'));
      expect(find.descendant(of: greetingCard, matching: find.text('READY TO NAVIGATE')), findsOneWidget);

      // 2. Default greeting when no name is set
      expect(find.descendant(of: greetingCard, matching: find.text('WELCOME, RIDER')), findsOneWidget);
      expect(find.text('READY TO RACE'), findsNothing);

      // 3. Model displayed without year
      expect(find.text('KTM Duke 160'), findsOneWidget);
      expect(find.text('KTM Duke 160 (2025)'), findsNothing);

      // 4. Setup card is completely removed from Home Screen
      expect(find.text('SETUP'), findsNothing);
      expect(find.text('Configure your READY TO NAVIGATE experience'), findsNothing);

      // 5. Update to personalized name "Sri"
      await state.setRiderName('Sri');
      await tester.pump();
      expect(find.descendant(of: greetingCard, matching: find.text('WELCOME, SRI')), findsOneWidget);

      // 6. Update to personalized name "Arun"
      await state.setRiderName('Arun');
      await tester.pump();
      expect(find.descendant(of: greetingCard, matching: find.text('WELCOME, ARUN')), findsOneWidget);
    });

    testWidgets('3. Bluetooth Permission States & Rationale Handling', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const BluetoothScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Change 10: Custom permission containers are completely removed in favor of native dialogs.
      state.bluetoothService.setPermissionsGrantedForTesting(false);
      state.bluetoothService.setPermanentlyDeniedForTesting(false);
      await tester.pump();

      expect(find.text('Bluetooth Permissions Required'), findsNothing);
      expect(find.text('GRANT'), findsNothing);

      // Permanently Denied state: No custom banner shown on screen
      state.bluetoothService.setPermanentlyDeniedForTesting(true);
      await tester.pump();

      expect(find.text('Bluetooth Permissions Blocked'), findsNothing);
      expect(find.text('SETTINGS'), findsNothing);

      // Clean screen maintains title and scan button
      expect(find.text('DISCOVERED KTM MOTORCYCLES'), findsOneWidget);
      expect(find.text('SCAN BLUETOOTH'), findsOneWidget);
    });

    test('4. AI Companion: Engine Oil Schedule Inquiry', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final result = VoiceAssistantEngine.parse('When should I change my engine oil?', state);
      expect(result.type, VoiceIntentType.query);
      expect(result.answer, contains('KTM Duke 160'));
      expect(result.answer, contains('5,000 km'));
      expect(result.answer, contains('JASO MA2'));
      expect(result.answer, contains('sight glass'));
    });

    test('5. AI Companion: 500 Kilometres Ridden Guidance', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final result = VoiceAssistantEngine.parse('I have ridden another 500 kilometres. What maintenance should I do?', state);
      expect(result.type, VoiceIntentType.query);
      expect(result.answer, contains('Chain'));
      expect(result.answer, contains('10 to 15 mm'));
      expect(result.answer, contains('Tyre Pressure'));
      expect(result.answer, contains('29 PSI'));
    });

    test('6. AI Companion: Low Battery Voltage Troubleshooting', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final result = VoiceAssistantEngine.parse('My bike battery voltage is low. What should I check?', state);
      expect(result.type, VoiceIntentType.query);
      expect(result.answer, contains('Terminal Inspection'));
      expect(result.answer, contains('12.6V to 12.8V'));
      expect(result.answer, contains('13.8V - 14.4V'));
      expect(result.answer, contains('starter'));
    });

    test('7. AI Companion: Next Service Due Inquiry', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final result = VoiceAssistantEngine.parse('What is my next service due?', state);
      expect(result.type, VoiceIntentType.query);
      expect(result.answer, isNotEmpty);
      expect(result.answer, contains('service'));
    });

    test('8. AI Companion: Odometer Update requires Confirmation Flow', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final result = VoiceAssistantEngine.parse('Update my odometer to 14,500 kilometres', state);
      expect(result.type, VoiceIntentType.odometer);
      expect(result.odometerKm, 14500);
      expect(result.isReadyForConfirmation, isTrue);
      expect(result.confirmationTitle, contains('Confirm Odometer Update'));
      expect(result.confirmationItems.containsKey('New ODO Reading'), isTrue);
      expect(result.confirmationItems['New ODO Reading'], '14500 km');
    });

    test('9. AI Companion: Tamil Language natural responses', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final oilTamil = VoiceAssistantEngine.parse('எப்பொழுது என்ஜின் ஆயில் மாற்ற வேண்டும்?', state);
      expect(oilTamil.type, VoiceIntentType.query);
      expect(oilTamil.answer, contains('5,000 km'));
      expect(oilTamil.answer, contains('ஆயில்'));

      final batteryTamil = VoiceAssistantEngine.parse('பேட்டரி வோல்டேஜ் குறைவாக உள்ளது என்ன செய்ய வேண்டும்?', state);
      expect(batteryTamil.type, VoiceIntentType.query);
      expect(batteryTamil.answer, contains('பேட்டரி'));
      expect(batteryTamil.answer, contains('12.6V'));
    });

    test('10. AI Backend Service: Transparency & Cost Structure', () {
      final costs = AiBackendService.operatingCostEstimation;
      expect(costs.containsKey('Local Engine (Default)'), isTrue);
      expect(costs['Local Engine (Default)'], contains('offline'));
      expect(costs.containsKey('Gemini 1.5 Flash Proxy'), isTrue);
      expect(costs.containsKey('GPT-4o-mini Proxy'), isTrue);
    });
  });
}
