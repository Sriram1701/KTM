import 'dart:ui' show PlatformDispatcher;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'providers/app_state.dart';
import 'screens/main_shell.dart';
import 'services/app_check_service.dart';
import 'services/auth_service.dart';
import 'services/entitlement_service.dart';
import 'services/error_reporting_service.dart';
import 'services/telemetry_service.dart';
import 'widgets/app_update_gate.dart';
import 'widgets/auth_gate.dart';
import 'widgets/bikeville_splash_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Register safe application-wide error handlers
  FlutterError.onError = (details) {
    ErrorReportingService.instance.handleFlutterError(details);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    return ErrorReportingService.instance.handlePlatformError(error, stack);
  };

  // Safe Firebase Core initialization with platform options
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('[Firebase] Safe initialization notice: $e');
  }

  // Initialize Firebase App Check before callable operations
  await AppCheckService.instance.initialize();

  // Initialize opt-in privacy defaults (Analytics & Crashlytics OFF until user consents)
  try {
    await TelemetryService.instance.initialize();
  } catch (e) {
    debugPrint('[TelemetryService] Safe initialization notice: $e');
  }

  // Initialize Google Play Billing & Firestore entitlement sync cleanly
  try {
    await EntitlementService.instance.initialize();
  } catch (e) {
    debugPrint('[EntitlementService] Safe initialization notice: $e');
  }

  // Prepare Google Sign-In 7.x SDK infrastructure asynchronously
  AuthService.instance.initializeGoogleSignIn().catchError((e) {
    debugPrint('[GoogleSignIn] Safe initialization notice: $e');
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => AuthService.instance),
        ChangeNotifierProvider.value(value: EntitlementService.instance),
      ],
      child: const KtmVibeApp(),
    ),
  );
}

class KtmVibeApp extends StatelessWidget {
  const KtmVibeApp({super.key});

  @override
  Widget build(BuildContext context) {
    final currentTheme = context.select<AppStateProvider, ThemeData>((s) => s.currentTheme);
    return MaterialApp(
      title: 'READY TO NAVIGATE',
      debugShowCheckedModeBanner: false,
      theme: currentTheme,
      darkTheme: currentTheme,
      themeMode: ThemeMode.dark,
      home: const BikevilleSplashGate(
        child: AppUpdateGate(
          child: AuthGate(
            child: MainShell(),
          ),
        ),
      ),
    );
  }
}
