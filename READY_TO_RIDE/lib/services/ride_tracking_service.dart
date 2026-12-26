import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';
import 'diagnostic_service.dart';

/// Service responsible for GPS-based ride tracking, filtering, movement detection,
/// and automatic start/stop detection based on motorcycle BLE GATT connection.
class RideTrackingService extends ChangeNotifier {
  // Filtering and threshold constants
  static const double maxAcceptableAccuracyM = 30.0;
  static const double minMovementDistanceM = 3.0; // Filter stationary GPS jitter
  static const double maxRealisticSpeedKmh = 250.0; // Impossible speed jump threshold
  static const double autoStartSpeedThresholdKmh = 7.0; // Minimum speed to confirm motion
  static const double autoStartDisplacementM = 35.0; // Cumulative distance to confirm motion

  // Configurable stop threshold (default 3 minutes, can be shortened for tests)
  Duration autoStopDuration = const Duration(minutes: 3);

  // BLE connection state
  bool _isBleConnected = false;
  bool _isBleTemporarilyDisconnected = false;

  // Active ride state
  bool _isRecording = false;
  String _recordingType = 'automatic'; // 'automatic' or 'manual'
  String _currentBikeId = 'duke160';
  String _activeDestination = '';
  DateTime? _rideStartTime;
  DateTime? _lastMovementTime;
  double _currentDistanceKm = 0.0;
  int _currentDurationSeconds = 0;
  double _currentSpeedKmh = 0.0;
  double _topSpeedKmh = 0.0;
  final List<GpsPoint> _currentRoutePoints = [];
  GpsPoint? _lastGpsPoint;

  // Candidates buffer for automatic start movement verification
  final List<GpsPoint> _movementCandidates = [];

  // Duration timer for manual or auto ride
  Timer? _durationTimer;

  // Callbacks
  void Function(RideRecord ride)? onRideAutoStarted;
  void Function(RideRecord ride)? onRideAutoStopped;

  // Getters
  bool get isRecording => _isRecording;
  bool get isAutoRecording => _isRecording && _recordingType == 'automatic';
  bool get isManualRecording => _isRecording && _recordingType == 'manual';
  bool get isBleConnected => _isBleConnected;
  bool get isBleTemporarilyDisconnected => _isBleTemporarilyDisconnected;
  String get activeDestination => _activeDestination;

  double get currentDistanceKm => _currentDistanceKm;
  int get currentDurationSeconds => _currentDurationSeconds;
  double get currentSpeedKmh => _currentSpeedKmh;
  double get topSpeedKmh => _topSpeedKmh;
  DateTime? get rideStartTime => _rideStartTime;
  List<GpsPoint> get currentRoutePoints => List.unmodifiable(_currentRoutePoints);

  // ---------------------------------------------------------------------------
  // GEOGRAPHIC DISTANCE (HAVERSINE)
  // ---------------------------------------------------------------------------

