import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../services/places_service.dart';
import '../services/weather_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/ktm_card.dart';

class WeatherScreen extends StatefulWidget {
  final WeatherService? weatherService;
  final double? initialLat;
  final double? initialLon;
  final String? initialLocationName;

  const WeatherScreen({
    super.key,
    this.weatherService,
    this.initialLat,
    this.initialLon,
    this.initialLocationName,
  });

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  late final WeatherService _weatherService;

  bool _isLoading = false;
  String? _errorMessage;
  WeatherData? _weatherData;

  // Manual location overrides
  double? _selectedLat;
  double? _selectedLon;
  String? _selectedCityName;
  bool _isManualSelection = false;

  static const List<Map<String, dynamic>> _presetHubs = [
    {'name': 'Cuddalore', 'lat': 11.7480, 'lon': 79.7714},
    {'name': 'Pondicherry', 'lat': 11.9416, 'lon': 79.8083},
    {'name': 'Chennai', 'lat': 13.0827, 'lon': 80.2707},
    {'name': 'Bengaluru', 'lat': 12.9716, 'lon': 77.5946},
    {'name': 'Coimbatore', 'lat': 11.0168, 'lon': 76.9558},
    {'name': 'Madurai', 'lat': 9.9252, 'lon': 78.1198},
    {'name': 'Salem', 'lat': 11.6643, 'lon': 78.1460},
    {'name': 'Tiruchirappalli', 'lat': 10.7905, 'lon': 78.7047},
  ];

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? WeatherService();

