import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';
import 'bikeville_motion.dart';

/// Bikeville-inspired animated Preloader / Splash Gate.
///
/// Replicates the KTM Bikeville preloader UX:
/// - Full-screen #0B0B0C showroom canvas while the underlying app mounts & initializes
/// - Kinetic brand reveal + glowing progress sweep (~1.8s)
/// - Smooth 0.6s fade-out once complete (never blocks startup; tap or reduced-motion skips)
class BikevilleSplashGate extends StatefulWidget {
  final Widget child;
  final Duration playDuration;
  final Duration fadeDuration;
  final bool enabled;

  const BikevilleSplashGate({
    super.key,
    required this.child,
    this.playDuration = const Duration(milliseconds: 1800),
    this.fadeDuration = const Duration(milliseconds: 550),
    this.enabled = true,
  });

  @override
  State<BikevilleSplashGate> createState() => _BikevilleSplashGateState();
}

class _BikevilleSplashGateState extends State<BikevilleSplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _hardCapTimer;
  bool _fadingOut = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.playDuration,
    );

    if (!widget.enabled) {
      _dismissed = true;
      return;
    }

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _beginFadeOut();
      }
    });

    // Hard safety cap so startup is never blocked
    _hardCapTimer = Timer(
      widget.playDuration + const Duration(milliseconds: 600),
      _beginFadeOut,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dismissed) return;
      final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (disableAnim) {
        setState(() {
          _dismissed = true;
        });
        return;
      }
      _controller.forward();
    });
  }

  void _beginFadeOut() {
    if (!mounted || _fadingOut || _dismissed) return;
    _hardCapTimer?.cancel();
    _controller.stop();
    setState(() {
      _fadingOut = true;
    });
  }

  @override
  void dispose() {
    _hardCapTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Underlying app mounts and initializes behind the preloader
        widget.child,
        if (!_dismissed)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _fadingOut,
              child: AnimatedOpacity(
                opacity: _fadingOut ? 0.0 : 1.0,
                duration: widget.fadeDuration,
                curve: KtmTheme.bikevilleEase,
                onEnd: () {
                  if (_fadingOut && mounted) {
                    setState(() {
                      _dismissed = true;
                    });
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _beginFadeOut,
                  child: _BikevilleSplashContent(animation: _controller),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BikevilleSplashContent extends StatelessWidget {
  final Animation<double> animation;

  const _BikevilleSplashContent({required this.animation});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: KtmTheme.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Subtle dark architectural showroom backdrop
          BikevilleShowroomBackdrop(
            imageAsset: 'assets/images/ktm_duke_smoke_halo.jpg',
            imageOpacity: 0.14,
            accentColor: accent,
          ),
          SafeArea(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = KtmTheme.bikevilleEase.transform(
                  (animation.value / 0.55).clamp(0.0, 1.0),
                );
                final sweep = animation.value.clamp(0.0, 1.0);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top showroom tag
                      Align(
                        alignment: Alignment.topCenter,
                        child: Opacity(
                          opacity: t,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: KtmTheme.obsidian,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: KtmTheme.bone.withValues(alpha: 0.16),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                const Text(
                                  'SHOWROOM ENTRY',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.8,
                                    color: KtmTheme.bone,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Center brand emblem + kinetic wordmark
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform.scale(
                            scale: 0.86 + (0.14 * t),
                            child: Opacity(
                              opacity: t,
                              child: Container(
                                width: 92,
                                height: 92,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: KtmTheme.obsidian,
                                  border: Border.all(color: accent, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.36 * t),
                                      blurRadius: 28,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/ready_to_navigate_logo.png',
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Icon(
                                      Icons.sports_motorsports_rounded,
                                      size: 44,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          BikevilleHeadline(
                            text: 'READY TO NAVIGATE',
                            hotWord: 'NAVIGATE',
                            fontSize: 30,
                            accentColor: accent,
                          ),
                          const SizedBox(height: 10),
                          Opacity(
                            opacity: t,
                            child: const Text(
                              'TFT NAVIGATION  •  RIDE COCKPIT',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.0,
                                color: KtmTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Bottom Bikeville sweep track
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 3,
                                color: KtmTheme.bone.withValues(alpha: 0.14),
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: sweep,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [accent, KtmTheme.warmWhite],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'TAP TO ENTER',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.6,
                              color: KtmTheme.bone.withValues(alpha: 0.45),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