  /// Calculates the great-circle distance between two GPS coordinates using the Haversine formula.
  static double haversineDistanceKm(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadiusKm = 6371.0;
    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degreesToRadians(lat1)) *
            math.cos(_degreesToRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degreesToRadians(double degrees) => degrees * (math.pi / 180.0);

  // ---------------------------------------------------------------------------
  // GPS SAMPLE VALIDATION & FILTERING
  // ---------------------------------------------------------------------------

  /// Validates GPS sample sanity (accuracy within 30m, valid coordinates).
  static bool isValidGpsSample(GpsPoint sample) {
    if (sample.latitude < -90.0 || sample.latitude > 90.0) return false;
    if (sample.longitude < -180.0 || sample.longitude > 180.0) return false;
    if (sample.accuracyMeters <= 0.0 || sample.accuracyMeters > maxAcceptableAccuracyM) {
      return false;
    }
    return true;
  }

  /// Determines whether motion between previous and current point represents genuine movement.
  static bool isGenuineMovement(GpsPoint prev, GpsPoint current) {
    final distM = haversineDistanceKm(prev.latitude, prev.longitude, current.latitude, current.longitude) * 1000.0;
    // Genuine movement if moved at least 3 meters or has speed >= 3 km/h
    return distM >= minMovementDistanceM || current.speedKmh >= 3.0;
  }

  /// Detects impossible GPS jumps/teleportation.
  static bool isImpossibleJump(GpsPoint prev, GpsPoint current) {
    final timeDiffMs = current.timestamp.difference(prev.timestamp).inMilliseconds;
    if (timeDiffMs <= 0) return true; // time inverted or duplicate timestamp

    final distKm = haversineDistanceKm(prev.latitude, prev.longitude, current.latitude, current.longitude);
    final speedKmh = distKm / (timeDiffMs / 3600000.0);
    return speedKmh > maxRealisticSpeedKmh;
  }

  // ---------------------------------------------------------------------------
  // BLE STATE INTEGRATION
  // ---------------------------------------------------------------------------

  /// Updates motorcycle BLE GATT connection state.
  void setBleConnectionState(bool connected) {
    if (_isBleConnected == connected) return;
    _isBleConnected = connected;

    if (_isRecording) {
      if (!connected) {
        // BLE dropped while riding: DO NOT DISCARD active ride!
        _isBleTemporarilyDisconnected = true;
      } else {
        // BLE reconnected: restore link without creating a duplicate ride.
        _isBleTemporarilyDisconnected = false;
      }
    } else {
      _isBleTemporarilyDisconnected = false;
      _movementCandidates.clear();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // GPS SAMPLE PROCESSING (AUTOMATIC & ACTIVE RIDE LOGIC)
  // ---------------------------------------------------------------------------

  /// Processes an incoming GPS location update (from native Android or test simulator).
  void processGpsSample(GpsPoint sample) {
    // 1. Accuracy & coordinate bounds check
    if (!isValidGpsSample(sample)) {
      return;
    }

    // 2. Handle when NOT currently recording (Automatic detection)
    if (!_isRecording) {
      _evaluateAutoStartMovement(sample);
      return;
    }

    // 3. Handle when RECORDING (Active ride)
    _processActiveRideSample(sample);
  }

  void _evaluateAutoStartMovement(GpsPoint sample) {
    // Requirement 2: Automatic recording requires actual motorcycle BLE GATT connection
    if (!_isBleConnected) {
      _movementCandidates.clear();
      return;
    }

    // Clean up candidate samples older than 30 seconds
    final now = sample.timestamp;
    _movementCandidates.removeWhere((c) => now.difference(c.timestamp).inSeconds > 30);
    _movementCandidates.add(sample);

    // Verify movement criteria:
    // Criterion A: 2 consecutive samples with speed >= autoStartSpeedThresholdKmh
    bool speedConfirmed = false;
    if (_movementCandidates.length >= 2) {
      final last2 = _movementCandidates.sublist(_movementCandidates.length - 2);
      if (last2[0].speedKmh >= autoStartSpeedThresholdKmh && last2[1].speedKmh >= autoStartSpeedThresholdKmh) {
        speedConfirmed = true;
      }
    }

    // Criterion B: Cumulative displacement >= autoStartDisplacementM from first candidate
    bool displacementConfirmed = false;
    if (_movementCandidates.isNotEmpty) {
      final first = _movementCandidates.first;
      final distM = haversineDistanceKm(first.latitude, first.longitude, sample.latitude, sample.longitude) * 1000.0;
      if (distM >= autoStartDisplacementM && sample.speedKmh >= 4.0) {
        displacementConfirmed = true;
      }
    }

    if (speedConfirmed || displacementConfirmed) {
      // Movement confirmed! Auto-start ride.
      _startRecordingInternal(
        type: 'automatic',
        bikeId: _currentBikeId,
        initialPoint: sample,
      );
      _movementCandidates.clear();
    }
  }

  void _processActiveRideSample(GpsPoint sample) {
    final prev = _lastGpsPoint;
    _currentSpeedKmh = sample.speedKmh;

    if (prev != null) {
      // Check for impossible jump or duplicate timestamp
      if (isImpossibleJump(prev, sample)) {
        return;
      }

      final distKm = haversineDistanceKm(prev.latitude, prev.longitude, sample.latitude, sample.longitude);
      final distM = distKm * 1000.0;

      if (distM >= minMovementDistanceM || sample.speedKmh >= 3.0) {
        // Genuine movement
        _currentDistanceKm += distKm;
        _lastMovementTime = sample.timestamp;
        _currentRoutePoints.add(sample);
        _lastGpsPoint = sample;

        if (sample.speedKmh > _topSpeedKmh) {
          _topSpeedKmh = sample.speedKmh;
        }
        _persistActiveRideCheckpoint();
      } else {
        // Stationary or GPS jitter below threshold: update last point for timestamp freshness
        _lastGpsPoint = sample;

        // Check for automatic stop if recording is automatic
        if (_recordingType == 'automatic' && _lastMovementTime != null) {
          final stationaryDuration = sample.timestamp.difference(_lastMovementTime!);
          if (stationaryDuration >= autoStopDuration) {
            // Vehicle has stopped for configurable duration -> Auto finish and save
            final completedRide = stopAndFinalizeRide();
            if (completedRide != null && onRideAutoStopped != null) {
              onRideAutoStopped!(completedRide);
            }
            return;
          }
        }
      }
    } else {
      _currentRoutePoints.add(sample);
      _lastGpsPoint = sample;
      _lastMovementTime = sample.timestamp;
    }

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // AUTOMATIC & MANUAL RECORDING CONTROLS
  // ---------------------------------------------------------------------------

  /// Starts automatic ride recording triggered by active navigation and Bluetooth link.
  bool startAutomaticNavigationRide({
    required String bikeId,
    String? destination,
    GpsPoint? initialPoint,
  }) {
    if (_isRecording) {
      return false; // Prevent duplicate ride recordings
    }

    _activeDestination = destination ?? '';
    _startRecordingInternal(
      type: 'automatic',
      bikeId: bikeId,
      initialPoint: initialPoint,
    );
    return true;
  }

  /// Starts manual GPS ride recording. Returns false if already recording.
  bool startManualRecording({String bikeId = 'duke160', GpsPoint? initialPoint}) {
    if (_isRecording) {
      return false; // Prevent duplicate ride recordings
    }

    _startRecordingInternal(
      type: 'manual',
      bikeId: bikeId,
      initialPoint: initialPoint,
    );
    return true;
  }

  void _startRecordingInternal({
    required String type,
    required String bikeId,
    GpsPoint? initialPoint,
  }) {
    _isRecording = true;
    _recordingType = type;
    _currentBikeId = bikeId;
    final now = initialPoint?.timestamp ?? DateTime.now();
    _rideStartTime = now;
    _lastMovementTime = now;
    _currentDistanceKm = 0.0;
    _currentDurationSeconds = 0;
    _currentSpeedKmh = initialPoint?.speedKmh ?? 0.0;
    _topSpeedKmh = initialPoint?.speedKmh ?? 0.0;
    _currentRoutePoints.clear();
    _isBleTemporarilyDisconnected = false;

    if (initialPoint != null) {
      _currentRoutePoints.add(initialPoint);
      _lastGpsPoint = initialPoint;
    } else {
      _lastGpsPoint = null;
    }

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isRecording) {
        _currentDurationSeconds++;
        notifyListeners();
      }
    });

    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.rideRecording,
      eventType: 'RECORDING_STARTED',
      details: {'type': type, 'bikeId': bikeId},
    );

    notifyListeners();

    if (type == 'automatic' && onRideAutoStarted != null) {
      final activeRide = buildActiveRideSnapshot();
      onRideAutoStarted!(activeRide);
    }
  }