    if (widget.initialLat != null && widget.initialLon != null) {
      _selectedLat = widget.initialLat;
      _selectedLon = widget.initialLon;
      _selectedCityName = widget.initialLocationName ?? 'Selected Location';
      _isManualSelection = true;
      _fetchWeather(forceRefresh: true);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initLocationAndFetch();
      });
    }
  }

  Future<void> _initLocationAndFetch() async {
    final state = context.read<AppStateProvider>();
    if (state.hasValidGpsLocation) {
      _selectedLat = state.currentLatitude;
      _selectedLon = state.currentLongitude;
      _selectedCityName = 'Current Location';
      _isManualSelection = false;
      await _fetchWeather();
    } else {
      // Try to acquire current GPS location once
      setState(() => _isLoading = true);
      final loc = await state.getCurrentLocation();
      if (loc != null && loc['latitude'] != null && loc['longitude'] != null) {
        _selectedLat = (loc['latitude'] as num).toDouble();
        _selectedLon = (loc['longitude'] as num).toDouble();
        _selectedCityName = 'Current Location';
        _isManualSelection = false;
        await _fetchWeather();
      } else {
        setState(() {
          _isLoading = false;
          _weatherData = null;
        });
      }
    }
  }

  Future<void> _fetchWeather({bool forceRefresh = false}) async {
    if (_selectedLat == null || _selectedLon == null) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _weatherService.fetchWeather(
        latitude: _selectedLat!,
        longitude: _selectedLon!,
        locationName: _selectedCityName,
        forceRefresh: forceRefresh,
        isManual: _isManualSelection,
      );

      if (mounted) {
        setState(() {
          _weatherData = data;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Unable to fetch weather forecast: $e';
        });
      }
    }
  }

  void _onSelectManualCity(String name, double lat, double lon) {
    setState(() {
      _selectedCityName = name;
      _selectedLat = lat;
      _selectedLon = lon;
      _isManualSelection = true;
    });
    _fetchWeather(forceRefresh: true);
  }

  void _useGpsLocation() {
    final state = context.read<AppStateProvider>();
    if (state.hasValidGpsLocation) {
      setState(() {
        _selectedLat = state.currentLatitude;
        _selectedLon = state.currentLongitude;
        _selectedCityName = 'Current Location';
        _isManualSelection = false;
      });
      _fetchWeather(forceRefresh: true);
    } else {
      _initLocationAndFetch();
    }
  }

  void _showCitySearchDialog() {
    final controller = TextEditingController();
    List<Map<String, dynamic>> searchResults = [];
    bool isSearching = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 18,
            right: 18,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'SELECT WEATHER LOCATION',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search city or town (e.g., Cuddalore)...',
                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                  prefixIcon: Icon(Icons.search, color: KtmTheme.orange, size: 20),
                  suffixIcon: isSearching
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: KtmTheme.orange),
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFF090A0E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: KtmTheme.orange),
                  ),
                ),
                onSubmitted: (query) async {
                  if (query.trim().isEmpty) return;
                  setSheetState(() => isSearching = true);
                  final places = await PlacesService().searchPlaces(query.trim());
                  setSheetState(() {
                    isSearching = false;
                    searchResults = places
                        .map((p) => {'name': p.name, 'lat': p.latitude, 'lon': p.longitude})
                        .toList();
                  });
                },
              ),
              const SizedBox(height: 16),
              if (searchResults.isNotEmpty) ...[
                const Text('SEARCH RESULTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: KtmTheme.textSecondary)),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: searchResults.length,
                    itemBuilder: (context, index) {
                      final item = searchResults[index];
                      return ListTile(
                        dense: true,
                        leading: Icon(Icons.place, color: KtmTheme.orange, size: 18),
                        title: Text(item['name'] as String, style: const TextStyle(color: Colors.white, fontSize: 12)),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _onSelectManualCity(item['name'] as String, item['lat'] as double, item['lon'] as double);
                        },
                      );
                    },
                  ),
                ),
              ],
              const Text('MAJOR RIDING HUBS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: KtmTheme.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presetHubs.map((hub) {
                  return ActionChip(
                    backgroundColor: const Color(0xFF1B1E28),
                    side: const BorderSide(color: Colors.white12),
                    label: Text(hub['name'] as String, style: const TextStyle(fontSize: 11, color: Colors.white)),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _onSelectManualCity(hub['name'] as String, hub['lat'] as double, hub['lon'] as double);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTemp(double celsius, String unit) {
    if (unit.toUpperCase() == 'F') {
      final f = (celsius * 9 / 5) + 32;
      return '${f.toStringAsFixed(0)}°F';
    }
    return '${celsius.toStringAsFixed(0)}°C';
  }

  String _formatWind(double kmh, String unit) {
    if (unit.toLowerCase() == 'mph') {
      final mph = kmh * 0.621371;
      return '${mph.toStringAsFixed(0)} mph';
    }
    return '${kmh.toStringAsFixed(0)} km/h';
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final tempUnit = state.tempUnit;
    final speedUnit = state.speedUnit;

    return Scaffold(
      backgroundColor: KtmTheme.background,
      appBar: AppBar(
        title: const Text('WEATHER & RIDING RADAR'),
        backgroundColor: KtmTheme.background,
        actions: [
          IconButton(
            icon: const Icon(Icons.location_city_rounded, color: Colors.white70),
            tooltip: 'Choose City',
            onPressed: _showCitySearchDialog,
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: KtmTheme.orange),
            tooltip: 'Refresh Weather',
            onPressed: _isLoading ? null : () => _fetchWeather(forceRefresh: true),
          ),
        ],
      ),
      body: _buildBody(state, tempUnit, speedUnit),
    );
  }

  Widget _buildBody(AppStateProvider state, String tempUnit, String speedUnit) {
    if (_isLoading && _weatherData == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: KtmTheme.orange),
            const SizedBox(height: 16),
            const Text(
              'Fetching live weather forecast from Open-Meteo...',
              style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null && _weatherData == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_rounded, color: Colors.white38, size: 56),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: KtmTheme.orange),
                onPressed: () => _fetchWeather(forceRefresh: true),
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _showCitySearchDialog,
                child: const Text('CHOOSE LOCATION MANUALLY', style: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
        ),
      );
    }

    // Location is missing and no manual location selected
    if (_selectedLat == null || _selectedLon == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: KtmTheme.orange.withValues(alpha: 0.15),
                ),
                child: Icon(Icons.location_off_rounded, size: 48, color: KtmTheme.orange),
              ),
              const SizedBox(height: 18),
              const Text(
                'Location Needed for Live Weather',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 8),
              const Text(
                'Live weather requires GPS coordinates to calculate microclimate forecast and rain warnings. We never substitute a silent fake location.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: KtmTheme.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: KtmTheme.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                icon: const Icon(Icons.my_location),
                label: const Text('ENABLE GPS / REFRESH LOCATION', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: _useGpsLocation,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                icon: const Icon(Icons.location_city, size: 18),
                label: const Text('CHOOSE CITY MANUALLY', style: TextStyle(fontSize: 12)),
                onPressed: _showCitySearchDialog,
              ),
            ],
          ),
        ),
      );
    }

    final data = _weatherData!;

    return RefreshIndicator(
      color: KtmTheme.orange,
      backgroundColor: const Color(0xFF141416),
      onRefresh: () => _fetchWeather(forceRefresh: true),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Current Location & Temp Hero Card
            KtmCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    data.locationName,
                                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: data.isManualLocation ? Colors.orange.withValues(alpha: 0.2) : Colors.green.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: data.isManualLocation ? Colors.orange : Colors.green,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    data.isManualLocation ? 'MANUAL' : 'GPS LIVE',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: data.isManualLocation ? Colors.orange : Colors.greenAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (data.isManualLocation) ...[
                              const SizedBox(height: 2),
                              GestureDetector(
                                onTap: _useGpsLocation,
                                child: Text(
                                  'Tap to revert to current GPS location',
                                  style: TextStyle(fontSize: 10, color: KtmTheme.orange, decoration: TextDecoration.underline),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        icon: _isLoading
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: KtmTheme.orange),
                              )
                            : Icon(Icons.refresh, color: KtmTheme.orange, size: 20),
                        tooltip: 'Refresh',
                        onPressed: _isLoading ? null : () => _fetchWeather(forceRefresh: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: const Color(0x334285F4),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(data.icon, color: const Color(0xFF4FC3F7), size: 36),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  _formatTemp(data.temperature, tempUnit),
                                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white, height: 1),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Feels ${_formatTemp(data.apparentTemperature, tempUnit)}',
                                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              data.condition,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white70),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (data.precipitation > 0)
                              Text(
                                'Rainfall: ${data.precipitation.toStringAsFixed(1)} mm',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF4FC3F7)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 12),

                  // Microclimate metrics row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _metricCol('HUMIDITY', '${data.humidity}%', Icons.water_drop_outlined),
                      _metricCol('WIND SPEED', _formatWind(data.windSpeed, speedUnit), Icons.air),
                      _metricCol('RADAR API', 'Open-Meteo', Icons.radar),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Motorcycle Safety Advisory Banner
            KtmCard(
              backgroundColor: data.isRainWarning ? const Color(0x26FF3B30) : const Color(0x26FF6600),
              borderColor: data.isRainWarning ? KtmTheme.danger : KtmTheme.orange,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    data.isRainWarning ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                    color: data.isRainWarning ? KtmTheme.danger : KtmTheme.orange,
                    size: 28,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.isRainWarning ? 'Adverse Riding Conditions Detected' : 'Motorcycle Safety Advisory',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          data.safetyAdvisory,
                          style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Hourly Forecast
            if (data.hourlyForecast.isNotEmpty) ...[
              const Text(
                'HOURLY FORECAST (OPEN-METEO)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.8),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: data.hourlyForecast.map((h) {
                    return _hourCard(
                      h.timeLabel,
                      _formatTemp(h.temperature, tempUnit),
                      h.icon,
                      rainProb: h.precipitationProbability,
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Switch Location Action Banner
            Center(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                icon: const Icon(Icons.swap_horiz, size: 16),
                label: const Text('CHANGE WEATHER LOCATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                onPressed: _showCitySearchDialog,
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _metricCol(String label, String value, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: Colors.white54, size: 16),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: const TextStyle(fontSize: 9, color: KtmTheme.textSecondary, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _hourCard(String hour, String temp, IconData icon, {int rainProb = 0}) {
    return Container(
      width: 76,
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF141416),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Text(hour, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.white60)),
          const SizedBox(height: 6),
          Icon(icon, color: KtmTheme.orange, size: 20),
          const SizedBox(height: 6),
          Text(temp, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
          if (rainProb > 0) ...[
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.water_drop, size: 9, color: Color(0xFF4FC3F7)),
                Text('$rainProb%', style: const TextStyle(fontSize: 9, color: Color(0xFF4FC3F7), fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
