import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'voice/voice_platform.dart';

class VoiceAssistantService extends ChangeNotifier {
  bool _isEnabled = true;
  String _language = 'ta-IN'; // Tamil (India) default
  double _speechRate = 1.0;
  bool _voiceNavigationEnabled = true;
  bool _voiceSpeedAlertsEnabled = true;
  bool _voiceSafetyAlertsEnabled = true;

  bool _isSpeaking = false;
  DateTime? _lastSpokenTime;
  String _lastSpokenText = '';
  Timer? _speakResetTimer;
  bool _disposed = false;

  bool get isDisposed => _disposed;
  bool get isEnabled => _isEnabled;
  String get language => _language;
  double get speechRate => _speechRate;
  bool get voiceNavigationEnabled => _voiceNavigationEnabled;
  bool get voiceSpeedAlertsEnabled => _voiceSpeedAlertsEnabled;
  bool get voiceSafetyAlertsEnabled => _voiceSafetyAlertsEnabled;
  bool get isSpeaking => _isSpeaking;
  bool get isTamil => _language.startsWith('ta');

  String get languageDisplayName {
    switch (_language) {
      case 'ta-IN':
        return 'தமிழ் (Tamil)';
      case 'en-IN':
      case 'en-US':
        return 'English';
      case 'hi-IN':
        return 'हिन्दी (Hindi)';
      case 'ml-IN':
        return 'മലയാളം (Malayalam)';
      case 'kn-IN':
        return 'ಕನ್ನಡ (Kannada)';
      case 'te-IN':
        return 'తెలుగు (Telugu)';
      default:
        return _language;
    }
  }