  // ---------------------------------------------------------------------------
  // STOP & FINALIZE RIDE
  // ---------------------------------------------------------------------------

  /// Stops the active ride and compiles a finished RideRecord. Returns null if not recording.
  RideRecord? stopAndFinalizeRide({
    String? startLocationName,
    String? endLocationName,
  }) {
    if (!_isRecording || _rideStartTime == null) {
      return null;
    }

    _durationTimer?.cancel();
    _durationTimer = null;

    final endTime = _lastGpsPoint?.timestamp ?? DateTime.now();
    final durationSec = math.max(1, _currentDurationSeconds);
    final hours = durationSec / 3600.0;
    final avgSpeed = hours > 0 ? (_currentDistanceKm / hours) : 0.0;

    final firstPoint = _currentRoutePoints.isNotEmpty ? _currentRoutePoints.first : null;
    final lastPoint = _currentRoutePoints.isNotEmpty ? _currentRoutePoints.last : null;

    String resolvedStart = startLocationName ?? _inferLocationName(firstPoint, 'Start Point');
    String resolvedEnd = endLocationName ?? _inferLocationName(lastPoint, 'Destination');

    if (_activeDestination.isNotEmpty) {
      final dest = _activeDestination;
      if (dest.contains(' to ') || dest.contains(' → ') || dest.contains(' - ')) {
        final delimiter = dest.contains(' to ')
            ? ' to '
            : (dest.contains(' → ') ? ' → ' : ' - ');
        final parts = dest.split(delimiter);
        if (parts.length >= 2 && parts[0].trim().isNotEmpty && parts[1].trim().isNotEmpty) {
          resolvedStart = parts[0].trim();
          resolvedEnd = parts[1].trim();
        } else {
          resolvedEnd = dest.trim();
        }
      } else {
        resolvedEnd = dest.trim();
      }
    }

    final ride = RideRecord(
      id: 'ride_${_rideStartTime!.millisecondsSinceEpoch}',
      bikeId: _currentBikeId,
      startTimestamp: _rideStartTime!,
      endTimestamp: endTime,
      startLatitude: firstPoint?.latitude ?? 0.0,
      startLongitude: firstPoint?.longitude ?? 0.0,
      endLatitude: lastPoint?.latitude ?? 0.0,
      endLongitude: lastPoint?.longitude ?? 0.0,
      startLocationName: resolvedStart,
      endLocationName: resolvedEnd,
      distanceKm: double.parse(_currentDistanceKm.toStringAsFixed(2)),
      durationSeconds: durationSec,
      avgSpeedKmh: double.parse(avgSpeed.toStringAsFixed(1)),
      topSpeedKmh: double.parse(_topSpeedKmh.toStringAsFixed(1)),
      recordingType: _recordingType,
      routePoints: List.from(_currentRoutePoints),
    );

    DiagnosticService.instance.logEvent(
      category: DiagnosticCategory.rideRecording,
      eventType: 'RECORDING_COMPLETED',
      details: {'distanceKm': ride.distanceKm, 'durationSec': ride.durationSeconds},
    );

    // Reset recording state
    _isRecording = false;
    _recordingType = 'automatic';
    _activeDestination = '';
    _rideStartTime = null;
    _lastMovementTime = null;
    _currentDistanceKm = 0.0;
    _currentDurationSeconds = 0;
    _currentSpeedKmh = 0.0;
    _topSpeedKmh = 0.0;
    _currentRoutePoints.clear();
    _lastGpsPoint = null;
    _isBleTemporarilyDisconnected = false;

    _clearActiveRideCheckpoint();

    notifyListeners();
    return ride;
  }

