// Stub implementation for environments where neither io nor web js_interop is active.
void speakPlatform(String text, {String language = 'ta-IN', double rate = 1.0}) {}
void stopSpeakingPlatform() {}
bool isTtsSupportedPlatform() => false;

Future<Map<String, dynamic>> getTamilVoiceInfoPlatform() async {
  return {
    'isAvailable': false,
    'selectedVoice': 'none',
    'hasTamilSupport': false,
    'availableTamilVoices': <String>[],
  };
}
