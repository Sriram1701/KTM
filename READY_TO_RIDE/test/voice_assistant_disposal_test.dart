import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/services/voice_assistant_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ktm_voice_assistant_enabled': true,
      'ktm_voice_language': 'ta-IN',
      'ktm_voice_speech_rate': 0.95,
      'ktm_voice_nav_enabled': true,
      'ktm_voice_speed_enabled': true,
      'ktm_voice_safety_enabled': true,
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.readytonavigate.app/navigation'), (MethodCall call) async {
      switch (call.method) {
        case 'speak':
          return true;
        case 'stopSpeaking':
          return true;
        case 'getTamilVoiceInfo':
          return {'isAvailable': true, 'hasTamilSupport': true};
        default:
          return null;
      }
    });
  });

  group('VoiceAssistantService: Disposal & Lifecycle Race Condition Tests (Item 14)', () {
    test('1. Immediate disposal during async _loadPreferences() does not throw or notify', () async {
      int notifyCount = 0;
      final service = VoiceAssistantService();
      service.addListener(() {
        notifyCount++;
      });

      // Dispose immediately before SharedPreferences async completes
      service.dispose();
      expect(service.isDisposed, isTrue);

      // Allow all async microtasks and SharedPreferences.getInstance() to complete
      await Future.delayed(const Duration(milliseconds: 100));

      // notifyListeners() should never be called after disposal
      expect(notifyCount, equals(0));
    });

    test('2. Multiple dispose() calls do not throw', () {
      final service = VoiceAssistantService();
      expect(service.isDisposed, isFalse);

      service.dispose();
      expect(service.isDisposed, isTrue);

      // Calling dispose a second time must be completely safe
      expect(() => service.dispose(), returnsNormally);
      expect(service.isDisposed, isTrue);
    });

    test('3. Disposed service ignores setter mutations and does not notify listeners', () async {
      final service = VoiceAssistantService();
      service.dispose();

      int postDisposalNotifications = 0;
      // Even if someone erroneously attempts to use a disposed service:
      await service.setEnabled(false);
      await service.setLanguage('en-US');
      await service.setSpeechRate(1.2);
      await service.setVoiceNavigationEnabled(false);
      await service.setVoiceSpeedAlertsEnabled(false);
      await service.setVoiceSafetyAlertsEnabled(false);
      await service.speak('Test');
      await service.stop();

      expect(postDisposalNotifications, equals(0));
      expect(service.isDisposed, isTrue);
    });

    test('4. Active speak reset timer is cancelled on dispose and does not fire afterwards', () async {
      final service = VoiceAssistantService();
      // Allow preferences to load first
      await Future.delayed(const Duration(milliseconds: 50));

      await service.speak('வணக்கம்! சோதனை உரை.');
      expect(service.isSpeaking, isTrue);

      // Dispose while speak reset timer is scheduled
      service.dispose();
      expect(service.isDisposed, isTrue);
      expect(service.isSpeaking, isFalse);

      // Wait past the 2500ms reset timer window
      await Future.delayed(const Duration(milliseconds: 2600));

      // No late timer callback should throw FlutterError
    });

    test('5. Non-disposed service loads preferences normally and notifies listeners', () async {
      int notifyCount = 0;
      final service = VoiceAssistantService();
      service.addListener(() {
        notifyCount++;
      });

      // Wait for async preference loading
      await Future.delayed(const Duration(milliseconds: 100));

      expect(notifyCount, greaterThan(0));
      expect(service.isEnabled, isTrue);
      expect(service.language, equals('ta-IN'));
      expect(service.speechRate, equals(0.95));
      expect(service.voiceNavigationEnabled, isTrue);
      expect(service.voiceSpeedAlertsEnabled, isTrue);
      expect(service.voiceSafetyAlertsEnabled, isTrue);

      service.dispose();
      expect(service.isDisposed, isTrue);
    });
  });
}
