import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Cross-platform device utility for hardware identity and system naming.
class DeviceUtils {
  static const MethodChannel _channel = MethodChannel('com.example.pc_controller/device_info');
  static String? _cachedDeviceName;

  /// Retrieves the authentic device name or model (e.g., "Samsung Galaxy S23", "Pixel 8", "John's iPhone").
  static Future<String> getDeviceName() async {
    if (_cachedDeviceName != null && _cachedDeviceName!.isNotEmpty) {
      return _cachedDeviceName!;
    }

    if (Platform.isAndroid) {
      try {
        final String? name = await _channel.invokeMethod<String>('getDeviceName');
        if (name != null && name.trim().isNotEmpty) {
          _cachedDeviceName = name.trim();
          return _cachedDeviceName!;
        }
      } catch (e) {
        debugPrint('[DeviceUtils] Platform channel error fetching Android name: $e');
      }
    }

    final host = Platform.localHostname;
    if (host.isNotEmpty && host != 'localhost') {
      _cachedDeviceName = host;
      return host;
    }

    final osName = Platform.isAndroid ? 'Android' : (Platform.isIOS ? 'iPhone' : Platform.operatingSystem);
    _cachedDeviceName = '$osName Device';
    return _cachedDeviceName!;
  }
}