  /// Cancels and discards active recording without saving.
  void cancelRecording() {
    _durationTimer?.cancel();
    _durationTimer = null;
    _isRecording = false;
    _activeDestination = '';
    _currentDistanceKm = 0.0;
    _currentDurationSeconds = 0;
    _currentSpeedKmh = 0.0;
    _topSpeedKmh = 0.0;
    _currentRoutePoints.clear();
    _lastGpsPoint = null;
    _isBleTemporarilyDisconnected = false;
    _clearActiveRideCheckpoint();
    notifyListeners();
  }

  Future<void> _persistActiveRideCheckpoint() async {
    if (!_isRecording || _rideStartTime == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = {
        'startTimeMs': _rideStartTime!.millisecondsSinceEpoch,
        'bikeId': _currentBikeId,
        'destination': _activeDestination,
        'distanceKm': _currentDistanceKm,
        'durationSeconds': _currentDurationSeconds,
        'topSpeedKmh': _topSpeedKmh,
      };
      await prefs.setString('ktm_active_ride_checkpoint', jsonEncode(data));
    } catch (_) {}
  }

  Future<void> _clearActiveRideCheckpoint() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ktm_active_ride_checkpoint');
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> getActiveRideCheckpoint() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString('ktm_active_ride_checkpoint');
      if (str != null && str.isNotEmpty) {
        return jsonDecode(str) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  /// Builds a snapshot of the active ride in progress.
  RideRecord buildActiveRideSnapshot() {
    final start = _rideStartTime ?? DateTime.now();
    final first = _currentRoutePoints.isNotEmpty ? _currentRoutePoints.first : null;
    final last = _currentRoutePoints.isNotEmpty ? _currentRoutePoints.last : null;

    return RideRecord(
      id: 'active_ride_${start.millisecondsSinceEpoch}',
      bikeId: _currentBikeId,
      startTimestamp: start,
      endTimestamp: last?.timestamp ?? DateTime.now(),
      startLatitude: first?.latitude ?? 0.0,
      startLongitude: first?.longitude ?? 0.0,
      endLatitude: last?.latitude ?? 0.0,
      endLongitude: last?.longitude ?? 0.0,
      startLocationName: _inferLocationName(first, 'Start Point'),
      endLocationName: _inferLocationName(last, 'In Progress'),
      distanceKm: double.parse(_currentDistanceKm.toStringAsFixed(2)),
      durationSeconds: _currentDurationSeconds,
      avgSpeedKmh: _currentDurationSeconds > 0
          ? double.parse((_currentDistanceKm / (_currentDurationSeconds / 3600.0)).toStringAsFixed(1))
          : 0.0,
      topSpeedKmh: double.parse(_topSpeedKmh.toStringAsFixed(1)),
      recordingType: _recordingType,
      routePoints: List.from(_currentRoutePoints),
    );
  }

  String _inferLocationName(GpsPoint? pt, String fallback) {
    if (pt == null) return fallback;
    return '${pt.latitude.toStringAsFixed(4)}, ${pt.longitude.toStringAsFixed(4)}';
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    super.dispose();
  }
}
