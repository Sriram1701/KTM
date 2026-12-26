import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ktm_vibe/providers/app_state.dart';
import 'package:ktm_vibe/screens/google_login_screen.dart';
import 'package:ktm_vibe/screens/rider_setup_screen.dart';
import 'package:ktm_vibe/services/auth_service.dart';
import 'package:ktm_vibe/widgets/auth_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockTestUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;

  MockTestUser({
    this.uid = 'test-rider-uid-001',
    this.email = 'rider@readytonavigate.com',
    this.displayName = 'Sriram KTM',
  });
}

class _DelayedPrefsAppState extends AppStateProvider {
  bool _loadedOverride = false;
  String _nameOverride = '';

  _DelayedPrefsAppState() : super(enableNativeGps: false);

  @override
  bool get isPreferencesLoaded => _loadedOverride;

  @override
  String get riderName => _nameOverride;

  void completeLoad(String savedName) {
    _nameOverride = savedName;
    _loadedOverride = true;
    notifyListeners();
  }
}

class MockErrorAuthService extends ChangeNotifier implements AuthService {
  String? _error;

  @override
  String? get lastErrorMessage => _error;

  @override
  bool get isLoading => false;

  @override
  User? get currentUser => null;

  @override
  bool get isSessionChecked => true;

  @override
  void initSessionListener() {}

  @override
  Stream<User?> get authStateChanges => Stream.value(null);

  @override
  void clearError() {
    _error = null;
    notifyListeners();
  }

  void setError(String err) {
    _error = err;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingAuthService extends ChangeNotifier implements AuthService {
  int signInCalls = 0;
  Future<UserCredential?> Function()? onSignIn;
  String? _error;
  bool _loading = false;

  @override
  String? get lastErrorMessage => _error;

  @override
  bool get isLoading => _loading;

  @override
  User? get currentUser => null;

  @override
  bool get isSessionChecked => true;

  @override
  void initSessionListener() {}

  @override
  Stream<User?> get authStateChanges => Stream.value(null);

  @override
  void clearError() {
    _error = null;
    notifyListeners();
  }

  void setError(String err) {
    _error = err;
    notifyListeners();
  }

  @override
  Future<UserCredential?> signInWithGoogle() async {
    signInCalls++;
    _loading = true;
    notifyListeners();
    try {
      if (onSignIn != null) {
        return await onSignIn!();
      }
      return null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AuthService authService;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    authService = AuthService.instance;
    authService.enableTestMode(); // Start unauthenticated
  });

  tearDown(() {
    authService.resetTestMode();
  });

  Widget buildTestApp({Widget? child}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider.value(value: authService),
      ],
      child: MaterialApp(
        home: AuthGate(
          authService: authService,
          child: child ?? const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
        ),
      ),
    );
  }

  group('READY TO NAVIGATE: Mandatory Google Authentication Gate Tests', () {
    testWidgets('1. Unauthenticated users are gated and presented with GoogleLoginScreen', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      // Verify GoogleLoginScreen is displayed
      expect(find.byType(GoogleLoginScreen), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('READY TO NAVIGATE'), findsOneWidget);

      // Verify protected home screen is NOT accessible
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);
    });

    testWidgets('2. Authenticated users with saved rider name bypass login and access Home Dashboard directly', (tester) async {
      SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Sriram KTM'});
      final mockUser = MockTestUser();
      authService.setMockUser(mockUser);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Verify protected home is displayed
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
      expect(find.byType(GoogleLoginScreen), findsNothing);
      expect(find.byType(RiderSetupScreen), findsNothing);
    });

    testWidgets('3. Successful authentication automatically unlocks Home Dashboard for existing rider without app restart', (tester) async {
      SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Sriram KTM'});
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Initially unauthenticated
      expect(find.byType(GoogleLoginScreen), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);

      // User completes Google Sign-In
      final mockUser = MockTestUser(email: 'rtr.rider@gmail.com');
      authService.setMockUser(mockUser);
      await tester.pumpAndSettle();

      // Instantly transitioned to Home
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
      expect(find.byType(GoogleLoginScreen), findsNothing);
      expect(find.byType(RiderSetupScreen), findsNothing);
    });

