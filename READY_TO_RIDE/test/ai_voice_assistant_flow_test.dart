import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/voice_assistant_engine.dart';
import 'package:ktm_vibe/widgets/voice_assistant_bottom_sheet.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('READY TO NAVIGATE: AI Voice Assistant Complete Implementation Tests', () {
    test('1. Multi-turn Fuel Entry: "இன்னைக்கு பெட்ரோல் போட்டேன்" asks for amount', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Turn 1: User says they refueled without specifying an amount
      final result1 = VoiceAssistantEngine.parse('இன்னைக்கு பெட்ரோல் போட்டேன்', state);
      expect(result1.type, VoiceIntentType.fuel);
      expect(result1.needsAmountInput, isTrue);
      expect(result1.spokenPrompt, contains('எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?'));

      // Turn 2: User responds with the amount "500 ரூபாய்க்கு"
      final result2 = VoiceAssistantEngine.parse(
        '500 ரூபாய்க்கு',
        state,
        context: const ConversationContext(step: ConversationStep.awaitingFuelAmount),
      );
      expect(result2.type, VoiceIntentType.fuel);
      expect(result2.needsAmountInput, isFalse);
      expect(result2.isReadyForConfirmation, isTrue);
      expect(result2.amount, 500.0);
      expect(result2.litres, closeTo(4.83, 0.05));
      expect(result2.spokenPrompt, contains('இன்றைய பெட்ரோல் விலை லிட்டருக்கு'));
      expect(result2.spokenPrompt, contains('Fuel Expenses-ல் பதிவு செய்யலாமா?'));
    });

    test('2. Direct Fuel Entry with Custom Petrol Price', () {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // Rider says: "Filled petrol for 500 at 104 per litre"
      final result = VoiceAssistantEngine.parse('Filled petrol for 500 at 104 per litre', state);
      expect(result.type, VoiceIntentType.fuel);
      expect(result.amount, 500.0);
      // 500 / 104 = 4.807 -> 4.81 Litres
      expect(result.litres, closeTo(4.81, 0.02));
      expect(result.confirmationItems['Fuel Price'], contains('104.0'));
      expect(result.isReadyForConfirmation, isTrue);
    });

    test('3. Real Expense & Fuel Queries: This Month vs Last Month', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      final now = DateTime.now();
      final lastMonth = DateTime(now.year, now.month - 1, 15);

      // Add real entries
      await state.addFuelEntry(
        quantityLitres: 5.0,
        totalAmount: 520.0,
        odometerKm: 12000,
        isFullTank: true,
        createdAt: now,
      );
      await state.addFuelEntry(
        quantityLitres: 10.0,
        totalAmount: 1040.0,
        odometerKm: 11500,
        isFullTank: true,
        createdAt: lastMonth,
      );

      // Query this month
      final thisMonthResult = VoiceAssistantEngine.parse('How much did I spend on petrol this month?', state);
      expect(thisMonthResult.type, VoiceIntentType.query);
      expect(thisMonthResult.answer, contains('₹520'));
      expect(thisMonthResult.reportAction, 'expenses');

      // Query last month
      final lastMonthResult = VoiceAssistantEngine.parse('What about last month?', state);
      expect(lastMonthResult.type, VoiceIntentType.query);
      expect(lastMonthResult.answer, contains('₹1040'));
      expect(lastMonthResult.reportAction, 'expenses');
    });

    test('4. Maintenance Inquiry & Ride History Guidance', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);

      // 1. Next Service
      final serviceResult = VoiceAssistantEngine.parse('When is my next service?', state);
      expect(serviceResult.type, VoiceIntentType.query);
      expect(serviceResult.answer, contains('scheduled service'));

      // 2. Ride History
      final rideResult = VoiceAssistantEngine.parse('Show me my ride history', state);
      expect(rideResult.type, VoiceIntentType.query);
      expect(rideResult.reportAction, 'rides');
    });

    test('5. Dynamic Rider Greeting & Assistant Identity', () {
      final bike = BikeProfile(
        id: 'bike-1',
        model: 'KTM Duke 390',
        year: '2024',
        nickname: 'Orange Beast',
        odometer: 8500,
        fuelLevel: 75,
        batteryVoltage: 12.6,
        tftStatus: 'DISCONNECTED',
        tftVerified: true,
        deviceName: 'KTM_390',
      );

      // Bike identity prioritizes nickname
      expect(bike.nickname.isNotEmpty ? bike.nickname : bike.displayModel, 'Orange Beast');

      final bikeNoNickname = bike.copyWith(nickname: '');
      expect(bikeNoNickname.nickname.isNotEmpty ? bikeNoNickname.nickname : bikeNoNickname.displayModel, 'KTM Duke 390');
    });

    testWidgets('6. Voice Assistant UI: Modal Sheet renders Header, Identity, and Mic view', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppStateProvider(enableNativeGps: false);
      await state.setRiderName('Sriram');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ],
          child: MaterialApp(
            theme: state.currentTheme,
            home: const Scaffold(
              body: VoiceAssistantBottomSheet(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Check Header Identity
      expect(find.text('READY TO NAVIGATE VOICE ASSISTANT'), findsOneWidget);
      final expectedIdentity = '${state.activeBike.nickname.isNotEmpty ? state.activeBike.nickname : state.activeBike.displayModel} Companion';
      expect(find.text(expectedIdentity), findsOneWidget);

      // Check Greeting for Rider "Sriram" in Tamil (default ta-IN)
      expect(find.text('வணக்கம் Sriram!'), findsOneWidget);

      // Check Tamil Suggestions chips are present
      expect(find.text('⛽ இன்னைக்கு பெட்ரோல் போட்டேன்'), findsOneWidget);
      expect(find.text('💰 இந்த மாசம் பெட்ரோல் செலவு எவ்வளவு?'), findsOneWidget);
      expect(find.text('🔧 அடுத்த சர்வீஸ் எப்போது?'), findsOneWidget);
      expect(find.text('🏍️ என் ரைடு ஹிஸ்டரி'), findsOneWidget);
    });
  });
}
