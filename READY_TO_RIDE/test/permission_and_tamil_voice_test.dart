import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/app_permission_service.dart';
import 'package:ktm_vibe/services/voice_assistant_service.dart';
import 'package:ktm_vibe/widgets/voice_assistant_bottom_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppPermissionService permissionService;
  late VoiceAssistantService voiceService;
  final List<String> nativeInvocations = [];

  setUp(() async {
    nativeInvocations.clear();
    SharedPreferences.setMockInitialValues({
      'ktm_voice_assistant_enabled': true,
      'ktm_voice_language': 'ta-IN',
      'ktm_voice_speech_rate': 0.94,
      'ktm_voice_nav_enabled': true,
      'ktm_voice_speed_enabled': true,
      'ktm_voice_safety_enabled': true,
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.readytonavigate.app/navigation'), (MethodCall call) async {
      nativeInvocations.add(call.method);
      switch (call.method) {
        case 'getAndroidSdkVersion':
          return 33;
        case 'isNotificationAccessGranted':
          return false;
        case 'isLocationPermissionGranted':
          return true;
        case 'isBackgroundLocationGranted':
          return false;
        case 'isNearbyDevicesGranted':
          return true;
        case 'isNotificationPermissionGranted':
          return true;
        case 'speak':
          return true;
        case 'stopSpeaking':
          return true;
        case 'getTamilVoiceInfo':
          return {
            'isAvailable': true,
            'selectedVoice': 'ta-in-x-taf-network',
            'hasTamilSupport': true,
            'availableTamilVoices': ['ta-in-x-taf-network', 'ta-in-x-tag-local'],
          };
        default:
          return null;
      }
    });

    permissionService = AppPermissionService();
    voiceService = VoiceAssistantService();
  });

  group('Part 1: AppPermissionService Concurrency & Safe Serialization Tests', () {
    test('1.1 Serializes concurrent permission calls without throwing PlatformException', () async {
      // Simulate multiple concurrent requests launched at the exact same millisecond
      final futures = [
        permissionService.requestSingleSafe(Permission.microphone),
        permissionService.requestSingleSafe(Permission.locationWhenInUse),
        permissionService.requestSingleSafe(Permission.microphone),
      ];

      final results = await Future.wait(futures);
      expect(results.length, equals(3));
      for (final res in results) {
        expect(res, isA<PermissionStatus>());
      }
    });

    test('1.2 Serializes concurrent multiple-permission calls safely', () async {
      final futures = [
        permissionService.requestMultipleSafe([Permission.bluetoothScan, Permission.bluetoothConnect]),
        permissionService.requestMultipleSafe([Permission.locationWhenInUse]),
      ];

      final results = await Future.wait(futures);
      expect(results.length, equals(2));
      expect(results[0], isA<Map<Permission, PermissionStatus>>());
      expect(results[1], isA<Map<Permission, PermissionStatus>>());
    });

    test('1.3 Handles Android SDK detection correctly', () async {
      final sdk = await permissionService.getAndroidSdkVersion();
      expect(sdk, equals(33));
      expect(nativeInvocations, contains('getAndroidSdkVersion'));
    });

    test('1.4 Checks microphone permission without throwing', () async {
      final hasMic = await permissionService.checkMicrophonePermission();
      expect(hasMic, isA<bool>());
    });

    test('1.5 Checks Bluetooth permissions passively without prompt', () async {
      final hasBt = await permissionService.checkBluetoothPermissions();
      expect(hasBt, isA<bool>());
    });
  });

  group('Part 2: Natural Tamil Female Voice Assistant Speech Tests', () {
    test('2.1 Preprocesses Tamil text to normalize currency, speed, and motorcycle units', () {
      const raw = 'பெட்ரோல் ₹500 போட்டாச்சு. வேகம் 65km/h, தூரம் 12km. TFT டிஸ்பிளேவில் பாருங்கள்.';
      final processed = VoiceAssistantService.preprocessForTamilSpeech(raw);

      expect(processed, contains('ரூபாய் 500'));
      expect(processed, contains('65 கிலோமீட்டர் வேகம்'));
      expect(processed, contains('12 கிலோமீட்டர்'));
      expect(processed, contains('டி.எஃப்.டி'));
      expect(processed.contains('₹'), isFalse);
      expect(processed.contains('km/h'), isFalse);
    });

    test('2.2 Generates natural turn instructions in Tamil for navigation cues', () async {
      await voiceService.announceTurn(
        direction: 'sharp_left',
        distance: '200m',
        road: 'GST Road',
      );
      // Wait for async invoke
      await Future.delayed(const Duration(milliseconds: 50));
      expect(nativeInvocations, contains('speak'));
    });

    test('2.3 Generates overspeed safety warning in Tamil', () async {
      await voiceService.announceSpeedWarning(95.0, 80.0);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(nativeInvocations, contains('speak'));
    });

    test('2.4 Generates low fuel warning in Tamil', () async {
      await voiceService.announceLowFuel(12);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(nativeInvocations, contains('speak'));
    });

    test('2.5 Welcome greeting in Tamil addresses rider warmly', () async {
      await voiceService.announceWelcome('Karthik');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(nativeInvocations, contains('speak'));
    });

    test('2.6 Queries native Tamil voice information', () async {
      final info = await voiceService.getTamilVoiceInfo();
      expect(info['isAvailable'], isTrue);
      expect(info['hasTamilSupport'], isTrue);
      expect(info['selectedVoice'], contains('taf'));
      expect(nativeInvocations, contains('getTamilVoiceInfo'));
    });

    test('2.7 Throttles duplicate spoken utterances within 4-second window', () async {
      nativeInvocations.clear();
      await voiceService.speak('வணக்கம்!');
      await voiceService.speak('வணக்கம்!'); // Duplicate should be throttled
      await Future.delayed(const Duration(milliseconds: 50));

      final speakCount = nativeInvocations.where((m) => m == 'speak').length;
      expect(speakCount, equals(1));
    });
  });

  group('Part 3: VoiceAssistantBottomSheet Integration & Debounce Tests', () {
    testWidgets('3.1 VoiceAssistantBottomSheet renders cleanly with manual input fallback', (tester) async {
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppStateProvider>.value(
            value: appState,
            child: const Scaffold(
              body: VoiceAssistantBottomSheet(),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should show assistant header and mic or manual action buttons
      expect(find.byType(VoiceAssistantBottomSheet), findsOneWidget);
    });
  });
}
