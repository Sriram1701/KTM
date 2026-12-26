import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

class RouteStep {
  final LatLng location;
  final String instruction;
  final String roadName;
  final String maneuverType;
  final String modifier;
  final double distanceMeters;

  const RouteStep({
    required this.location,
    required this.instruction,
    required this.roadName,
    required this.maneuverType,
    required this.modifier,
    required this.distanceMeters,
  });

  String get directionToken {
    final mod = modifier.toLowerCase().replaceAll(' ', '');
    final type = maneuverType.toLowerCase();
    if (type == 'arrive') return 'arrive';
    if (type == 'roundabout') return 'roundabout';
    if (mod.contains('uturn')) {
      if (mod.contains('right')) return 'uturnright';
      if (mod.contains('left')) return 'uturnleft';
      return 'uturn';
    }
    if (mod.contains('sharpleft') || mod.contains('heavyleft')) return 'sharpleft';
    if (mod.contains('sharpright') || mod.contains('heavyright')) return 'sharpright';
    if (mod.contains('keepleft') || mod.contains('stayleft')) return 'keepleft';
    if (mod.contains('keepright') || mod.contains('stayright')) return 'keepright';
    if (mod.contains('slightleft')) return 'slightleft';
    if (mod.contains('slightright')) return 'slightright';
    if (mod.contains('left')) return 'left';
    if (mod.contains('right')) return 'right';
    return 'straight';
  }

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000.0).toStringAsFixed(1)} km';
  }

  static String buildInstruction({
    required String type,
    required String modifier,
    required String roadName,
  }) {
    final road = roadName.trim().isNotEmpty ? ' onto $roadName' : '';
    final mod = modifier.toLowerCase();
    final t = type.toLowerCase();

    if (t == 'arrive') {
      return 'Arrive at destination';
    }
    if (t == 'depart') {
      return roadName.trim().isNotEmpty ? 'Head out on $roadName' : 'Start heading out';
    }
    if (t == 'roundabout') {
      return 'Enter roundabout$road';
    }
    if (mod.contains('uturn')) {
      return 'Make a U-turn$road';
    }
    if (mod.contains('slight left')) {
      return 'Keep slight left$road';
    }
    if (mod.contains('slight right')) {
      return 'Keep slight right$road';
    }
    if (mod.contains('sharp left') || mod.contains('heavy left')) {
      return 'Sharp left$road';
    }
    if (mod.contains('sharp right') || mod.contains('heavy right')) {
      return 'Sharp right$road';
    }
    if (mod.contains('left')) {
      return 'Turn left$road';
    }
    if (mod.contains('right')) {
      return 'Turn right$road';
    }
    if (mod.contains('straight') || t == 'continue') {
      return 'Continue straight$road';
    }
    return 'Proceed$road';
  }
}

class RouteInfo {
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
  final String summary;
  final List<List<LatLng>> alternatives;
  final List<RouteStep> steps;

  const RouteInfo({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.summary,
    this.alternatives = const [],
    this.steps = const [],
  });

  String get formattedDistance {
    if (distanceKm < 1.0) {
      return '${(distanceKm * 1000).round()} m';
    }
    return '${distanceKm.toStringAsFixed(1)} km';
  }

  String get formattedDuration {
    if (durationMinutes < 60) {
      return '$durationMinutes min';
    }
    final hours = durationMinutes ~/ 60;
    final mins = durationMinutes % 60;
    return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
  }
}

class _RouteCacheEntry {
  final RouteInfo route;
  final DateTime timestamp;

  const _RouteCacheEntry({
    required this.route,
    required this.timestamp,
  });

  bool isExpired(Duration ttl) => DateTime.now().difference(timestamp) > ttl;
}

class RoutingService {
  static final RoutingService _instance = RoutingService._internal();
  factory RoutingService() => _instance;
  RoutingService._internal();

  /// Default Time-To-Live for cached routes (15 minutes)
  static const Duration defaultTtl = Duration(minutes: 15);

  /// Maximum number of cached routes to prevent unbounded memory growth
  static const int maxCacheEntries = 50;

  /// Bounded in-memory route cache (keyed by normalized origin, destination, profile)
  final Map<String, _RouteCacheEntry> _cache = <String, _RouteCacheEntry>{};

  /// Single-flight in-flight request deduplication map
  final Map<String, Future<RouteInfo>> _inFlightRequests = <String, Future<RouteInfo>>{};

  /// Optional custom HTTP client (for unit testing and mock injection)
  http.Client? _customClient;

  @visibleForTesting
  void setClientForTesting(http.Client? client) {
    _customClient = client;
  }

