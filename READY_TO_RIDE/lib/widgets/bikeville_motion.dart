import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';

/// Bikeville-inspired floating warm-white pill header for entry & splash flows.
/// Features a leaning orange brand block, title wordmark, optional trailing widget,
/// and a bottom progress track.
class BikevillePillHeader extends StatelessWidget {
  final String brandTitle;
  final double progress;
  final Widget? trailing;
  final Color? accentColor;

  const BikevillePillHeader({
    super.key,
    this.brandTitle = 'READY TO NAVIGATE',
    this.progress = 1.0,
    this.trailing,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? Theme.of(context).primaryColor;
    final clampedProgress = progress.clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        color: KtmTheme.warmWhite.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: accent.withValues(alpha: 0.14),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                // Leaning orange parallelogram brand block
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.skewX(-0.18),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'RTN',
                      style: TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        fontSize: 12,
                        letterSpacing: 1.0,
                        color: Colors.white,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    brandTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 1.1,
                      color: KtmTheme.ink,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
          ),
          // Bottom orange progress bar
          Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: clampedProgress),
              duration: const Duration(milliseconds: 480),
              curve: KtmTheme.bikevilleEase,
              builder: (context, value, _) {
                return FractionallySizedBox(
                  widthFactor: value,
                  child: Container(
                    height: 2.5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent, KtmTheme.deepOrange],
                      ),
                    ),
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

/// Bikeville kinetic headline: words rise from behind a bottom clip edge,
/// leaning -26 degrees and straightening upright while cooling from hot orange
/// to warm white using cubic-bezier(0.16, 1, 0.3, 1).
class BikevilleHeadline extends StatefulWidget {
  final String text;
  final String? hotWord;
  final double fontSize;
  final TextAlign textAlign;
  final Duration delay;
  final Color? accentColor;
  final bool animate;

  const BikevilleHeadline({
    super.key,
    required this.text,
    this.hotWord,
    this.fontSize = 32,
    this.textAlign = TextAlign.center,
    this.delay = Duration.zero,
    this.accentColor,
    this.animate = true,
  });

