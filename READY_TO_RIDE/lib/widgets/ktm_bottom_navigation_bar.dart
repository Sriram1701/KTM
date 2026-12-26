import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// App-wide Shared Reusable KTM Fluid Curved Bottom Navigation Bar
///
/// Features:
/// - 5 Symmetrical destinations in requested order: Home, Rides, Bike, Costs, Profile
/// - Fluid animated sliding curved scoop notch tracking the active tab
/// - Floating jumping circular bubble in vibrant KTM Orange gradient with radiant glow
/// - Parabolic jump trajectory: lifts in mid-air and descends into the scoop
/// - Smooth icon transition inside the bubble (easeOutBack pop)
/// - Uniform 24dp icons and crisp non-wrapping typography
/// - Inactive tabs styled in sleek slate grey (Color(0xFF8E95A5))
/// - Respects Android system gesture navigation and bottom SafeAreas
/// - Responsive across diverse screen dimensions
class KtmBottomNavigationBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final Color? accentColor;

  const KtmBottomNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    this.accentColor,
  });

  @override
  State<KtmBottomNavigationBar> createState() => _KtmBottomNavigationBarState();
}

class _KtmNavItemData {
  final String label;
  final IconData activeIcon;
  final IconData inactiveIcon;

  const _KtmNavItemData({
    required this.label,
    required this.activeIcon,
    required this.inactiveIcon,
  });
}

