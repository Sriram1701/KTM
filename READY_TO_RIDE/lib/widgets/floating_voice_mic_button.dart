import 'package:flutter/material.dart';
import 'voice_assistant_bottom_sheet.dart';

/// Minimal Floating Circular Microphone Button for KTM Home Dashboard
/// Positioned at bottom-right above the fluid bottom navigation bar.
class FloatingVoiceMicButton extends StatefulWidget {
  final VoidCallback? onTap;

  const FloatingVoiceMicButton({super.key, this.onTap});

  @override
  State<FloatingVoiceMicButton> createState() => _FloatingVoiceMicButtonState();
}

class _FloatingVoiceMicButtonState extends State<FloatingVoiceMicButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 8.0, end: 18.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }

    if (mounted) {
      VoiceAssistantBottomSheet.show(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final scale = _isPressed ? 0.90 : _scaleAnimation.value;
        final glowRadius = _glowAnimation.value;

        return Transform.scale(
          scale: scale,
          child: GestureDetector(
            onTapDown: (_) => setState(() => _isPressed = true),
            onTapUp: (_) {
              setState(() => _isPressed = false);
              _handleTap();
            },
            onTapCancel: () => setState(() => _isPressed = false),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent,
                    Color.lerp(accent, Colors.black, 0.35) ?? accent,
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.25),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.7),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: accent.withValues(alpha: 0.45),
                    blurRadius: glowRadius,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.mic_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
