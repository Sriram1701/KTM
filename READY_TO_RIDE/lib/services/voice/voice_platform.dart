export 'voice_platform_stub.dart'
    if (dart.library.js_interop) 'voice_platform_web.dart'
    if (dart.library.io) 'voice_platform_io.dart';