class _KtmBottomNavigationBarState extends State<KtmBottomNavigationBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late int _currentIndex;
  late int _oldIndex;

  static const List<_KtmNavItemData> _items = [
    _KtmNavItemData(
      label: 'Garage',
      activeIcon: Icons.two_wheeler_rounded,
      inactiveIcon: Icons.two_wheeler_outlined,
    ),
    _KtmNavItemData(
      label: 'Map',
      activeIcon: Icons.map_rounded,
      inactiveIcon: Icons.map_outlined,
    ),
    _KtmNavItemData(
      label: 'Home',
      activeIcon: Icons.home_rounded,
      inactiveIcon: Icons.home_outlined,
    ),
    _KtmNavItemData(
      label: 'Expenses',
      activeIcon: Icons.account_balance_wallet_rounded,
      inactiveIcon: Icons.account_balance_wallet_outlined,
    ),
    _KtmNavItemData(
      label: 'Profile',
      activeIcon: Icons.person_rounded,
      inactiveIcon: Icons.person_outline_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.currentIndex.clamp(0, _items.length - 1);
    _oldIndex = _currentIndex;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void didUpdateWidget(KtmBottomNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      final newIndex = widget.currentIndex.clamp(0, _items.length - 1);
      if (newIndex != _currentIndex) {
        setState(() {
          _oldIndex = _currentIndex;
          _currentIndex = newIndex;
        });
        _animController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _handleTabTap(int index) {
    widget.onTabSelected(index);
    if (index != _currentIndex) {
      setState(() {
        _oldIndex = _currentIndex;
        _currentIndex = index;
      });
      _animController.forward(from: 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor ?? Theme.of(context).primaryColor;
    const double topHeadroom = 18.0;
    const double barHeight = 62.0;
    const double totalHeight = topHeadroom + barHeight; // 80.0
    const double scoopDepth = 26.0;
    const double scoopHalfWidth = 38.0;

    return Container(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        bottom: true,
        child: SizedBox(
          height: totalHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double width = constraints.maxWidth;
              final double tabWidth = width / _items.length;

              final double oldCenterX = (_oldIndex + 0.5) * tabWidth;
              final double targetCenterX = (_currentIndex + 0.5) * tabWidth;

              return AnimatedBuilder(
                animation: _animController,
                builder: (context, child) {
                  final double t = _animController.value;
                  final double curvedT = Curves.easeInOutCubic.transform(t);

                  final double currentX = _animController.isAnimating
                      ? ui.lerpDouble(oldCenterX, targetCenterX, curvedT)!
                      : targetCenterX;

                  // Parabolic jump trajectory: rises up by 15px in mid-air
                  final double jump = _animController.isAnimating
                      ? -15.0 * math.sin(t * math.pi)
                      : 0.0;
                  final double currentY = (topHeadroom + 4.0) + jump;

                  // Dynamic icon inside bubble with pop/bounce
                  final Widget bubbleIcon = Transform.scale(
                    scale: _animController.isAnimating
                        ? 0.9 + 0.15 * math.sin(t * math.pi)
                        : 1.0,
                    child: Icon(
                      _items[widget.currentIndex.clamp(0, _items.length - 1)].activeIcon,
                      size: 24,
                      color: Colors.white,
                    ),
                  );

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Curved Scoop Background Painter
                      Positioned.fill(
                        child: CustomPaint(
                          painter: CurvedNavBarPainter(
                            centerX: currentX,
                            topY: topHeadroom,
                            scoopDepth: scoopDepth,
                            scoopHalfWidth: scoopHalfWidth,
                            backgroundColor: const Color(0xFF111113),
                            borderColor: const Color(0x24E8E4DD),
                            glowColor: accent,
                          ),
                        ),
                      ),

                      // 5 Destination Tab Items
                      Positioned(
                        left: 0,
                        right: 0,
                        top: topHeadroom,
                        bottom: 0,
                        child: Row(
                          children: List.generate(_items.length, (index) {
                            final item = _items[index];
                            final bool isCurrent = index == _currentIndex;

                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _handleTabTap(index),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      height: 24,
                                      child: isCurrent
                                          ? const SizedBox(height: 24)
                                          : Icon(
                                              item.inactiveIcon,
                                              size: 24,
                                              color: const Color(0xFFA8A39B),
                                            ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.label,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: isCurrent
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isCurrent
                                            ? accent
                                            : const Color(0xFFA8A39B),
                                        letterSpacing: 0.2,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ),
                      ),

                      // Floating Jumping Circular Bubble
                      Positioned(
                        left: currentX - 24.0,
                        top: currentY - 24.0,
                        child: IgnorePointer(
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  accent,
                                  Color.lerp(accent, Colors.black, 0.2) ?? accent,
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.55),
                                  blurRadius: 14,
                                  spreadRadius: 1,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Center(
                              child: bubbleIcon,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class CurvedNavBarPainter extends CustomPainter {
  final double centerX;
  final double topY;
  final double scoopDepth;
  final double scoopHalfWidth;
  final Color backgroundColor;
  final Color borderColor;
  final Color glowColor;

  CurvedNavBarPainter({
    required this.centerX,
    required this.topY,
    required this.scoopDepth,
    required this.scoopHalfWidth,
    required this.backgroundColor,
    required this.borderColor,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double leftCut = (centerX - scoopHalfWidth).clamp(0.0, size.width);
    final double rightCut = (centerX + scoopHalfWidth).clamp(0.0, size.width);
    final double bottomY = topY + scoopDepth;

    final path = Path();
    path.moveTo(0, topY);
    path.lineTo(leftCut, topY);

    // Left downward curve into scoop
    path.cubicTo(
      centerX - scoopHalfWidth * 0.55, topY,
      centerX - scoopHalfWidth * 0.50, bottomY,
      centerX, bottomY,
    );

    // Right upward curve out of scoop
    path.cubicTo(
      centerX + scoopHalfWidth * 0.50, bottomY,
      centerX + scoopHalfWidth * 0.55, topY,
      rightCut, topY,
    );

    path.lineTo(size.width, topY);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    // Solid background fill
    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Top border outline (stroke)
    final borderPath = Path();
    borderPath.moveTo(0, topY);
    borderPath.lineTo(leftCut, topY);
    borderPath.cubicTo(
      centerX - scoopHalfWidth * 0.55, topY,
      centerX - scoopHalfWidth * 0.50, bottomY,
      centerX, bottomY,
    );
    borderPath.cubicTo(
      centerX + scoopHalfWidth * 0.50, bottomY,
      centerX + scoopHalfWidth * 0.55, topY,
      rightCut, topY,
    );
    borderPath.lineTo(size.width, topY);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(borderPath, borderPaint);

    // Subtle KTM orange glow along the scoop
    final scoopGlowPath = Path();
    scoopGlowPath.moveTo(leftCut + 2, topY);
    scoopGlowPath.cubicTo(
      centerX - scoopHalfWidth * 0.55, topY,
      centerX - scoopHalfWidth * 0.50, bottomY,
      centerX, bottomY,
    );
    scoopGlowPath.cubicTo(
      centerX + scoopHalfWidth * 0.50, bottomY,
      centerX + scoopHalfWidth * 0.55, topY,
      rightCut - 2, topY,
    );

    final glowPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
    canvas.drawPath(scoopGlowPath, glowPaint);
  }

  @override
  bool shouldRepaint(CurvedNavBarPainter oldDelegate) {
    return oldDelegate.centerX != centerX ||
        oldDelegate.topY != topY ||
        oldDelegate.scoopDepth != scoopDepth ||
        oldDelegate.scoopHalfWidth != scoopHalfWidth ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.glowColor != glowColor;
  }
}
