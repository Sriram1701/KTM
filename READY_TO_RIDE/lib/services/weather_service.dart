import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class HourlyForecast {
  final DateTime time;
  final double temperature;
  final int precipitationProbability;
  final int weatherCode;
  final String condition;
  final IconData icon;

  HourlyForecast({
    required this.time,
    required this.temperature,
    required this.precipitationProbability,
    required this.weatherCode,
    required this.condition,
    required this.icon,
  });

  String get timeLabel {
    final now = DateTime.now();
    if (time.year == now.year && time.month == now.month && time.day == now.day && time.hour == now.hour) {
      return 'NOW';
    }
    final hour = time.hour;
    if (hour == 0) return '12 AM';
    if (hour == 12) return '12 PM';
    if (hour > 12) return '${hour - 12} PM';
    return '$hour AM';
  }
}

class WeatherData {
  final double latitude;
  final double longitude;
  final String locationName;
  final double temperature;
  final double apparentTemperature;
  final int humidity;
  final double windSpeed;
  final double precipitation;
  final int weatherCode;
  final String condition;
  final IconData icon;
  final String safetyAdvisory;
  final bool isRainWarning;
  final bool isDay;
  final DateTime fetchTime;
  final bool isCached;
  final bool isManualLocation;
  final List<HourlyForecast> hourlyForecast;

  WeatherData({
    required this.latitude,
    required this.longitude,
    required this.locationName,
    required this.temperature,
    required this.apparentTemperature,
    required this.humidity,
    required this.windSpeed,
    required this.precipitation,
    required this.weatherCode,
    required this.condition,
    required this.icon,
    required this.safetyAdvisory,
    required this.isRainWarning,
    required this.isDay,
    required this.fetchTime,
    this.isCached = false,
    this.isManualLocation = false,
    this.hourlyForecast = const [],
  });

  WeatherData copyWith({
    bool? isCached,
    String? locationName,
  }) {
    return WeatherData(
      latitude: latitude,
      longitude: longitude,
      locationName: locationName ?? this.locationName,
      temperature: temperature,
      apparentTemperature: apparentTemperature,
      humidity: humidity,
      windSpeed: windSpeed,
      precipitation: precipitation,
      weatherCode: weatherCode,
      condition: condition,
      icon: icon,
      safetyAdvisory: safetyAdvisory,
      isRainWarning: isRainWarning,
      isDay: isDay,
      fetchTime: fetchTime,
      isCached: isCached ?? this.isCached,
      isManualLocation: isManualLocation,
      hourlyForecast: hourlyForecast,
    );
  }
}

class CachedWeatherEntry {
  final WeatherData data;
  final DateTime cachedAt;

  CachedWeatherEntry({required this.data, required this.cachedAt});

  bool isExpired(Duration ttl) {
    return DateTime.now().difference(cachedAt) > ttl;
  }
}

/// Service that retrieves real-time weather from Open-Meteo API
class WeatherService {
  static final WeatherService _instance = WeatherService._internal();
  factory WeatherService() => _instance;

  WeatherService._internal({http.Client? client}) : _client = client ?? http.Client();

  /// Visible for testing to inject custom mock clients
  WeatherService.withClient(http.Client client) : _client = client;

  final http.Client _client;

  // In-memory bounded cache
  final Map<String, CachedWeatherEntry> _cache = {};
  static const Duration defaultCacheTtl = Duration(minutes: 15);
  static const int maxCacheEntries = 20;

  void clearCache() {
    _cache.clear();
  }

  String _cacheKey(double lat, double lon) {
    final roundedLat = (lat * 100).round() / 100;
    final roundedLon = (lon * 100).round() / 100;
    return '$roundedLat,$roundedLon';
  }

