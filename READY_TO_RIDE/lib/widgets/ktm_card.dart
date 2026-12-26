import 'package:flutter/material.dart';
import 'ktm_angular_card.dart';

/// App-wide Shared Reusable KTM Angular Card
///
/// Automatically presents all containers across the application
/// with the signature motorsport polygon container design:
/// - Beveled cut corners (top-right and bottom-left)
/// - Dark metallic surface (Color(0xFF141416))
/// - Subtle technical border outline
/// - Dynamic theme accent left strip when selected
class KtmCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final bool isSelected;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;
  final bool hasLeftAccent;
  final double cutLength;

  const KtmCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.isSelected = false,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = 16,
    this.hasLeftAccent = false,
    this.cutLength = 14.0,
  });

  @override
  Widget build(BuildContext context) {
    return KtmAngularCard(
      padding: padding,
      margin: margin,
      onTap: onTap,
      isSelected: isSelected,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      cutLength: cutLength,
      hasLeftAccent: hasLeftAccent || isSelected,
      child: child,
    );
  }
}