  /// Current number of valid cached routes
  int get cacheSize => _cache.length;

  /// Clears all cached routes and in-flight requests (useful for tests and memory cleanup)
  void clearCache() {
    _cache.clear();
    _inFlightRequests.clear();
  }

  /// Checks if a route is currently cached and unexpired
  bool isCached(LatLng origin, LatLng destination, {String profile = 'driving', Duration ttl = defaultTtl}) {
    final key = generateCacheKey(origin, destination, profile: profile);
    final entry = _cache[key];
    if (entry == null) return false;
    if (entry.isExpired(ttl)) {
      _cache.remove(key);
      return false;
    }
    return true;
  }

  /// Invalidates a specific route from the cache
  void invalidateRoute(LatLng origin, LatLng destination, {String profile = 'driving'}) {
    final key = generateCacheKey(origin, destination, profile: profile);
    _cache.remove(key);
  }

  /// Generates a standardized cache key distinguishing origin, destination, and profile.
  /// Coordinates are normalized to 5 decimal places (~1.1 meter precision) to avoid floating-point noise.
  static String generateCacheKey(LatLng origin, LatLng destination, {String profile = 'driving'}) {
    final oLat = origin.latitude.toStringAsFixed(5);
    final oLng = origin.longitude.toStringAsFixed(5);
    final dLat = destination.latitude.toStringAsFixed(5);
    final dLng = destination.longitude.toStringAsFixed(5);
    return '$oLat,$oLng->$dLat,$dLng:$profile';
  }

  /// Evicts expired entries and enforces the bounded capacity limit
  void _evictIfNeeded() {
    final now = DateTime.now();
    _cache.removeWhere((_, entry) => now.difference(entry.timestamp) > defaultTtl);

    while (_cache.length >= maxCacheEntries) {
      final oldestKey = _cache.keys.first;
      _cache.remove(oldestKey);
    }
  }

  /// Calculate real driving route using road geometry engine with bounded caching and fallback
  Future<RouteInfo> calculateRoute(
    LatLng origin,
    LatLng destination, {
    String profile = 'driving',
    bool forceRefresh = false,
    Duration ttl = defaultTtl,
  }) async {
    final cacheKey = generateCacheKey(origin, destination, profile: profile);

    // 1. Check in-memory cache if forceRefresh is false
    if (!forceRefresh) {
      final cached = _cache[cacheKey];
      if (cached != null) {
        if (!cached.isExpired(ttl)) {
          return cached.route;
        } else {
          _cache.remove(cacheKey);
        }
      }
    }

    // 2. In-flight request deduplication (Single-flight)
    if (_inFlightRequests.containsKey(cacheKey)) {
      return _inFlightRequests[cacheKey]!;
    }

    // 3. Initiate request with single-flight tracking
    final requestFuture = _fetchRouteFromNetwork(origin, destination, profile, cacheKey);
    _inFlightRequests[cacheKey] = requestFuture;

    try {
      final route = await requestFuture;
      return route;
    } finally {
      _inFlightRequests.remove(cacheKey);
    }
  }

