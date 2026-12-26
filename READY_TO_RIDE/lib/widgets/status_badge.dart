import 'package:flutter/material.dart';
import '../theme/ktm_theme.dart';

enum BadgeStatus {
  connected,
  connecting,
  waiting,
  authenticated,
  disconnected,
  warning,
}

class StatusBadge extends StatelessWidget {
  final BadgeStatus status;
  final String? label;
  final double fontSize;

  const StatusBadge({
    super.key,
    required this.status,
    this.label,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final Color color;
    final Color bg;
    final String defaultLabel;

    switch (status) {
      case BadgeStatus.authenticated:
        color = KtmTheme.success;
        bg = KtmTheme.successSubtle;
        defaultLabel = 'TFT Authenticated';
        break;
      case BadgeStatus.connected:
        color = KtmTheme.success;
        bg = KtmTheme.successSubtle;
        defaultLabel = 'Connected';
        break;
      case BadgeStatus.connecting:
        color = const Color(0xFF4FC3F7);
        bg = const Color(0x264FC3F7);
        defaultLabel = 'Connecting...';
        break;
      case BadgeStatus.waiting:
        color = KtmTheme.orange;
        bg = KtmTheme.orangeSubtle;
        defaultLabel = 'Action Required';
        break;
      case BadgeStatus.warning:
        color = KtmTheme.warning;
        bg = KtmTheme.warningSubtle;
        defaultLabel = 'Notice';
        break;
      case BadgeStatus.disconnected:
        color = Colors.white54;
        bg = const Color(0x1AFFFFFF);
        defaultLabel = 'Disconnected';
        break;
    }

    final text = label ?? defaultLabel;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
