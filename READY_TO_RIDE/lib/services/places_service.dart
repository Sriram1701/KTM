import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/map_place.dart';
import 'auth_service.dart';
import 'telemetry_service.dart';

class PlacesService extends ChangeNotifier {
  static const String _savedPlacesPrefKey = 'ktm_saved_places_v1';
  static const String _placesLegacyOwnerUidKey = 'ktm_places_legacy_owner_uid_v1';
  static final PlacesService _instance = PlacesService._internal();

  factory PlacesService() => _instance;

  final List<MapPlace> _savedPlaces = [];
  bool _isLoadingSaved = false;
  Future<void>? _inFlightLoad;
  String? _lastSearchError;
  String? _lastSyncedUid;
  bool _hasSeenAuthUser = false;

  // Query response cache to eliminate redundant network roundtrips
  final Map<String, List<MapPlace>> _searchCache = {};
  static const int _maxCacheEntries = 40;

  // Shared process-wide Nominatim rate limiter (OSM Usage Policy: max 1 req/sec) & in-flight dedup
  static const Duration nominatimMinInterval = Duration(milliseconds: 1000);
  static DateTime? _nextAllowedNominatimAt;
  static DateTime? _nominatimBackoffUntil;
  static final Map<String, Future<List<MapPlace>>> _inFlightSearches = {};

  @visibleForTesting
  void resetNetworkStateForTesting() {
    _searchCache.clear();
    _inFlightSearches.clear();
    _nextAllowedNominatimAt = null;
    _nominatimBackoffUntil = null;
    _lastSyncedUid = AuthService.instance.currentUser?.uid.trim();
    _hasSeenAuthUser = _lastSyncedUid != null && _lastSyncedUid!.isNotEmpty;
    _savedPlaces.clear();
  }