  Future<RouteInfo> _fetchRouteFromNetwork(
    LatLng origin,
    LatLng destination,
    String profile,
    String cacheKey,
  ) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/$profile/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson&alternatives=true&steps=true',
      );

      final client = _customClient ?? http.Client();
      late final http.Response response;
      try {
        response = await client.get(url, headers: {
          'User-Agent': 'ReadyToNavigate/1.0.0',
        }).timeout(const Duration(seconds: 7));
      } finally {
        if (_customClient == null) {
          client.close();
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['code'] == 'Ok' && data['routes'] is List && (data['routes'] as List).isNotEmpty) {
          final routes = data['routes'] as List<dynamic>;
          final primary = routes[0] as Map<String, dynamic>;

          final distanceMeters = (primary['distance'] as num?)?.toDouble() ?? 0.0;
          final durationSeconds = (primary['duration'] as num?)?.toDouble() ?? 0.0;
          final geometry = primary['geometry'] as Map<String, dynamic>? ?? {};
          final coordinates = geometry['coordinates'] as List<dynamic>? ?? [];

          final points = coordinates.map((c) {
            final lng = (c[0] as num).toDouble();
            final lat = (c[1] as num).toDouble();
            return LatLng(lat, lng);
          }).toList();

          final alternatives = <List<LatLng>>[];
          for (int i = 1; i < routes.length; i++) {
            final alt = routes[i] as Map<String, dynamic>;
            final altGeom = alt['geometry'] as Map<String, dynamic>? ?? {};
            final altCoords = altGeom['coordinates'] as List<dynamic>? ?? [];
            if (altCoords.isNotEmpty) {
              alternatives.add(altCoords.map((c) {
                final lng = (c[0] as num).toDouble();
                final lat = (c[1] as num).toDouble();
                return LatLng(lat, lng);
              }).toList());
            }
          }

          // Parse turn-by-turn maneuvers from OSRM steps
          final steps = <RouteStep>[];
          final legs = primary['legs'] as List<dynamic>? ?? [];
          if (legs.isNotEmpty) {
            final firstLeg = legs[0] as Map<String, dynamic>? ?? {};
            final rawSteps = firstLeg['steps'] as List<dynamic>? ?? [];
            for (final s in rawSteps) {
              if (s is Map<String, dynamic>) {
                final sDist = (s['distance'] as num?)?.toDouble() ?? 0.0;
                final sName = (s['name'] as String?)?.trim() ?? '';
                final maneuver = s['maneuver'] as Map<String, dynamic>? ?? {};
                final mType = (maneuver['type'] as String?) ?? 'turn';
                final mModifier = (maneuver['modifier'] as String?) ?? 'straight';
                final mLoc = maneuver['location'] as List<dynamic>? ?? [];
                final latLng = (mLoc.length >= 2)
                    ? LatLng((mLoc[1] as num).toDouble(), (mLoc[0] as num).toDouble())
                    : (points.isNotEmpty ? points.first : origin);

                final instruction = RouteStep.buildInstruction(
                  type: mType,
                  modifier: mModifier,
                  roadName: sName,
                );

                steps.add(RouteStep(
                  location: latLng,
                  instruction: instruction,
                  roadName: sName,
                  maneuverType: mType,
                  modifier: mModifier,
                  distanceMeters: sDist,
                ));
              }
            }
          }

          if (steps.isEmpty && points.isNotEmpty) {
            steps.add(RouteStep(
              location: points.first,
              instruction: 'Proceed along route',
              roadName: (primary['legs'] as List?)?.firstOrNull?['summary']?.toString() ?? 'Route',
              maneuverType: 'depart',
              modifier: 'straight',
              distanceMeters: distanceMeters,
            ));
            steps.add(RouteStep(
              location: points.last,
              instruction: 'Arrive at destination',
              roadName: 'Destination',
              maneuverType: 'arrive',
              modifier: 'straight',
              distanceMeters: 0,
            ));
          }

          if (points.isNotEmpty) {
            final route = RouteInfo(
              points: points,
              distanceKm: distanceMeters / 1000.0,
              durationMinutes: (durationSeconds / 60.0).round(),
              summary: (primary['legs'] as List?)?.firstOrNull?['summary']?.toString() ?? 'Fastest Route',
              alternatives: alternatives,
              steps: steps,
            );

            // Bounded cache insertion for successful, valid routes only
            _evictIfNeeded();
            _cache[cacheKey] = _RouteCacheEntry(route: route, timestamp: DateTime.now());

            return route;
          }
        }
      }
    } catch (e) {
      debugPrint('RoutingService OSRM network error: $e');
    }

    // Offline / Network Failure Fallback: Direct Geodesic calculation.
    // Crucial requirement: NEVER cache the fallback route so retries can succeed.
    final distKm = _calculateHaversineDistance(origin, destination);
    final estMinutes = ((distKm / 45.0) * 60).round().clamp(1, 9999);

    final fallbackSteps = [
      RouteStep(
        location: origin,
        instruction: 'Head toward destination',
        roadName: 'Direct GPS Guidance',
        maneuverType: 'depart',
        modifier: 'straight',
        distanceMeters: distKm * 1000.0,
      ),
      RouteStep(
        location: destination,
        instruction: 'Arrive at destination',
        roadName: 'Destination',
        maneuverType: 'arrive',
        modifier: 'straight',
        distanceMeters: 0,
      ),
    ];

    return RouteInfo(
      points: [origin, destination],
      distanceKm: distKm,
      durationMinutes: estMinutes,
      summary: 'Direct GPS Guidance',
      alternatives: const [],
      steps: fallbackSteps,
    );
  }

  double _calculateHaversineDistance(LatLng p1, LatLng p2) {
    const r = 6371.0; // Earth radius in km
    final dLat = _degToRad(p2.latitude - p1.latitude);
    final dLon = _degToRad(p2.longitude - p1.longitude);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(p1.latitude)) * cos(_degToRad(p2.latitude)) *
        sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  double _degToRad(double deg) => deg * (pi / 180.0);
}
