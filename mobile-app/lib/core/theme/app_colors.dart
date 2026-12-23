import 'package:flutter/material.dart';

double _lerpDouble(double a, double b, double t) => a + (b - a) * t;

/// Supported visual design presets matching `theme-preview.html`.
enum AppThemePreset {
  origin('origin', 'Origin Atomic'),
  studio('studio', 'Studio Deck'),
  quiet('quiet', 'Quiet Utility'),
  sentinel('sentinel', 'Stealth Sentinel');

  final String id;
  final String displayName;
  const AppThemePreset(this.id, this.displayName);

  static AppThemePreset fromId(String? value) {
    final normalized = (value ?? '').toLowerCase().trim();
    for (final preset in values) {
      if (preset.id == normalized) return preset;
    }
    // Default to Studio Deck for synchronized Mobile + Desktop aesthetic
    return AppThemePreset.studio;
  }
}

/// Semantic color, surface, typography, and geometry tokens for PC Controller.
/// Defaults to **Origin Atomic** (Dark-first) with WCAG AA (>= 4.5:1) contrast
/// verified across Dark and Light modes.
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;
  final AppThemePreset preset;

  // Surfaces
  final Color canvas;
  final Color canvasChrome;
  final Color surface;
  final Color surfaceRecessed;
  final Color surfaceElevated;
  final Color surfaceHover;
  final Color surfaceSubtle;
  final Color overlay;
  final Color border;
  final Color borderStrong;
  final Color shadow;

  // Typography
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // Semantic Accents (WCAG AA >= 4.5:1 verified)
  final Color accent;
  final Color accentHover;
  final Color onAccent;
  final Color onAccentMuted;
  final Color accentSoft;
  final Color accentBorder;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSolid;
  final Color dangerSoft;
  final Color indigo;
  final Color teal;
  final Color purple;

  // Geometry (Squircle / Hardware radii)
  final double radiusFrame;
  final double radiusCard;
  final double radiusControl;
  final double radiusBadge;

  const AppPalette({
    required this.brightness,
    this.preset = AppThemePreset.origin,
    required this.canvas,
    required this.canvasChrome,
    required this.surface,
    required this.surfaceRecessed,
    required this.surfaceElevated,
    required this.surfaceHover,
    required this.surfaceSubtle,
    required this.overlay,
    required this.border,
    required this.borderStrong,
    required this.shadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentHover,
    required this.onAccent,
    required this.onAccentMuted,
    required this.accentSoft,
    required this.accentBorder,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSolid,
    required this.dangerSoft,
    required this.indigo,
    required this.teal,
    required this.purple,
    required this.radiusFrame,
    required this.radiusCard,
    required this.radiusControl,
    required this.radiusBadge,
  });

  bool get isDark => brightness == Brightness.dark;

  /// Resolves the palette for a given [preset] and [brightness].
  static AppPalette resolve(AppThemePreset preset, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    switch (preset) {
      case AppThemePreset.origin:
        return dark ? originDark : originLight;
      case AppThemePreset.studio:
        return dark ? studioDark : studioLight;
      case AppThemePreset.quiet:
        return dark ? quietDark : quietLight;
      case AppThemePreset.sentinel:
        return dark ? sentinelDark : sentinelLight;
    }
  }

  /// Default Dark & Light palettes point to **Origin Atomic**.
  static const AppPalette dark = originDark;
  static const AppPalette light = originLight;

  // ---------------------------------------------------------------------------
  // 1. ORIGIN ATOMIC (Default — vivo OriginOS Klotski Grid)
  // ---------------------------------------------------------------------------
  static const AppPalette originDark = AppPalette(
    brightness: Brightness.dark,
    preset: AppThemePreset.origin,
    canvas: Color(0xFF0D0F14),
    canvasChrome: Color(0xFF12151C),
    surface: Color(0xFF171A22),
    surfaceRecessed: Color(0xFF101218),
    surfaceElevated: Color(0xFF212530),
    surfaceHover: Color(0xFF292E3C),
    surfaceSubtle: Color(0xFF252A36),
    overlay: Color(0xF2171A22),
    border: Color(0xFF2B303E),
    borderStrong: Color(0xFF3E4558),
    shadow: Color(0x5C000000),
    textPrimary: Color(0xFFF5F7FA),
    textSecondary: Color(0xFFB2B9C8),
    textMuted: Color(0xFF8E97AB),
    accent: Color(0xFF5C92FF),
    accentHover: Color(0xFF7AA7FF),
    onAccent: Color(0xFF05122B),
    onAccentMuted: Color(0xFF0C2452),
    accentSoft: Color(0x295C92FF),
    accentBorder: Color(0x615C92FF),
    success: Color(0xFF34D399),
    successSoft: Color(0x2934D399),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x29FBBF24),
    danger: Color(0xFFFCA5A5),
    dangerSolid: Color(0xFFE11D48),
    dangerSoft: Color(0x2EF43F5E),
    indigo: Color(0xFF818CF8),
    teal: Color(0xFF38BDF8),
    purple: Color(0xFFA78BFA),
    radiusFrame: 22,
    radiusCard: 20,
    radiusControl: 15,
    radiusBadge: 999,
  );

  static const AppPalette originLight = AppPalette(
    brightness: Brightness.light,
    preset: AppThemePreset.origin,
    canvas: Color(0xFFF1F3F8),
    canvasChrome: Color(0xFFE8EBF3),
    surface: Color(0xFFFFFFFF),
    surfaceRecessed: Color(0xFFE5E9F2),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFF5F7FC),
    surfaceSubtle: Color(0xFFE8ECF5),
    overlay: Color(0xF5FFFFFF),
    border: Color(0xFFD5DBE8),
    borderStrong: Color(0xFFB6C0D4),
    shadow: Color(0x14111520),
    textPrimary: Color(0xFF111520),
    textSecondary: Color(0xFF414B61),
    textMuted: Color(0xFF56627B),
    accent: Color(0xFF2563EB),
    accentHover: Color(0xFF1D4ED8),
    onAccent: Color(0xFFFFFFFF),
    onAccentMuted: Color(0xFFDBEAFE),
    accentSoft: Color(0x1A2563EB),
    accentBorder: Color(0x472563EB),
    success: Color(0xFF047857),
    successSoft: Color(0x1C047857),
    warning: Color(0xFF9A3412),
    warningSoft: Color(0x1CB45309),
    danger: Color(0xFF9F1239),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0x1AB91C1C),
    indigo: Color(0xFF4F46E5),
    teal: Color(0xFF0369A1),
    purple: Color(0xFF7C3AED),
    radiusFrame: 22,
    radiusCard: 20,
    radiusControl: 15,
    radiusBadge: 999,
  );

  // ---------------------------------------------------------------------------
  // 2. STUDIO DECK (Tactile Hardware — Teenage Engineering / Braun)
  // ---------------------------------------------------------------------------
  static const AppPalette studioDark = AppPalette(
    brightness: Brightness.dark,
    preset: AppThemePreset.studio,
    canvas: Color(0xFF121316),
    canvasChrome: Color(0xFF16181C),
    surface: Color(0xFF1B1D22),
    surfaceRecessed: Color(0xFF0E0F12),
    surfaceElevated: Color(0xFF24272E),
    surfaceHover: Color(0xFF2C3039),
    surfaceSubtle: Color(0xFF262A32),
    overlay: Color(0xF21B1D22),
    border: Color(0xFF2E323C),
    borderStrong: Color(0xFF454B59),
    shadow: Color(0x6B000000),
    textPrimary: Color(0xFFF4F3EF),
    textSecondary: Color(0xFFB5BAC6),
    textMuted: Color(0xFF9299A8),
    accent: Color(0xFFFF5E2B),
    accentHover: Color(0xFFFF7447),
    onAccent: Color(0xFF160803),
    onAccentMuted: Color(0xFF2B1006),
    accentSoft: Color(0x26FF5E2B),
    accentBorder: Color(0x61FF5E2B),
    success: Color(0xFF22C55E),
    successSoft: Color(0x2622C55E),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x26FBBF24),
    danger: Color(0xFFFCA5A5),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0x2EEF4444),
    indigo: Color(0xFF818CF8),
    teal: Color(0xFF38BDF8),
    purple: Color(0xFFA78BFA),
    radiusFrame: 14,
    radiusCard: 11,
    radiusControl: 9,
    radiusBadge: 6,
  );

  static const AppPalette studioLight = AppPalette(
    brightness: Brightness.light,
    preset: AppThemePreset.studio,
    canvas: Color(0xFFEFECE6),
    canvasChrome: Color(0xFFE5E1D8),
    surface: Color(0xFFFAF9F5),
    surfaceRecessed: Color(0xFFE2DFD6),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFF2EFE9),
    surfaceSubtle: Color(0xFFE7E3DA),
    overlay: Color(0xF5FAF9F5),
    border: Color(0xFFCFCBC0),
    borderStrong: Color(0xFFB0AB9E),
    shadow: Color(0x1417181C),
    textPrimary: Color(0xFF15161A),
    textSecondary: Color(0xFF434750),
    textMuted: Color(0xFF585D68),
    accent: Color(0xFFC9380C),
    accentHover: Color(0xFFB02F08),
    onAccent: Color(0xFFFFFFFF),
    onAccentMuted: Color(0xFFFFE7DF),
    accentSoft: Color(0x1AC9380C),
    accentBorder: Color(0x52C9380C),
    success: Color(0xFF15803D),
    successSoft: Color(0x1F15803D),
    warning: Color(0xFF9A3412),
    warningSoft: Color(0x1FB45309),
    danger: Color(0xFF991B1B),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0x1CB91C1C),
    indigo: Color(0xFF4F46E5),
    teal: Color(0xFF0369A1),
    purple: Color(0xFF7C3AED),
    radiusFrame: 14,
    radiusCard: 11,
    radiusControl: 9,
    radiusBadge: 6,
  );

  // ---------------------------------------------------------------------------
  // 3. QUIET UTILITY (Fluent-Swiss / Windows 11 Harmony)
  // ---------------------------------------------------------------------------
  static const AppPalette quietDark = AppPalette(
    brightness: Brightness.dark,
    preset: AppThemePreset.quiet,
    canvas: Color(0xFF0E1117),
    canvasChrome: Color(0xFF12161F),
    surface: Color(0xFF161B24),
    surfaceRecessed: Color(0xFF0B0E13),
    surfaceElevated: Color(0xFF1E2532),
    surfaceHover: Color(0xFF252E3E),
    surfaceSubtle: Color(0xFF212938),
    overlay: Color(0xF2161B24),
    border: Color(0xFF273142),
    borderStrong: Color(0xFF39475E),
    shadow: Color(0x4D000000),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFB0BFD1),
    textMuted: Color(0xFF8E9FB5),
    accent: Color(0xFF38BDF8),
    accentHover: Color(0xFF7DD3FC),
    onAccent: Color(0xFF06131C),
    onAccentMuted: Color(0xFF0B2536),
    accentSoft: Color(0x2438BDF8),
    accentBorder: Color(0x5938BDF8),
    success: Color(0xFF34D399),
    successSoft: Color(0x2434D399),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x24FBBF24),
    danger: Color(0xFFFCA5A5),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0x29F87171),
    indigo: Color(0xFF818CF8),
    teal: Color(0xFF38BDF8),
    purple: Color(0xFFA78BFA),
    radiusFrame: 16,
    radiusCard: 14,
    radiusControl: 11,
    radiusBadge: 999,
  );

  static const AppPalette quietLight = AppPalette(
    brightness: Brightness.light,
    preset: AppThemePreset.quiet,
    canvas: Color(0xFFF5F7FB),
    canvasChrome: Color(0xFFECF0F7),
    surface: Color(0xFFFFFFFF),
    surfaceRecessed: Color(0xFFE8EEF6),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFF1F5FA),
    surfaceSubtle: Color(0xFFEBF0F7),
    overlay: Color(0xF5FFFFFF),
    border: Color(0xFFD5DFEC),
    borderStrong: Color(0xFFB4C3D8),
    shadow: Color(0x120F172A),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF3B495E),
    textMuted: Color(0xFF526178),
    accent: Color(0xFF0369A1),
    accentHover: Color(0xFF075985),
    onAccent: Color(0xFFFFFFFF),
    onAccentMuted: Color(0xFFE0F2FE),
    accentSoft: Color(0x1A0369A1),
    accentBorder: Color(0x4D0369A1),
    success: Color(0xFF047857),
    successSoft: Color(0x1C047857),
    warning: Color(0xFF9A3412),
    warningSoft: Color(0x1CB45309),
    danger: Color(0xFF991B1B),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0x1AB91C1C),
    indigo: Color(0xFF4F46E5),
    teal: Color(0xFF0369A1),
    purple: Color(0xFF7C3AED),
    radiusFrame: 16,
    radiusCard: 14,
    radiusControl: 11,
    radiusBadge: 999,
  );

  // ---------------------------------------------------------------------------
  // 4. STEALTH SENTINEL (OLED Night-Ops & Zero-Cloud Security)
  // ---------------------------------------------------------------------------
  static const AppPalette sentinelDark = AppPalette(
    brightness: Brightness.dark,
    preset: AppThemePreset.sentinel,
    canvas: Color(0xFF050807),
    canvasChrome: Color(0xFF080D0B),
    surface: Color(0xFF0C1210),
    surfaceRecessed: Color(0xFF030504),
    surfaceElevated: Color(0xFF121C18),
    surfaceHover: Color(0xFF172520),
    surfaceSubtle: Color(0xFF14201C),
    overlay: Color(0xF20C1210),
    border: Color(0xFF1C2D27),
    borderStrong: Color(0xFF2B453C),
    shadow: Color(0x66000000),
    textPrimary: Color(0xFFECFDF5),
    textSecondary: Color(0xFFA2C4B8),
    textMuted: Color(0xFF7CA396),
    accent: Color(0xFF10B981),
    accentHover: Color(0xFF34D399),
    onAccent: Color(0xFF02160F),
    onAccentMuted: Color(0xFF052E1F),
    accentSoft: Color(0x2610B981),
    accentBorder: Color(0x6110B981),
    success: Color(0xFF10B981),
    successSoft: Color(0x2610B981),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x26FBBF24),
    danger: Color(0xFFFCA5A5),
    dangerSolid: Color(0xFFE11D48),
    dangerSoft: Color(0x2EF43F5E),
    indigo: Color(0xFF818CF8),
    teal: Color(0xFF2DD4BF),
    purple: Color(0xFFA78BFA),
    radiusFrame: 10,
    radiusCard: 8,
    radiusControl: 7,
    radiusBadge: 5,
  );

  static const AppPalette sentinelLight = AppPalette(
    brightness: Brightness.light,
    preset: AppThemePreset.sentinel,
    canvas: Color(0xFFEDF3F1),
    canvasChrome: Color(0xFFE2ECE9),
    surface: Color(0xFFF9FCFB),
    surfaceRecessed: Color(0xFFDFEAE6),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFEEF5F3),
    surfaceSubtle: Color(0xFFE4EEEB),
    overlay: Color(0xF5F9FCFB),
    border: Color(0xFFC2D4CE),
    borderStrong: Color(0xFF9CB5AE),
    shadow: Color(0x120B1D19),
    textPrimary: Color(0xFF0B1D19),
    textSecondary: Color(0xFF304943),
    textMuted: Color(0xFF49645D),
    accent: Color(0xFF047857),
    accentHover: Color(0xFF065F46),
    onAccent: Color(0xFFFFFFFF),
    onAccentMuted: Color(0xFFD1FAE5),
    accentSoft: Color(0x1C047857),
    accentBorder: Color(0x4D047857),
    success: Color(0xFF047857),
    successSoft: Color(0x1C047857),
    warning: Color(0xFF9A3412),
    warningSoft: Color(0x1CB45309),
    danger: Color(0xFF9F1239),
    dangerSolid: Color(0xFFE11D48),
    dangerSoft: Color(0x1CBE123C),
    indigo: Color(0xFF4F46E5),
    teal: Color(0xFF0F766E),
    purple: Color(0xFF7C3AED),
    radiusFrame: 10,
    radiusCard: 8,
    radiusControl: 7,
    radiusBadge: 5,
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    AppThemePreset? preset,
    Color? canvas,
    Color? canvasChrome,
    Color? surface,
    Color? surfaceRecessed,
    Color? surfaceElevated,
    Color? surfaceHover,
    Color? surfaceSubtle,
    Color? overlay,
    Color? border,
    Color? borderStrong,
    Color? shadow,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentHover,
    Color? onAccent,
    Color? onAccentMuted,
    Color? accentSoft,
    Color? accentBorder,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSolid,
    Color? dangerSoft,
    Color? indigo,
    Color? teal,
    Color? purple,
    double? radiusFrame,
    double? radiusCard,
    double? radiusControl,
    double? radiusBadge,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      preset: preset ?? this.preset,
      canvas: canvas ?? this.canvas,
      canvasChrome: canvasChrome ?? this.canvasChrome,
      surface: surface ?? this.surface,
      surfaceRecessed: surfaceRecessed ?? this.surfaceRecessed,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceHover: surfaceHover ?? this.surfaceHover,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      overlay: overlay ?? this.overlay,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      shadow: shadow ?? this.shadow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      onAccent: onAccent ?? this.onAccent,
      onAccentMuted: onAccentMuted ?? this.onAccentMuted,
      accentSoft: accentSoft ?? this.accentSoft,
      accentBorder: accentBorder ?? this.accentBorder,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSolid: dangerSolid ?? this.dangerSolid,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      indigo: indigo ?? this.indigo,
      teal: teal ?? this.teal,
      purple: purple ?? this.purple,
      radiusFrame: radiusFrame ?? this.radiusFrame,
      radiusCard: radiusCard ?? this.radiusCard,
      radiusControl: radiusControl ?? this.radiusControl,
      radiusBadge: radiusBadge ?? this.radiusBadge,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      preset: t < 0.5 ? preset : other.preset,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasChrome: Color.lerp(canvasChrome, other.canvasChrome, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRecessed: Color.lerp(surfaceRecessed, other.surfaceRecessed, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceHover: Color.lerp(surfaceHover, other.surfaceHover, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      onAccentMuted: Color.lerp(onAccentMuted, other.onAccentMuted, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentBorder: Color.lerp(accentBorder, other.accentBorder, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSolid: Color.lerp(dangerSolid, other.dangerSolid, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      indigo: Color.lerp(indigo, other.indigo, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      radiusFrame: _lerpDouble(radiusFrame, other.radiusFrame, t),
      radiusCard: _lerpDouble(radiusCard, other.radiusCard, t),
      radiusControl: _lerpDouble(radiusControl, other.radiusControl, t),
      radiusBadge: _lerpDouble(radiusBadge, other.radiusBadge, t),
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
/// Prefer `context.palette` in widgets so Light, Dark, and Theme Presets update dynamically.
class AppColors {
  static const Color iosBackground = Color(0xFF0D0F14);
  static const Color iosCard = Color(0xFF171A22);
  static const Color iosElevated = Color(0xFF212530);
  static const Color iosQuaternary = Color(0xFF292E3C);
  static const Color iosGlass = Color(0xF2171A22);
  static const Color iosGlassElevated = Color(0xF2212530);
  static const Color iosGlassBorder = Color(0xFF2B303E);
  static const Color iosSeparator = Color(0xFF2B303E);

  static const Color iosLabelPrimary = Color(0xFFF5F7FA);
  static const Color iosLabelSecondary = Color(0xFFB2B9C8);
  static const Color iosLabelTertiary = Color(0xFF8E97AB);
  static const Color iosLabelQuaternary = Color(0xFF56627B);

  static const Color iosBlue = Color(0xFF5C92FF);
  static const Color iosGreen = Color(0xFF34D399);
  static const Color iosOrange = Color(0xFFFBBF24);
  static const Color iosRed = Color(0xFFE11D48);
  static const Color iosIndigo = Color(0xFF818CF8);
  static const Color iosTeal = Color(0xFF38BDF8);
  static const Color iosPurple = Color(0xFFA78BFA);
  static const Color iosPink = Color(0xFFEC4899);
  static const Color iosYellow = Color(0xFFFBBF24);
  static const Color iosGray = Color(0xFF8E97AB);

  // Legacy aliases
  static const Color zinc950 = iosBackground;
  static const Color zinc900 = iosCard;
  static const Color zinc850 = Color(0xFF12151C);
  static const Color zinc800 = iosSeparator;
  static const Color zinc750 = iosElevated;
  static const Color zinc700 = Color(0xFF3E4558);
  static const Color zinc600 = Color(0xFF56627B);
  static const Color zinc500 = iosGray;
  static const Color zinc400 = iosLabelSecondary;
  static const Color zinc300 = Color(0xFFD5DBE8);
  static const Color zinc200 = Color(0xFFE5E9F2);
  static const Color zinc100 = Color(0xFFF1F3F8);
  static const Color zinc50 = iosLabelPrimary;
  static const Color darkSlot = Color(0xFF101218);

  static const Color neonCyan = iosTeal;
  static const Color neonCyanGlow = iosTeal;
  static const Color neonCyanDark = iosBlue;
  static const Color neonBlue = iosBlue;
  static const Color neonEmerald = iosGreen;
  static const Color neonEmeraldGlow = iosGreen;
  static const Color neonEmeraldDark = Color(0xFF047857);
  static const Color neonCrimson = iosRed;
  static const Color neonCrimsonDark = Color(0xFF4C0519);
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
