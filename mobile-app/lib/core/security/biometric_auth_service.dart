import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// On-device Biometric Authentication Service (Face ID / Touch ID / Fingerprint / Device Passcode).
class BiometricAuthService {
  final LocalAuthentication _auth;

  BiometricAuthService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  /// Checks if the device has biometric hardware and enrolled biometrics
  Future<bool> canAuthenticate() async {
    try {
      final isSupported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return isSupported && canCheck;
    } catch (_) {
      return false;
    }
  }

  /// Performs biometric authentication (Face ID, Touch ID, Fingerprint, or Device PIN/Passcode fallback)
  Future<bool> authenticate({
    required String reason,
    bool biometricOnly = false,
  }) async {
    try {
      final canAuth = await canAuthenticate();
      if (!canAuth) {
        // If hardware/enrolled biometrics are unavailable on the device, allow operation
        return true;
      }

      return await _auth.authenticate(
        localizedReason: reason,
        options: AuthenticationOptions(
          biometricOnly: biometricOnly,
          sensitiveTransaction: true,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Specific protection for Instant Shutdown
  Future<bool> authenticateShutdown() async {
    return authenticate(
      reason: 'Confirm your biometric identity to execute instant PC shutdown.',
    );
  }

  /// Specific protection for Live Screen Preview
  Future<bool> authenticateLiveScreenPreview() async {
    return authenticate(
      reason: 'Confirm your biometric identity to view live PC screen preview.',
    );
  }

  /// Specific protection for Remote Keyboard unlock
  Future<bool> authenticateRemoteKeyboard() async {
    return authenticate(
      reason: 'Confirm your biometric identity to unlock remote keyboard access.',
    );
  }
}

final biometricAuthServiceProvider = Provider<BiometricAuthService>((ref) {
  return BiometricAuthService();
});
