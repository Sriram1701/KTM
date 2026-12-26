import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';
import 'ktm_angular_shape_border.dart';

/// Reusable Angular Polygon Card for KTM Motorsport Design Language.
///
/// Distinctive visual traits:
/// - Asymmetrical chamfered cut corners (top-right and bottom-left)
/// - Dark metallic surface (Color(0xFF141416))
/// - Subtle technical border outline
/// - Optional dynamic left vertical accent bar
/// - Smooth splash/ripple clipped to the angular contour
class KtmAngularCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final bool isSelected;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double cutLength;
  final bool hasLeftAccent;
  final Color? leftAccentColor;
  final List<BoxShadow>? boxShadow;

  const KtmAngularCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.isSelected = false,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1.0,
    this.cutLength = 14.0,
    this.hasLeftAccent = false,
    this.leftAccentColor,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    final effectiveBorderColor = borderColor ??
        (isSelected ? accent : KtmTheme.border);
    final effectiveBgColor = backgroundColor ??
        (isSelected ? accent.withValues(alpha: 0.11) : KtmTheme.card);
    final effectiveBorderWidth = isSelected ? 1.8 : borderWidth;

    final shape = KtmAngularShapeBorder(
      cutLength: cutLength,
      side: BorderSide(
        color: effectiveBorderColor,
        width: effectiveBorderWidth,
      ),
      hasLeftAccent: hasLeftAccent || isSelected,
      leftAccentColor: leftAccentColor ?? accent,
      leftAccentWidth: 3.5,
      topRightCut: true,
      bottomLeftCut: true,
    );

    Widget cardWidget = Material(
      color: effectiveBgColor,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shadowColor: isSelected ? accent.withValues(alpha: 0.3) : Colors.black54,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        splashColor: accent.withValues(alpha: 0.15),
        highlightColor: accent.withValues(alpha: 0.08),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );

    if (margin != null) {
      cardWidget = Padding(
        padding: margin!,
        child: cardWidget,
      );
    }

    return cardWidget;
  }
}
