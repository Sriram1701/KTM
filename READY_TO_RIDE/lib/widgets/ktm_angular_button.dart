import 'package:flutter/material.dart';
import 'ktm_angular_shape_border.dart';

/// Reusable Angular Motorsport Action Button
///
/// Features:
/// - Distinctive chamfered cut corners (top-right and bottom-left)
/// - Solid KTM Orange primary fill with bold black typography
/// - Secondary dark outlined style
/// - Smooth tap animation and splash conforming to angular shape
class KtmAngularButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final double height;
  final double cutLength;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final bool uppercase;
  final double? width;
  final EdgeInsetsGeometry padding;
  final double? fontSize;
  final FontWeight? fontWeight;

  const KtmAngularButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.isPrimary = true,
    this.height = 48.0,
    this.cutLength = 14.0,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.uppercase = false,
    this.width,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.fontSize,
    this.fontWeight,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    final bgCol = backgroundColor ??
        (isPrimary ? accent : const Color(0xFF14161F));
    final fgCol = foregroundColor ??
        (isPrimary ? Colors.black : Colors.white);
    final borderCol = borderColor ??
        (isPrimary ? Colors.transparent : accent.withValues(alpha: 0.6));

    final shape = KtmAngularShapeBorder(
      cutLength: cutLength,
      side: BorderSide(
        color: borderCol,
        width: isPrimary ? 0.0 : 1.4,
      ),
      topRightCut: true,
      bottomLeftCut: true,
    );

    return SizedBox(
      height: height,
      width: width ?? double.infinity,
      child: Material(
        color: onPressed != null ? bgCol : bgCol.withValues(alpha: 0.4),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        elevation: isPrimary && onPressed != null ? 3 : 0,
        shadowColor: accent.withValues(alpha: 0.4),
        child: InkWell(
          onTap: onPressed,
          customBorder: shape,
          splashColor: (isPrimary ? Colors.black : accent).withValues(alpha: 0.2),
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: fgCol),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    uppercase ? label.toUpperCase() : label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontFamilyFallback: const ['Rajdhani', 'Impact', 'Titillium Web', 'sans-serif'],
                      fontSize: fontSize ?? 14.0,
                      fontWeight: fontWeight ?? FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      letterSpacing: 0.8,
                      color: fgCol,
                    ),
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
