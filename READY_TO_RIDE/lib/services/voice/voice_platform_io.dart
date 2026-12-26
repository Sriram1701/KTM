import 'dart:io';
import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('com.readytonavigate.app/navigation');

bool _canUseNativeTts() =>
    Platform.isAndroid || Platform.environment.containsKey('FLUTTER_TEST');

void speakPlatform(String text, {String language = 'ta-IN', double rate = 1.0}) {
  if (!_canUseNativeTts()) return;
  _channel.invokeMethod('speak', {
    'text': text,
    'language': language,
    'rate': rate,
  }).catchError((_) => null);
}

void stopSpeakingPlatform() {
  if (!_canUseNativeTts()) return;
  _channel.invokeMethod('stopSpeaking').catchError((_) => null);
}

bool isTtsSupportedPlatform() => _canUseNativeTts();

Future<Map<String, dynamic>> getTamilVoiceInfoPlatform() async {
  if (!_canUseNativeTts()) {
    return {
      'isAvailable': false,
      'selectedVoice': 'none',
      'hasTamilSupport': false,
      'availableTamilVoices': <String>[],
    };
  }
  try {
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('getTamilVoiceInfo');
    if (res != null) {
      return Map<String, dynamic>.from(res);
    }
  } catch (_) {}
  return {
    'isAvailable': false,
    'selectedVoice': 'none',
    'hasTamilSupport': false,
    'availableTamilVoices': <String>[],
  };
}