  VoiceAssistantService() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      _isEnabled = prefs.getBool('ktm_voice_assistant_enabled') ?? true;
      _language = prefs.getString('ktm_voice_language') ?? 'ta-IN';
      _speechRate = prefs.getDouble('ktm_voice_speech_rate') ?? 1.0;
      _voiceNavigationEnabled = prefs.getBool('ktm_voice_nav_enabled') ?? true;
      _voiceSpeedAlertsEnabled = prefs.getBool('ktm_voice_speed_enabled') ?? true;
      _voiceSafetyAlertsEnabled = prefs.getBool('ktm_voice_safety_enabled') ?? true;
      if (!_disposed) {
        notifyListeners();
      }
    } catch (e) {
      if (!_disposed) {
        debugPrint('VoiceAssistantService: error loading preferences: $e');
      }
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (_disposed) return;
    _isEnabled = enabled;
    if (!enabled) {
      stop();
    }
    if (_disposed) return;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setBool('ktm_voice_assistant_enabled', enabled);
    } catch (_) {}
  }

  Future<void> setLanguage(String lang) async {
    if (_disposed) return;
    _language = lang;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setString('ktm_voice_language', lang);
    } catch (_) {}
  }

  Future<void> setSpeechRate(double rate) async {
    if (_disposed) return;
    _speechRate = rate;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setDouble('ktm_voice_speech_rate', rate);
    } catch (_) {}
  }

  Future<void> setVoiceNavigationEnabled(bool enabled) async {
    if (_disposed) return;
    _voiceNavigationEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setBool('ktm_voice_nav_enabled', enabled);
    } catch (_) {}
  }

  Future<void> setVoiceSpeedAlertsEnabled(bool enabled) async {
    if (_disposed) return;
    _voiceSpeedAlertsEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setBool('ktm_voice_speed_enabled', enabled);
    } catch (_) {}
  }

  Future<void> setVoiceSafetyAlertsEnabled(bool enabled) async {
    if (_disposed) return;
    _voiceSafetyAlertsEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      await prefs.setBool('ktm_voice_safety_enabled', enabled);
    } catch (_) {}
  }

  /// Smoothly normalizes abbreviations and technical terms for natural Tamil female pronunciation
  static String preprocessForTamilSpeech(String text) {
    var processed = text;
    // Currency symbols
    processed = processed.replaceAll('₹', ' ரூபாய் ');
    processed = processed.replaceAll('Rs.', ' ரூபாய் ');
    // Distance and speed units using replaceAllMapped for Dart RegExp matching
    processed = processed.replaceAllMapped(
      RegExp(r'(\d+)\s*km/h', caseSensitive: false),
      (m) => '${m.group(1)} கிலோமீட்டர் வேகம்',
    );
    processed = processed.replaceAllMapped(
      RegExp(r'(\d+)\s*km\b', caseSensitive: false),
      (m) => '${m.group(1)} கிலோமீட்டர்',
    );
    processed = processed.replaceAllMapped(
      RegExp(r'(\d+)\s*m\b', caseSensitive: false),
      (m) => '${m.group(1)} மீட்டர்',
    );
    // Motorcycle abbreviations
    processed = processed.replaceAll('TFT', 'டி.எஃப்.டி');
    processed = processed.replaceAll('GPS', 'ஜி.பி.எஸ்');
    processed = processed.replaceAll('BCCU', 'பி.சி.சி.யு');
    return processed.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<void> speak(String text, {String? languageOverride, double? rateOverride}) async {
    if (_disposed || !_isEnabled || text.trim().isEmpty) return;

    final targetLang = languageOverride ?? _language;
    final isTamilTarget = targetLang.startsWith('ta');
    final formattedText = isTamilTarget ? preprocessForTamilSpeech(text) : text;

    // Throttle exact duplicate spoken sentences within 4 seconds
    final now = DateTime.now();
    if (_lastSpokenText == formattedText &&
        _lastSpokenTime != null &&
        now.difference(_lastSpokenTime!).inSeconds < 4) {
      return;
    }

    _lastSpokenText = formattedText;
    _lastSpokenTime = now;
    _isSpeaking = true;
    if (_disposed) return;
    notifyListeners();

    try {
      speakPlatform(
        formattedText,
        language: targetLang,
        rate: rateOverride ?? _speechRate,
      );
    } catch (e) {
      if (!_disposed) {
        debugPrint('VoiceAssistantService speak error: $e');
      }
    } finally {
      if (isTtsSupportedPlatform()) {
        _speakResetTimer?.cancel();
        _speakResetTimer = Timer(const Duration(milliseconds: 2500), () {
          if (_disposed) return;
          _isSpeaking = false;
          notifyListeners();
        });
      } else {
        _isSpeaking = false;
      }
    }
  }

  /// Returns information about the available Tamil voices in the native TTS engine
  Future<Map<String, dynamic>> getTamilVoiceInfo() async {
    if (_disposed) return <String, dynamic>{'isAvailable': false};
    return await getTamilVoiceInfoPlatform();
  }

  Future<void> stop() async {
    _speakResetTimer?.cancel();
    _isSpeaking = false;
    if (!_disposed) {
      notifyListeners();
    }
    try {
      stopSpeakingPlatform();
    } catch (_) {}
  }

  /// Preview voice output in Tamil for testing & rider verification
  Future<void> testTamilVoice() async {
    if (isTamil) {
      await speak(
        'வணக்கம்! வாய்ஸ் அசிஸ்டண்ட் தயார். உங்கள் பயணம் பாதுகாப்பாக அமையட்டும். Ready to Navigate!',
        languageOverride: 'ta-IN',
      );
    } else {
      await speak(
        'Hello! Voice Assistant is active. Ride safely. Ready to Navigate!',
        languageOverride: 'en-US',
      );
    }
  }

  /// Welcome greeting upon connecting or opening dashboard
  Future<void> announceWelcome(String riderName) async {
    if (!_isEnabled) return;
    final trimmed = riderName.trim();
    final hasValidName = trimmed.isNotEmpty && !trimmed.toLowerCase().contains('rider');
    if (isTamil) {
      final name = hasValidName ? trimmed : 'ரைடர்';
      await speak('வணக்கம் $name! ரெடி டு நேவிகேட்டிற்கு நல்வரவு.');
    } else {
      final name = hasValidName ? trimmed : 'Rider';
      await speak('Hello, $name! Welcome to READY TO NAVIGATE.');
    }
  }

  /// Spoken navigation guidance in Tamil
  Future<void> announceTurn({
    required String direction,
    required String distance,
    required String road,
  }) async {
    if (!_isEnabled || !_voiceNavigationEnabled) return;

    if (isTamil) {
      final prompt = _buildTamilTurnPrompt(direction, distance, road);
      await speak(prompt, languageOverride: 'ta-IN');
    } else {
      final prompt = _buildEnglishTurnPrompt(direction, distance, road);
      await speak(prompt, languageOverride: 'en-US');
    }
  }

  /// Translates turn cues into crisp, rider-friendly Tamil speech
  String _buildTamilTurnPrompt(String direction, String distance, String road) {
    final dir = direction.toLowerCase();
    final roadClean = road.trim().isNotEmpty ? ' $road-ல்' : '';
    final distClean = distance.trim().isNotEmpty ? 'அடுத்த $distance-ல் ' : '';

    if (dir.contains('sharp_left') || dir.contains('sharp left')) {
      return '$distCleanகூர்மையான இடதுபுற வளைவு.$roadClean வேகத்தை குறைக்கவும்.';
    } else if (dir.contains('sharp_right') || dir.contains('sharp right')) {
      return '$distCleanகூர்மையான வலதுபுற வளைவு.$roadClean வேகத்தை குறைக்கவும்.';
    } else if (dir.contains('left')) {
      return '$distCleanஇடதுபுறம் திரும்பவும்.$roadClean';
    } else if (dir.contains('right')) {
      return '$distCleanவலதுபுறம் திரும்பவும்.$roadClean';
    } else if (dir.contains('uturn') || dir.contains('u-turn') || dir.contains('u_turn')) {
      return 'இங்கே யூ-டர்ன் எடுக்கவும்.';
    } else if (dir.contains('straight') || dir.contains('continue')) {
      return '$distCleanநேராக தொடரவும்.';
    } else if (dir.contains('roundabout')) {
      return 'வட்டச் சாலையில் கவனமாக வெளியேறவும்.';
    } else if (dir.contains('destination') || dir.contains('arrived')) {
      return 'நீங்கள் உங்கள் இலக்கை அடைந்துவிட்டீர்கள். வாழ்த்துகள்!';
    }
    return '$distCleanதொடரவும்.$roadClean';
  }

  String _buildEnglishTurnPrompt(String direction, String distance, String road) {
    final dir = direction.toLowerCase();
    final roadClean = road.trim().isNotEmpty ? ' onto $road' : '';
    final distClean = distance.trim().isNotEmpty ? 'In $distance, ' : '';

    if (dir.contains('left')) {
      return '${distClean}turn left$roadClean.';
    } else if (dir.contains('right')) {
      return '${distClean}turn right$roadClean.';
    } else if (dir.contains('straight')) {
      return '${distClean}continue straight$roadClean.';
    } else if (dir.contains('destination') || dir.contains('arrived')) {
      return 'You have arrived at your destination.';
    }
    return '${distClean}follow route$roadClean.';
  }

  /// Overspeed safety voice warning
  Future<void> announceSpeedWarning(double currentSpeed, double limit) async {
    if (!_isEnabled || !_voiceSpeedAlertsEnabled) return;
    if (isTamil) {
      await speak('எச்சரிக்கை! நீங்கள் வேக வரம்பை தாண்டிவிட்டீர்கள். வேகத்தை குறைக்கவும்.');
    } else {
      await speak('Speed alert! You have exceeded the speed threshold. Please slow down.');
    }
  }

  /// Low fuel advisory
  Future<void> announceLowFuel(int percent) async {
    if (!_isEnabled || !_voiceSafetyAlertsEnabled) return;
    if (isTamil) {
      await speak('எச்சரிக்கை! உங்கள் பைக்கில் பெட்ரோல் $percent சதவீதம் மட்டுமே உள்ளது. அருகில் உள்ள பெட்ரோல் பங்கிற்கு செல்லவும்.');
    } else {
      await speak('Low fuel alert! Tank is at $percent percent. Please refuel soon.');
    }
  }

  /// Motorcycle connected notification
  Future<void> announceBikeConnected(String bikeName) async {
    if (!_isEnabled) return;
    if (isTamil) {
      await speak('$bikeName புளூடூத் வெற்றிகரமாக இணைக்கப்பட்டது.');
    } else {
      await speak('$bikeName connected successfully via Bluetooth.');
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _speakResetTimer?.cancel();
    _isSpeaking = false;
    try {
      stopSpeakingPlatform();
    } catch (_) {}
    super.dispose();
  }
}

