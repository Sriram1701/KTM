import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../screens/google_login_screen.dart';
import '../screens/rider_setup_screen.dart';
import '../services/auth_service.dart';
import '../theme/ktm_theme.dart';
import 'bikeville_motion.dart';

/// Mandatory Authentication Gate for READY TO NAVIGATE.
/// Protects the application root and ensures users must authenticate via Google Sign-In
/// before accessing the motorcycle dashboard, navigation, or features.
class AuthGate extends StatefulWidget {
  final Widget child;
  final AuthService? authService;

  const AuthGate({
    super.key,
    required this.child,
    this.authService,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  int _retryKey = 0;

  @override
  void initState() {
    super.initState();
    // Initialize session listener on startup
    final auth = widget.authService ?? AuthService.instance;
    auth.initSessionListener();
  }

  void _retry() {
    setState(() {
      _retryKey++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authService ?? context.watch<AuthService>();
    final appState = context.watch<AppStateProvider>();

    return StreamBuilder<User?>(
      key: ValueKey(_retryKey),
      stream: auth.authStateChanges,
      initialData: auth.currentUser,
      builder: (context, snapshot) {
        // 1. Error state
        if (snapshot.hasError) {
          return _AuthErrorScreen(
            error: snapshot.error.toString(),
            onRetry: _retry,
          );
        }

        // 2. Initial loading state (only while checking stored session on cold boot)
        if (!auth.isSessionChecked && auth.currentUser == null) {
          return const _AuthLoadingScreen();
        }

        // 3. Unauthenticated state -> Mandatory Google Login
        final user = snapshot.data ?? auth.currentUser;
        if (user == null) {
          return GoogleLoginScreen(authService: auth);
        }

        // 4. Authenticated: Wait for preferences to load before checking riderName
        if (!appState.isPreferencesLoaded) {
          return const _AuthLoadingScreen();
        }

        // 5. Mandatory Rider Setup Gate if riderName is empty
        if (appState.riderName.trim().isEmpty) {
          return const RiderSetupScreen();
        }

        // 6. Authenticated & profile ready -> MainShell
        return widget.child;
      },
    );
  }
}

/// Sleek, Bikeville-styled loading screen shown while verifying Firebase session
class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final primaryAccent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          BikevilleShowroomBackdrop(
            imageAsset: 'assets/images/ktm_duke_smoke_halo.jpg',
            imageOpacity: 0.14,
            accentColor: primaryAccent,
          ),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: KtmTheme.obsidian,
                    border: Border.all(color: primaryAccent, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: primaryAccent.withValues(alpha: 0.34),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/ready_to_navigate_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (ctx, err, stack) => Icon(
                        Icons.sports_motorsports_rounded,
                        size: 38,
                        color: primaryAccent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'READY TO NAVIGATE',
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.0,
                    fontStyle: FontStyle.italic,
                    color: KtmTheme.warmWhite,
                    shadows: [
                      Shadow(
                        color: primaryAccent.withValues(alpha: 0.4),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(primaryAccent),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Verifying rider session...',
                  style: TextStyle(
                    fontSize: 12,
                    color: KtmTheme.bone.withValues(alpha: 0.65),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Clear error screen with a retry action
class _AuthErrorScreen extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _AuthErrorScreen({
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final primaryAccent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0C),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_clock_outlined,
                  size: 54,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 18),
                const Text(
                  'AUTHENTICATION NOTICE',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'RETRY VERIFICATION',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
