import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/ktm_theme.dart';

/// Standardized permission states for contextual permission handling
enum AppPermissionStatus {
  notRequested,
  granted,
  denied,
  permanentlyDenied,
  restricted,
  specialNotEnabled,
}

/// Centralized service for contextual Android runtime permissions and special permissions
class AppPermissionService {
  static final AppPermissionService _instance = AppPermissionService._internal();
  factory AppPermissionService() => _instance;
  AppPermissionService._internal();

  static const MethodChannel _navChannel = MethodChannel('com.readytonavigate.app/navigation');

  /// Cached Android SDK version (API level)
  int? _cachedSdkVersion;

  /// Centralized Coordinator: Mutex for serialized permission requests
  Future<dynamic>? _activeRequestFuture;
  final Set<Permission> _inFlightPermissions = {};

  /// Asynchronously coordinates all permission requests so that no two requests
  /// are dispatched to the platform at the same time.
  Future<T> _coordinateRequest<T>(Future<T> Function() action) async {
    while (_activeRequestFuture != null) {
      debugPrint('AppPermissionService: Waiting for in-flight permission request to complete...');
      try {
        await _activeRequestFuture;
      } catch (_) {}
    }

    final completer = Completer<T>();
    _activeRequestFuture = completer.future;

    try {
      final result = await action();
      if (!completer.isCompleted) completer.complete(result);
      return result;
    } catch (e) {
      if (!completer.isCompleted) completer.completeError(e);
      rethrow;
    } finally {
      _activeRequestFuture = null;
    }
  }

