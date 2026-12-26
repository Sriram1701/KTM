import 'dart:js_interop';

@JS('window.speechSynthesis.speak')
external void _jsSpeak(JSObject utterance);

@JS('window.speechSynthesis.cancel')
external void _jsCancel();

@JS('SpeechSynthesisUtterance')
extension type JSSpeechSynthesisUtterance._(JSObject _) implements JSObject {
  external JSSpeechSynthesisUtterance(String text);
  external set lang(String value);
  external set rate(double value);
}

void speakPlatform(String text, {String language = 'ta-IN', double rate = 1.0}) {
  try {
    _jsCancel();
    final utterance = JSSpeechSynthesisUtterance(text);
    utterance.lang = language;
    utterance.rate = rate;
    _jsSpeak(utterance);
  } catch (_) {}
}

void stopSpeakingPlatform() {
  try {
    _jsCancel();
  } catch (_) {}
}

bool isTtsSupportedPlatform() => true;

Future<Map<String, dynamic>> getTamilVoiceInfoPlatform() async {
  return {
    'isAvailable': true,
    'selectedVoice': 'web-speech-synth',
    'hasTamilSupport': true,
    'availableTamilVoices': <String>['ta-IN'],
  };
}
