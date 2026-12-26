import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_models.dart';

/// Service responsible for managing local maintenance alerts and rider actions (Done / Not Done)
class MaintenanceNotificationService extends ChangeNotifier {
  static final MaintenanceNotificationService _instance = MaintenanceNotificationService._internal();
  factory MaintenanceNotificationService() => _instance;

  static const MethodChannel _navMethodChannel = MethodChannel('com.readytonavigate.app/navigation');

  ServiceReminder? _activeDueAlert;
  final Set<String> _snoozedTaskIds = {};

  ServiceReminder? get activeDueAlert => _activeDueAlert;

  MaintenanceNotificationService._internal();

  /// Dispatches a due notification for a maintenance task
  void triggerDueNotification(ServiceReminder reminder) {
    if (_snoozedTaskIds.contains(reminder.id)) return;
    if (_activeDueAlert?.id == reminder.id) return;

    _activeDueAlert = reminder;
    notifyListeners();

    // Trigger local platform notification if running on Android
    _dispatchPlatformNotification(reminder);
  }

  Future<void> _dispatchPlatformNotification(ServiceReminder reminder) async {
    if (kIsWeb) return;
    try {
      await _navMethodChannel.invokeMethod('updateTftMediaNavigation', {
        'title': 'KTM Maintenance Alert',
        'subtitle': '${reminder.title} is due. Have you completed it?',
      });
    } catch (_) {}
  }

  /// Rider taps 'Not Done': Keep task pending, snooze reminder without spamming
  void markNotDone(String taskId) {
    _snoozedTaskIds.add(taskId);
    if (_activeDueAlert?.id == taskId) {
      _activeDueAlert = null;
    }
    notifyListeners();
  }

  /// Rider taps 'Done': Clears the active due alert
  void markDone(String taskId) {
    _snoozedTaskIds.remove(taskId);
    if (_activeDueAlert?.id == taskId) {
      _activeDueAlert = null;
    }
    notifyListeners();
  }

  void clearAlert() {
    _activeDueAlert = null;
    notifyListeners();
  }
}
