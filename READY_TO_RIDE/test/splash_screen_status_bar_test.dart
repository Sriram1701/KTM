import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ktm_vibe/main.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/dashboard_screen.dart';
import 'package:ktm_vibe/screens/google_login_screen.dart';
import 'package:ktm_vibe/screens/main_shell.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/widgets/bikeville_splash_gate.dart';

class MockSplashTestUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;

  MockSplashTestUser({
    this.uid = 'splash-test-user-001',
    this.email = 'rider@readytonavigate.com',
    this.displayName = 'Rider Sriram',
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'ktm_rider_name': 'Rider Sriram',
    });
    AuthService.instance.enableTestMode(
      initialUser: MockSplashTestUser(),
      isSessionChecked: true,
    );
  });

  tearDown(() {
    AuthService.instance.resetTestMode();
  });

  group('READY TO NAVIGATE: Bikeville Splash Gate & Entry Tests', () {
    test('1. Old splash screen image assets remain removed from disk', () {
      final removedAssets = [
        'assets/images/ktm_duke_halo_splash.jpg',
        'assets/images/ktm_splash_clean.jpg',
        'assets/images/ktm_splash_screen_art.jpg',
        'assets/images/ktm_splash_screen_full.jpg',
        'assets/images/ktm_splash_smoke.jpg',
        'assets/images/motorcycle_splash_headlight.png',
      ];

      for (final assetPath in removedAssets) {
        final file = File(assetPath);
        expect(
          file.existsSync(),
          isFalse,
          reason: '$assetPath must be completely removed from assets.',
        );
      }
    });

    testWidgets('2. KtmVibeApp shows BikevilleSplashGate on launch and fades into MainShell & Dashboard',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
          ],
          child: const KtmVibeApp(),
        ),
      );

      await tester.pump();
      expect(find.byType(BikevilleSplashGate), findsOneWidget);
      expect(find.text('SHOWROOM ENTRY'), findsOneWidget);

      // Advance past Bikeville splash play + fade-out duration
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('SHOWROOM ENTRY'), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(DashboardScreen), findsOneWidget);

      appState.dispose();
    });

    test('3. Android native styles configure neutral system launch background without splash branding', () {
      final stylesFile = File('android/app/src/main/res/values/styles.xml');
      expect(stylesFile.existsSync(), isTrue);
      final stylesContent = stylesFile.readAsStringSync();
      expect(stylesContent.contains('@drawable/launch_background'), isTrue);

      final v31StylesFile = File('android/app/src/main/res/values-v31/styles.xml');
      expect(v31StylesFile.existsSync(), isTrue);
      final v31Content = v31StylesFile.readAsStringSync();
      expect(v31Content.contains('windowSplashScreenBackground'), isTrue);
      expect(v31Content.contains('#000000'), isTrue);

      final launchBgFile = File('android/app/src/main/res/drawable/launch_background.xml');
      expect(launchBgFile.existsSync(), isTrue);
      final launchBgContent = launchBgFile.readAsStringSync();
      expect(launchBgContent.contains('@color/launch_background_color'), isTrue);
    });

    testWidgets('4. Tapping the Bikeville splash skips immediately into MainShell',
        (WidgetTester tester) async {
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
          ],
          child: const KtmVibeApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('TAP TO ENTER'), findsOneWidget);

      await tester.tap(find.text('TAP TO ENTER'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();

      expect(find.text('SHOWROOM ENTRY'), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);

      appState.dispose();
    });

    testWidgets('5. Unauthenticated cold startup transitions from splash into 3-slide GoogleLoginScreen',
        (WidgetTester tester) async {
      AuthService.instance.enableTestMode(initialUser: null);

      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: AuthService.instance),
          ],
          child: const KtmVibeApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(GoogleLoginScreen), findsOneWidget);
      expect(find.text('01  •  WELCOME TO THE SHOWROOM'), findsOneWidget);
      expect(find.byType(MainShell), findsNothing);

      appState.dispose();
    });

    testWidgets('6. 3-slide Bikeville entry transitions cleanly across Hero, Line-Up, and Cockpit Sign-In',
        (WidgetTester tester) async {
      AuthService.instance.enableTestMode(initialUser: null);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthService>.value(
          value: AuthService.instance,
          child: MaterialApp(
            home: GoogleLoginScreen(authService: AuthService.instance),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Slide 1: Hero Showroom
      expect(find.text('01  •  WELCOME TO THE SHOWROOM'), findsOneWidget);
      expect(find.text('READY TO NAVIGATE'), findsOneWidget);

      // Tap Next wheel button to go to Slide 2: Line-Up
      await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
      await tester.pumpAndSettle();
      expect(find.text('02  •  SHOWROOM LINE-UP'), findsOneWidget);
      expect(find.text('390 DUKE'), findsWidgets);

      // Select 250 DUKE on the showroom floor
      await tester.tap(find.text('250 DUKE').last);
      await tester.pumpAndSettle();
      expect(find.text('249 CC  •  BLE SYNC'), findsOneWidget);

      // Tap SKIP to jump to Slide 3: Cockpit Sign-In
      await tester.tap(find.text('SKIP'));
      await tester.pumpAndSettle();
      expect(find.text('03 / 03'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });
  });
}