  /// Translates WMO Weather Code (WMO 4677) into rider-friendly text & icon
  static (String, IconData, bool) interpretWeatherCode(int code, {bool isDay = true}) {
    switch (code) {
      case 0:
        return ('Clear Sky', isDay ? Icons.wb_sunny : Icons.nightlight_round, false);
      case 1:
        return ('Mainly Clear', isDay ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined, false);
      case 2:
        return ('Partly Cloudy', Icons.wb_cloudy_outlined, false);
      case 3:
        return ('Overcast', Icons.cloud_queue, false);
      case 45:
      case 48:
        return ('Foggy / Low Visibility', Icons.blur_on, true);
      case 51:
      case 53:
      case 55:
        return ('Light Drizzle', Icons.grain, true);
      case 56:
      case 57:
        return ('Freezing Drizzle', Icons.ac_unit, true);
      case 61:
        return ('Light Rain', Icons.umbrella_outlined, true);
      case 63:
        return ('Moderate Rain', Icons.umbrella, true);
      case 65:
        return ('Heavy Rain', Icons.beach_access, true);
      case 66:
      case 67:
        return ('Freezing Rain', Icons.severe_cold, true);
      case 71:
      case 73:
      case 75:
        return ('Snow Flurries', Icons.snowshoeing, true);
      case 77:
        return ('Snow Grains', Icons.ac_unit, true);
      case 80:
      case 81:
        return ('Rain Showers', Icons.shower_outlined, true);
      case 82:
        return ('Violent Rain Showers', Icons.thunderstorm_outlined, true);
      case 85:
      case 86:
        return ('Snow Showers', Icons.ac_unit, true);
      case 95:
        return ('Thunderstorm', Icons.flash_on, true);
      case 96:
      case 99:
        return ('Severe Hail & Storm', Icons.thunderstorm, true);
      default:
        return ('Partly Cloudy', Icons.wb_cloudy, false);
    }
  }

  /// Generates motorcycle riding safety advice based on live weather parameters
  static String generateSafetyAdvisory({
    required int weatherCode,
    required double windSpeedKmh,
    required double temperatureC,
    required double rainMm,
  }) {
    if (weatherCode >= 95) {
      return 'Severe Thunderstorm alert: Extreme road hazards. Pull over under shelter and avoid tree lines.';
    }
    if (weatherCode >= 61 || rainMm > 0.5) {
      return 'Wet asphalt reduces braking grip by up to 40%. Increase following distance and avoid sudden throttle inputs.';
    }
    if (weatherCode >= 51) {
      return 'Drizzle and oily road films possible. Keep smooth lean angles and brake progressively.';
    }
    if (windSpeedKmh > 35.0) {
      return 'Strong crosswinds (${windSpeedKmh.toStringAsFixed(0)} km/h). Relax handlebar grip and stay centered in lane on elevated bridges.';
    }
    if (temperatureC > 38.0) {
      return 'Extreme ambient heat (${temperatureC.toStringAsFixed(0)}°C). Ensure rider hydration and monitor tire expansion pressure.';
    }
    if (temperatureC < 8.0) {
      return 'Cold ambient temperature. Cold tires take longer to gain optimal cornering grip.';
    }
    return 'Optimal Riding Conditions: Dry asphalt, good visibility and favorable ambient conditions.';
  }

  /// Fetches live weather forecast from Open-Meteo API
  Future<WeatherData> fetchWeather({
    required double latitude,
    required double longitude,
    String? locationName,
    bool forceRefresh = false,
    bool isManual = false,
    Duration cacheTtl = defaultCacheTtl,
  }) async {
    final key = _cacheKey(latitude, longitude);

    // 1. Check in-memory cache if not forcing refresh
    if (!forceRefresh && _cache.containsKey(key)) {
      final cached = _cache[key]!;
      if (!cached.isExpired(cacheTtl)) {
        return cached.data.copyWith(
          isCached: true,
          locationName: locationName ?? cached.data.locationName,
        );
      }
    }

    // 2. Query Open-Meteo REST API
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=$latitude'
      '&longitude=$longitude'
      '&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,rain,weather_code,wind_speed_10m'
      '&hourly=temperature_2m,precipitation_probability,weather_code'
      '&timezone=auto'
      '&forecast_days=2',
    );

