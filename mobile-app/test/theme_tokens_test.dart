import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pc_controller_mobile/core/theme/app_colors.dart';
import 'package:pc_controller_mobile/core/theme/forui_theme.dart';
import 'package:pc_controller_mobile/features/settings/presentation/controllers/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 1 — Origin Atomic Design System & Theme Engine', () {
    test('defaults to Origin Atomic Dark & Light palettes matching preview tokens', () {
      expect(AppPalette.dark.preset, AppThemePreset.origin);
      expect(AppPalette.dark.canvas, const Color(0xFF0D0F14));
      expect(AppPalette.dark.surface, const Color(0xFF171A22));
      expect(AppPalette.dark.accent, const Color(0xFF5C92FF));
      expect(AppPalette.dark.radiusCard, 20);
      expect(AppPalette.dark.radiusControl, 15);
      expect(AppPalette.dark.radiusBadge, 999);

      expect(AppPalette.light.preset, AppThemePreset.origin);
      expect(AppPalette.light.canvas, const Color(0xFFF1F3F8));
      expect(AppPalette.light.surface, const Color(0xFFFFFFFF));
      expect(AppPalette.light.accent, const Color(0xFF2563EB));
    });

    test('resolves all 4 theme presets across Dark and Light brightnesses', () {
      for (final preset in AppThemePreset.values) {
        final darkTheme = AppTheme.darkThemeFor(preset);
        final lightTheme = AppTheme.lightThemeFor(preset);

        final darkPalette = darkTheme.extension<AppPalette>();
        final lightPalette = lightTheme.extension<AppPalette>();

        expect(darkPalette, isNotNull);
        expect(lightPalette, isNotNull);
        expect(darkPalette!.preset, preset);
        expect(lightPalette!.preset, preset);
        expect(darkPalette.isDark, isTrue);
        expect(lightPalette.isDark, isFalse);
        expect(darkTheme.textTheme.bodyMedium?.fontFamily, AppTheme.uiFontFamily);
        expect(lightTheme.textTheme.bodyMedium?.fontFamily, AppTheme.uiFontFamily);
      }
    });

    test('AppTheme.monoStyle uses JetBrainsMono with tabular figures', () {
      final style = AppTheme.monoStyle(color: AppPalette.dark.textPrimary);
      expect(style.fontFamily, AppTheme.monoFontFamily);
      expect(style.fontFeatures, AppTheme.tabularFigures);
    });

    test('SettingsController defaults to studio preset and persists changes', () async {
      SharedPreferences.setMockInitialValues({});
      final controller = SettingsController();
      await controller.initialized;

      expect(controller.state.themeMode, 'dark');
      expect(controller.state.themePreset, AppThemePreset.studio);

      await controller.setThemePreset(AppThemePreset.origin);
      expect(controller.state.themePreset, AppThemePreset.origin);

      final reloaded = SettingsController();
      await reloaded.initialized;
      expect(reloaded.state.themePreset, AppThemePreset.origin);
    });

    test('Phase 7 WCAG AA: all 4 presets x Dark/Light meet >= 4.5:1 text & accent contrast', () {
      double linearize(double c) =>
          c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

      double luminance(Color color) {
        return 0.2126 * linearize(color.r) +
            0.7152 * linearize(color.g) +
            0.0722 * linearize(color.b);
      }

      double contrastRatio(Color fg, Color bg) {
        final l1 = luminance(fg);
        final l2 = luminance(bg);
        final lighter = math.max(l1, l2);
        final darker = math.min(l1, l2);
        return (lighter + 0.05) / (darker + 0.05);
      }

      for (final preset in AppThemePreset.values) {
        for (final brightness in Brightness.values) {
          final p = AppPalette.resolve(preset, brightness);
          final label = '${preset.id}/${brightness.name}';

          expect(
            contrastRatio(p.textPrimary, p.canvas),
            greaterThanOrEqualTo(4.5),
            reason: '$label textPrimary on canvas',
          );
          expect(
            contrastRatio(p.textPrimary, p.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label textPrimary on surface',
          );
          expect(
            contrastRatio(p.textSecondary, p.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label textSecondary on surface',
          );
          expect(
            contrastRatio(p.textMuted, p.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label textMuted on surface',
          );
          expect(
            contrastRatio(p.onAccent, p.accent),
            greaterThanOrEqualTo(4.5),
            reason: '$label onAccent on accent',
          );
        }
      }
    });
  });
}
