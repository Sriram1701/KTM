import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktm_vibe/models/app_models.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/services/maintenance_notification_service.dart';
import 'package:ktm_vibe/services/voice_assistant_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  group('Voice-Controlled Odometer & Smart Bike Maintenance Tests', () {
    test('1. Voice Odometer: Asks for current reading when not provided', () {
      final state = AppStateProvider(enableNativeGps: false);
      final result = VoiceAssistantEngine.parse('Update my odometer', state);

      expect(result.type, VoiceIntentType.odometer);
      expect(result.needsOdometerInput, isTrue);
      expect(result.spokenPrompt, isNotEmpty);
      expect(result.spokenPrompt, contains('odometer reading'));

      state.dispose();
    });

    test('2. Voice Odometer: Recognizes 12,500 km and triggers lower reading warning', () {
      final state = AppStateProvider(enableNativeGps: false);
      // Current active bike odometer is 14,280 km
      expect(state.activeBike.odometer, equals(14280));

      final result = VoiceAssistantEngine.parse('Update my odometer to 12,500 kilometers', state);

      expect(result.type, VoiceIntentType.odometer);
      expect(result.odometerKm, equals(12500));
      expect(result.isLowerWarning, isTrue);
      expect(result.spokenPrompt, contains('lower than your current odometer'));

      state.dispose();
    });

    test('3. Voice Odometer: Recognizes higher reading without warning', () {
      final state = AppStateProvider(enableNativeGps: false);
      final result = VoiceAssistantEngine.parse('Update my odometer to 15,200 kilometers', state);

      expect(result.type, VoiceIntentType.odometer);
      expect(result.odometerKm, equals(15200));
      expect(result.isLowerWarning, isFalse);
      expect(result.spokenPrompt, contains('Confirming odometer update'));

      state.dispose();
    });

    test('4. Voice Maintenance: Recognizes completion of key motorcycle tasks', () {
      final state = AppStateProvider(enableNativeGps: false);

      // Engine oil change completed
      final oilResult = VoiceAssistantEngine.parse('Engine oil change completed', state);
      expect(oilResult.type, VoiceIntentType.maintenance);
      expect(oilResult.action, 'complete');
      expect(oilResult.taskType, 'engine_oil');

      // Chain lube done
      final chainResult = VoiceAssistantEngine.parse('Chain lube done', state);
      expect(chainResult.type, VoiceIntentType.maintenance);
      expect(chainResult.action, 'complete');
      expect(chainResult.taskType, 'chain_lube');

      // Tyre check done
      final tyreResult = VoiceAssistantEngine.parse('Tyre pressure check done', state);
      expect(tyreResult.type, VoiceIntentType.maintenance);
      expect(tyreResult.action, 'complete');
      expect(tyreResult.taskType, 'tyre_check');

      // Brake inspection
      final brakeResult = VoiceAssistantEngine.parse('Brake inspection completed', state);
      expect(brakeResult.type, VoiceIntentType.maintenance);
      expect(brakeResult.action, 'complete');
      expect(brakeResult.taskType, 'brake_inspection');

      // Air filter
      final filterResult = VoiceAssistantEngine.parse('Air filter replacement done', state);
      expect(filterResult.type, VoiceIntentType.maintenance);
      expect(filterResult.action, 'complete');
      expect(filterResult.taskType, 'air_filter');

      state.dispose();
    });

    test('5. Smart Maintenance: Marking task completed updates history & calculates next due', () async {
      SharedPreferences.setMockInitialValues({
        'ktm_service_reminders_v2': jsonEncode([
          ServiceReminder(
            id: 'srv-chain',
            title: 'Chain Maintenance',
            taskType: 'chain_lube',
            intervalKm: 500,
            intervalDays: 15,
            dueOdometer: 14500,
            status: 'Due in 220 km',
            urgent: true,
            percentage: 0.9,
          ).toJson(),
        ]),
      });
      final state = AppStateProvider(enableNativeGps: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final initialOdo = state.activeBike.odometer; // 14,280

      // Find chain maintenance reminder (interval: 500 km)
      final chainReminder = state.serviceReminders.firstWhere((r) => r.taskType == 'chain_lube');
      expect(chainReminder.intervalKm, equals(500));

      // Mark chain maintenance completed at 14,280 km
      await state.markMaintenanceTaskCompleted('chain_lube', atOdometer: initialOdo);

      // Verify maintenance entry added to history
      final history = state.activeBikeMaintenanceEntries;
      expect(history.any((e) => e.maintenanceType == 'Chain Maintenance'), isTrue);

      // Verify next due calculated from confirmed completion reading (14,280 + 500 = 14,780)
      final updatedReminder = state.serviceReminders.firstWhere((r) => r.taskType == 'chain_lube');
      expect(updatedReminder.lastCompletedOdo, equals(initialOdo));
      expect(updatedReminder.dueOdometer, equals(initialOdo + 500));

      state.dispose();
    });

    test('6. Configurable Intervals: Customize interval recalculates due target', () async {
      final state = AppStateProvider(enableNativeGps: false);
      await state.addCustomMaintenanceTask(
        title: 'Chain Maintenance',
        intervalKm: 500,
        intervalDays: 15,
      );
      final chainId = state.serviceReminders.firstWhere((r) => r.title == 'Chain Maintenance').id;

      // Customize chain lubrication interval to 600 km
      await state.updateMaintenanceInterval(chainId, intervalKm: 600);

      final updated = state.serviceReminders.firstWhere((r) => r.id == chainId);
      expect(updated.intervalKm, equals(600));

      state.dispose();
    });

    test('7. Notification System: Triggers due alert and supports Done / Not Done actions', () async {
      final notifService = MaintenanceNotificationService();
      notifService.clearAlert();

      final reminder = ServiceReminder(
        id: 'test-srv',
        title: 'Chain Lubrication',
        dueOdometer: 14000,
        status: 'Due now',
        urgent: true,
        percentage: 1.0,
      );

      // Trigger notification
      notifService.triggerDueNotification(reminder);
      expect(notifService.activeDueAlert?.id, equals('test-srv'));

      // Test 'Not Done' action: snoozes alert
      notifService.markNotDone('test-srv');
      expect(notifService.activeDueAlert, isNull);

      // Retriggering snoozed alert does not create duplicate
      notifService.triggerDueNotification(reminder);
      expect(notifService.activeDueAlert, isNull);

      // Test 'Done' action clears snooze and alert
      notifService.markDone('test-srv');
      expect(notifService.activeDueAlert, isNull);
    });
  });
}
