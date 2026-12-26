import 'package:flutter/material.dart';
import 'ktm_angular_shape_border.dart';

/// Reusable Angular Polygon Showcase Panel for Hero cards & Dashboards.
class KtmAngularPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double cutLength;
  final bool hasLeftAccent;
  final Color? leftAccentColor;
  final Color? borderColor;
  final double borderWidth;
  final List<Color>? gradientColors;

  const KtmAngularPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.cutLength = 16.0,
    this.hasLeftAccent = false,
    this.leftAccentColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.gradientColors,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    final borderCol = borderColor ?? accent.withValues(alpha: 0.28);

    final shape = KtmAngularShapeBorder(
      cutLength: cutLength,
      side: BorderSide(
        color: borderCol,
        width: borderWidth,
      ),
      hasLeftAccent: hasLeftAccent,
      leftAccentColor: leftAccentColor ?? accent,
      leftAccentWidth: 4.0,
      topRightCut: true,
      bottomLeftCut: true,
    );

    Widget panel = Container(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors ??
              const [
                Color(0xFF18181B),
                Color(0xFF101012),
                Color(0xFF0B0B0C),
              ],
        ),
        shadows: [
          const BoxShadow(
            color: Color(0xAA000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
          BoxShadow(
            color: accent.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );

    if (margin != null) {
      panel = Padding(
        padding: margin!,
        child: panel,
      );
    }

    return panel;
  }
}
