import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Controls native screen-awake flag via the Android `com.pccontroller/device` channel.
class ScreenAwakeService {
  static const MethodChannel _channel = MethodChannel('com.pccontroller/device');
  static bool _isEnabled = false;

  /// Returns the last requested keep-screen-awake state.
  static bool get isEnabled => _isEnabled;

  /// Enables or disables keeping the device screen awake.
  /// Safely ignores MissingPluginException in unit tests or unsupported platforms.
  static Future<void> setKeepScreenOn(bool enabled) async {
    _isEnabled = enabled;
    try {
      await _channel.invokeMethod<dynamic>('setKeepScreenOn', enabled);
    } on MissingPluginException {
      // Safe no-op in tests or non-Android platforms without channel handler.
    } on PlatformException catch (e) {
      debugPrint('[ScreenAwakeService] PlatformException: $e');
    } catch (e) {
      debugPrint('[ScreenAwakeService] Unexpected error: $e');
    }
  }
}