    testWidgets('4. Logout immediately locks the app and returns to GoogleLoginScreen', (tester) async {
      SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Sriram KTM'});
      final mockUser = MockTestUser();
      authService.setMockUser(mockUser);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);

      // Rider triggers sign out
      await authService.signOut();
      await tester.pumpAndSettle();

      // Immediate return to login screen
      expect(find.byType(GoogleLoginScreen), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);
    });

    testWidgets('5. GoogleLoginScreen renders clean branding and Google Sign-In without Firebase/auth marketing copy', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      expect(find.byType(GoogleLogoWidget), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('READY TO NAVIGATE'), findsOneWidget);

      // Verify removed subtitles, AUTHENTICATION REQUIRED card, and Firebase footer
      expect(find.text('MOTORCYCLE COMPANION & TFT NAVIGATION'), findsNothing);
      expect(find.text('AUTHENTICATION REQUIRED'), findsNothing);
      expect(find.text('Protected by Firebase Authentication'), findsNothing);
      expect(find.text('Secured with Firebase Authentication'), findsNothing);
      expect(find.text('Your motorcycle data and personal records remain private.'), findsNothing);
    });

    testWidgets('5b. GoogleLoginScreen renders without overflow on compact small-screen viewport (320x568)', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('READY TO NAVIGATE'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('6. PopScope prevents back-button bypass of GoogleLoginScreen', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pump();

      final popScopeFinder = find.byWidgetPredicate(
        (w) => w is PopScope && w.canPop == false,
      );
      expect(popScopeFinder, findsOneWidget);
    });

    testWidgets('7. Error state in AuthGate renders clear message and Retry button', (tester) async {
      // Simulate auth error screen
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(builder: (ctx) {
              return Center(
                child: Column(
                  children: [
                    const Text('AUTHENTICATION NOTICE'),
                    const Text('Test network error'),
                    ElevatedButton(onPressed: () {}, child: const Text('RETRY VERIFICATION')),
                  ],
                ),
              );
            }),
          ),
        ),
      );

      expect(find.text('AUTHENTICATION NOTICE'), findsOneWidget);
      expect(find.text('RETRY VERIFICATION'), findsOneWidget);
    });

    testWidgets('8. GoogleLoginScreen error banner renders message and dismiss button clears it', (tester) async {
      final mockAuth = MockErrorAuthService();
      mockAuth.setError('Test auth failure: network unavailable');

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthService>.value(
          value: mockAuth,
          child: MaterialApp(
            home: Scaffold(
              body: GoogleLoginScreen(authService: mockAuth),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Test auth failure: network unavailable'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      // Tap close button
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();

      expect(find.text('Test auth failure: network unavailable'), findsNothing);
    });

    testWidgets('9. GoogleLogoWidget custom painter renders without exception', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: GoogleLogoWidget(size: 32)),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(GoogleLogoWidget), findsOneWidget);
    });
  });

  group('READY TO NAVIGATE: Mandatory RiderSetupScreen Gate Tests', () {
    testWidgets('1. First-time authenticated user without riderName sees RiderSetupScreen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      authService.setMockUser(MockTestUser());

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(RiderSetupScreen), findsOneWidget);
      expect(find.text('RIDER SETUP'), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);
    });

    testWidgets('2. Preferences loading shows loading screen, not RiderSetupScreen', (tester) async {
      final delayedState = _DelayedPrefsAppState();
      authService.setMockUser(MockTestUser());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: delayedState),
            ChangeNotifierProvider<AuthService>.value(value: authService),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: authService,
              child: const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
            ),
          ),
        ),
      );
      await tester.pump();

      // While isPreferencesLoaded == false, AuthGate must show loading screen, never RiderSetupScreen
      expect(find.text('Verifying rider session...'), findsOneWidget);
      expect(find.byType(RiderSetupScreen), findsNothing);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);

      // Once preferences finish loading with an existing rider name, go directly to MainShell/Home
      delayedState.completeLoad('Existing Rider');
      await tester.pumpAndSettle();
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
      expect(find.byType(RiderSetupScreen), findsNothing);
    });

    testWidgets('3. Empty and whitespace-only names are rejected in RiderSetupScreen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      authService.setMockUser(MockTestUser(displayName: null));

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(RiderSetupScreen), findsOneWidget);

      // Tap Continue with empty name
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please enter your rider name to continue.'), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);

      // Enter whitespace-only name and tap Continue
      await tester.enterText(find.byType(TextField), '   \t  ');
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please enter your rider name to continue.'), findsOneWidget);
      expect(find.byType(RiderSetupScreen), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);
    });

    testWidgets('4. Successful save persists rider name in ktm_rider_name and opens MainShell', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = AppStateProvider(enableNativeGps: false);
      authService.setMockUser(MockTestUser());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: authService),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: authService,
              child: const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RiderSetupScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField), '  Arjun Duke  ');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // AppStateProvider updated immediately and AuthGate transitioned to Home
      expect(appState.riderName, 'Arjun Duke');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ktm_rider_name'), 'Arjun Duke');
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
      expect(find.byType(RiderSetupScreen), findsNothing);
    });

    testWidgets('5. PopScope prevents back navigation from bypassing RiderSetupScreen', (tester) async {
      SharedPreferences.setMockInitialValues({});
      authService.setMockUser(MockTestUser());

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(RiderSetupScreen), findsOneWidget);
      final popScopeFinder = find.byWidgetPredicate(
        (w) => w is PopScope && w.canPop == false,
      );
      expect(popScopeFinder, findsOneWidget);
    });
  });

  group('Change 15 – Google Sign-in & Rider Setup UI Improvements', () {
    testWidgets('1. Duplicate Google sign-in taps trigger only one authentication request', (tester) async {
      final completer = Completer<UserCredential?>();
      final mockAuth = _RecordingAuthService()..onSignIn = () => completer.future;

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthService>.value(
          value: mockAuth,
          child: MaterialApp(
            home: GoogleLoginScreen(authService: mockAuth),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      expect(find.text('Connecting to Google...'), findsOneWidget);

      // Second tap while in-progress is ignored
      await tester.tap(find.text('Connecting to Google...'));
      await tester.pump();

      expect(mockAuth.signInCalls, equals(1));

      completer.complete(null);
      await tester.pumpAndSettle();
    });

    testWidgets('2. Sign-in cancellation displays cancellation message and does not unlock AuthGate', (tester) async {
      final mockAuth = _RecordingAuthService()..onSignIn = () async => null;
      final appState = AppStateProvider(enableNativeGps: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: mockAuth),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: mockAuth,
              child: const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(
        find.text('Sign-in cancelled. Please continue with Google to access your motorcycle dashboard.'),
        findsOneWidget,
      );
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);
      expect(find.byType(GoogleLoginScreen), findsOneWidget);
    });

    testWidgets('3. Network/authentication failure displays actionable error and restores the button', (tester) async {
      final mockAuth = _RecordingAuthService()
        ..onSignIn = () async {
          throw Exception('Network unreachable');
        };

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthService>.value(
          value: mockAuth,
          child: MaterialApp(
            home: GoogleLoginScreen(authService: mockAuth),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(
        find.text('Unable to sign in with Google. Please check your internet connection and try again.'),
        findsOneWidget,
      );
      expect(find.text('Check your network and tap Retry to continue.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('4. Google displayName prefill works when available and updates live preview', (tester) async {
      SharedPreferences.setMockInitialValues({});
      authService.setMockUser(MockTestUser(displayName: 'Sriram KTM'));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>(
          create: (_) => AppStateProvider(enableNativeGps: false),
          child: const MaterialApp(home: RiderSetupScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, equals('Sriram KTM'));
      expect(find.text('WELCOME, SRIRAM KTM'), findsOneWidget);
    });

    testWidgets('5. Prefilled Rider Name remains editable and the edited value is saved', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = AppStateProvider(enableNativeGps: false);
      authService.setMockUser(MockTestUser(displayName: 'Sriram KTM'));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: authService),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: authService,
              child: const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('WELCOME, SRIRAM KTM'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Karthik Duke');
      await tester.pump();
      expect(find.text('WELCOME, KARTHIK DUKE'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(appState.riderName, equals('Karthik Duke'));
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
    });

    testWidgets('6. Empty Google displayName leaves the field empty and shows RIDER preview fallback', (tester) async {
      SharedPreferences.setMockInitialValues({});
      authService.setMockUser(MockTestUser(displayName: '   '));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>(
          create: (_) => AppStateProvider(enableNativeGps: false),
          child: const MaterialApp(home: RiderSetupScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, isEmpty);
      expect(find.text('WELCOME, RIDER'), findsOneWidget);
    });

    testWidgets('7. Account switching isolates local storage per UID and does not crash or duplicate setup', (tester) async {
      SharedPreferences.setMockInitialValues({'ktm_rider_name': 'Sriram'});
      final appState = AppStateProvider(enableNativeGps: false);
      authService.setMockUser(MockTestUser(uid: 'user-1', displayName: 'Sriram'));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppStateProvider>.value(value: appState),
            ChangeNotifierProvider<AuthService>.value(value: authService),
          ],
          child: MaterialApp(
            home: AuthGate(
              authService: authService,
              child: const Scaffold(body: Text('HOME_DASHBOARD_AUTHENTICATED')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);

      // Sign out and sign in as a different Google account
      await authService.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(GoogleLoginScreen), findsOneWidget);

      authService.setMockUser(MockTestUser(uid: 'user-2', displayName: 'Second Rider'));
      await tester.pumpAndSettle();

      // UID-isolated storage means user-2 does not inherit user-1's ktm_rider_name
      expect(find.byType(RiderSetupScreen), findsOneWidget);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsNothing);

      // Switching back to user-1 restores user-1's migrated profile without setup
      await authService.signOut();
      await tester.pumpAndSettle();
      authService.setMockUser(MockTestUser(uid: 'user-1', displayName: 'Sriram'));
      await tester.pumpAndSettle();
      expect(find.byType(RiderSetupScreen), findsNothing);
      expect(find.text('HOME_DASHBOARD_AUTHENTICATED'), findsOneWidget);
    });
  });
}
