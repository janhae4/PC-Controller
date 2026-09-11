import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/security/biometric_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BiometricAuthService Tests', () {
    test('Can instantiate BiometricAuthService', () {
      final service = BiometricAuthService();
      expect(service, isNotNull);
    });

    test('Authenticate helpers return a boolean', () async {
      final service = BiometricAuthService();

      // On non-supported / headless test platforms, canAuthenticate is false and gracefully falls back to true
      final shutdownRes = await service.authenticateShutdown();
      expect(shutdownRes, isA<bool>());

      final sleepRes = await service.authenticateSleep();
      expect(sleepRes, isA<bool>());

      final lockRes = await service.authenticateLock();
      expect(lockRes, isA<bool>());

      final powerActionRes = await service.authenticatePowerAction('restart');
      expect(powerActionRes, isA<bool>());

      final screenPreviewRes = await service.authenticateLiveScreenPreview();
      expect(screenPreviewRes, isA<bool>());

      final keyboardRes = await service.authenticateRemoteKeyboard();
      expect(keyboardRes, isA<bool>());
    });
  });
}
