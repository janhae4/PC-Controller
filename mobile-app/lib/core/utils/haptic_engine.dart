import 'package:flutter/services.dart';

class HapticEngine {
  /// Light tap for high-frequency interactions (slider ticks, tab changes).
  static Future<void> light() async {
    await HapticFeedback.lightImpact();
  }

  /// Medium tap for physical Stream Deck button presses (Toggle Mute, Volume buttons).
  static Future<void> medium() async {
    await HapticFeedback.mediumImpact();
  }

  /// Heavy pronounced vibration for critical actions (Lock Screen, Sleep, Shutdown).
  static Future<void> heavy() async {
    await HapticFeedback.heavyImpact();
  }

  /// Selection vibration for numeric PIN entry.
  static Future<void> selection() async {
    await HapticFeedback.selectionClick();
  }

  /// Double-pulse vibration for successful operations (Pairing complete).
  static Future<void> success() async {
    await HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 100));
    await HapticFeedback.mediumImpact();
  }

  /// Triple-pulse alert vibration for rejected actions or errors.
  static Future<void> error() async {
    await HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 80));
    await HapticFeedback.heavyImpact();
  }
}
