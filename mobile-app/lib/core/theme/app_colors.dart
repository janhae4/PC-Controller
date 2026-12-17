import 'package:flutter/material.dart';

/// Semantic color tokens for Light ("Porcelain Daylight") and Dark ("Obsidian Slate")
/// themes — neutral cross-platform aesthetic built for Android & iOS alike.
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;

  // Surfaces
  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color overlay;
  final Color border;
  final Color borderStrong;
  final Color shadow;

  // Typography
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // Semantic Accents (tuned per brightness for WCAG AA >= 4.5:1 contrast)
  final Color accent;
  final Color onAccent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color indigo;
  final Color teal;
  final Color purple;

  const AppPalette({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.overlay,
    required this.border,
    required this.borderStrong,
    required this.shadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.indigo,
    required this.teal,
    required this.purple,
  });

  bool get isDark => brightness == Brightness.dark;

  /// Clean Porcelain Light Theme ("Theme Trắng")
  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    canvas: Color(0xFFF5F6F8),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEEF1F5),
    surfaceSubtle: Color(0xFFE6EAF0),
    overlay: Color(0xF5FFFFFF),
    border: Color(0xFFE4E7EE),
    borderStrong: Color(0xFFD0D5DF),
    shadow: Color(0x120F172A),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF525B6B),
    textMuted: Color(0xFF838C9E),
    accent: Color(0xFF2563EB),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    indigo: Color(0xFF4F46E5),
    teal: Color(0xFF0891B2),
    purple: Color(0xFF7C3AED),
  );

  /// Refined Obsidian Dark Theme
  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0B0C0F),
    surface: Color(0xFF15171C),
    surfaceElevated: Color(0xFF1F222A),
    surfaceSubtle: Color(0xFF262A34),
    overlay: Color(0xF015171C),
    border: Color(0xFF262A34),
    borderStrong: Color(0xFF353B48),
    shadow: Color(0x40000000),
    textPrimary: Color(0xFFF4F5F7),
    textSecondary: Color(0xFF9CA3B0),
    textMuted: Color(0xFF6B7280),
    accent: Color(0xFF3B82F6),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    indigo: Color(0xFF818CF8),
    teal: Color(0xFF38BDF8),
    purple: Color(0xFFA78BFA),
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? overlay,
    Color? border,
    Color? borderStrong,
    Color? shadow,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? onAccent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? indigo,
    Color? teal,
    Color? purple,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      overlay: overlay ?? this.overlay,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      shadow: shadow ?? this.shadow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      indigo: indigo ?? this.indigo,
      teal: teal ?? this.teal,
      purple: purple ?? this.purple,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      indigo: Color.lerp(indigo, other.indigo, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ??
      (Theme.of(this).brightness == Brightness.light
          ? AppPalette.light
          : AppPalette.dark);
}

/// Static color constants preserved for legacy references & non-BuildContext enums.
/// Prefer `context.palette` in widgets so Light and Dark themes update dynamically.
class AppColors {
  static const Color iosBackground = Color(0xFF0B0C0F);
  static const Color iosCard = Color(0xFF15171C);
  static const Color iosElevated = Color(0xFF1F222A);
  static const Color iosQuaternary = Color(0xFF2B303B);
  static const Color iosGlass = Color(0xF015171C);
  static const Color iosGlassElevated = Color(0xF01F222A);
  static const Color iosGlassBorder = Color(0xFF262A34);
  static const Color iosSeparator = Color(0xFF262A34);

  static const Color iosLabelPrimary = Color(0xFFF4F5F7);
  static const Color iosLabelSecondary = Color(0xFF9CA3B0);
  static const Color iosLabelTertiary = Color(0xFF6B7280);
  static const Color iosLabelQuaternary = Color(0xFF4B5563);

  static const Color iosBlue = Color(0xFF3B82F6);
  static const Color iosGreen = Color(0xFF22C55E);
  static const Color iosOrange = Color(0xFFF59E0B);
  static const Color iosRed = Color(0xFFEF4444);
  static const Color iosIndigo = Color(0xFF6366F1);
  static const Color iosTeal = Color(0xFF0EA5E9);
  static const Color iosPurple = Color(0xFF8B5CF6);
  static const Color iosPink = Color(0xFFEC4899);
  static const Color iosYellow = Color(0xFFEAB308);
  static const Color iosGray = Color(0xFF6B7280);

  // Legacy aliases
  static const Color zinc950 = iosBackground;
  static const Color zinc900 = iosCard;
  static const Color zinc850 = Color(0xFF111318);
  static const Color zinc800 = iosSeparator;
  static const Color zinc750 = iosElevated;
  static const Color zinc700 = Color(0xFF353B48);
  static const Color zinc600 = Color(0xFF4B5563);
  static const Color zinc500 = iosGray;
  static const Color zinc400 = iosLabelSecondary;
  static const Color zinc300 = Color(0xFFD1D5DB);
  static const Color zinc200 = Color(0xFFE5E7EB);
  static const Color zinc100 = Color(0xFFF3F4F6);
  static const Color zinc50 = iosLabelPrimary;
  static const Color darkSlot = Color(0xFF0E1015);

  static const Color neonCyan = iosTeal;
  static const Color neonCyanGlow = iosTeal;
  static const Color neonCyanDark = iosBlue;
  static const Color neonBlue = iosBlue;
  static const Color neonEmerald = iosGreen;
  static const Color neonEmeraldGlow = iosGreen;
  static const Color neonEmeraldDark = Color(0xFF14532D);
  static const Color neonCrimson = iosRed;
  static const Color neonCrimsonDark = Color(0xFF450A0A);
  static const Color neonAmber = iosOrange;
  static const Color neonPurple = iosIndigo;

  static const Color background = iosBackground;
  static const Color card = iosCard;
  static const Color cardHeader = iosElevated;
  static const Color border = iosSeparator;
  static const Color textPrimary = iosLabelPrimary;
  static const Color textSecondary = iosLabelSecondary;
  static const Color textMuted = iosGray;
  static const Color surfacePrimary = iosBackground;
  static const Color accent = iosBlue;
}
