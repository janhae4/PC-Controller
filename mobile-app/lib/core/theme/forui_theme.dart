import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Platform-adaptive scroll behavior (Android stretch glow, iOS bounce).
class AdaptiveScrollBehavior extends MaterialScrollBehavior {
  const AdaptiveScrollBehavior();
}

/// Legacy alias kept for compatibility.
typedef IosScrollBehavior = AdaptiveScrollBehavior;

/// Clean Cross-Platform Theme System (Light "Porcelain" & Dark "Obsidian").
/// Refined minimalist geometry, platform-native Material 3 affordances on Android,
/// crisp typography, and WCAG AA contrast across both themes.
class AppTheme {
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static ShapeBorder cardShape({
    double radius = 16,
    BorderSide side = BorderSide.none,
  }) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: side,
    );
  }

  /// Legacy helper alias mapped to clean 16px rounded card shape.
  static ShapeBorder squircleShape({
    double radius = 16,
    BorderSide side = BorderSide.none,
  }) =>
      cardShape(radius: radius, side: side);

  static ThemeData get lightTheme => _buildTheme(AppPalette.light);
  static ThemeData get darkTheme => _buildTheme(AppPalette.dark);

  static ThemeData _buildTheme(AppPalette p) {
    final isDark = p.isDark;
    final colorScheme = ColorScheme(
      brightness: p.brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.teal,
      onSecondary: Colors.white,
      error: p.danger,
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.textPrimary,
      surfaceContainerHighest: p.surfaceElevated,
      outline: p.border,
      outlineVariant: p.borderStrong,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: colorScheme,
      extensions: [p],
      scaffoldBackgroundColor: p.canvas,
      splashFactory: InkSparkle.splashFactory,
      highlightColor: p.accent.withValues(alpha: isDark ? 0.08 : 0.06),
      splashColor: p.accent.withValues(alpha: isDark ? 0.12 : 0.08),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.canvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: p.textPrimary),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 8,
        shadowColor: p.shadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border, width: 1),
        ),
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        contentTextStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 14,
          height: 1.45,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.surface,
        elevation: isDark ? 0 : 12,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? p.surfaceElevated : const Color(0xFF1F2937),
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: isDark
              ? BorderSide(color: p.border, width: 1)
              : BorderSide.none,
        ),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            letterSpacing: -0.15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.borderStrong, width: 1),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            letterSpacing: -0.15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? const Color(0xFF9CA3B0) : const Color(0xFF6B7280);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.accent;
          return p.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return p.borderStrong;
        }),
        trackOutlineWidth: const WidgetStatePropertyAll(1.2),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceElevated,
        hintStyle: TextStyle(color: p.textMuted, fontSize: 14.5),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 14),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accent,
        inactiveTrackColor: p.surfaceElevated,
        thumbColor: Colors.white,
        overlayColor: p.accent.withValues(alpha: 0.14),
        trackHeight: 6,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
      textTheme: TextTheme(
        displaySmall: TextStyle(
          color: p.textPrimary,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          height: 1.18,
        ),
        headlineMedium: TextStyle(
          color: p.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
        ),
        titleLarge: TextStyle(
          color: p.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.25,
        ),
        titleMedium: TextStyle(
          color: p.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        bodyLarge: TextStyle(
          color: p.textPrimary,
          fontSize: 15,
          letterSpacing: -0.1,
        ),
        bodyMedium: TextStyle(
          color: p.textSecondary,
          fontSize: 13.5,
        ),
        labelSmall: TextStyle(
          color: p.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Clean adaptive surface card (single elevation rule: crisp 1px border in dark,
/// soft borderless shadow or hairline in light — never nested ghost cards).
class AppSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool elevated;

  const AppSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = 16,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = color ?? p.surface;
    final border = borderColor ?? p.border;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 1),
        boxShadow: !p.isDark
            ? [
                BoxShadow(
                  color: p.shadow,
                  blurRadius: elevated ? 16 : 8,
                  offset: Offset(0, elevated ? 4 : 2),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
    );
  }
}

/// Backward-compatible wrapper so any remaining references automatically adapt to Light & Dark.
class IosSquircleCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool frosted;

  const IosSquircleCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = 16,
    this.frosted = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      padding: padding,
      color: color,
      borderColor: borderColor,
      radius: radius > 18 ? 16 : radius,
      elevated: frosted,
      child: child,
    );
  }
}

