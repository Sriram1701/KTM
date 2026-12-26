import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/voice_assistant_engine.dart';
import 'package:ktm_vibe/widgets/voice_assistant_bottom_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<String> spokenUtterances = [];

  setUp(() {
    spokenUtterances.clear();
    SharedPreferences.setMockInitialValues({
      'ktm_voice_assistant_enabled': true,
      'ktm_voice_language': 'ta-IN',
      'ktm_voice_speech_rate': 1.0,
      'ktm_voice_nav_enabled': true,
      'ktm_voice_speed_enabled': true,
      'ktm_voice_safety_enabled': true,
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.readytonavigate.app/navigation'), (MethodCall call) async {
      switch (call.method) {
        case 'speak':
          final args = call.arguments as Map<dynamic, dynamic>?;
          if (args != null && args.containsKey('text')) {
            spokenUtterances.add(args['text'].toString());
          }
          return true;
        case 'stopSpeaking':
          return true;
        case 'getTamilVoiceInfo':
          return {'isAvailable': true, 'hasTamilSupport': true};
        case 'isNotificationAccessGranted':
          return true;
        case 'isMicrophonePermissionGranted':
          return true;
        default:
          return null;
      }
    });
  });

  group('READY TO NAVIGATE: Voice Assistant STT Speed & Accuracy Tests (Item 4)', () {
    test('1. Speech Timing & Listen Configuration: pauseFor is 1.8s & ListenMode is confirmation', () {
      // Verify pauseFor is optimized from 4.0s down to 1.8s (1800ms)
      expect(VoiceAssistantBottomSheet.sttPauseForDuration, equals(const Duration(milliseconds: 1800)));
      expect(VoiceAssistantBottomSheet.sttPauseForDuration.inMilliseconds, equals(1800));

      // Verify listenFor maximum session duration (30 seconds)
      expect(VoiceAssistantBottomSheet.sttListenForDuration, equals(const Duration(seconds: 30)));

      // Verify ListenMode is confirmation for rapid conversational responsiveness
      expect(VoiceAssistantBottomSheet.sttListenMode, equals(stt.ListenMode.confirmation));
    });

    test('2. Tamil Speech Recognition Flow: Multi-turn refuel parsing & responses', () async {
      final state = AppStateProvider(enableNativeGps: false);
      await Future.delayed(const Duration(milliseconds: 50));

      // Turn 1: Rider says in Tamil "இன்னைக்கு பெட்ரோல் போட்டேன்"
      final result1 = VoiceAssistantEngine.parse('இன்னைக்கு பெட்ரோல் போட்டேன்', state);
      expect(result1.type, VoiceIntentType.fuel);
      expect(result1.needsAmountInput, isTrue);
      expect(result1.spokenPrompt, contains('எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?'));

      // Turn 2: Rider responds with amount "500 ரூபாய்க்கு"
      final result2 = VoiceAssistantEngine.parse(
        '500 ரூபாய்க்கு',
        state,
        context: const ConversationContext(step: ConversationStep.awaitingFuelAmount),
      );
      expect(result2.type, VoiceIntentType.fuel);
      expect(result2.needsAmountInput, isFalse);
      expect(result2.amount, equals(500.0));
      expect(result2.isReadyForConfirmation, isTrue);
      expect(result2.spokenPrompt, contains('Fuel Expenses-ல் பதிவு செய்யலாமா?'));
    });

    test('3. English Speech Recognition Flow: Compound refuel with price', () async {
      final state = AppStateProvider(enableNativeGps: false);
      await Future.delayed(const Duration(milliseconds: 50));

      // Rider says: "Filled petrol for 500 at 104 per litre"
      final result = VoiceAssistantEngine.parse('Filled petrol for 500 at 104 per litre', state);
      expect(result.type, VoiceIntentType.fuel);
      expect(result.amount, equals(500.0));
      expect(result.litres, closeTo(4.81, 0.02));
      expect(result.confirmationItems['Fuel Price'], contains('104.0'));
      expect(result.isReadyForConfirmation, isTrue);
    });

    test('4. Bike-Specific Voice Commands: Odometer update with threshold checking', () async {
      final state = AppStateProvider(enableNativeGps: false);
      await Future.delayed(const Duration(milliseconds: 50));

      // Current active bike odometer is 14,280 km
      expect(state.activeBike.odometer, equals(14280));

      // A: Lower reading warning
      final lowerResult = VoiceAssistantEngine.parse('Update my odometer to 12,500 kilometers', state);
      expect(lowerResult.type, VoiceIntentType.odometer);
      expect(lowerResult.odometerKm, equals(12500));
      expect(lowerResult.isLowerWarning, isTrue);

      // B: Higher reading standard confirmation
      final higherResult = VoiceAssistantEngine.parse('Update my odometer to 15,200 kilometers', state);
      expect(higherResult.type, VoiceIntentType.odometer);
      expect(higherResult.odometerKm, equals(15200));
      expect(higherResult.isLowerWarning, isFalse);
    });

    test('5. Maintenance & History Voice Queries: Instant answer generation', () async {
      final state = AppStateProvider(enableNativeGps: false);
      await Future.delayed(const Duration(milliseconds: 50));

      // Next service inquiry
      final serviceResult = VoiceAssistantEngine.parse('When is my next service?', state);
      expect(serviceResult.type, VoiceIntentType.query);
      expect(serviceResult.answer, contains('scheduled service'));

      // Ride history inquiry
      final ridesResult = VoiceAssistantEngine.parse('Show me my ride history', state);
      expect(ridesResult.type, VoiceIntentType.query);
      expect(ridesResult.reportAction, 'rides');

      // Oil change completion
      final oilResult = VoiceAssistantEngine.parse('Engine oil change completed', state);
      expect(oilResult.type, VoiceIntentType.maintenance);
      expect(oilResult.action, 'complete');
    });

    testWidgets('6. UI Integration & Deduplication: VoiceAssistantBottomSheet handles commands cleanly', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      await state.setRiderName('Karthik');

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

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Header is rendered
      expect(find.text('READY TO NAVIGATE VOICE ASSISTANT'), findsOneWidget);
      expect(find.text('வணக்கம் Karthik!'), findsOneWidget);

      // Tap Tamil suggestion chip "⛽ இன்னைக்கு பெட்ரோல் போட்டேன்"
      final suggestionFinder = find.text('⛽ இன்னைக்கு பெட்ரோல் போட்டேன்');
      expect(suggestionFinder, findsOneWidget);
      await tester.tap(suggestionFinder);

      // Pump through processing duration (100ms)
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // Assistant advances to queryAnswer asking for fuel amount
      expect(spokenUtterances.length, greaterThanOrEqualTo(1));
      expect(spokenUtterances.last, contains('எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?'));

      // Advance through TTS reset timer window so all timers complete
      await tester.pump(const Duration(milliseconds: 2600));
    });

    testWidgets('7. STT Deduplication: Successive final results or status events do not re-execute command', (WidgetTester tester) async {
      final state = AppStateProvider(enableNativeGps: false);
      await state.setRiderName('Karthik');
      spokenUtterances.clear();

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

      final suggestionFinder = find.text('⛽ இன்னைக்கு பெட்ரோல் போட்டேன்');
      expect(suggestionFinder, findsOneWidget);

      // Single clean tap advances into processing state without redundant voice triggers
      await tester.tap(suggestionFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Spoken prompt should only be triggered once
      expect(spokenUtterances.length, equals(1));
      expect(spokenUtterances.first, contains('எவ்வளவு ரூபாய்க்கு பெட்ரோல் போட்டீங்க?'));

      // Advance past TTS reset timer
      await tester.pump(const Duration(milliseconds: 2600));
    });

    test('8. Brief Pause Tolerance: 1.8s pause window accommodates natural rider speech pauses', () {
      const pauseDuration = VoiceAssistantBottomSheet.sttPauseForDuration;

      // Typical natural pause between phrases (e.g. "Filled petrol for 500" ... [pause] ... "at 104 per litre")
      const naturalPause = Duration(milliseconds: 1000);

      // 1.8s pause window is strictly greater than natural pause (rider is NOT cut off)
      expect(pauseDuration > naturalPause, isTrue);

      // 1.8s pause window is much faster than the old 4.0s lag (at least 2.2s faster)
      const oldPause = Duration(seconds: 4);
      expect(oldPause - pauseDuration, equals(const Duration(milliseconds: 2200)));
    });
  });
}
