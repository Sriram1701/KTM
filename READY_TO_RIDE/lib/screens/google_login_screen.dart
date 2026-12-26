import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/telemetry_service.dart';
import '../theme/ktm_theme.dart';
import '../widgets/bikeville_motion.dart';

/// 3-Slide Bikeville Showroom Entry + Google Sign-In Screen for READY TO NAVIGATE.
/// Extracts the Bikeville showroom UI/UX (Hero -> Bike Line-Up -> Cockpit Sign-In)
/// while preserving all existing AuthService & TelemetryService authentication logic.
class GoogleLoginScreen extends StatefulWidget {
  final AuthService? authService;

  const GoogleLoginScreen({
    super.key,
    this.authService,
  });

  @override
  State<GoogleLoginScreen> createState() => _GoogleLoginScreenState();
}

class _GoogleLoginScreenState extends State<GoogleLoginScreen> {
  final PageController _pageController = PageController();
  int _currentSlide = 0;
  int _selectedBikeIndex = 0;
  String? _localErrorMessage;
  bool _isSigningIn = false;

  static const List<_ShowroomBikePreview> _showroomBikes = [
    _ShowroomBikePreview(
      name: '390 DUKE',
      badge: 'STREET NAKED',
      spec: '399 CC  •  TFT READY',
      assetPath: 'assets/images/duke_390_orange.webp',
    ),
    _ShowroomBikePreview(
      name: '250 DUKE',
      badge: 'AGILE PERFORMER',
      spec: '249 CC  •  BLE SYNC',
      assetPath: 'assets/images/duke_250_orange.webp',
    ),
    _ShowroomBikePreview(
      name: 'ADVENTURE',
      badge: 'TOURING READY',
      spec: 'GPS HUD  •  OFFLINE MAPS',
      assetPath: 'assets/images/motorcycle_adventure.png',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToSlide(int index) {
    final target = index.clamp(0, 2);
    if (!_pageController.hasClients) {
      setState(() => _currentSlide = target);
      return;
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 520),
      curve: KtmTheme.bikevilleEase,
    );
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isSigningIn) return;
    setState(() {
      _isSigningIn = true;
      _localErrorMessage = null;
    });

    final auth = widget.authService ?? context.read<AuthService>();
    auth.clearError();

    try {
      final credential = await auth.signInWithGoogle();
      if (credential != null) {
        TelemetryService.instance.logEvent(
          'auth_login_result',
          parameters: {'result': 'success', 'auth_method': 'google'},
        );
      } else if (mounted) {
        TelemetryService.instance.logEvent(
          'auth_login_result',
          parameters: {'result': 'failure', 'auth_method': 'google'},
        );
        setState(() {
          _localErrorMessage = auth.lastErrorMessage ??
              'Sign-in cancelled. Please continue with Google to access your motorcycle dashboard.';
        });
      }
    } catch (e) {
      TelemetryService.instance.logEvent(
        'auth_login_result',
        parameters: {'result': 'failure', 'auth_method': 'google'},
      );
      if (mounted) {
        setState(() {
          _localErrorMessage = auth.lastErrorMessage ??
              'Unable to sign in with Google. Please check your internet connection and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authService ?? context.watch<AuthService>();
    final activeError = _localErrorMessage ?? auth.lastErrorMessage;
    final isLoading = _isSigningIn || auth.isLoading;
    final primaryAccent = Theme.of(context).primaryColor;

    final slideBgAsset = switch (_currentSlide) {
      0 => 'assets/images/ktm_duke_hero.jpg',
      1 => null,
      _ => 'assets/images/ktm_duke_smoke_halo.jpg',
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: KtmTheme.ink,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Dynamic Bikeville showroom atmosphere per slide
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              switchInCurve: KtmTheme.bikevilleEase,
              child: BikevilleShowroomBackdrop(
                key: ValueKey(_currentSlide),
                imageAsset: slideBgAsset,
                imageOpacity: _currentSlide == 0 ? 0.30 : 0.22,
                accentColor: primaryAccent,
                showParkingLines: _currentSlide == 1,
              ),
            ),

            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    children: [
                      // 1. Floating Bikeville Pill Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: BikevillePillHeader(
                          brandTitle: 'READY TO NAVIGATE',
                          progress: (_currentSlide + 1) / 3.0,
                          accentColor: primaryAccent,
                          trailing: _currentSlide < 2
                              ? InkWell(
                                  onTap: () => _goToSlide(2),
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: KtmTheme.ink,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'SKIP',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                        color: KtmTheme.warmWhite,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: KtmTheme.ink,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Text(
                                    '03 / 03',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: KtmTheme.warmWhite,
                                    ),
                                  ),
                                ),
                        ),
                      ),

                      // 2. 3-Slide Swipeable Showroom Showcase
                      Expanded(
                        child: PageView(
                          controller: _pageController,
                          physics: const BouncingScrollPhysics(),
                          onPageChanged: (index) {
                            setState(() {
                              _currentSlide = index;
                            });
                          },
                          children: [
                            _HeroShowroomSlide(accent: primaryAccent),
                            _BikeLineupSlide(
                              accent: primaryAccent,
                              bikes: _showroomBikes,
                              selectedIndex: _selectedBikeIndex,
                              onSelect: (idx) {
                                setState(() => _selectedBikeIndex = idx);
                              },
                            ),
                            _CockpitSignInSlide(accent: primaryAccent),
                          ],
                        ),
                      ),

                      // 3. Persistent Bottom Dock (Indicators + Error + Bikeville CTA)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Slide indicator bars
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(3, (index) {
                                final active = _currentSlide == index;
                                return GestureDetector(
                                  onTap: () => _goToSlide(index),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 280),
                                    curve: KtmTheme.bikevilleEase,
                                    margin: const EdgeInsets.symmetric(horizontal: 4),
                                    height: 4,
                                    width: active ? 26 : 10,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: active
                                          ? primaryAccent
                                          : KtmTheme.bone.withValues(alpha: 0.25),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 12),

                            // Error Banner (if any)
                            if (activeError != null) ...[
                              _ErrorBanner(
                                message: activeError,
                                accent: primaryAccent,
                                isLoading: isLoading,
                                onRetry: _handleGoogleSignIn,
                                onDismiss: () {
                                  setState(() {
                                    _localErrorMessage = null;
                                  });
                                  auth.clearError();
                                },
                              ),
                              const SizedBox(height: 12),
                            ],

                            // Slide-aware Bikeville Pill+Wheel Action Area
                            if (_currentSlide < 2)
                              Row(
                                children: [
                                  Expanded(
                                    child: BikevillePillButton(
                                      label: 'Continue with Google',
                                      loadingLabel: 'Connecting to Google...',
                                      isLoading: isLoading,
                                      tone: BikevilleButtonTone.warmWhite,
                                      accentColor: primaryAccent,
                                      leading: const GoogleLogoWidget(size: 20),
                                      trailingIcon: Icons.login_rounded,
                                      height: 50,
                                      onPressed: _handleGoogleSignIn,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _NextWheelButton(
                                    accent: primaryAccent,
                                    onTap: () => _goToSlide(_currentSlide + 1),
                                  ),
                                ],
                              )
                            else
                              BikevillePillButton(
                                label: 'Continue with Google',
                                loadingLabel: 'Connecting to Google...',
                                isLoading: isLoading,
                                tone: BikevilleButtonTone.warmWhite,
                                accentColor: primaryAccent,
                                leading: const GoogleLogoWidget(size: 22),
                                trailingIcon: Icons.arrow_forward_rounded,
                                height: 54,
                                onPressed: _handleGoogleSignIn,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Slide 1: Bikeville Hero Entrance ("Walk into the Showroom")
class _HeroShowroomSlide extends StatelessWidget {
  final Color accent;

  const _HeroShowroomSlide({required this.accent});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 360;

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top step tag
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: KtmTheme.obsidian.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: KtmTheme.bone.withValues(alpha: 0.16)),
                  ),
                  child: Text(
                    '01  •  WELCOME TO THE SHOWROOM',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: accent,
                    ),
                  ),
                ),

                // Center hero showcase card & headline
                Padding(
                  padding: EdgeInsets.symmetric(vertical: compact ? 10 : 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BikevilleHeadline(
                        text: 'WALK INTO THE RIDE',
                        hotWord: 'RIDE',
                        fontSize: compact ? 28 : 38,
                        textAlign: TextAlign.left,
                        accentColor: accent,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Turn-by-turn TFT cluster mirroring, offline ride telemetry, and live motorcycle diagnostics built for every road.',
                        style: TextStyle(
                          fontSize: compact ? 12 : 13.5,
                          height: 1.45,
                          color: KtmTheme.bone.withValues(alpha: 0.82),
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: KtmTheme.obsidian.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: KtmTheme.bone.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.swipe_left_rounded, size: 18, color: accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Swipe to preview the bike line-up & rider cockpit',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: KtmTheme.warmWhite.withValues(alpha: 0.88),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Bottom Bikeville odometer telemetry strip
                Row(
                  children: [
                    Expanded(
                      child: BikevilleOdometer(
                        value: 3,
                        suffix: '+',
                        label: 'Riding Modes',
                        icon: Icons.tune_rounded,
                        accentColor: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BikevilleOdometer(
                        value: 100,
                        suffix: '%',
                        label: 'Offline Ready',
                        icon: Icons.cloud_done_outlined,
                        accentColor: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BikevilleOdometer(
                        value: 24,
                        suffix: '/7',
                        label: 'BLE Auto-Sync',
                        icon: Icons.bluetooth_connected_rounded,
                        accentColor: accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Slide 2: Bikeville "Choose Your Ride" Interactive Showroom Line-Up
class _BikeLineupSlide extends StatelessWidget {
  final Color accent;
  final List<_ShowroomBikePreview> bikes;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _BikeLineupSlide({
    required this.accent,
    required this.bikes,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final activeBike = bikes[selectedIndex];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 360;

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: KtmTheme.obsidian.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: KtmTheme.bone.withValues(alpha: 0.16)),
                      ),
                      child: Text(
                        '02  •  SHOWROOM LINE-UP',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    BikevilleHeadline(
                      text: 'CHOOSE YOUR MACHINE',
                      hotWord: 'MACHINE',
                      fontSize: compact ? 24 : 32,
                      textAlign: TextAlign.left,
                      accentColor: accent,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select a model to preview it on the showroom floor.',
                      style: TextStyle(
                        fontSize: 12,
                        color: KtmTheme.bone.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),

                // Featured Bike Stage with Parking Slot Glow
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        switchInCurve: KtmTheme.bikevilleEase,
                        child: SizedBox(
                          key: ValueKey(activeBike.assetPath),
                          height: compact ? 115 : 165,
                          child: Image.asset(
                            activeBike.assetPath,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.two_wheeler_rounded,
                              size: 86,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Leaning floor nameplate
                      Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.skewX(-0.14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: KtmTheme.obsidian.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  activeBike.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Barlow Condensed',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    letterSpacing: 1.0,
                                    color: KtmTheme.warmWhite,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  activeBike.spec,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Parking Slot Switcher Chips
                Row(
                  children: List.generate(bikes.length, (idx) {
                    final selected = idx == selectedIndex;
                    final bike = bikes[idx];
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: idx < bikes.length - 1 ? 8 : 0,
                        ),
                        child: GestureDetector(
                          onTap: () => onSelect(idx),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            curve: KtmTheme.bikevilleEase,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.16)
                                  : KtmTheme.obsidian.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? accent
                                    : KtmTheme.bone.withValues(alpha: 0.15),
                                width: selected ? 1.4 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  bike.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Barlow Condensed',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12.5,
                                    color: selected
                                        ? KtmTheme.warmWhite
                                        : KtmTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  bike.badge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? accent
                                        : KtmTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Slide 3: Rider Cockpit & Google Sign-In Entry
class _CockpitSignInSlide extends StatelessWidget {
  final Color accent;

  const _CockpitSignInSlide({required this.accent});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 340;

        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: compact ? 68 : 88,
                  height: compact ? 68 : 88,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: KtmTheme.obsidian,
                    border: Border.all(color: accent, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.35),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/ready_to_navigate_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (ctx, err, stack) => Icon(
                        Icons.sports_motorsports_rounded,
                        size: 44,
                        color: accent,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: compact ? 14 : 20),
                BikevilleHeadline(
                  text: 'ENTER YOUR COCKPIT',
                  hotWord: 'COCKPIT',
                  fontSize: compact ? 26 : 32,
                  textAlign: TextAlign.center,
                  accentColor: accent,
                ),
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 44,
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Turn-by-Turn TFT Navigation & Ride Companion',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: KtmTheme.bone,
                    height: 1.35,
                  ),
                ),
                SizedBox(height: compact ? 12 : 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FeaturePill(
                      icon: Icons.navigation_rounded,
                      label: 'TFT Navigation',
                      accent: accent,
                    ),
                    _FeaturePill(
                      icon: Icons.speed_rounded,
                      label: 'Ride & Odometer Logs',
                      accent: accent,
                    ),
                    _FeaturePill(
                      icon: Icons.cloud_done_outlined,
                      label: 'Offline Backup',
                      accent: accent,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NextWheelButton extends StatelessWidget {
  final Color accent;
  final VoidCallback onTap;

  const _NextWheelButton({required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 50,
      height: 50,
      child: Material(
        color: accent,
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: accent.withValues(alpha: 0.4),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const Icon(
            Icons.arrow_forward_rounded,
            color: KtmTheme.ink,
            size: 22,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final Color accent;
  final bool isLoading;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const _ErrorBanner({
    required this.message,
    required this.accent,
    required this.isLoading,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2A1515),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Color(0xFFFFB4B4),
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white54),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: onDismiss,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Check your network and tap Retry to continue.',
                  style: TextStyle(
                    color: Color(0xFFD6A0A0),
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton(
                onPressed: isLoading ? null : onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShowroomBikePreview {
  final String name;
  final String badge;
  final String spec;
  final String assetPath;

  const _ShowroomBikePreview({
    required this.name,
    required this.badge,
    required this.spec,
    required this.assetPath,
  });
}

/// Crisp, authentic 4-color Google "G" vector logo
class GoogleLogoWidget extends StatelessWidget {
  final double size;

  const GoogleLogoWidget({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GoogleLogoPainter(),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final center = Offset(w / 2, h / 2);
    final radius = w / 2;

    final paintBlue = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final paintGreen = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.fill;
    final paintYellow = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.fill;
    final paintRed = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.fill;

    final outerRect = Rect.fromCircle(center: center, radius: radius);
    final innerRect = Rect.fromCircle(center: center, radius: radius * 0.55);

    final pathRed = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(outerRect, -3.14159 / 2, -3.14159 * 0.72, false)
      ..close();
    canvas.drawPath(pathRed, paintRed);

    final pathYellow = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(outerRect, -3.14159 * 1.22, -3.14159 * 0.55, false)
      ..close();
    canvas.drawPath(pathYellow, paintYellow);

    final pathGreen = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(outerRect, 3.14159 * 0.23, 3.14159 * 0.54, false)
      ..close();
    canvas.drawPath(pathGreen, paintGreen);

    final pathBlue = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(outerRect, -3.14159 * 0.22, 3.14159 * 0.45, false)
      ..close();
    canvas.drawPath(pathBlue, paintBlue);

    final paintWhite = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawOval(innerRect, paintWhite);

    final barRect = Rect.fromLTWH(
      center.dx,
      center.dy - (radius * 0.22),
      radius * 0.95,
      radius * 0.44,
    );
    canvas.drawRect(barRect, paintBlue);

    final cutoutTopRight = Path()
      ..moveTo(center.dx, center.dy - (radius * 0.22))
      ..lineTo(center.dx + radius, center.dy - (radius * 0.22))
      ..lineTo(center.dx + radius, center.dy - radius)
      ..lineTo(center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(cutoutTopRight, paintWhite);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;

  const _FeaturePill({
    required this.icon,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: KtmTheme.obsidian,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: KtmTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: KtmTheme.bone,
            ),
          ),
        ],
      ),
    );
  }
}