/// Clean 44x44+ Material-native icon button that adapts to Light & Dark themes.
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? fillColor;
  final double size;
  final double iconSize;

  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.iconColor,
    this.fillColor,
    this.size = 44,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final targetSize = size < 44 ? 44.0 : size;
    final fg = iconColor ?? p.textPrimary;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: fillColor ?? p.surface,
        shape: CircleBorder(
          side: BorderSide(color: p.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: targetSize,
            height: targetSize,
            child: Icon(
              icon,
              size: iconSize,
              color: onTap != null ? fg : p.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Backward-compatible alias for AppIconButton.
class IosGlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? fillColor;
  final double size;
  final double iconSize;

  const IosGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.iconColor,
    this.fillColor,
    this.size = 44,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: icon,
      tooltip: tooltip,
      onTap: onTap,
      iconColor: iconColor,
      fillColor: fillColor,
      size: size,
      iconSize: iconSize,
    );
  }
}

/// Subtle tinted icon container (modern cross-platform aesthetic, not solid Apple squares).
class AppIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final bool filled;

  const AppIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 34,
    this.iconSize = 18,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tintAlpha = p.isDark ? 0.16 : 0.11;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: tintAlpha),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: filled ? Colors.white : color,
        size: iconSize,
      ),
    );
  }
}

/// Backward-compatible alias for AppIconBadge.
class IosIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final bool tinted;

  const IosIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 34,
    this.iconSize = 18,
    this.tinted = true,
  });

  @override
  Widget build(BuildContext context) {
    return AppIconBadge(
      icon: icon,
      color: color,
      size: size,
      iconSize: iconSize,
      filled: !tinted,
    );
  }
}

/// Clean section label with breathing room above.
class AppSectionLabel extends StatelessWidget {
  final String title;
  final EdgeInsetsGeometry padding;

  const AppSectionLabel({
    super.key,
    required this.title,
    this.padding = const EdgeInsets.only(left: 4, bottom: 8),
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: padding,
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: p.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

/// Backward-compatible alias for AppSectionLabel.
typedef IosSectionHeader = AppSectionLabel;

/// Clean cross-platform modal bottom sheet container with drag handle & adaptive Light/Dark surface.
class AppSheetContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? maxHeightFraction;
  final Color? backgroundColor;

  const AppSheetContainer({
    super.key,
    required this.child,
    this.padding,
    this.maxHeightFraction,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final screenHeight = MediaQuery.of(context).size.height;

    Widget inner = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: p.borderStrong,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Flexible(
          child: Padding(
            padding: padding ?? EdgeInsets.zero,
            child: child,
          ),
        ),
      ],
    );

    if (maxHeightFraction != null) {
      inner = ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight * maxHeightFraction!,
        ),
        child: inner,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: p.border, width: 1),
          left: BorderSide(color: p.border, width: 1),
          right: BorderSide(color: p.border, width: 1),
        ),
        boxShadow: !p.isDark
            ? [
                BoxShadow(
                  color: p.shadow,
                  blurRadius: 24,
                  offset: const Offset(0, -6),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: inner,
      ),
    );
  }
}

/// Backward-compatible alias for AppSheetContainer.
typedef IosSheetContainer = AppSheetContainer;

/// Clean floating toast notification that adapts cleanly to Light & Dark modes.
void showAppToast(
  BuildContext context,
  String message, {
  Color? accentColor,
  IconData? icon,
  Duration duration = const Duration(seconds: 2),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final p = context.palette;
  final tint = accentColor ?? p.accent;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: duration,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      backgroundColor: p.isDark ? p.surfaceElevated : const Color(0xFF1F2937),
      content: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: tint, size: 18),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Backward-compatible alias for showAppToast.
void showIosToast(
  BuildContext context,
  String message, {
  Color? accentColor,
  IconData? icon,
  Duration duration = const Duration(seconds: 2),
}) =>
    showAppToast(
      context,
      message,
      accentColor: accentColor,
      icon: icon,
      duration: duration,
    );
