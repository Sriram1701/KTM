import 'package:flutter/material.dart';

/// Reusable Angular Polygon ShapeBorder for KTM Motorsport Design System.
///
/// Features:
/// - 45-degree chamfered cut corners (default: top-right and bottom-left)
/// - Configurable border stroke
/// - Optional technical left vertical accent strip
/// - Supports Material, InkWell, ShapeDecoration, Dialogs, and Buttons
class KtmAngularShapeBorder extends OutlinedBorder {
  final double cutLength;
  final bool topRightCut;
  final bool bottomLeftCut;
  final bool topLeftCut;
  final bool bottomRightCut;
  final bool hasLeftAccent;
  final Color? leftAccentColor;
  final double leftAccentWidth;

  const KtmAngularShapeBorder({
    this.cutLength = 14.0,
    super.side = BorderSide.none,
    this.topRightCut = true,
    this.bottomLeftCut = true,
    this.topLeftCut = false,
    this.bottomRightCut = false,
    this.hasLeftAccent = false,
    this.leftAccentColor,
    this.leftAccentWidth = 3.5,
  });

  @override
  OutlinedBorder copyWith({BorderSide? side}) {
    return KtmAngularShapeBorder(
      cutLength: cutLength,
      side: side ?? this.side,
      topRightCut: topRightCut,
      bottomLeftCut: bottomLeftCut,
      topLeftCut: topLeftCut,
      bottomRightCut: bottomRightCut,
      hasLeftAccent: hasLeftAccent,
      leftAccentColor: leftAccentColor,
      leftAccentWidth: leftAccentWidth,
    );
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  ShapeBorder scale(double t) {
    return KtmAngularShapeBorder(
      cutLength: cutLength * t,
      side: side.scale(t),
      topRightCut: topRightCut,
      bottomLeftCut: bottomLeftCut,
      topLeftCut: topLeftCut,
      bottomRightCut: bottomRightCut,
      hasLeftAccent: hasLeftAccent,
      leftAccentColor: leftAccentColor,
      leftAccentWidth: leftAccentWidth * t,
    );
  }

  Path _buildPath(Rect rect, double inset) {
    final l = rect.left + inset;
    final t = rect.top + inset;
    final r = rect.right - inset;
    final b = rect.bottom - inset;

    // Safety clamp cut length so small containers don't collapse
    final maxCut = (rect.shortestSide / 2) - 2;
    final effectiveCut = (cutLength - inset).clamp(4.0, maxCut > 4.0 ? maxCut : 4.0);

    final path = Path();

    // Top-Left corner
    if (topLeftCut) {
      path.moveTo(l, t + effectiveCut);
      path.lineTo(l + effectiveCut, t);
    } else {
      path.moveTo(l, t);
    }

    // Top-Right corner
    if (topRightCut) {
      path.lineTo(r - effectiveCut, t);
      path.lineTo(r, t + effectiveCut);
    } else {
      path.lineTo(r, t);
    }

    // Bottom-Right corner
    if (bottomRightCut) {
      path.lineTo(r, b - effectiveCut);
      path.lineTo(r - effectiveCut, b);
    } else {
      path.lineTo(r, b);
    }

    // Bottom-Left corner
    if (bottomLeftCut) {
      path.lineTo(l + effectiveCut, b);
      path.lineTo(l, b - effectiveCut);
    } else {
      path.lineTo(l, b);
    }

    path.close();
    return path;
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return _buildPath(rect, side.width);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return _buildPath(rect, 0.0);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    // 1. Paint Outer Border Stroke
    if (side.style != BorderStyle.none && side.width > 0) {
      final paint = Paint()
        ..color = side.color
        ..strokeWidth = side.width
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.miter;

      final path = _buildPath(rect, side.width / 2);
      canvas.drawPath(path, paint);
    }

    // 2. Paint Left Vertical Accent Strip (if enabled)
    if (hasLeftAccent && leftAccentColor != null) {
      final accentPaint = Paint()
        ..color = leftAccentColor!
        ..strokeWidth = leftAccentWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final maxCut = (rect.shortestSide / 2) - 2;
      final effectiveCut = cutLength.clamp(4.0, maxCut > 4.0 ? maxCut : 4.0);

      final startY = topLeftCut ? rect.top + effectiveCut + 2 : rect.top + 2;
      final endY = bottomLeftCut ? rect.bottom - effectiveCut - 2 : rect.bottom - 2;

      if (endY > startY) {
        canvas.drawLine(
          Offset(rect.left + (leftAccentWidth / 2) + 0.5, startY),
          Offset(rect.left + (leftAccentWidth / 2) + 0.5, endY),
          accentPaint,
        );
      }
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other.runtimeType != runtimeType) return false;
    return other is KtmAngularShapeBorder &&
        other.cutLength == cutLength &&
        other.side == side &&
        other.topRightCut == topRightCut &&
        other.bottomLeftCut == bottomLeftCut &&
        other.topLeftCut == topLeftCut &&
        other.bottomRightCut == bottomRightCut &&
        other.hasLeftAccent == hasLeftAccent &&
        other.leftAccentColor == leftAccentColor &&
        other.leftAccentWidth == leftAccentWidth;
  }

  @override
  int get hashCode => Object.hash(
        cutLength,
        side,
        topRightCut,
        bottomLeftCut,
        topLeftCut,
        bottomRightCut,
        hasLeftAccent,
        leftAccentColor,
        leftAccentWidth,
      );
}
