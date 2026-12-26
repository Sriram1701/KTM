import 'package:flutter/material.dart';
import 'ktm_angular_shape_border.dart';

/// Reusable Angular Polygon Dialog for KTM Motorsport Design System.
class KtmAngularDialog extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final double cutLength;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  const KtmAngularDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.cutLength = 16.0,
    this.borderColor,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        decoration: ShapeDecoration(
          color: const Color(0xFF141416),
          shape: KtmAngularShapeBorder(
            cutLength: cutLength,
            side: BorderSide(
              color: borderColor ?? accent.withValues(alpha: 0.5),
              width: 1.5,
            ),
            topRightCut: true,
            bottomLeftCut: true,
          ),
          shadows: [
            const BoxShadow(
              color: Colors.black87,
              blurRadius: 28,
              offset: Offset(0, 8),
            ),
            BoxShadow(
              color: accent.withValues(alpha: 0.2),
              blurRadius: 18,
            ),
          ],
        ),
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              title!,
              const SizedBox(height: 14),
            ],
            if (content != null) ...[
              content!,
              const SizedBox(height: 18),
            ],
            if (actions != null && actions!.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: actions!,
              ),
          ],
        ),
      ),
    );
  }
}
