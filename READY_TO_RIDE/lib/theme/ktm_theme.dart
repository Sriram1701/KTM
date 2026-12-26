import 'package:flutter/material.dart';
import '../widgets/ktm_angular_shape_border.dart';

class KtmTheme {
  // Brand Oranges & Defaults
  static const Color brandOrange = Color(0xFFFF6600);
  static const Color orangeDefault = Color(0xFFF47721);
  static Color orange = const Color(0xFFFF6600);
  static Color get orangeBright => orange;
  static Color get orangeNeon => orange;
  static Color get orangeGlow => orange.withValues(alpha: 0.4);
  static Color get orangeSubtle => orange.withValues(alpha: 0.15);
  static Color get orangeDeep => orange;

  // 8 Curated Racing Accent Presets
  static const Map<String, Color> presets = {
    'KTM Orange': Color(0xFFFF6600),
    'Racing Red': Color(0xFFFF1E27),
    'Forest Green': Color(0xFF00C853),
    'Electric Blue': Color(0xFF00A2FF),
    'Royal Purple': Color(0xFF9D00FF),
    'Neon Yellow': Color(0xFFFFE600),
    'Cyan': Color(0xFF00F0FF),
    'Rose Pink': Color(0xFFFF2E93),
  };

  /// Returns the human-readable theme preset name for a given Color
  static String getThemeNameForColor(Color color) {
    for (final entry in presets.entries) {
      if (entry.value.toARGB32() == color.toARGB32()) {
        return entry.key;
      }
    }
    return 'Custom Theme';
  }

  // Hex conversion utilities
  static String colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
  }

  static Color hexToColor(String hex) {
    try {
      String clean = hex.replaceAll('#', '').trim();
      if (clean.length == 6) {
        clean = 'FF$clean';
      }
      return Color(int.parse(clean, radix: 16));
    } catch (_) {
      return brandOrange;
    }
  }

  // Showroom Reference Palette (KTM Bikeville inspired)
  static const Color ink = Color(0xFF0B0B0C);
  static const Color coal = Color(0xFF151517);
  static const Color steel = Color(0xFF8F9297);
  static const Color obsidian = Color(0xFF141416);
  static const Color bone = Color(0xFFE8E4DD);
  static const Color warmWhite = Color(0xFFF7F5F2);
  static const Color deepOrange = Color(0xFFD94E00);
  static const Color carbonLine = Color(0x26E8E4DD);

  // Bikeville Signature Ease-Out Motion Curve
  static const Curve bikevilleEase = Cubic(0.16, 1.0, 0.3, 1.0);

  // Backgrounds & Surfaces (Always preserved dark OLED showroom)
  static const Color background = Color(0xFF0B0B0C);
  static const Color backgroundSecondary = Color(0xFF101012);
  static const Color card = Color(0xFF141416);
  static const Color cardElevated = Color(0xFF1B1B1E);
  static const Color cardSurface = Color(0xFF121214);

  // Borders & Accents
  static const Color border = Color(0x1FE8E4DD);
  static const Color borderSubtle = Color(0x14E8E4DD);
  static Color get borderOrange => orange.withValues(alpha: 0.42);
  static Color get borderOrangeActive => orange;

  // Typography Colors (Warm White & Muted Stone)
  static const Color textPrimary = Color(0xFFF7F5F2);
  static const Color textSecondary = Color(0xFFA8A39B);
  static const Color textMuted = Color(0xFF6B6760);

  // Functional Status
  static const Color success = Color(0xFF00E676);
  static const Color successSubtle = Color(0x2600E676);
  static const Color warning = Color(0xFFFFB300);
  static const Color warningSubtle = Color(0x26FFB300);
  static const Color danger = Color(0xFFFF3B30);
  static const Color dangerSubtle = Color(0x26FF3B30);

  // Shadow Styles
  static List<BoxShadow> get orangeButtonShadow => [
    BoxShadow(
      color: orange.withValues(alpha: 0.4),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> accentButtonShadow(Color accent) => [
    BoxShadow(
      color: accent.withValues(alpha: 0.4),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get cardGlowShadow => const [
    BoxShadow(
      color: Color(0x14000000),
      blurRadius: 12,
      offset: Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get activeCardShadow => [
    BoxShadow(
      color: orange.withValues(alpha: 0.2),
      blurRadius: 14,
      spreadRadius: 1,
    ),
  ];

  static List<BoxShadow> activeAccentShadow(Color accent) => [
    BoxShadow(
      color: accent.withValues(alpha: 0.25),
      blurRadius: 14,
      spreadRadius: 1,
    ),
  ];

  static ThemeData get darkTheme => getThemeWithAccent(orange);

  static ThemeData getThemeWithAccent(Color accent, {ThemeMode mode = ThemeMode.dark}) {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: accent,
      colorScheme: ColorScheme.dark(
        primary: accent,
        secondary: accent,
        surface: card,
        error: danger,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: const KtmAngularShapeBorder(
          cutLength: 14,
          side: BorderSide(color: border, width: 1),
          topRightCut: true,
          bottomLeftCut: true,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        shape: KtmAngularShapeBorder(
          cutLength: 16,
          side: BorderSide(color: accent.withValues(alpha: 0.5), width: 1.2),
          topRightCut: true,
          bottomLeftCut: true,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          elevation: 4,
          shadowColor: accent.withValues(alpha: 0.4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: const KtmAngularShapeBorder(
            cutLength: 12,
            topRightCut: true,
            bottomLeftCut: true,
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            letterSpacing: 1.0,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: accent, width: 1.4),
          shape: const KtmAngularShapeBorder(
            cutLength: 12,
            topRightCut: true,
            bottomLeftCut: true,
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            letterSpacing: 1.0,
            fontSize: 13,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return accent;
          }
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return accent.withValues(alpha: 0.35);
          }
          return Colors.white12;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.2),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: accent.withValues(alpha: 0.2),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: textSecondary,
        indicatorColor: accent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: card,
        contentTextStyle: const TextStyle(
          color: textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: accent.withValues(alpha: 0.5), width: 1.2),
        ),
        elevation: 8,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}