  /// Safe single permission request that serializes requests and catches concurrency collisions
  Future<PermissionStatus> requestSingleSafe(Permission permission) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return PermissionStatus.granted;
    }

    // De-duplicate if the exact permission is already in flight
    if (_inFlightPermissions.contains(permission)) {
      debugPrint('AppPermissionService: Permission $permission already in-flight. Awaiting current request.');
      if (_activeRequestFuture != null) {
        try {
          await _activeRequestFuture;
        } catch (_) {}
      }
      return await permission.status;
    }

    return _coordinateRequest(() async {
      _inFlightPermissions.add(permission);
      try {
        // Fast path: if already granted, return status without opening OS dialog
        final currentStatus = await permission.status;
        if (currentStatus.isGranted || currentStatus.isLimited) {
          return currentStatus;
        }

        final requested = await permission.request();
        return requested;
      } on PlatformException catch (e) {
        debugPrint('AppPermissionService.requestSingleSafe collision caught: $e');
        // If system reports a request is already running, wait briefly and return current status
        await Future.delayed(const Duration(milliseconds: 300));
        return await permission.status;
      } catch (e) {
        debugPrint('AppPermissionService.requestSingleSafe generic error: $e');
        return await permission.status;
      } finally {
        _inFlightPermissions.remove(permission);
      }
    });
  }

  /// Safe multiple permissions request that serializes requests and catches concurrency collisions
  Future<Map<Permission, PermissionStatus>> requestMultipleSafe(List<Permission> permissions) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return {for (var p in permissions) p: PermissionStatus.granted};
    }

    return _coordinateRequest(() async {
      _inFlightPermissions.addAll(permissions);
      try {
        final statuses = await permissions.request();
        return statuses;
      } on PlatformException catch (e) {
        debugPrint('AppPermissionService.requestMultipleSafe collision caught: $e');
        await Future.delayed(const Duration(milliseconds: 300));
        final map = <Permission, PermissionStatus>{};
        for (final p in permissions) {
          map[p] = await p.status;
        }
        return map;
      } catch (e) {
        debugPrint('AppPermissionService.requestMultipleSafe generic error: $e');
        final map = <Permission, PermissionStatus>{};
        for (final p in permissions) {
          map[p] = await p.status;
        }
        return map;
      } finally {
        _inFlightPermissions.removeAll(permissions);
      }
    });
  }

  /// Retrieves the Android SDK level (e.g. 33 for Android 13, 31 for Android 12)
  Future<int> getAndroidSdkVersion() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.environment.containsKey('FLUTTER_TEST'))) return 33;
    if (_cachedSdkVersion != null) return _cachedSdkVersion!;

    try {
      final version = await _navChannel.invokeMethod<int>('getAndroidSdkVersion');
      if (version != null && version > 0) {
        _cachedSdkVersion = version;
        return version;
      }
    } catch (_) {}
    _cachedSdkVersion = 33;
    return 33;
  }

  // ---------------------------------------------------------------------------
  // A. BLUETOOTH PERMISSIONS
  // ---------------------------------------------------------------------------

  /// Checks whether Bluetooth permissions are currently granted without prompting the user.
  Future<bool> checkBluetoothPermissions() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }

    try {
      final sdk = await getAndroidSdkVersion();
      if (sdk >= 31) {
        final scan = await Permission.bluetoothScan.status;
        final connect = await Permission.bluetoothConnect.status;
        return (scan.isGranted || scan.isLimited) && (connect.isGranted || connect.isLimited);
      } else {
        final loc = await Permission.location.status;
        return loc.isGranted || loc.isLimited;
      }
    } catch (e) {
      debugPrint('AppPermissionService.checkBluetoothPermissions error: $e');
      return false;
    }
  }

  /// Requests Bluetooth permissions contextually (only when user attempts connect or discovery).
  Future<bool> requestBluetoothPermissions({BuildContext? context}) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }

    try {
      final sdk = await getAndroidSdkVersion();
      if (sdk >= 31) {
        // Android 12+: Request BLUETOOTH_SCAN and BLUETOOTH_CONNECT only (never location)
        final statuses = await requestMultipleSafe([
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ]);

        final scanGranted = statuses[Permission.bluetoothScan]?.isGranted == true;
        final connectGranted = statuses[Permission.bluetoothConnect]?.isGranted == true;
        final isPermanent = statuses[Permission.bluetoothScan]?.isPermanentlyDenied == true ||
            statuses[Permission.bluetoothConnect]?.isPermanentlyDenied == true;

        if (!scanGranted || !connectGranted) {
          if (context != null && context.mounted) {
            _showPermissionFeedback(
              context,
              title: 'Bluetooth Permissions Required',
              message: isPermanent
                  ? 'Nearby Devices access is permanently disabled. Enable it in App Settings to pair with your KTM motorcycle.'
                  : 'Nearby Devices access is needed to scan for and connect to your KTM motorcycle TFT cluster.',
              isPermanent: isPermanent,
            );
          }
          return false;
        }
        return true;
      } else {
        // Android < 12: Location is required by Android OS for BLE discovery
        final status = await requestSingleSafe(Permission.location);
        if (!status.isGranted) {
          if (context != null && context.mounted) {
            _showPermissionFeedback(
              context,
              title: 'Location Permission Required for Bluetooth',
              message: status.isPermanentlyDenied
                  ? 'Location access is required by Android for Bluetooth scanning. Please enable it in App Settings.'
                  : 'Android requires Location access to discover nearby Bluetooth devices.',
              isPermanent: status.isPermanentlyDenied,
            );
          }
          return false;
        }
        return true;
      }
    } catch (e) {
      debugPrint('AppPermissionService.requestBluetoothPermissions error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // B. LOCATION PERMISSIONS (MAPS & NAVIGATION)
  // ---------------------------------------------------------------------------

  /// Checks foreground location permission status without prompting
  Future<bool> checkLocationPermission() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }
    try {
      final status = await Permission.locationWhenInUse.status;
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  /// Requests foreground location permission contextually with appropriate explanation
  Future<bool> requestLocationPermission({
    required BuildContext context,
    VoidCallback? onGranted,
  }) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      onGranted?.call();
      return true;
    }

    try {
      final status = await Permission.locationWhenInUse.status;
      if (status.isGranted || status.isLimited) {
        onGranted?.call();
        return true;
      }

      if (status.isPermanentlyDenied) {
        if (context.mounted) {
          _showPermissionFeedback(
            context,
            title: 'Location Permission Blocked',
            message: 'Location access is permanently disabled. Enable it in App Settings to see your live position on the map.',
            isPermanent: true,
          );
        }
        return false;
      }

      final requested = await requestSingleSafe(Permission.locationWhenInUse);
      final granted = requested.isGranted || requested.isLimited;

      if (granted) {
        onGranted?.call();
      } else if (context.mounted) {
        _showPermissionFeedback(
          context,
          title: 'Location Permission Denied',
          message: requested.isPermanentlyDenied
              ? 'Location access is blocked. Enable it in App Settings to track your ride.'
              : 'Location access allows Ready to Navigate to center your map and provide navigation guidance.',
          isPermanent: requested.isPermanentlyDenied,
        );
      }
      return granted;
    } catch (e) {
      debugPrint('AppPermissionService.requestLocationPermission error: $e');
      return false;
    }
  }

  /// Requests background location permission contextually (for screen-off navigation)
  Future<bool> requestBackgroundLocationPermission({
    required BuildContext context,
    VoidCallback? onGranted,
  }) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      onGranted?.call();
      return true;
    }

    try {
      final fgStatus = await checkLocationPermission();
      if (!fgStatus) {
        if (!context.mounted) return false;
        final fgGranted = await requestLocationPermission(context: context);
        if (!fgGranted) return false;
      }

      final bgStatus = await Permission.locationAlways.status;
      if (bgStatus.isGranted) {
        onGranted?.call();
        return true;
      }

      final requested = await requestSingleSafe(Permission.locationAlways);
      if (requested.isGranted) {
        onGranted?.call();
        return true;
      } else if (context.mounted) {
        _showPermissionFeedback(
          context,
          title: 'Background Location Access',
          message: requested.isPermanentlyDenied
              ? 'To update your motorcycle TFT while your phone screen is off, set Location to "Allow all the time" in Settings.'
              : 'Background location allows Ready to Navigate to keep distance counters updated when your phone is in your pocket.',
          isPermanent: requested.isPermanentlyDenied,
        );
      }
      return requested.isGranted;
    } catch (e) {
      debugPrint('AppPermissionService.requestBackgroundLocationPermission error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // C. MICROPHONE PERMISSION (VOICE ASSISTANT)
  // ---------------------------------------------------------------------------

  /// Checks microphone permission without prompting
  Future<bool> checkMicrophonePermission() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }
    try {
      final status = await Permission.microphone.status;
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests microphone permission contextually when user activates voice input
  Future<bool> requestMicrophonePermission({
    required BuildContext context,
    VoidCallback? onGranted,
  }) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      onGranted?.call();
      return true;
    }

    try {
      final status = await Permission.microphone.status;
      if (status.isGranted) {
        onGranted?.call();
        return true;
      }

      if (status.isPermanentlyDenied) {
        if (context.mounted) {
          _showPermissionFeedback(
            context,
            title: 'Microphone Permission Blocked',
            message: 'Microphone permission is blocked in system settings. Tap below to open app settings and grant permission.',
            isPermanent: true,
          );
        }
        return false;
      }

      final requested = await requestSingleSafe(Permission.microphone);
      if (requested.isGranted) {
        onGranted?.call();
        return true;
      } else {
        if (context.mounted) {
          _showPermissionFeedback(
            context,
            title: 'Microphone Permission Denied',
            message: requested.isPermanentlyDenied
                ? 'Microphone access is blocked in system settings. Enable it in Settings to use Voice Assistant.'
                : 'Microphone access is needed for hands-free motorcycle voice commands and voice search.',
            isPermanent: requested.isPermanentlyDenied,
          );
        }
        return false;
      }
    } catch (e) {
      debugPrint('AppPermissionService.requestMicrophonePermission error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // D. NOTIFICATION PERMISSION (POST_NOTIFICATIONS)
  // ---------------------------------------------------------------------------

  /// Checks POST_NOTIFICATIONS status (Android 13+) without prompting
  Future<bool> checkNotificationPermission() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }
    try {
      final sdk = await getAndroidSdkVersion();
      if (sdk < 33) return true; // Granted at install on older Android
      final status = await Permission.notification.status;
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests POST_NOTIFICATIONS contextually when user enables notifications or alerts
  Future<bool> requestNotificationPermission({
    required BuildContext context,
    VoidCallback? onGranted,
  }) async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      onGranted?.call();
      return true;
    }

    try {
      final sdk = await getAndroidSdkVersion();
      if (sdk < 33) {
        onGranted?.call();
        return true;
      }

      final status = await Permission.notification.status;
      if (status.isGranted) {
        onGranted?.call();
        return true;
      }

      if (status.isPermanentlyDenied) {
        if (context.mounted) {
          _showPermissionFeedback(
            context,
            title: 'Notifications Blocked',
            message: 'Notification permission is disabled in system settings. Enable it in App Settings to receive background ride updates and service alerts.',
            isPermanent: true,
          );
        }
        return false;
      }

      final requested = await requestSingleSafe(Permission.notification);
      if (requested.isGranted) {
        onGranted?.call();
        return true;
      } else if (context.mounted) {
        _showPermissionFeedback(
          context,
          title: 'Notifications Denied',
          message: requested.isPermanentlyDenied
              ? 'Notifications are blocked. Enable them in Settings for ride tracking alerts.'
              : 'Notification permission allows Ready to Navigate to keep ride tracking alive in the background.',
          isPermanent: requested.isPermanentlyDenied,
        );
      }
      return requested.isGranted;
    } catch (e) {
      debugPrint('AppPermissionService.requestNotificationPermission error: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // E. NOTIFICATION LISTENER ACCESS (SPECIAL PERMISSION)
  // ---------------------------------------------------------------------------

  /// Checks if Notification Listener Access is enabled without prompting
  Future<bool> checkNotificationListenerAccess() async {
    if (kIsWeb || (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      return true;
    }
    try {
      final bool granted = await _navChannel.invokeMethod('isNotificationAccessGranted') ?? false;
      return granted;
    } catch (_) {
      return false;
    }
  }

  /// Displays explicit user consent dialog before opening Android Notification Listener settings
  Future<void> showNotificationListenerConsentDialog(
    BuildContext context, {
    required VoidCallback onConsentGranted,
  }) async {
    if (!context.mounted) return;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF14161F),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: KtmTheme.orange.withValues(alpha: 0.4)),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.notifications_active_rounded, color: KtmTheme.orange, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'TFT NAVIGATION SYNC',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'Connect your READY TO NAVIGATE dongle to sync navigation with your KTM TFT.',
            style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('NOT NOW', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: KtmTheme.orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('PROCEED TO SETTINGS', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );

    if (result == true) {
      onConsentGranted();
    }
  }

  // ---------------------------------------------------------------------------
  // HELPER FEEDBACK UI
  // ---------------------------------------------------------------------------

  void _showPermissionFeedback(
    BuildContext context, {
    required String title,
    required String message,
    required bool isPermanent,
  }) {
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1E212B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isPermanent
                ? Colors.redAccent.withValues(alpha: 0.5)
                : KtmTheme.orange.withValues(alpha: 0.5),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isPermanent ? Colors.redAccent : KtmTheme.orange,
              ),
            ),
            const SizedBox(height: 2),
            Text(message, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        action: isPermanent
            ? SnackBarAction(
                label: 'SETTINGS',
                textColor: KtmTheme.orange,
                onPressed: () => openAppSettings(),
              )
            : null,
      ),
    );
  }
}
