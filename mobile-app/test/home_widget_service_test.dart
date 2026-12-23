import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pc_controller_mobile/core/services/home_widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 5 — Android Home Widget Service', () {
    test('parses valid pccontrol://widget/<action> URIs', () {
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/lock')),
        'lock',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/mute')),
        'mute',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/media')),
        'media',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/sleep')),
        'sleep',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/power')),
        'power',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/wol')),
        'wol',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('pccontrol://widget/vol_up')),
        'vol_up',
      );
      expect(
        HomeWidgetService.parseAction(Uri.parse('https://example.com/lock')),
        isNull,
      );
    });

    test('Power button requires double-tap within 3.5s safety window', () async {
      SharedPreferences.setMockInitialValues({});
      final t0 = DateTime(2026, 12, 18, 12, 0, 0);

      // First tap arms Power without shutting down
      final first = await HomeWidgetService.checkOrArmPowerConfirmation(now: t0);
      expect(first, isFalse);

      // Second tap within 2 seconds confirms shutdown
      final second = await HomeWidgetService.checkOrArmPowerConfirmation(
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(second, isTrue);

      // Subsequent tap after confirmation starts fresh (must re-arm)
      final third = await HomeWidgetService.checkOrArmPowerConfirmation(
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(third, isFalse);

      // Tap after 4 seconds (expired window) re-arms instead of confirming
      final expired = await HomeWidgetService.checkOrArmPowerConfirmation(
        now: t0.add(const Duration(seconds: 8)),
      );
      expect(expired, isFalse);
    });
  });
}
