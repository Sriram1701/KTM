import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';
import '../models/map_place.dart';
import '../providers/app_state.dart';
import '../services/app_permission_service.dart';
import '../services/places_service.dart';
import '../services/routing_service.dart';
import '../services/telemetry_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/open_saved_place_sheet.dart';
import 'bluetooth_screen.dart';

class NavigationScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final PlacesService? placesService;
  final VoidCallback? onPostStopCompleted;
  const NavigationScreen({
    super.key,
    this.onBack,
    this.placesService,
    this.onPostStopCompleted,
  });

  static const Duration searchDebounceDuration = Duration(milliseconds: 450);
  static const int maxExternalMapsRetries = 3;
  static const Duration externalMapsRetryDelay = Duration(milliseconds: 1200);

  /// Builds the primary and fallback URIs for opening Google Maps.
  /// If a destination is provided, opens turn-by-turn directions to it;
  /// otherwise opens Google Maps directly without requiring a destination.
  static ({Uri primary, Uri fallback}) buildGoogleMapsLaunchUris({
    double? destLat,
    double? destLng,
    String? destName,
    double? userLat,
    double? userLng,
  }) {
    final hasCoords = destLat != null && destLng != null;
    final hasName = destName != null && destName.trim().isNotEmpty;

    if (hasCoords || hasName) {
      final destinationQuery = hasCoords
          ? '$destLat,$destLng'
          : Uri.encodeComponent(destName!.trim());
      final originParam = (userLat != null && userLng != null)
          ? '&origin=$userLat,$userLng'
          : '';
      return (
        primary: Uri.parse('google.navigation:q=$destinationQuery&mode=d'),
        fallback: Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$destinationQuery$originParam',
        ),
      );
    }

    final geoUri = (userLat != null && userLng != null)
        ? Uri.parse('geo:$userLat,$userLng')
        : Uri.parse('geo:0,0');
    return (
      primary: geoUri,
      fallback: Uri.parse('https://www.google.com/maps'),
    );
  }

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> with WidgetsBindingObserver {
  late final TextEditingController _searchController;
  GoogleMapController? _mapController;
  bool _isLocationPermissionGranted = false;
  bool _isGpsEnabled = false;
  bool _hasDeniedLocation = false;
  bool _showNotificationAccessBanner = true;

  // Places & Search state
  late final PlacesService _placesService = widget.placesService ?? PlacesService();
  final RoutingService _routingService = RoutingService();
  Timer? _debounceTimer;
  int _searchRequestId = 0;
  String _lastSearchedQuery = '';
  List<MapPlace> _searchResults = [];
  bool _isSearching = false;
  bool _showSuggestions = false;
  String? _searchErrorMessage;
  MapPlace? _selectedPlace;
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};

  // Route & Navigation state
  RouteInfo? _currentRoute;
  bool _isCalculatingRoute = false;
  int _selectedRouteIndex = 0;
  bool _hasInitiallyCenteredOnUser = false;
  bool _hasShownBatteryGuidanceThisSession = false;
  bool _isStartingNavigation = false;

  // External Google Maps recovery state
  bool _externalMapsSessionActive = false;
  int _externalMapsRetryCount = 0;
  ({Uri primary, Uri fallback})? _lastExternalMapsUris;
  Timer? _externalMapsRetryTimer;
  bool _isLaunchingExternalMaps = false;
  bool _isRecoverySheetVisible = false;

  // Default camera position: Tamil Nadu / Chennai center
  static const LatLng _defaultLocation = LatLng(13.0827, 80.2707);
  static const CameraPosition _initialCameraPosition = CameraPosition(
    target: _defaultLocation,
    zoom: 13.0,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchController = TextEditingController();

    // Observe saved places updates
    _placesService.addListener(_onPlacesServiceChanged);

    // Initial permission and location verification
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recheckAllPermissions();
    });
  }

  void _onPlacesServiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recheckAllPermissions();
      if (mounted &&
          _externalMapsSessionActive &&
          !_isLaunchingExternalMaps &&
          (_externalMapsRetryTimer == null || !_externalMapsRetryTimer!.isActive)) {
        final appState = context.read<AppStateProvider>();
        if (!appState.navigationService.isNavigationActive) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _externalMapsSessionActive) {
              _showExternalMapsRecoverySheet();
            }
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _isStartingNavigation = false;
    _cancelExternalMapsRecovery();
    _placesService.removeListener(_onPlacesServiceChanged);
    _debounceTimer?.cancel();
    _debounceTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    final state = context.read<AppStateProvider>();
    if (state.hasValidGpsLocation) {
      _hasInitiallyCenteredOnUser = true;
      _animateCameraToPosition(state.currentLatitude!, state.currentLongitude!);
    }
  }

  LatLng _getRiderOrigin() {
    final state = context.read<AppStateProvider>();
    if (state.hasValidGpsLocation) {
      return LatLng(state.currentLatitude!, state.currentLongitude!);
    }
    return _defaultLocation;
  }

  /// Automatically re-checks both Location and Notification permission states in parallel
  Future<void> _recheckAllPermissions() async {
    if (!mounted) return;
    final state = context.read<AppStateProvider>();

    // Parallelize independent permission and status checks to eliminate startup delay
    final notificationFuture = state.checkNotificationAccess();
    final locationPermFuture = kIsWeb
        ? Future.value(PermissionStatus.granted)
        : Permission.locationWhenInUse.status.catchError((e) {
            debugPrint('Error checking location permission: $e');
            return PermissionStatus.denied;
          });
    final gpsOnFuture = kIsWeb
        ? Future.value(true)
        : state.isLocationServiceEnabled().catchError((e) {
            debugPrint('Error checking location service: $e');
            return false;
          });

    final results = await Future.wait([
      notificationFuture,
      locationPermFuture,
      gpsOnFuture,
    ]);

    final status = results[1] as PermissionStatus;
    final permGranted = status.isGranted || status.isLimited;
    final permDenied = status.isPermanentlyDenied;
    final gpsOn = results[2] as bool;

    if (mounted) {
      setState(() {
        _isLocationPermissionGranted = permGranted;
        _hasDeniedLocation = permDenied;
        _isGpsEnabled = gpsOn;
      });
    }

    // If both location permission and GPS are available, start tracking and sync position
    if (permGranted && gpsOn) {
      await state.startNativeGpsTracking();
      if (!state.hasValidGpsLocation) {
        final loc = await state.getCurrentLocation();
        if (loc != null && mounted) {
          final lat = (loc['latitude'] as num).toDouble();
          final lon = (loc['longitude'] as num).toDouble();
          _updateUserLocationMarker(lat, lon);
          if (!_hasInitiallyCenteredOnUser && _selectedPlace == null) {
            _hasInitiallyCenteredOnUser = true;
            _animateCameraToPosition(lat, lon);
          }
        }
      } else if (!_hasInitiallyCenteredOnUser && _selectedPlace == null) {
        _hasInitiallyCenteredOnUser = true;
        _animateCameraToPosition(state.currentLatitude!, state.currentLongitude!);
      }
    }
  }

  /// Handles "GRANT ACCESS" tap on the bottom Notification Access card
  Future<void> _handleGrantNotificationAccess() async {
    final state = context.read<AppStateProvider>();
    await AppPermissionService().showNotificationListenerConsentDialog(
      context,
      onConsentGranted: () => state.openNotificationSettings(),
    );
  }

  /// Recenter / Focus Location button handler:
  /// Direct native Android location permission and native GPS enable dialog without custom popups
  Future<void> _handleRecenterUserLocation() async {
    final state = context.read<AppStateProvider>();

    // 1. Direct native Android Location permission request if not yet granted
    if (!_isLocationPermissionGranted) {
      if (_hasDeniedLocation) {
        await openAppSettings();
        return;
      }

      final requested = await AppPermissionService().requestSingleSafe(Permission.locationWhenInUse);
      final granted = requested.isGranted || requested.isLimited;
      if (mounted) {
        setState(() {
          _isLocationPermissionGranted = granted;
          _hasDeniedLocation = requested.isPermanentlyDenied;
        });
      }
      if (!granted) {
        // Handled cleanly without repeating permission requests
        return;
      }
    }

    // 2. Check GPS / Location service switch via native prompt
    bool isGpsOn = await state.isLocationServiceEnabled();
    if (!isGpsOn) {
      // Trigger native Android system dialog (Google Play Services ResolvableApiException)
      final enabled = await state.promptEnableLocation();
      if (enabled) {
        isGpsOn = true;
      }
    }

    if (mounted) {
      setState(() => _isGpsEnabled = isGpsOn);
    }

    if (!isGpsOn) {
      // User dismissed native prompt; do not redirect to settings unnecessarily
      return;
    }

    // 3. Ensure native GPS tracking is active
    await state.startNativeGpsTracking(force: true);

    // 4. Query fresh location update directly from device and center camera
    final fresh = await state.getCurrentLocation(forceRefresh: true);
    if (fresh != null && fresh['latitude'] != null && fresh['longitude'] != null) {
      final lat = (fresh['latitude'] as num).toDouble();
      final lon = (fresh['longitude'] as num).toDouble();
      if (mounted) {
        _animateCameraToPosition(lat, lon);
      }
    } else if (state.hasValidGpsLocation && mounted) {
      _animateCameraToPosition(state.currentLatitude!, state.currentLongitude!);
    }
  }

  void _animateCameraToPosition(double lat, double lon, {double zoom = 16.0}) {
    if (_mapController == null) return;
    _updateUserLocationMarker(lat, lon);
    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(lat, lon),
          zoom: zoom,
        ),
      ),
    );
  }

  void _updateUserLocationMarker(double lat, double lon) {
    if (!mounted) return;
    setState(() {
      _markers.removeWhere((m) => m.markerId == const MarkerId('user_current_position'));
      _markers.add(
        Marker(
          markerId: const MarkerId('user_current_position'),
          position: LatLng(lat, lon),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          infoWindow: const InfoWindow(title: 'Your Location'),
          zIndexInt: 10,
        ),
      );
    });
  }

  // Real-time place search with 450ms debounce, unchanged-query dedup, and stale response rejection
  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchRequestId++;
      _lastSearchedQuery = '';
      setState(() {
        _searchResults = [];
        _isSearching = false;
        _showSuggestions = false;
        _searchErrorMessage = null;
      });
      return;
    }

    if (trimmed == _lastSearchedQuery && _searchResults.isNotEmpty && !_isSearching) {
      setState(() {
        _showSuggestions = true;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _showSuggestions = true;
      _searchErrorMessage = null;
    });

    final requestId = ++_searchRequestId;

    _debounceTimer = Timer(NavigationScreen.searchDebounceDuration, () async {
      if (!mounted || _searchRequestId != requestId) return;
      try {
        final state = context.read<AppStateProvider>();
        final userLat = state.hasValidGpsLocation ? state.currentLatitude : null;
        final userLon = state.hasValidGpsLocation ? state.currentLongitude : null;

        _lastSearchedQuery = trimmed;
        final results = await _placesService.searchPlaces(
          trimmed,
          userLat: userLat,
          userLon: userLon,
        );

        if (mounted && _searchRequestId == requestId && _searchController.text.trim() == trimmed) {
          setState(() {
            _searchResults = results;
            _searchErrorMessage = _placesService.lastSearchError;
            _isSearching = false;
          });
        }
      } catch (e) {
        if (mounted && _searchRequestId == requestId) {
          setState(() {
            _searchResults = [];
            _searchErrorMessage = 'Search service error. Please check connection.';
            _isSearching = false;
          });
        }
      }
    });
  }

  // Handle Enter / Submit on the search text field immediately without waiting for typing debounce
  Future<void> _handleSearchSubmitted(String query) async {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    FocusScope.of(context).unfocus();

    if (_searchResults.isNotEmpty && trimmed == _lastSearchedQuery) {
      await _selectPlace(_searchResults.first);
      return;
    }

    final requestId = ++_searchRequestId;
    _lastSearchedQuery = trimmed;

    setState(() {
      _isSearching = true;
      _showSuggestions = true;
      _searchErrorMessage = null;
    });

    try {
      final state = context.read<AppStateProvider>();
      final userLat = state.hasValidGpsLocation ? state.currentLatitude : null;
      final userLon = state.hasValidGpsLocation ? state.currentLongitude : null;

      final results = await _placesService.searchPlaces(
        trimmed,
        userLat: userLat,
        userLon: userLon,
      );

      if (mounted && _searchRequestId == requestId) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
          _searchErrorMessage = _placesService.lastSearchError;
        });

        if (results.isNotEmpty) {
          await _selectPlace(results.first);
        } else {
          // Do NOT force Villupuram or hardcoded coordinates.
          // Inform the user gracefully so they can refine their search.
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('No destination found for "$trimmed". Try adding a city name.'),
              backgroundColor: const Color(0xFF1E212B),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'DISMISS',
                textColor: KtmTheme.orange,
                onPressed: () {},
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted && _searchRequestId == requestId) {
        setState(() {
          _searchResults = [];
          _isSearching = false;
          _searchErrorMessage = 'Search service error. Please check connection.';
        });
      }
    }
  }

  // Selecting a place moves the map camera, drops marker, and calculates real driving route
  Future<void> _selectPlace(MapPlace place) async {
    FocusScope.of(context).unfocus();

    MapPlace activePlace = place;
    // Handle invalid or missing coordinates gracefully (e.g. NaN, infinite, out-of-range, or 0.0,0.0)
    if (!PlacesService.isValidCoordinates(activePlace.latitude, activePlace.longitude) &&
        activePlace.name.trim().isNotEmpty) {
      try {
        final state = context.read<AppStateProvider>();
        final resolved = await _placesService.searchPlaces(
          activePlace.name,
          userLat: state.hasValidGpsLocation ? state.currentLatitude : null,
          userLon: state.hasValidGpsLocation ? state.currentLongitude : null,
        );
        final validMatch = resolved.where(
          (p) => PlacesService.isValidCoordinates(p.latitude, p.longitude),
        );
        if (validMatch.isNotEmpty) {
          activePlace = validMatch.first;
        }
      } catch (_) {}
    }

    if (!PlacesService.isValidCoordinates(activePlace.latitude, activePlace.longitude)) {
      if (mounted) {
        setState(() {
          _selectedPlace = null;
          _currentRoute = null;
          _isCalculatingRoute = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Valid coordinates are not available for "${place.name}". Please choose another destination.'),
            backgroundColor: const Color(0xFF1E212B),
          ),
        );
      }
      return;
    }

    final destLatLng = LatLng(activePlace.latitude, activePlace.longitude);
    final originLatLng = _getRiderOrigin();

    setState(() {
      _selectedPlace = activePlace;
      _showSuggestions = false;
      _searchController.text = activePlace.name;
      _selectedRouteIndex = 0;
      _isCalculatingRoute = true;
      _markers.removeWhere((m) => m.markerId.value != 'user_current_position');
      _markers.add(
        Marker(
          markerId: MarkerId('dest_${activePlace.id}'),
          position: destLatLng,
          infoWindow: InfoWindow(
            title: activePlace.name,
            snippet: activePlace.address,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        ),
      );
    });

    // Animate camera to destination immediately
    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(destLatLng, 14.5),
    );

    // Calculate real driving route
    try {
      final route = await _routingService.calculateRoute(originLatLng, destLatLng);
      if (mounted) {
        setState(() {
          _currentRoute = route;
          _isCalculatingRoute = false;
          _updatePolylines(route);
        });

        // Fit bounds to show entire route if multiple points exist
        if (route.points.length > 1) {
          _fitRouteBounds(originLatLng, destLatLng, route.points);
        }
      }
    } catch (e) {
      debugPrint('Route calculation error: $e');
      if (mounted) {
        setState(() {
          _isCalculatingRoute = false;
        });
      }
    }
  }

  void _updatePolylines(RouteInfo route) {
    final polylines = <Polyline>{};

    // Alternative routes in subtle grey
    for (int i = 0; i < route.alternatives.length; i++) {
      polylines.add(
        Polyline(
          polylineId: PolylineId('alt_route_$i'),
          points: route.alternatives[i],
          color: Colors.white24,
          width: 4,
          consumeTapEvents: true,
          onTap: () {
            setState(() {
              _selectedRouteIndex = i + 1;
            });
          },
        ),
      );
    }

    // Primary route in bright KTM Orange
    polylines.add(
      Polyline(
        polylineId: const PolylineId('primary_route'),
        points: route.points,
        color: KtmTheme.orange,
        width: 6,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    );

    _polylines = polylines;
  }

  void _fitRouteBounds(LatLng p1, LatLng p2, List<LatLng> points) {
    double minLat = min(p1.latitude, p2.latitude);
    double maxLat = max(p1.latitude, p2.latitude);
    double minLng = min(p1.longitude, p2.longitude);
    double maxLng = max(p1.longitude, p2.longitude);

    for (final pt in points) {
      if (pt.latitude < minLat) minLat = pt.latitude;
      if (pt.latitude > maxLat) maxLat = pt.latitude;
      if (pt.longitude < minLng) minLng = pt.longitude;
      if (pt.longitude > maxLng) maxLng = pt.longitude;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );

    _mapController?.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 65.0),
    );
  }

  // Tapping Save Place
  Future<void> _handleSavePlace(MapPlace place) async {
    final alreadySaved = _placesService.isPlaceSaved(place);
    if (alreadySaved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${place.name} is already in your Saved Places.'),
          backgroundColor: const Color(0xFF1E212B),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final saved = await _placesService.savePlace(place);
    if (mounted && saved) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: KtmTheme.orange, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Saved "${place.name}" successfully!'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF141416),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  // Start Navigation with Bluetooth Independence check
  void _initiateNavigation(BuildContext context, AppStateProvider state, String destination) {
    final trimmed = destination.trim();
    if (trimmed.isEmpty) return;
    if (state.isMapNavigationActive || _isStartingNavigation) return;

    if (state.isBtConnected) {
      unawaited(_executeStartNavigation(state, trimmed));
    } else {
      _showBluetoothReminder(context, state, trimmed);
    }
  }

  Future<void> _executeStartNavigation(
      AppStateProvider state, String destination) async {
    final trimmed = destination.trim();
    if (trimmed.isEmpty) return;
    if (state.isMapNavigationActive || _isStartingNavigation) return;

    if (_selectedPlace != null &&
        !PlacesService.isValidCoordinates(_selectedPlace!.latitude, _selectedPlace!.longitude)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot start navigation: invalid destination coordinates.'),
          backgroundColor: Color(0xFF1E212B),
        ),
      );
      return;
    }

    _isStartingNavigation = true;
    var shouldOpenBatterySettings = false;
    try {
      if (!_hasShownBatteryGuidanceThisSession && !kIsWeb) {
        final isExempt = await state.navigationService.checkBatteryOptimizationIgnored();
        if (!mounted) return;
        if (state.isMapNavigationActive) return;

        if (!isExempt) {
          final action = await _showBatteryOptimizationGuidance();
          if (!mounted) return;
          if (state.isMapNavigationActive) return;
          _hasShownBatteryGuidanceThisSession = true;
          if (action == null) return;
          shouldOpenBatterySettings = action == _BatteryGuidanceAction.openSettings;
        }
      }

      if (state.isMapNavigationActive) return;
      await state.startNavigationSession(trimmed, route: _currentRoute);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.navigation_rounded, color: KtmTheme.orange, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('Navigation to "$trimmed" active')),
            ],
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF1E212B),
        ),
      );

      if (shouldOpenBatterySettings) {
        await state.openBatteryOptimizationSettings();
      }
    } finally {
      _isStartingNavigation = false;
    }
  }

  Future<_BatteryGuidanceAction?> _showBatteryOptimizationGuidance() {
    return showModalBottomSheet<_BatteryGuidanceAction>(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.battery_alert_rounded, color: KtmTheme.orange, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Background Battery Check',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0E13),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Android battery restrictions may interrupt background GPS and TFT updates when your screen is off.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'திரை அணைந்தாலும் navigation தொடர்ந்து இயங்க Battery Settings-ல் Unrestricted தேர்வு செய்யலாம்.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, _BatteryGuidanceAction.continueNav),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Continue',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, _BatteryGuidanceAction.openSettings),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: KtmTheme.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Open Battery Settings',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _cancelExternalMapsRecovery() {
    _externalMapsRetryTimer?.cancel();
    _externalMapsRetryTimer = null;
    _externalMapsSessionActive = false;
    _externalMapsRetryCount = 0;
    _lastExternalMapsUris = null;
    _isLaunchingExternalMaps = false;
  }

  void _stopNavigation(BuildContext context, AppStateProvider state) {
    _cancelExternalMapsRecovery();
    state.stopNavigationSession();
    _hasShownBatteryGuidanceThisSession = false;
    _lastSearchedQuery = '';
    setState(() {
      _polylines = {};
      _markers = {};
      _selectedPlace = null;
      _currentRoute = null;
      _searchController.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Navigation session ended.'),
        duration: Duration(seconds: 2),
      ),
    );
    widget.onPostStopCompleted?.call();
  }

  // Bluetooth Disconnected Reminder modal
  void _showBluetoothReminder(BuildContext context, AppStateProvider state, String destination) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.bluetooth_searching_rounded, color: KtmTheme.orange, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Motorcycle Bluetooth',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0E13),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Text(
                  'Bluetooth is not connected. Navigation will continue on your phone. Connect your bike if supported TFT navigation is available.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(_executeStartNavigation(state, destination));
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Continue Without Bluetooth',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const BluetoothScreen()),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: KtmTheme.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Connect Bluetooth',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Voice Search Dialog
  Future<void> _openVoiceSearchDialog(BuildContext context) async {
    final state = context.read<AppStateProvider>();
    final speech = stt.SpeechToText();
    bool hasSpeech = false;
    String recognizedText = '';
    bool isListening = false;
    String statusMessage = 'Initializing speech recognition...';

    final hasMic = await AppPermissionService().checkMicrophonePermission();
    if (!hasMic) {
      final req = await AppPermissionService().requestSingleSafe(Permission.microphone);
      if (!req.isGranted) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Microphone permission is required for Voice Search.'),
              backgroundColor: Color(0xFF1E212B),
            ),
          );
        }
        return;
      }
    }

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setSheetState) {
          Future<void> startListening() async {
            try {
              hasSpeech = await speech.initialize(
                onError: (err) {
                  setSheetState(() {
                    statusMessage = 'Could not understand. Please try again.';
                    isListening = false;
                  });
                },
                onStatus: (status) {
                  if (status == 'done' || status == 'notListening') {
                    setSheetState(() => isListening = false);
                  }
                },
              );

              if (hasSpeech) {
                setSheetState(() {
                  isListening = true;
                  statusMessage = 'Listening... Speak destination (e.g. Cuddalore, Yelagiri)';
                });

                final langCode = state.voiceAssistant.language;
                await speech.listen(
                  onResult: (res) {
                    setSheetState(() {
                      recognizedText = res.recognizedWords;
                      if (res.finalResult) {
                        isListening = false;
                        statusMessage = 'Recognized destination';
                      }
                    });
                  },
                  listenOptions: stt.SpeechListenOptions(
                    localeId: langCode,
                    listenMode: stt.ListenMode.confirmation,
                  ),
                );
              }
            } catch (e) {
              setSheetState(() {
                statusMessage = 'Microphone service error. Type destination instead.';
                isListening = false;
              });
            }
          }

          if (!hasSpeech && !isListening && statusMessage.startsWith('Init')) {
            startListening();
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'VOICE DESTINATION SEARCH',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: KtmTheme.orange,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Language: ${state.voiceAssistant.languageDisplayName}',
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                  const SizedBox(height: 24),
                  // Animated Mic Icon
                  GestureDetector(
                    onTap: isListening
                        ? () {
                            speech.stop();
                            setSheetState(() => isListening = false);
                          }
                        : startListening,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isListening ? KtmTheme.orange : const Color(0xFF1E212B),
                        border: Border.all(color: KtmTheme.orange, width: 2),
                        boxShadow: isListening
                            ? [
                                BoxShadow(
                                  color: KtmTheme.orange.withValues(alpha: 0.4),
                                  blurRadius: 18,
                                  spreadRadius: 4,
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        isListening ? Icons.mic : Icons.mic_none,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    statusMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: isListening ? Colors.white70 : Colors.white54,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Recognized Text Card
                  if (recognizedText.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D0E13),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.6)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('DESTINATION DETECTED:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white38)),
                          const SizedBox(height: 4),
                          Text(
                            recognizedText,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  // Action buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            speech.stop();
                            Navigator.pop(ctx);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white70,
                            side: const BorderSide(color: Colors.white24),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('CANCEL'),
                        ),
                      ),
                      if (recognizedText.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              speech.stop();
                              Navigator.pop(ctx);
                              _searchController.text = recognizedText;
                              _handleSearchSubmitted(recognizedText);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: KtmTheme.orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('SEARCH ON MAP', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Saved Places Modal Sheet
  void _showSavedPlacesModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalContext, setModalState) {
          final places = _placesService.savedPlaces;

          return SafeArea(
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.75,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.bookmark_rounded, color: KtmTheme.orange, size: 22),
                      const SizedBox(width: 8),
                      const Text(
                        'Saved Places',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${places.length} saved',
                        style: const TextStyle(fontSize: 12, color: Colors.white54, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (places.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.location_off_rounded, size: 48, color: Colors.white24),
                            SizedBox(height: 12),
                            Text(
                              'No Saved Places Yet',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white70),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Search for a destination and tap "Save Place" to bookmark your favorite motorcycle spots.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.white38),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: places.length,
                        separatorBuilder: (ctx, index) => const SizedBox(height: 8),
                        itemBuilder: (c, index) {
                          final place = places[index];
                          return Material(
                            color: const Color(0xFF0D0E13),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              leading: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: KtmTheme.orange.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.place_rounded, color: KtmTheme.orange, size: 20),
                              ),
                              title: Text(
                                place.name,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.white),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                place.address,
                                style: const TextStyle(fontSize: 11, color: Colors.white54),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.white38, size: 20),
                                onPressed: () async {
                                  await _placesService.deletePlace(place.id);
                                  setModalState(() {});
                                  if (mounted) setState(() {});
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _showOpenSavedPlaceSelection(place);
                              },
                            ),
                          ),
                        );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Open Saved Place Selection Bottom Sheet (In-app or Google Maps)
  void _showOpenSavedPlaceSelection(MapPlace place) {
    OpenSavedPlaceSheet.show(
      context: context,
      place: place,
      onOpenInApp: () => _selectPlace(place),
      onContinueInGoogleMaps: () => _launchExternalGoogleMapsForPlace(place),
    );
  }

  Future<bool> _launchExternalMapsWithRecovery(
    ({Uri primary, Uri fallback}) uris, {
    bool isAutoRetry = false,
    bool isManualRetry = false,
  }) async {
    if (_isLaunchingExternalMaps) return false;
    if (!isAutoRetry && !isManualRetry) {
      _externalMapsRetryTimer?.cancel();
      _externalMapsRetryTimer = null;
      _externalMapsRetryCount = 0;
    }

    _externalMapsSessionActive = true;
    _lastExternalMapsUris = uris;
    _isLaunchingExternalMaps = true;

    bool launched = false;
    try {
      if (await canLaunchUrl(uris.primary)) {
        launched = await launchUrl(uris.primary, mode: LaunchMode.externalApplication);
      } else if (await canLaunchUrl(uris.fallback)) {
        launched = await launchUrl(uris.fallback, mode: LaunchMode.externalApplication);
      } else {
        launched = await launchUrl(uris.fallback, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      debugPrint('NavigationScreen: Failed to launch Google Maps intent: $e');
      try {
        launched = await launchUrl(uris.fallback, mode: LaunchMode.externalApplication);
      } catch (_) {
        launched = false;
      }
    } finally {
      _isLaunchingExternalMaps = false;
    }

    if (launched) {
      TelemetryService.instance.logEvent(
        'nav_session_started',
        parameters: {'navigation_mode': 'external'},
      );
      return true;
    }

    if (!mounted || !_externalMapsSessionActive) return false;

    if (!isManualRetry && _externalMapsRetryCount < NavigationScreen.maxExternalMapsRetries) {
      if (_externalMapsRetryTimer == null || !_externalMapsRetryTimer!.isActive) {
        _externalMapsRetryCount++;
        _externalMapsRetryTimer = Timer(NavigationScreen.externalMapsRetryDelay, () {
          _externalMapsRetryTimer = null;
          if (!mounted || !_externalMapsSessionActive) return;
          final retryUris = _lastExternalMapsUris;
          if (retryUris != null) {
            unawaited(_launchExternalMapsWithRecovery(retryUris, isAutoRetry: true));
          }
        });
      }
      return false;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Could not launch Google Maps. Please ensure Google Maps or a web browser is available.',
            style: TextStyle(color: Colors.white, fontSize: 13),
          ),
          backgroundColor: const Color(0xFF1E202C),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      _showExternalMapsRecoverySheet();
    }
    return false;
  }

  void _showExternalMapsRecoverySheet() {
    if (!mounted || _isRecoverySheetVisible || !_externalMapsSessionActive) return;
    _isRecoverySheetVisible = true;
    final state = context.read<AppStateProvider>();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: KtmTheme.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.map_outlined, color: KtmTheme.orange, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Google Maps Recovery',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'External Google Maps navigation is no longer active. You can retry opening Google Maps or stop navigation.',
                style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 8),
              Text(
                'Retries used: $_externalMapsRetryCount / ${NavigationScreen.maxExternalMapsRetries}',
                style: const TextStyle(fontSize: 11.5, color: Colors.white54),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('maps_recovery_stop_button'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _stopNavigation(context, state);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Stop Navigation',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('maps_recovery_retry_button'),
                      onPressed: (_externalMapsRetryCount >= NavigationScreen.maxExternalMapsRetries ||
                              _isLaunchingExternalMaps)
                          ? null
                          : () {
                              final uris = _lastExternalMapsUris;
                              Navigator.pop(ctx);
                              if (uris != null) {
                                _externalMapsRetryCount++;
                                unawaited(_launchExternalMapsWithRecovery(uris, isManualRetry: true));
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: KtmTheme.orange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Retry Maps',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      _isRecoverySheetVisible = false;
    });
  }

  // Launches Google Maps directly for the selected saved place
  Future<void> _launchExternalGoogleMapsForPlace(MapPlace place) async {
    final state = context.read<AppStateProvider>();
    final hasValidCoordinates = (place.latitude != 0.0 || place.longitude != 0.0) &&
        !place.latitude.isNaN &&
        !place.longitude.isNaN &&
        place.latitude >= -90.0 &&
        place.latitude <= 90.0 &&
        place.longitude >= -180.0 &&
        place.longitude <= 180.0;

    final String? destName;
    if (hasValidCoordinates) {
      destName = null;
    } else if (place.name.trim().isNotEmpty) {
      destName = place.name.trim();
    } else if (place.address.trim().isNotEmpty) {
      destName = place.address.trim();
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Coordinates and name unavailable for this saved place.'),
            backgroundColor: const Color(0xFF1E202C),
          ),
        );
      }
      return;
    }

    final uris = NavigationScreen.buildGoogleMapsLaunchUris(
      destLat: hasValidCoordinates ? place.latitude : null,
      destLng: hasValidCoordinates ? place.longitude : null,
      destName: destName,
      userLat: state.hasValidGpsLocation ? state.currentLatitude : null,
      userLng: state.hasValidGpsLocation ? state.currentLongitude : null,
    );

    await _launchExternalMapsWithRecovery(uris);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();

    // Check if an external screen (e.g. SavedPlacesScreen) requested selecting a place
    if (state.pendingNavigationPlace != null) {
      final pendingPlace = state.pendingNavigationPlace!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          state.setPendingNavigationPlace(null);
          _selectPlace(pendingPlace);
        }
      });
    }

    // Once a valid GPS lock is established, automatically center camera once on the rider's real position
    if (state.hasValidGpsLocation && !_hasInitiallyCenteredOnUser && _selectedPlace == null) {
      _hasInitiallyCenteredOnUser = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _mapController != null) {
          _mapController!.animateCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(state.currentLatitude!, state.currentLongitude!),
              15.0,
            ),
          );
        }
      });
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      body: SafeArea(
        child: Column(
          children: [
            // Top Header: Left-aligned GOOGLE MAPS Title with Back Button
            _buildTopHeader(context),

            // Top Search Bar with Destination input & Saved Places button
            _buildSearchAndSavedPlacesBar(context, state),

            // Google Maps Continuation Action Button
            _buildContinueInGoogleMapsButton(context, state),

            // Interactive Google Map Body with Floating Controls & Overlays
            Expanded(
              child: Stack(
                children: [
                  // Normal GoogleMap Widget with Native Colors (style: null)
                  GoogleMap(
                    initialCameraPosition: _initialCameraPosition,
                    onMapCreated: _onMapCreated,
                    markers: _markers,
                    polylines: _polylines,
                    myLocationEnabled: _isLocationPermissionGranted && _isGpsEnabled,
                    myLocationButtonEnabled: false, // Using custom floating target button
                    zoomControlsEnabled: false,     // Using custom floating +/- buttons
                    zoomGesturesEnabled: true,
                    scrollGesturesEnabled: true,
                    rotateGesturesEnabled: true,
                    tiltGesturesEnabled: true,
                    compassEnabled: true,
                    mapToolbarEnabled: false,
                    gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                      Factory<OneSequenceGestureRecognizer>(
                        () => EagerGestureRecognizer(),
                      ),
                    },
                    // Normal roadmap colors with native roads, greenery, water, landmarks & labels
                    style: null,
                  ),

                  // Right-side Floating Action Controls Stack (Recenter, Zoom In/Out)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: _buildFloatingControlsColumn(context, state),
                  ),

                  // Search Suggestions Overlay
                  if (_showSuggestions)
                    Positioned(
                      top: 4,
                      left: 16,
                      right: 16,
                      child: _buildSearchSuggestionsCard(context, state),
                    ),

                  // Destination Selected Floating Card
                  if (_selectedPlace != null && !_showSuggestions && !state.isNavigationSessionActive)
                    Positioned(
                      bottom: 16,
                      left: 16,
                      right: 16,
                      child: _buildSelectedPlaceCard(context, state, _selectedPlace!),
                    ),

                  // Bottom Notification Access Banner (shown only when access is missing and not dismissed)
                  if (!state.isNotificationAccessGranted && _showNotificationAccessBanner && !state.isNavigationSessionActive)
                    Positioned(
                      bottom: (_selectedPlace != null) ? 180 : 16,
                      left: 16,
                      right: 16,
                      child: _buildNotificationAccessCard(context, state),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Top Header: Left-aligned GOOGLE MAPS Title with Back Arrow
  Widget _buildTopHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 8, bottom: 4, left: 12, right: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                if (widget.onBack != null) {
                  widget.onBack!();
                } else if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF141416),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'GOOGLE MAPS',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 1.8,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // Top Search & Saved Places Bar
  Widget _buildSearchAndSavedPlacesBar(BuildContext context, AppStateProvider state) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          // Search Field
          Expanded(
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF141416),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: state.isNavigationSessionActive ? KtmTheme.orange.withValues(alpha: 0.6) : Colors.white12,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: KtmTheme.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                      textInputAction: TextInputAction.search,
                      onChanged: _onSearchChanged,
                      onSubmitted: _handleSearchSubmitted,
                      decoration: const InputDecoration(
                        hintText: 'Search destination...',
                        hintStyle: TextStyle(fontSize: 12, color: Colors.white38),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        if (state.isNavigationSessionActive) {
                          _stopNavigation(context, state);
                        } else {
                          setState(() {
                            _searchController.clear();
                            _showSuggestions = false;
                            _searchResults = [];
                            _selectedPlace = null;
                            _polylines = {};
                            _markers = {};
                          });
                        }
                      },
                      child: const Icon(Icons.close_rounded, color: Colors.white38, size: 18),
                    )
                  else
                    GestureDetector(
                      onTap: () => _openVoiceSearchDialog(context),
                      child: Icon(Icons.mic_rounded, color: KtmTheme.orange, size: 20),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Saved Places Outlined Action Button
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 115),
            child: OutlinedButton.icon(
              onPressed: () => _showSavedPlacesModal(context),
              icon: Icon(Icons.bookmark_border_rounded, size: 16, color: KtmTheme.orange),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Saved Places',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: KtmTheme.orange,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: KtmTheme.orange, width: 1.2),
                backgroundColor: const Color(0x1AFF6600),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: const Size(0, 44),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Google Maps Continuation Action Button
  Widget _buildContinueInGoogleMapsButton(BuildContext context, AppStateProvider state) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _continueInGoogleMaps(context, state),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF141416),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.45), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.map_rounded,
                    color: KtmTheme.orange,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Continue in Google Maps',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.open_in_new_rounded,
                    color: KtmTheme.orange.withValues(alpha: 0.8),
                    size: 13,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Opens Google Maps directly, preserving destination handoff if one is selected.
  Future<void> _continueInGoogleMaps(BuildContext context, AppStateProvider state) async {
    double? destLat;
    double? destLng;
    String? destName;

    final searchInput = _searchController.text.trim();

    if (_selectedPlace != null &&
        PlacesService.isValidCoordinates(_selectedPlace!.latitude, _selectedPlace!.longitude)) {
      destLat = _selectedPlace!.latitude;
      destLng = _selectedPlace!.longitude;
      destName = _selectedPlace!.name;
    } else if (state.isNavigationSessionActive && state.activeDestination.isNotEmpty) {
      destName = state.activeDestination;
      if (state.activeRoute != null && state.activeRoute!.points.isNotEmpty) {
        final routeEnd = state.activeRoute!.points.last;
        if (PlacesService.isValidCoordinates(routeEnd.latitude, routeEnd.longitude)) {
          destLat = routeEnd.latitude;
          destLng = routeEnd.longitude;
        }
      }
    } else if (searchInput.isNotEmpty) {
      destName = searchInput;
    }

    final uris = NavigationScreen.buildGoogleMapsLaunchUris(
      destLat: destLat,
      destLng: destLng,
      destName: destName,
      userLat: state.hasValidGpsLocation ? state.currentLatitude : null,
      userLng: state.hasValidGpsLocation ? state.currentLongitude : null,
    );

    await _launchExternalMapsWithRecovery(uris);
  }

  // Right-side Floating Action Controls (Location Recenter, Zoom In/Out)
  Widget _buildFloatingControlsColumn(BuildContext context, AppStateProvider state) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Current Location Recenter Target Button
        _buildFloatingActionButton(
          icon: Icons.my_location_rounded,
          tooltip: 'My Location',
          onTap: _handleRecenterUserLocation,
        ),
        const SizedBox(height: 12),

        // 2. Zoom In Button
        _buildFloatingActionButton(
          icon: Icons.add_rounded,
          tooltip: 'Zoom In',
          onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
        ),
        const SizedBox(height: 4),

        // 3. Zoom Out Button
        _buildFloatingActionButton(
          icon: Icons.remove_rounded,
          tooltip: 'Zoom Out',
          onTap: () => _mapController?.animateCamera(CameraUpdate.zoomOut()),
        ),
      ],
    );
  }

  Widget _buildFloatingActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141416).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: KtmTheme.orange, size: 20),
          ),
        ),
      ),
    );
  }

  // Notification Access Banner placed at the bottom of the map (Matching Image 2)
  Widget _buildNotificationAccessCard(BuildContext context, AppStateProvider state) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141416).withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KtmTheme.orange, width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Colors.black87,
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: KtmTheme.orange.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.notifications_active_rounded, color: KtmTheme.orange, size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'NOTIFICATION ACCESS REQUIRED',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Grant access to read Google Maps directions',
                  style: TextStyle(fontSize: 10.5, color: Colors.white60),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _handleGrantNotificationAccess,
            style: ElevatedButton.styleFrom(
              backgroundColor: KtmTheme.orange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text(
              'GRANT',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () => setState(() => _showNotificationAccessBanner = false),
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, color: Colors.white54, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  // Search Suggestions Card Overlay
  Widget _buildSearchSuggestionsCard(BuildContext context, AppStateProvider state) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 310),
        decoration: BoxDecoration(
          color: const Color(0xFF141416),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.5)),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!state.hasValidGpsLocation)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  border: Border(
                    bottom: BorderSide(color: Colors.amber.withValues(alpha: 0.35)),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_off_rounded, color: Colors.amberAccent, size: 16),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Location off. Showing general results. Enable GPS for nearby places.',
                        style: TextStyle(fontSize: 11, color: Colors.amberAccent, fontWeight: FontWeight.w500),
                      ),
                    ),
                    TextButton(
                      onPressed: _handleRecenterUserLocation,
                      style: TextButton.styleFrom(
                        foregroundColor: KtmTheme.orange,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('ENABLE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            Flexible(
              child: _isSearching
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: KtmTheme.orange),
                            ),
                            const SizedBox(width: 12),
                            const Text('Searching places...', style: TextStyle(fontSize: 12, color: Colors.white70)),
                          ],
                        ),
                      ),
                    )
                  : _searchErrorMessage != null && _searchResults.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.info_outline_rounded, color: Colors.amberAccent, size: 18),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _searchErrorMessage!,
                                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton.icon(
                                icon: const Icon(Icons.refresh_rounded, size: 14),
                                label: const Text('Retry Search', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: KtmTheme.orange,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: () => _onSearchChanged(_searchController.text),
                              ),
                            ],
                          ),
                        )
                      : _searchResults.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: Text(
                                  'No matching places found for "${_searchController.text.trim()}".\nTry searching for a city, town, or landmark.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12, color: Colors.white54, height: 1.4),
                                ),
                              ),
                            )
                          : ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: _searchResults.length,
                            separatorBuilder: (ctx, index) => const Divider(height: 1, color: Colors.white10),
                            itemBuilder: (ctx, idx) {
                              final item = _searchResults[idx];
                              return Material(
                                color: Colors.transparent,
                                child: ListTile(
                                  dense: true,
                                  leading: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: KtmTheme.orange.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.location_on_rounded, color: KtmTheme.orange, size: 18),
                                  ),
                                  title: Text(
                                    item.name,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    item.address,
                                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (item.formattedDistance != null)
                                        Text(
                                          item.formattedDistance!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: KtmTheme.orange,
                                          ),
                                        ),
                                      if (item.category != null) ...[
                                        const SizedBox(height: 2),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: Colors.white10,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            item.category!,
                                            style: const TextStyle(
                                              fontSize: 8.5,
                                              color: Colors.white70,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  onTap: () => _selectPlace(item),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    ),
  );
}

  // Selected Place Floating Card with Distance, Travel Time, Save & Start Navigation
  Widget _buildSelectedPlaceCard(BuildContext context, AppStateProvider state, MapPlace place) {
    final isSaved = _placesService.isPlaceSaved(place);
    final route = _currentRoute;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141416).withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KtmTheme.orange.withValues(alpha: 0.6)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black87,
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: KtmTheme.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.place_rounded, color: KtmTheme.orange, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.address,
                      style: const TextStyle(fontSize: 11, color: Colors.white60),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white38, size: 20),
                onPressed: () {
                  setState(() {
                    _selectedPlace = null;
                    _markers = {};
                    _polylines = {};
                    _currentRoute = null;
                  });
                },
              ),
            ],
          ),

          // Route Distance & Duration metrics bar
          if (_isCalculatingRoute)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: KtmTheme.orange),
                  ),
                  const SizedBox(width: 8),
                  const Text('Calculating fastest route...', style: TextStyle(fontSize: 11, color: Colors.white60)),
                ],
              ),
            )
          else if (route != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0D0E13),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  Icon(Icons.directions_bike_rounded, color: KtmTheme.orange, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    route.formattedDistance,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 10),
                  const Text('•', style: TextStyle(color: Colors.white38)),
                  const SizedBox(width: 10),
                  Icon(Icons.access_time_rounded, color: Colors.white70, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    route.formattedDuration,
                    style: const TextStyle(color: Color(0xFF00E676), fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedRouteIndex > 0 ? 'Route ${_selectedRouteIndex + 1}' : route.summary,
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          Row(
            children: [
              // Save Place Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _handleSavePlace(place),
                  icon: Icon(
                    isSaved ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                    size: 16,
                    color: isSaved ? const Color(0xFF00E676) : KtmTheme.orange,
                  ),
                  label: Text(
                    isSaved ? 'Saved' : 'Save Place',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSaved ? const Color(0xFF00E676) : KtmTheme.orange,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isSaved ? const Color(0xFF00E676) : KtmTheme.orange,
                      width: 1.2,
                    ),
                    backgroundColor: (isSaved ? const Color(0xFF00E676) : KtmTheme.orange).withValues(alpha: 0.1),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Start Navigation Button
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _initiateNavigation(context, state, place.name),
                  icon: const Icon(Icons.navigation_rounded, size: 16),
                  label: const Text(
                    'Start Navigation',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KtmTheme.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _BatteryGuidanceAction { continueNav, openSettings }
