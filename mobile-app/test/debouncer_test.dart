import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/utils/debouncer.dart';

void main() {
  group('Debouncer Tests', () {
    test('Debouncer delays action execution until quiet window', () async {
      final debouncer = Debouncer(duration: const Duration(milliseconds: 50));
      int callCount = 0;

      // Trigger 5 times rapidly
      for (int i = 0; i < 5; i++) {
        debouncer.run(() {
          callCount++;
        });
      }

      // Immediately after triggering, callCount should still be 0
      expect(callCount, equals(0));

      // Wait 80ms (greater than 50ms debounce window)
      await Future.delayed(const Duration(milliseconds: 80));

      // Action should have executed exactly once
      expect(callCount, equals(1));
    });

    test('Debouncer cancel prevents execution', () async {
      final debouncer = Debouncer(duration: const Duration(milliseconds: 50));
      int callCount = 0;

      debouncer.run(() {
        callCount++;
      });

      debouncer.cancel();

      await Future.delayed(const Duration(milliseconds: 80));
      expect(callCount, equals(0));
    });
  });
}