  String _scopedSavedPlacesKey(SharedPreferences prefs, String? uid) {
    final trimmed = uid?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return 'u_${trimmed}_$_savedPlacesPrefKey';
    }
    return _savedPlacesPrefKey;
  }

  Future<void> _ensureSavedPlacesMigration(
    SharedPreferences prefs,
    String? uid,
  ) async {
    final trimmed = uid?.trim();
    if (trimmed == null || trimmed.isEmpty) return;

    final legacyOwner = prefs.getString(_placesLegacyOwnerUidKey);
    if (legacyOwner != null && legacyOwner.isNotEmpty) return;

    final scopedKey = _scopedSavedPlacesKey(prefs, trimmed);
    final legacyRaw = prefs.getString(_savedPlacesPrefKey);
    if (legacyRaw != null &&
        legacyRaw.isNotEmpty &&
        !prefs.containsKey(scopedKey)) {
      await prefs.setString(scopedKey, legacyRaw);
    }
    await prefs.setString(_placesLegacyOwnerUidKey, trimmed);
    if (prefs.containsKey(_savedPlacesPrefKey)) {
      await prefs.remove(_savedPlacesPrefKey);
    }
  }

  /// Clears user-saved places from memory and persistence during account deletion.
  Future<void> clearSavedPlacesOnAccountDelete({String? deletedUid}) async {
    _savedPlaces.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = (deletedUid ?? AuthService.instance.currentUser?.uid)?.trim();
      if (uid != null && uid.isNotEmpty) {
        await prefs.remove(_scopedSavedPlacesKey(prefs, uid));
        if (prefs.getString(_placesLegacyOwnerUidKey) == uid) {
          await prefs.remove(_placesLegacyOwnerUidKey);
          await prefs.remove(_savedPlacesPrefKey);
        }
      } else {
        await prefs.remove(_savedPlacesPrefKey);
      }
    } catch (e) {
      debugPrint('PlacesService: failed to clear saved places: $e');
    }
  }

  List<MapPlace> get savedPlaces => List.unmodifiable(_savedPlaces);
  bool get isLoadingSaved => _isLoadingSaved;
  String? get lastSearchError => _lastSearchError;

  PlacesService._internal() {
    _lastSyncedUid = AuthService.instance.currentUser?.uid.trim();
    _hasSeenAuthUser = _lastSyncedUid != null && _lastSyncedUid!.isNotEmpty;
    AuthService.instance.addListener(_onAuthServiceChanged);
    loadSavedPlaces();
  }

  void _onAuthServiceChanged() {
    final currentUid = AuthService.instance.currentUser?.uid.trim();
    final normalizedNext =
        (currentUid != null && currentUid.isNotEmpty) ? currentUid : null;
    if (normalizedNext == _lastSyncedUid) return;
    _lastSyncedUid = normalizedNext;
    if (normalizedNext != null) {
      _hasSeenAuthUser = true;
    }
    unawaited(loadSavedPlaces());
  }

  /// Loads saved places from SharedPreferences with persistent storage
  Future<void> loadSavedPlaces() {
    if (_inFlightLoad != null) {
      return _inFlightLoad!;
    }
    final future = _performLoadSavedPlaces();
    _inFlightLoad = future;
    future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
    return future;
  }

  Future<void> _performLoadSavedPlaces() async {
    _isLoadingSaved = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = AuthService.instance.currentUser?.uid.trim();
      final normalizedUid = (uid != null && uid.isNotEmpty) ? uid : null;
      _lastSyncedUid = normalizedUid;
      if (normalizedUid != null) {
        _hasSeenAuthUser = true;
        await _ensureSavedPlacesMigration(prefs, normalizedUid);
      } else if (_hasSeenAuthUser ||
          prefs.containsKey(_placesLegacyOwnerUidKey)) {
        _savedPlaces.clear();
        return;
      }

      final rawJson = prefs.getString(_scopedSavedPlacesKey(prefs, normalizedUid));

      if (rawJson != null && rawJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(rawJson) as List<dynamic>;
        _savedPlaces.clear();
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _savedPlaces.add(MapPlace.fromJson(item));
          }
        }
      } else {
        _savedPlaces.clear();
      }
    } catch (e) {
      debugPrint('PlacesService: error loading saved places: $e');
    } finally {
      _isLoadingSaved = false;
      notifyListeners();
    }
  }

  Future<void> _persistSavedPlaces() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = AuthService.instance.currentUser?.uid.trim();
      final normalizedUid = (uid != null && uid.isNotEmpty) ? uid : null;
      if (normalizedUid != null) {
        await _ensureSavedPlacesMigration(prefs, normalizedUid);
      } else if (_hasSeenAuthUser ||
          prefs.containsKey(_placesLegacyOwnerUidKey)) {
        return;
      }
      final encoded = jsonEncode(_savedPlaces.map((p) => p.toJson()).toList());
      await prefs.setString(_scopedSavedPlacesKey(prefs, normalizedUid), encoded);
    } catch (e) {
      debugPrint('PlacesService: error persisting saved places: $e');
    }
  }

  /// Checks if a place is already saved to prevent accidental duplicates
  bool isPlaceSaved(MapPlace place) {
    return _savedPlaces.any((p) {
      if (p.id == place.id) return true;
      if (p.placeId != null && place.placeId != null && p.placeId == place.placeId) return true;
      final nameMatches = p.name.trim().toLowerCase() == place.name.trim().toLowerCase();
      final coordsMatch = (p.latitude - place.latitude).abs() < 0.0005 &&
          (p.longitude - place.longitude).abs() < 0.0005;
      return nameMatches && coordsMatch;
    });
  }

  /// Saves a place, preventing accidental duplicates
  Future<bool> savePlace(MapPlace place) async {
    if (isPlaceSaved(place)) {
      return false; // Prevent accidental duplicate
    }

    _savedPlaces.insert(0, place);
    _searchCache.clear();
    notifyListeners();
    await _persistSavedPlaces();
    return true;
  }

  /// Removes a saved place by id
  Future<void> removeSavedPlace(String id) async {
    _savedPlaces.removeWhere((p) => p.id == id);
    _searchCache.clear();
    notifyListeners();
    await _persistSavedPlaces();
  }

  /// Restores places list from an in-memory snapshot for rollback safety
  void restoreFromSnapshot(List<MapPlace> snapshot) {
    _savedPlaces.clear();
    _savedPlaces.addAll(snapshot);
    _searchCache.clear();
    notifyListeners();
    _persistSavedPlaces();
  }

  /// Restores saved places from a decoded JSON list.
  /// When [overwrite] is false (default Safe Merge), missing places are added and existing
  /// matching places are updated by stable ID, preventing duplicates without data loss.
  /// When [overwrite] is true, existing saved places are replaced with the imported collection.
  int restoreSavedPlaces(List<dynamic> placesJson, {bool overwrite = false}) {
    final snapshot = List<MapPlace>.from(_savedPlaces);
    try {
      if (overwrite) {
        _savedPlaces.clear();
      }

      int imported = 0;
      for (final item in placesJson) {
        if (item is Map<String, dynamic>) {
          try {
            final place = MapPlace.fromJson(item);
            final existingIndex = _savedPlaces.indexWhere((p) {
              if (p.id == place.id) return true;
              if (p.placeId != null && place.placeId != null && p.placeId == place.placeId) return true;
              final sameName = p.name.trim().toLowerCase() == place.name.trim().toLowerCase();
              final sameCoords = (p.latitude - place.latitude).abs() < 0.0005 &&
                  (p.longitude - place.longitude).abs() < 0.0005;
              return sameName && sameCoords;
            });

            if (existingIndex >= 0) {
              // Update matching record by stable ID/identity
              _savedPlaces[existingIndex] = place;
            } else {
              _savedPlaces.add(place);
              imported++;
            }
          } catch (e) {
            debugPrint('PlacesService: error parsing place during restore: $e');
          }
        }
      }

      if (imported > 0 || overwrite) {
        _searchCache.clear();
        notifyListeners();
        _persistSavedPlaces();
      }
      return overwrite ? _savedPlaces.length : imported;
    } catch (e) {
      _savedPlaces.clear();
      _savedPlaces.addAll(snapshot);
      rethrow;
    }
  }

  /// Alias for removeSavedPlace
  Future<void> deletePlace(String id) => removeSavedPlace(id);

  /// Calculates Haversine distance in kilometers between two GPS coordinates
  static double calculateDistanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const p = 0.017453292519943295; // Math.PI / 180
    final a = 0.5 -
        math.cos((lat2 - lat1) * p) / 2 +
        math.cos(lat1 * p) *
            math.cos(lat2 * p) *
            (1 - math.cos((lon2 - lon1) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(math.max(0.0, math.min(1.0, a))));
  }

  /// Validates geographic coordinates (rejects NaN, out-of-range, and Null Island 0.0,0.0).
  static bool isValidCoordinates(double lat, double lon) {
    if (!lat.isFinite || !lon.isFinite) return false;
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) return false;
    if (lat == 0.0 && lon == 0.0) return false;
    return true;
  }

  static const Set<String> _genericCategoryKeywords = {
    // Fuel & Charging
    'petrol', 'fuel', 'diesel', 'gas', 'bunk', 'pump', 'cng', 'ev', 'charging',
    // Health & Emergency
    'hospital', 'clinic', 'medical', 'pharmacy', 'doctor', 'chemist', 'emergency',
    // Food & Stay
    'hotel', 'restaurant', 'cafe', 'coffee', 'tea', 'food', 'dhaba', 'eatery',
    'bakery', 'lodge', 'resort', 'inn', 'stay', 'rooms', 'breakfast', 'dinner', 'lunch',
    // Banking
    'atm', 'bank', 'cash',
    // Auto & Repair
    'service', 'mechanic', 'puncture', 'tyre', 'tire', 'garage', 'repair',
    'spares', 'parts', 'wash', 'center', 'centre', 'workshop',
    // Transit & Travel
    'parking', 'station', 'junction', 'stand', 'bus', 'train', 'railway', 'metro', 'airport', 'toll',
    // Daily & Shopping
    'shop', 'store', 'market', 'supermarket', 'groceries', 'mart', 'mall', 'shopping',
    // Places of worship & tourism
    'temple', 'church', 'mosque', 'tourist', 'attraction',
  };

  static const Set<String> _categoryFillerTokens = {
    'near', 'nearby', 'me', 'closest', 'nearest', 'around', 'local', 'the', 'in', 'a',
  };

  static bool containsTamil(String text) => RegExp(r'[\u0B80-\u0BFF]').hasMatch(text);

  static const Map<String, List<String>> _categoryOsmTags = {
    'temple': ['amenity:place_of_worship'],
    'kovil': ['amenity:place_of_worship'],
    'koil': ['amenity:place_of_worship'],
    'mosque': ['amenity:place_of_worship'],
    'masjid': ['amenity:place_of_worship'],
    'church': ['amenity:place_of_worship'],
    'restaurant': ['amenity:restaurant'],
    'food': ['amenity:restaurant'],
    'dhaba': ['amenity:restaurant'],
    'eatery': ['amenity:restaurant'],
    'hospital': ['amenity:hospital'],
    'clinic': ['amenity:hospital'],
    'pharmacy': ['amenity:pharmacy'],
    'chemist': ['amenity:pharmacy'],
    'medical': ['amenity:pharmacy'],
    'petrol': ['amenity:fuel'],
    'petrol bunk': ['amenity:fuel'],
    'fuel': ['amenity:fuel'],
    'fuel station': ['amenity:fuel'],
    'bunk': ['amenity:fuel'],
    'diesel': ['amenity:fuel'],
    'atm': ['amenity:atm'],
    'cash': ['amenity:atm'],
    'bank': ['amenity:bank'],
    'hotel': ['tourism:hotel'],
    'lodge': ['tourism:hotel'],
    'resort': ['tourism:hotel'],
    'bus stand': ['amenity:bus_station'],
    'bus station': ['amenity:bus_station'],
    'bus stop': ['highway:bus_stop'],
    'railway station': ['railway:station'],
    'train station': ['railway:station'],
    'railway': ['railway:station'],
    'shopping mall': ['shop:mall'],
    'mall': ['shop:mall'],
    'tourist attraction': ['tourism:attraction'],
    'attraction': ['tourism:attraction'],
  };

  /// Returns valid Photon `osm_tag` filters for a pure category query across the 13 supported categories.
  static List<String> getCategoryOsmTags(String query) {
    final normalized = query
        .toLowerCase()
        .trim()
        .split(RegExp(r'[\s,/\-_]+'))
        .where((t) => t.isNotEmpty && !_categoryFillerTokens.contains(t))
        .join(' ');
    if (normalized.isEmpty) return const [];

    final direct = _categoryOsmTags[normalized];
    if (direct != null) return direct;

    for (final token in normalized.split(' ')) {
      final tag = _categoryOsmTags[token];
      if (tag != null) return tag;
    }
    return const [];
  }
  static const Map<String, List<String>> _curatedAliases = {
    'trichy': ['tiruchirappalli'],
    'tiruchirappalli': ['trichy'],
    'kovai': ['coimbatore'],
    'coimbatore': ['kovai'],
    'madras': ['chennai'],
    'chennai': ['madras'],
    'pondicherry': ['puducherry'],
    'puducherry': ['pondicherry'],
    'petrol bunk': ['fuel station', 'petrol', 'fuel'],
    'fuel station': ['petrol bunk', 'petrol'],
    'steve jobs': ['steve jobs theater', 'apple park'],
  };

  /// Returns curated search expansion aliases for [query] without fabricating any place results.
  static List<String> expandQueryAliases(String query) {
    final normalized = query.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return const [];

    final expansions = <String>{};
    final direct = _curatedAliases[normalized];
    if (direct != null) {
      expansions.addAll(direct);
    }

    for (final entry in _curatedAliases.entries) {
      if (normalized.contains(entry.key) && entry.key != normalized) {
        for (final alias in entry.value) {
          expansions.add(normalized.replaceFirst(entry.key, alias));
          expansions.add(alias);
        }
      }
    }
    return expansions.toList(growable: false);
  }

  /// Determines if a search query is a PURE generic category phrase (which requires local proximity bias)
  /// versus a named destination or city-qualified query (e.g. "Apollo Hospital Chennai").
  static bool isGenericCategoryQuery(String query) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return false;
    final tokens = q
        .split(RegExp(r'[\s,/\-_]+'))
        .where((t) => t.isNotEmpty && !_categoryFillerTokens.contains(t))
        .toList();
    if (tokens.isEmpty) return false;

    for (final token in tokens) {
      if (!_genericCategoryKeywords.contains(token)) {
        return false;
      }
    }
    return true;
  }

  /// Computes optimal string alignment (Damerau-Levenshtein) distance with an early length cutoff.
  static int damerauLevenshtein(String a, String b, {int maxDistance = 2}) {
    if (a == b) return 0;
    final lenA = a.length;
    final lenB = b.length;
    if ((lenA - lenB).abs() > maxDistance) return maxDistance + 1;
    if (lenA == 0) return lenB;
    if (lenB == 0) return lenA;

    final dp = List.generate(lenA + 1, (_) => List<int>.filled(lenB + 1, 0));
    for (var i = 0; i <= lenA; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= lenB; j++) {
      dp[0][j] = j;
    }

    for (var i = 1; i <= lenA; i++) {
      var rowMin = maxDistance + 1;
      for (var j = 1; j <= lenB; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var val = math.min(
          math.min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
          dp[i - 1][j - 1] + cost,
        );
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          val = math.min(val, dp[i - 2][j - 2] + cost);
        }
        dp[i][j] = val;
        if (val < rowMin) rowMin = val;
      }
      if (rowMin > maxDistance && i < lenA - maxDistance) {
        // Continue safely; full matrix is tiny for single words (< 30 chars)
      }
    }
    return dp[lenA][lenB];
  }

  /// Returns true when [queryToken] fuzzily matches [targetToken] within safe edit bounds.
  static bool _isFuzzyTokenMatch(String queryToken, String targetToken) {
    if (queryToken.length < 4 || targetToken.length < 4) return false;
    final maxAllowed = (queryToken.length >= 7 && targetToken.length >= 7) ? 2 : 1;
    return damerauLevenshtein(queryToken, targetToken, maxDistance: maxAllowed) <= maxAllowed;
  }

  /// Attaches distance to results and ranks them appropriately:
  /// - Pure category searches (e.g. petrol bunk, hospital) strictly prioritize closer distances.
  /// - Named searches (including named+category like "Apollo Hospital Chennai") prioritize name relevance first.
  List<MapPlace> rankPlaces(
    List<MapPlace> places,
    String query, {
    double? userLat,
    double? userLon,
    Set<String>? consensusIds,
  }) {
    if (places.isEmpty) return places;
    final hasUserLocation = userLat != null &&
        userLon != null &&
        isValidCoordinates(userLat, userLon);

    final withDistance = places.map((p) {
      final dist = hasUserLocation
          ? calculateDistanceKm(userLat, userLon, p.latitude, p.longitude)
          : null;
      return p.copyWith(distanceKm: dist);
    }).toList();

    final q = query.toLowerCase().trim();
    final isGeneric = isGenericCategoryQuery(q);

    withDistance.sort((a, b) {
      final distA = a.distanceKm ?? double.infinity;
      final distB = b.distanceKm ?? double.infinity;

      if (isGeneric && hasUserLocation) {
        // Pure category queries strictly prioritize nearby proximity when location is known
        return distA.compareTo(distB);
      }

      // Explicit / named / entity query:
      // Score based on name & alias & typo match quality first, plus modest consensus boost (never overrides exact/prefix)
      var scoreA = _computeNameMatchScore(a.name, a.address, q);
      var scoreB = _computeNameMatchScore(b.name, b.address, q);
      if (consensusIds != null) {
        if (consensusIds.contains(a.id)) scoreA += 12;
        if (consensusIds.contains(b.id)) scoreB += 12;
      }

      if (scoreA != scoreB) {
        return scoreB.compareTo(scoreA); // Higher match score first
      }

      // If textual match relevance is equal, prefer closer result when location is known
      if (hasUserLocation) {
        return distA.compareTo(distB);
      }
      return 0;
    });

    return withDistance;
  }

  static int _computeDirectScore(String n, String a, String q) {
    if (q.isEmpty) return 0;
    if (n == q) return 100; // Exact name match
    if (n.startsWith(q)) return 80; // Prefix match on name
    if (n.contains(q)) return 60; // Substring match in name
    if (a.contains(q)) return 40; // Substring match in address

    final queryTokens = q.split(RegExp(r'[\s,/\-_]+')).where((t) => t.isNotEmpty).toList();
    if (queryTokens.isEmpty) return 0;

    final targetTokens = '$n $a'
        .split(RegExp(r'[\s,/\-_()]+'))
        .where((t) => t.isNotEmpty)
        .toList();

    int score = 0;
    for (final token in queryTokens) {
      if (n.contains(token)) {
        score += 15;
      } else if (a.contains(token)) {
        score += 10;
      } else if (token.length >= 4 && targetTokens.any((t) => _isFuzzyTokenMatch(token, t))) {
        score += 8; // Typo signal strictly weaker than exact/prefix/substring
      }
    }
    return score;
  }

  static int _computeNameMatchScore(String name, String address, String query) {
    final n = name.toLowerCase().trim();
    final a = address.toLowerCase().trim();
    final q = query.toLowerCase().trim();

    var best = _computeDirectScore(n, a, q);
    if (best >= 100) return best;

    for (final alias in expandQueryAliases(q)) {
      final aliasScore = _computeDirectScore(n, a, alias);
      // Keep direct exact/prefix matches stronger than alias matches
      final weighted = aliasScore > 0 ? math.max(1, aliasScore - 15) : 0;
      if (weighted > best) {
        best = weighted;
      }
    }
    return best;
  }

  @visibleForTesting
  void addUniquePlaceForTesting(List<MapPlace> list, MapPlace place) =>
      _addUniquePlace(list, place);

  void _addUniquePlace(List<MapPlace> list, MapPlace place) {
    if (!isValidCoordinates(place.latitude, place.longitude)) return;

    final placeId = place.placeId?.trim();
    final placeName = place.name.trim().toLowerCase();

    final exists = list.any((p) {
      if (placeId != null &&
          placeId.isNotEmpty &&
          p.placeId != null &&
          p.placeId!.trim().isNotEmpty &&
          p.placeId!.trim() == placeId) {
        return true;
      }
      final sameSpot = (p.latitude - place.latitude).abs() < 0.0005 &&
          (p.longitude - place.longitude).abs() < 0.0005;
      if (sameSpot) return true;

      final sameName = placeName.isNotEmpty && p.name.trim().toLowerCase() == placeName;
      final tightRadius = (p.latitude - place.latitude).abs() < 0.002 &&
          (p.longitude - place.longitude).abs() < 0.002;
      return sameName && tightRadius;
    });
    if (!exists) {
      list.add(place);
    }
  }

  List<MapPlace> _findMatchingSavedPlaces(String query) {
    if (_savedPlaces.isEmpty) return const [];
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return const [];
    final isGeneric = isGenericCategoryQuery(q);

    final matches = <MapPlace>[];
    for (final p in _savedPlaces) {
      if (!isValidCoordinates(p.latitude, p.longitude)) continue;
      final score = _computeNameMatchScore(p.name, p.address, q);
      final catLower = (p.category ?? '').toLowerCase();
      final catMatch = isGeneric && catLower.isNotEmpty && q.split(RegExp(r'\s+')).any((t) => t.length >= 3 && catLower.contains(t));
      if (score > 0 || catMatch) {
        matches.add(p);
      }
    }
    return matches;
  }

  List<MapPlace> _mergeSavedPlacesAndRank(
    List<MapPlace> providerResults,
    String query, {
    double? userLat,
    double? userLon,
    Set<String>? consensusIds,
  }) {
    final merged = <MapPlace>[];
    for (final p in providerResults) {
      _addUniquePlace(merged, p);
    }
    for (final saved in _findMatchingSavedPlaces(query)) {
      _addUniquePlace(merged, saved);
    }
    return rankPlaces(
      merged,
      query,
      userLat: userLat,
      userLon: userLon,
      consensusIds: consensusIds,
    );
  }

  /// Acquires a shared 1000ms non-blocking cooldown slot for public Nominatim requests.
  /// Returns false immediately if Nominatim is in HTTP 429 backoff or within the 1000ms cooldown window.
  bool _acquireNominatimSlot() {
    final now = DateTime.now();
    if (_nominatimBackoffUntil != null && now.isBefore(_nominatimBackoffUntil!)) {
      return false;
    }
    if (_nextAllowedNominatimAt != null && now.isBefore(_nextAllowedNominatimAt!)) {
      return false;
    }
    _nextAllowedNominatimAt = now.add(nominatimMinInterval);
    return true;
  }

  static String _extractNominatimName(
    Map<String, dynamic> item,
    String fallbackQuery,
    String displayName,
    bool isTamilQuery,
  ) {
    final namedetails = item['namedetails'];
    if (namedetails is Map<String, dynamic>) {
      if (isTamilQuery) {
        final ta = namedetails['name:ta']?.toString().trim() ?? '';
        if (ta.isNotEmpty) return ta;
      } else {
        final en = namedetails['name:en']?.toString().trim() ?? '';
        if (en.isNotEmpty) return en;
      }
      final ndName = namedetails['name']?.toString().trim() ?? '';
      if (ndName.isNotEmpty) return ndName;
    }
    final rawName = (item['name'] as String? ?? '').trim();
    if (rawName.isNotEmpty) return rawName;
    final firstPart = displayName.split(',').first.trim();
    return firstPart.isNotEmpty ? firstPart : fallbackQuery;
  }

  /// Multi-tier real-world place search (OSM Nominatim + Photon merge -> Open-Meteo -> Offline + Saved Places)
  /// with shared Nominatim rate-limit protection, in-flight deduplication, category OSM tags, and Tamil/English support.
  Future<List<MapPlace>> searchPlaces(
    String query, {
    double? userLat,
    double? userLon,
    http.Client? client,
  }) async {
    final clean = query.trim();
    if (clean.length < 2) {
      _lastSearchError = null;
      return [];
    }

    final hasUserLocation = userLat != null &&
        userLon != null &&
        isValidCoordinates(userLat, userLon);

    // Cache key incorporates coarse grid (~10km) if user location is available
    final cacheKey = hasUserLocation
        ? '${clean.toLowerCase()}_${(userLat * 10).round()}_${(userLon * 10).round()}'
        : '${clean.toLowerCase()}_global';

    if (_searchCache.containsKey(cacheKey)) {
      _lastSearchError = null;
      TelemetryService.instance.logEvent(
        'place_search_result',
        parameters: {'result': 'success', 'provider_category': 'cache'},
      );
      return List<MapPlace>.from(_searchCache[cacheKey]!);
    }

    // Deduplicate concurrent identical in-flight requests
    final existingInFlight = _inFlightSearches[cacheKey];
    if (existingInFlight != null) {
      return existingInFlight;
    }

    final future = _executeSearchPlaces(
      clean,
      cacheKey: cacheKey,
      hasUserLocation: hasUserLocation,
      userLat: userLat,
      userLon: userLon,
      client: client,
    );
    _inFlightSearches[cacheKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightSearches[cacheKey], future)) {
        _inFlightSearches.remove(cacheKey);
      }
    }
  }

  Future<List<MapPlace>> _executeSearchPlaces(
    String clean, {
    required String cacheKey,
    required bool hasUserLocation,
    double? userLat,
    double? userLon,
    http.Client? client,
  }) async {
    _lastSearchError = null;
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    final isTamilQuery = containsTamil(clean);
    final requestHeaders = <String, String>{
      'User-Agent': 'ReadyToNavigateMotorcycleCompanion/1.0.0 (contact: readytonavigatesupport@gmail.com)',
      'Accept': 'application/json',
      if (!isTamilQuery) 'Accept-Language': 'en',
    };

    try {
      final nominatimResults = <MapPlace>[];
      var shouldQueryPhoton = true;

      // Tier 1: OpenStreetMap Nominatim with shared 1000ms rate limiter, namedetails=1 & viewbox bias
      try {
        final slotGranted = _acquireNominatimSlot();
        if (slotGranted) {
          String viewboxParam = '';
          if (hasUserLocation) {
            final minLon = (userLon! - 1.0).toStringAsFixed(4);
            final maxLat = (userLat! + 1.0).toStringAsFixed(4);
            final maxLon = (userLon + 1.0).toStringAsFixed(4);
            final minLat = (userLat - 1.0).toStringAsFixed(4);
            viewboxParam = '&viewbox=$minLon,$maxLat,$maxLon,$minLat&bounded=0';
          }
          final acceptLangParam = isTamilQuery ? '' : '&accept-language=en';

          final uri = Uri.parse(
            'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(clean)}&format=json&addressdetails=1&namedetails=1&limit=10$acceptLangParam$viewboxParam',
          );

          final response = await httpClient.get(
            uri,
            headers: requestHeaders,
          ).timeout(const Duration(seconds: 8));

          if (response.statusCode == 429) {
            // Back off Nominatim immediately without retry storm; fall through to Photon
            _nominatimBackoffUntil = DateTime.now().add(const Duration(seconds: 60));
            debugPrint('PlacesService: Nominatim rate-limited (429); continuing with Photon.');
          } else if (response.statusCode == 200) {
            final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;
            for (final item in data) {
              if (item is Map<String, dynamic>) {
                final lat = double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
                final lon = double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;
                if (!isValidCoordinates(lat, lon)) continue;

                final displayName = item['display_name'] as String? ?? clean;
                final name = _extractNominatimName(item, clean, displayName, isTamilQuery);
                final osmType = item['osm_type']?.toString();
                final osmId = item['osm_id']?.toString();
                final placeId = (osmType != null && osmId != null)
                    ? '${osmType}_$osmId'
                    : (item['place_id']?.toString() ??
                        '${lat.toStringAsFixed(4)}_${lon.toStringAsFixed(4)}');
                final type = item['type'] as String? ?? item['class'] as String? ?? 'Location';

                _addUniquePlace(
                  nominatimResults,
                  MapPlace(
                    id: 'search_$placeId',
                    name: name,
                    address: displayName,
                    latitude: lat,
                    longitude: lon,
                    placeId: placeId,
                    category: type.toUpperCase(),
                  ),
                );
              }
            }

            // Skip Photon only when Nominatim already returned >= 5 results with a strong direct match
            if (nominatimResults.length >= 5) {
              final qLower = clean.toLowerCase();
              final hasStrongMatch = nominatimResults.any(
                (p) => _computeNameMatchScore(p.name, p.address, qLower) >= 80,
              );
              if (hasStrongMatch) {
                shouldQueryPhoton = false;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('PlacesService: Nominatim search error: $e');
      }

      // Tier 2: Photon geocoding (queried when Nominatim is empty/throttled, < 5 results, or lacks strong match)
      final photonResults = <MapPlace>[];
      if (shouldQueryPhoton) {
        try {
          final locParam = hasUserLocation
              ? '&lat=${userLat!.toStringAsFixed(5)}&lon=${userLon!.toStringAsFixed(5)}'
              : '';
          final langParam = isTamilQuery ? '' : '&lang=en';
          final osmTags = isGenericCategoryQuery(clean) ? getCategoryOsmTags(clean) : const <String>[];
          final osmTagParam = osmTags.map((t) => '&osm_tag=${Uri.encodeComponent(t)}').join();

          final uri = Uri.parse(
            'https://photon.komoot.io/api/?q=${Uri.encodeComponent(clean)}&limit=10$locParam$langParam$osmTagParam',
          );

          final response = await httpClient.get(
            uri,
            headers: requestHeaders,
          ).timeout(const Duration(seconds: 8));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            final features = data['features'] as List<dynamic>? ?? [];

            for (final f in features) {
              final props = f['properties'] as Map<String, dynamic>? ?? {};
              final geom = f['geometry'] as Map<String, dynamic>? ?? {};
              final coords = geom['coordinates'] as List<dynamic>? ?? [];

              if (coords.length >= 2) {
                final lng = (coords[0] as num).toDouble();
                final lat = (coords[1] as num).toDouble();
                if (!isValidCoordinates(lat, lng)) continue;

                final name = props['name'] as String? ?? clean;
                final addressParts = [
                  props['street'],
                  props['city'] ?? props['town'] ?? props['village'] ?? props['district'],
                  props['state'],
                  props['country'],
                ].where((p) => p != null && p.toString().trim().isNotEmpty).toList();

                final address = addressParts.isNotEmpty
                    ? addressParts.join(', ')
                    : (props['country']?.toString() ?? 'Coordinate Location');

                final osmType = props['osm_type']?.toString();
                final osmId = props['osm_id']?.toString();
                final placeId = (osmType != null && osmId != null)
                    ? '${osmType}_$osmId'
                    : (osmId ?? '${lat.toStringAsFixed(4)}_${lng.toStringAsFixed(4)}');

                _addUniquePlace(
                  photonResults,
                  MapPlace(
                    id: 'search_$placeId',
                    name: name,
                    address: address,
                    latitude: lat,
                    longitude: lng,
                    placeId: placeId,
                    category: props['osm_value']?.toString().toUpperCase() ?? 'DESTINATION',
                  ),
                );
              }
            }
          }
        } catch (e) {
          debugPrint('PlacesService: Photon search error: $e');
        }
      }

      // Merge Nominatim + Photon results and compute provider consensus IDs
      if (nominatimResults.isNotEmpty || photonResults.isNotEmpty) {
        final merged = <MapPlace>[];
        final consensusIds = <String>{};

        for (final nPlace in nominatimResults) {
          _addUniquePlace(merged, nPlace);
        }
        for (final pPlace in photonResults) {
          final matchIdx = merged.indexWhere((existing) {
            if (existing.placeId != null &&
                pPlace.placeId != null &&
                existing.placeId == pPlace.placeId) {
              return true;
            }
            return (existing.latitude - pPlace.latitude).abs() < 0.0005 &&
                (existing.longitude - pPlace.longitude).abs() < 0.0005;
          });
          if (matchIdx >= 0) {
            consensusIds.add(merged[matchIdx].id);
          } else {
            _addUniquePlace(merged, pPlace);
          }
        }

        final ranked = _mergeSavedPlacesAndRank(
          merged,
          clean,
          userLat: userLat,
          userLon: userLon,
          consensusIds: consensusIds,
        );
        if (_searchCache.length >= _maxCacheEntries) {
          _searchCache.remove(_searchCache.keys.first);
        }
        _searchCache[cacheKey] = List<MapPlace>.from(ranked);
        _lastSearchError = null;
        TelemetryService.instance.logEvent(
          'place_search_result',
          parameters: {'result': 'success', 'provider_category': 'osm_merged'},
        );
        return ranked;
      }

      // Tier 2.5: Open-Meteo Geocoding fallback for cities/towns when OSM/Photon are unavailable
      try {
        final langParam = isTamilQuery ? '' : '&language=en';
        final uri = Uri.parse(
          'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(clean)}&count=10$langParam&format=json',
        );
        final response = await httpClient.get(
          uri,
          headers: requestHeaders,
        ).timeout(const Duration(seconds: 6));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final items = data['results'] as List<dynamic>? ?? [];
          final results = <MapPlace>[];

          for (final item in items) {
            if (item is Map<String, dynamic>) {
              final lat = (item['latitude'] as num?)?.toDouble() ?? 0.0;
              final lng = (item['longitude'] as num?)?.toDouble() ?? 0.0;
              if (lat == 0.0 && lng == 0.0) continue;

              final name = (item['name'] ?? clean).toString();
              final addressParts = [
                item['admin2'],
                item['admin1'],
                item['country'],
              ].where((p) => p != null && p.toString().trim().isNotEmpty).toList();
              final address = addressParts.isNotEmpty ? addressParts.join(', ') : name;
              final placeId = item['id']?.toString() ??
                  '${lat.toStringAsFixed(4)}_${lng.toStringAsFixed(4)}';

              _addUniquePlace(
                results,
                MapPlace(
                  id: 'search_om_$placeId',
                  name: name,
                  address: address,
                  latitude: lat,
                  longitude: lng,
                  placeId: placeId,
                  category: (item['feature_code'] ?? 'PLACE').toString().toUpperCase(),
                ),
              );
            }
          }

          if (results.isNotEmpty) {
            final ranked = _mergeSavedPlacesAndRank(results, clean, userLat: userLat, userLon: userLon);
            if (_searchCache.length >= _maxCacheEntries) {
              _searchCache.remove(_searchCache.keys.first);
            }
            _searchCache[cacheKey] = List<MapPlace>.from(ranked);
            _lastSearchError = null;
            TelemetryService.instance.logEvent(
              'place_search_result',
              parameters: {'result': 'success', 'provider_category': 'open_meteo'},
            );
            return ranked;
          }
        }
      } catch (e) {
        debugPrint('PlacesService: Open-Meteo geocoding error: $e');
      }

      // Tier 3: Offline Rider Database + Saved Places fallback
      final offlineMatches = _getOfflineRiderFallback(clean, userLat: userLat, userLon: userLon);
      final combinedFallback = _mergeSavedPlacesAndRank(
        offlineMatches,
        clean,
        userLat: userLat,
        userLon: userLon,
      );
      if (combinedFallback.isNotEmpty) {
        _lastSearchError = null;
        if (_searchCache.length >= _maxCacheEntries) {
          _searchCache.remove(_searchCache.keys.first);
        }
        _searchCache[cacheKey] = List<MapPlace>.from(combinedFallback);
        TelemetryService.instance.logEvent(
          'place_search_result',
          parameters: {'result': 'success', 'provider_category': 'offline'},
        );
        return combinedFallback;
      }

      // All engines returned no results
      _lastSearchError = 'No matching places found for "$clean". Try searching with a specific city, town, or landmark name.';
      TelemetryService.instance.logEvent(
        'place_search_result',
        parameters: {'result': 'failure', 'provider_category': 'none'},
      );
      return [];
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Comprehensive South India & Tamil Nadu rider destinations and city centers
  List<MapPlace> _getOfflineRiderFallback(
    String query, {
    double? userLat,
    double? userLon,
  }) {
    final q = query.toLowerCase().trim();
    final hasUserLocation = userLat != null &&
        userLon != null &&
        userLat != 0.0 &&
        userLon != 0.0;

    final allKnown = [
      // Cuddalore & Coastal Belt
      MapPlace(
        id: 'cuddalore_city',
        name: 'Cuddalore',
        address: 'Cuddalore District, Tamil Nadu, India',
        latitude: 11.7480,
        longitude: 79.7714,
        category: 'Coastal Highway',
      ),
      MapPlace(
        id: 'cuddalore_silver_beach',
        name: 'Silver Beach Cuddalore',
        address: 'Devanampattinam, Cuddalore, Tamil Nadu',
        latitude: 11.7410,
        longitude: 79.7820,
        category: 'Coastal Highway',
      ),
      MapPlace(
        id: 'cuddalore_old_town',
        name: 'Cuddalore Old Town',
        address: 'Old Town, Cuddalore, Tamil Nadu',
        latitude: 11.7289,
        longitude: 79.7618,
        category: 'Town Center',
      ),
      MapPlace(
        id: 'chidambaram_nataraja',
        name: 'Chidambaram',
        address: 'Chidambaram, Cuddalore District, Tamil Nadu',
        latitude: 11.3992,
        longitude: 79.6934,
        category: 'Heritage Destination',
      ),
      MapPlace(
        id: 'neyveli_township',
        name: 'Neyveli',
        address: 'Neyveli Township, Cuddalore District, Tamil Nadu',
        latitude: 11.5996,
        longitude: 79.4864,
        category: 'Town Center',
      ),
      // Puducherry / ECR Coastal Route
      MapPlace(
        id: 'known_3',
        name: 'Pondicherry Rock Beach',
        address: 'White Town, Puducherry',
        latitude: 11.9338,
        longitude: 79.8359,
        category: 'Highway Cruise',
      ),
      MapPlace(
        id: 'puducherry_promenade',
        name: 'Puducherry Promenade',
        address: 'Goubert Avenue, White Town, Puducherry',
        latitude: 11.9310,
        longitude: 79.8350,
        category: 'Coastal Highway',
      ),
      MapPlace(
        id: 'known_4',
        name: 'Mahabalipuram Shore Temple',
        address: 'Fisherman Colony, Mahabalipuram, Tamil Nadu',
        latitude: 12.6166,
        longitude: 80.1983,
        category: 'ECR Scenic',
      ),
      // Villupuram & Interior Hubs (Only matched if explicitly named!)
      MapPlace(
        id: 'villupuram_junction',
        name: 'Villupuram',
        address: 'Villupuram District, Tamil Nadu',
        latitude: 11.9401,
        longitude: 79.4861,
        category: 'Town Center',
      ),
      MapPlace(
        id: 'known_8',
        name: 'Kallakurichi Town Center',
        address: 'Kallakurichi District, Tamil Nadu',
        latitude: 11.7383,
        longitude: 78.9639,
        category: 'Town Center',
      ),
      MapPlace(
        id: 'tiruvannamalai_temple',
        name: 'Tiruvannamalai',
        address: 'Girivalam Road, Tiruvannamalai, Tamil Nadu',
        latitude: 12.2253,
        longitude: 79.0747,
        category: 'Spiritual Ride',
      ),
      // Hill Stations & Twisties
      MapPlace(
        id: 'known_2',
        name: 'Yelagiri Hills Viewpoint',
        address: 'Athanavur, Tirupattur, Tamil Nadu',
        latitude: 12.5893,
        longitude: 78.6324,
        category: 'Hills & Curves',
      ),
      MapPlace(
        id: 'known_5',
        name: 'Kolli Hills 70 Hairpin Bends',
        address: 'Namakkal District, Tamil Nadu',
        latitude: 11.2486,
        longitude: 78.3387,
        category: 'Twisties',
      ),
      MapPlace(
        id: 'known_ooty_hills',
        name: 'Ooty Hills',
        address: 'Nilgiris District, Tamil Nadu',
        latitude: 11.4102,
        longitude: 76.6950,
        category: 'Hill Station',
      ),
      MapPlace(
        id: 'known_6',
        name: 'Ooty Doddabetta Peak',
        address: 'Nilgiris, Tamil Nadu',
        latitude: 11.4014,
        longitude: 76.7360,
        category: 'Hill Station',
      ),
      MapPlace(
        id: 'kodaikanal_lake',
        name: 'Kodaikanal',
        address: 'Dindigul District, Tamil Nadu',
        latitude: 10.2381,
        longitude: 77.4892,
        category: 'Hill Station',
      ),
      MapPlace(
        id: 'yercaud_hills',
        name: 'Yercaud Shevaroys',
        address: 'Salem District, Tamil Nadu',
        latitude: 11.7753,
        longitude: 78.2093,
        category: 'Hills & Curves',
      ),
      // Major City Centers
      MapPlace(
        id: 'chennai_central',
        name: 'Chennai Central',
        address: 'Chennai, Tamil Nadu',
        latitude: 13.0827,
        longitude: 80.2707,
        category: 'Capital City',
      ),
      MapPlace(
        id: 'known_7',
        name: 'Marina Beach Road',
        address: 'Kamarajar Promenade, Chennai',
        latitude: 13.0500,
        longitude: 80.2824,
        category: 'City Ride',
      ),
      MapPlace(
        id: 'salem_city',
        name: 'Salem',
        address: 'Salem District, Tamil Nadu',
        latitude: 11.6643,
        longitude: 78.1460,
        category: 'City Center',
      ),
      MapPlace(
        id: 'trichy_rockfort',
        name: 'Tiruchirappalli (Trichy)',
        address: 'Tiruchirappalli, Tamil Nadu',
        latitude: 10.8270,
        longitude: 78.6970,
        category: 'City Center',
      ),
      MapPlace(
        id: 'coimbatore_center',
        name: 'Coimbatore',
        address: 'Coimbatore District, Tamil Nadu',
        latitude: 11.0168,
        longitude: 76.9558,
        category: 'City Center',
      ),
      MapPlace(
        id: 'madurai_meenakshi',
        name: 'Madurai',
        address: 'Madurai District, Tamil Nadu',
        latitude: 9.9195,
        longitude: 78.1193,
        category: 'City Center',
      ),
      MapPlace(
        id: 'vellore_fort',
        name: 'Vellore',
        address: 'Vellore District, Tamil Nadu',
        latitude: 12.9165,
        longitude: 79.1325,
        category: 'City Center',
      ),
      MapPlace(
        id: 'known_1',
        name: 'Motorcycle Authorized Service Hub',
        address: 'Authorized Service Hub, Chennai, Tamil Nadu',
        latitude: 13.0475,
        longitude: 80.2090,
        category: 'Service Hub',
      ),
    ];

    final isGeneric = isGenericCategoryQuery(q);

    // If query is generic (e.g. transit, hub, petrol, hotel), DO NOT return places based on category alone!
    // Never return Villupuram for generic queries!
    final matches = allKnown.where((p) {
      if (isGeneric) {
        if (hasUserLocation) {
          final dist = calculateDistanceKm(userLat, userLon, p.latitude, p.longitude);
          if (dist <= 35.0) {
            final catLower = p.category?.toLowerCase() ?? '';
            final nameLower = p.name.toLowerCase();
            return catLower.contains(q) || nameLower.contains(q);
          }
        }
        return false;
      }

      // Named / alias / typo match
      return _computeNameMatchScore(p.name, p.address, q) > 0;
    }).toList();

    return rankPlaces(matches, q, userLat: userLat, userLon: userLon);
  }
}