  @override
  State<BikevilleHeadline> createState() => _BikevilleHeadlineState();
}

class _BikevilleHeadlineState extends State<BikevilleHeadline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _startIfNeeded();
  }

  void _startIfNeeded() {
    if (!widget.animate) {
      _controller.value = 1.0;
      return;
    }
    if (widget.delay == Duration.zero) {
      _controller.forward();
      return;
    }
    _delayTimer = Timer(widget.delay, () {
      if (mounted) {
        _controller.forward();
      }
    });
  }

  @override
  void didUpdateWidget(covariant BikevilleHeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text && widget.animate) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnim && _controller.value < 1.0) {
      _controller.value = 1.0;
    }

    final accent = widget.accentColor ?? Theme.of(context).primaryColor;
    final words = widget.text.split(' ').where((w) => w.isNotEmpty).toList();
    final hot = widget.hotWord?.toUpperCase();

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Wrap(
          alignment: switch (widget.textAlign) {
            TextAlign.left || TextAlign.start => WrapAlignment.start,
            TextAlign.right || TextAlign.end => WrapAlignment.end,
            _ => WrapAlignment.center,
          },
          spacing: widget.fontSize * 0.24,
          runSpacing: 2,
          children: List.generate(words.length, (index) {
            final word = words[index];
            final isHot = hot != null && word.toUpperCase() == hot;
            final start = (index * 0.12).clamp(0.0, 0.55);
            final end = (start + 0.55).clamp(start + 0.1, 1.0);
            final t = KtmTheme.bikevilleEase.transform(
              ((_controller.value - start) / (end - start)).clamp(0.0, 1.0),
            );
            final skew = (1.0 - t) * -0.45; // ~ -26 deg straightening to 0
            final dy = (1.0 - t) * (widget.fontSize * 0.85);
            final targetColor = isHot ? accent : KtmTheme.warmWhite;
            final displayColor = Color.lerp(accent, targetColor, t) ?? targetColor;

            return ClipRect(
              child: Transform(
                alignment: Alignment.bottomLeft,
                transform: Matrix4.translationValues(0, dy, 0)..setEntry(0, 1, skew),
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Text(
                    word,
                    style: TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontFamilyFallback: const ['Rajdhani', 'Impact', 'sans-serif'],
                      fontWeight: FontWeight.w900,
                      fontSize: widget.fontSize,
                      height: 0.92,
                      letterSpacing: 1.2,
                      color: displayColor,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Bikeville-style rolling odometer counter for hero telemetry highlights.
class BikevilleOdometer extends StatelessWidget {
  final int value;
  final String suffix;
  final String label;
  final IconData icon;
  final Color? accentColor;

  const BikevilleOdometer({
    super.key,
    required this.value,
    this.suffix = '',
    required this.label,
    required this.icon,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? Theme.of(context).primaryColor;
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: disableAnim ? value.toDouble() : 0, end: value.toDouble()),
      duration: disableAnim ? Duration.zero : const Duration(milliseconds: 1100),
      curve: KtmTheme.bikevilleEase,
      builder: (context, current, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: accent),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '${current.round()}$suffix',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      height: 1.0,
                      color: KtmTheme.warmWhite,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: KtmTheme.textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }
}

enum BikevilleButtonTone { orange, warmWhite, darkOutline }

/// Bikeville signature pill button with circular wheel disc end-cap.
class BikevillePillButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final BikevilleButtonTone tone;
  final Widget? leading;
  final IconData trailingIcon;
  final bool isLoading;
  final String? loadingLabel;
  final double height;
  final Color? accentColor;

  const BikevillePillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = BikevilleButtonTone.orange,
    this.leading,
    this.trailingIcon = Icons.arrow_forward_rounded,
    this.isLoading = false,
    this.loadingLabel,
    this.height = 54,
    this.accentColor,
  });

  @override
  State<BikevillePillButton> createState() => _BikevillePillButtonState();
}

class _BikevillePillButtonState extends State<BikevillePillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor ?? Theme.of(context).primaryColor;
    final enabled = widget.onPressed != null && !widget.isLoading;

    final Color bg;
    final Color fg;
    final Color wheelBg;
    final Color wheelFg;
    final BorderSide border;

    switch (widget.tone) {
      case BikevilleButtonTone.orange:
        bg = accent;
        fg = KtmTheme.ink;
        wheelBg = KtmTheme.ink;
        wheelFg = KtmTheme.warmWhite;
        border = BorderSide.none;
      case BikevilleButtonTone.warmWhite:
        bg = KtmTheme.warmWhite;
        fg = KtmTheme.ink;
        wheelBg = accent;
        wheelFg = Colors.white;
        border = const BorderSide(color: Color(0xFFDADCE0), width: 1);
      case BikevilleButtonTone.darkOutline:
        bg = KtmTheme.obsidian.withValues(alpha: 0.92);
        fg = KtmTheme.warmWhite;
        wheelBg = accent;
        wheelFg = KtmTheme.ink;
        border = BorderSide(color: KtmTheme.bone.withValues(alpha: 0.24), width: 1);
    }

    final wheelSize = widget.height - 12;

    return AnimatedScale(
      scale: _pressed && enabled ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: KtmTheme.bikevilleEase,
      child: SizedBox(
        height: widget.height,
        child: Material(
          color: bg,
          shape: StadiumBorder(side: border),
          clipBehavior: Clip.antiAlias,
          elevation: widget.tone == BikevilleButtonTone.darkOutline ? 0 : 4,
          shadowColor: widget.tone == BikevilleButtonTone.orange
              ? accent.withValues(alpha: 0.35)
              : Colors.black54,
          child: InkWell(
            onTap: widget.isLoading ? null : widget.onPressed,
            onHighlightChanged: (v) {
              if (mounted) setState(() => _pressed = v);
            },
            customBorder: const StadiumBorder(),
            splashColor: accent.withValues(alpha: 0.18),
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.isLoading)
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                widget.tone == BikevilleButtonTone.orange
                                    ? KtmTheme.ink
                                    : accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              widget.loadingLabel ?? widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    if (widget.leading != null) ...[
                      widget.leading!,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: widget.leading != null
                            ? TextAlign.left
                            : TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: fg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: wheelSize,
                      height: wheelSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: wheelBg,
                      ),
                      child: Icon(
                        widget.trailingIcon,
                        size: 18,
                        color: wheelFg,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bikeville dark showroom atmospheric backdrop with subtle ribbed wall slats
/// and floor spotlight reflection.
class BikevilleShowroomBackdrop extends StatelessWidget {
  final String? imageAsset;
  final double imageOpacity;
  final Color? accentColor;
  final bool showParkingLines;

  const BikevilleShowroomBackdrop({
    super.key,
    this.imageAsset,
    this.imageOpacity = 0.28,
    this.accentColor,
    this.showParkingLines = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? Theme.of(context).primaryColor;

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: KtmTheme.ink),
        if (imageAsset != null)
          Opacity(
            opacity: imageOpacity,
            child: Image.asset(
              imageAsset!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        // Ribbed vertical showroom slats & floor spotlight
        CustomPaint(
          painter: _ShowroomAtmospherePainter(
            accent: accent,
            showParkingLines: showParkingLines,
          ),
        ),
        // Radial dark vignette for high text legibility
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.45, 1.0],
              colors: [
                KtmTheme.ink.withValues(alpha: 0.78),
                KtmTheme.ink.withValues(alpha: 0.35),
                KtmTheme.ink.withValues(alpha: 0.96),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ShowroomAtmospherePainter extends CustomPainter {
  final Color accent;
  final bool showParkingLines;

  const _ShowroomAtmospherePainter({
    required this.accent,
    required this.showParkingLines,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Vertical architectural slats on top half
    final slatPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.025)
      ..strokeWidth = 1;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height * 0.62), slatPaint);
    }

    // Warm orange showroom wall wash near center-top
    final washRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.34),
      width: size.width * 1.1,
      height: size.height * 0.52,
    );
    final washPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accent.withValues(alpha: 0.18),
          accent.withValues(alpha: 0.04),
          Colors.transparent,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(washRect);
    canvas.drawRect(washRect, washPaint);

    // Optional perspective parking-bay lines on glossy concrete floor
    if (showParkingLines) {
      final floorY = size.height * 0.62;
      final linePaint = Paint()
        ..color = KtmTheme.bone.withValues(alpha: 0.18)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;
      final cx = size.width * 0.5;
      for (final offset in [-0.36, 0.0, 0.36]) {
        final topX = cx + size.width * offset * 0.55;
        final botX = cx + size.width * offset * 1.15;
        canvas.drawLine(Offset(topX, floorY), Offset(botX, size.height * 0.88), linePaint);
      }
      final horizonLine = Paint()
        ..color = accent.withValues(alpha: math.min(1.0, 0.28))
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset(0, floorY), Offset(size.width, floorY), horizonLine);
    }
  }

  @override
  bool shouldRepaint(covariant _ShowroomAtmospherePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.showParkingLines != showParkingLines;
}