    final response = await _client.get(
      uri,
      headers: {
        'User-Agent': 'KTMReadyToNavigate/1.0.0 (Motorcycle Companion App)',
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw http.ClientException(
        'Open-Meteo API returned status ${response.statusCode}: ${response.body}',
        uri,
      );
    }

    final Map<String, dynamic> json = jsonDecode(response.body) as Map<String, dynamic>;
    final current = json['current'] as Map<String, dynamic>?;
    if (current == null) {
      throw const FormatException('Open-Meteo response missing "current" payload');
    }

    final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 25.0;
    final apparentTemp = (current['apparent_temperature'] as num?)?.toDouble() ?? temp;
    final humidity = (current['relative_humidity_2m'] as num?)?.toInt() ?? 60;
    final windSpeed = (current['wind_speed_10m'] as num?)?.toDouble() ?? 10.0;
    final precipitation = (current['precipitation'] as num?)?.toDouble() ?? 0.0;
    final weatherCode = (current['weather_code'] as num?)?.toInt() ?? 0;
    final isDay = (current['is_day'] as num?)?.toInt() == 1;

    final (condition, icon, isRainWarning) = interpretWeatherCode(weatherCode, isDay: isDay);
    final advisory = generateSafetyAdvisory(
      weatherCode: weatherCode,
      windSpeedKmh: windSpeed,
      temperatureC: temp,
      rainMm: precipitation,
    );

    // Parse Hourly Forecast (next 12 hours)
    final List<HourlyForecast> hourlyList = [];
    final hourly = json['hourly'] as Map<String, dynamic>?;
    if (hourly != null) {
      final times = hourly['time'] as List<dynamic>? ?? [];
      final temps = hourly['temperature_2m'] as List<dynamic>? ?? [];
      final probs = hourly['precipitation_probability'] as List<dynamic>? ?? [];
      final codes = hourly['weather_code'] as List<dynamic>? ?? [];

      final now = DateTime.now();
      for (int i = 0; i < times.length && hourlyList.length < 12; i++) {
        final t = DateTime.tryParse(times[i].toString());
        if (t != null && t.isAfter(now.subtract(const Duration(minutes: 55)))) {
          final hCode = i < codes.length ? (codes[i] as num).toInt() : 0;
          final (hCond, hIcon, _) = interpretWeatherCode(hCode, isDay: t.hour >= 6 && t.hour < 19);
          hourlyList.add(HourlyForecast(
            time: t,
            temperature: i < temps.length ? (temps[i] as num).toDouble() : temp,
            precipitationProbability: i < probs.length ? (probs[i] as num).toInt() : 0,
            weatherCode: hCode,
            condition: hCond,
            icon: hIcon,
          ));
        }
      }

      // Safe fallback if time filter yielded 0 entries (e.g. test payloads or device clock offset)
      if (hourlyList.isEmpty && times.isNotEmpty) {
        for (int i = 0; i < times.length && hourlyList.length < 12; i++) {
          final t = DateTime.tryParse(times[i].toString()) ?? DateTime.now();
          final hCode = i < codes.length ? (codes[i] as num).toInt() : 0;
          final (hCond, hIcon, _) = interpretWeatherCode(hCode, isDay: t.hour >= 6 && t.hour < 19);
          hourlyList.add(HourlyForecast(
            time: t,
            temperature: i < temps.length ? (temps[i] as num).toDouble() : temp,
            precipitationProbability: i < probs.length ? (probs[i] as num).toInt() : 0,
            weatherCode: hCode,
            condition: hCond,
            icon: hIcon,
          ));
        }
      }
    }

    final String resolvedName = locationName ?? '${latitude.toStringAsFixed(2)}°N, ${longitude.toStringAsFixed(2)}°E';

    final weatherData = WeatherData(
      latitude: latitude,
      longitude: longitude,
      locationName: resolvedName,
      temperature: temp,
      apparentTemperature: apparentTemp,
      humidity: humidity,
      windSpeed: windSpeed,
      precipitation: precipitation,
      weatherCode: weatherCode,
      condition: condition,
      icon: icon,
      safetyAdvisory: advisory,
      isRainWarning: isRainWarning,
      isDay: isDay,
      fetchTime: DateTime.now(),
      isCached: false,
      isManualLocation: isManual,
      hourlyForecast: hourlyList,
    );

    // Save to cache
    if (_cache.length >= maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = CachedWeatherEntry(data: weatherData, cachedAt: DateTime.now());

    return weatherData;
  }
}
