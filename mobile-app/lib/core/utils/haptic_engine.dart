import 'package:flutter/services.dart';

class HapticEngine {
  static const Set<String> _validIntensities = {'off', 'light', 'medium', 'heavy'};
  static String _intensity = 'medium';

  /// Current active haptic intensity ('off', 'light', 'medium', 'heavy').
  static String get intensity => _intensity;

  /// Configures global haptic intensity. Invalid values fall back to 'medium'.
  static void setIntensity(String intensity) {
    final normalized = intensity.toLowerCase().trim();
    _intensity = _validIntensities.contains(normalized) ? normalized : 'medium';
  }

  /// Light tap for high-frequency interactions (slider ticks, tab changes).
  static Future<void> light() async {
    switch (_intensity) {
      case 'off':
        return;
      case 'light':
        await HapticFeedback.selectionClick();
        return;
      case 'heavy':
        await HapticFeedback.mediumImpact();
        return;
      case 'medium':
      default:
        await HapticFeedback.lightImpact();
        return;
    }
  }

  /// Medium tap for physical Stream Deck button presses (Toggle Mute, Volume buttons).
  static Future<void> medium() async {
    switch (_intensity) {
      case 'off':
        return;
      case 'light':
        await HapticFeedback.lightImpact();
        return;
      case 'heavy':
        await HapticFeedback.heavyImpact();
        return;
      case 'medium':
      default:
        await HapticFeedback.mediumImpact();
        return;
    }
  }

  /// Heavy pronounced vibration for critical actions (Lock Screen, Sleep, Shutdown).
  static Future<void> heavy() async {
    switch (_intensity) {
      case 'off':
        return;
      case 'light':
        await HapticFeedback.mediumImpact();
        return;
      case 'heavy':
        await HapticFeedback.vibrate();
        return;
      case 'medium':
      default:
        await HapticFeedback.heavyImpact();
        return;
    }
  }

  /// Selection vibration for numeric PIN entry.
  static Future<void> selection() async {
    switch (_intensity) {
      case 'off':
        return;
      case 'heavy':
        await HapticFeedback.lightImpact();
        return;
      case 'light':
      case 'medium':
      default:
        await HapticFeedback.selectionClick();
        return;
    }
  }

  /// Crisp tactile click for 1x1 Origin Atomic Klotski tiles & quick shortcuts.
  static Future<void> tileTap() => light();

  /// Fine tick for Fluid Vertical Volume Pill & trackpad detents.
  static Future<void> sliderTick() => selection();

  /// Pronounced feedback for destructive / security actions (Lock, Sleep, Power).
  static Future<void> criticalAction() => heavy();

  /// Double-pulse vibration for successful operations (Pairing complete).
  static Future<void> success() async {
    if (_intensity == 'off') return;
    switch (_intensity) {
      case 'light':
        await HapticFeedback.lightImpact();
        await Future.delayed(const Duration(milliseconds: 100));
        await HapticFeedback.lightImpact();
        return;
      case 'heavy':
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 100));
        await HapticFeedback.heavyImpact();
        return;
      case 'medium':
      default:
        await HapticFeedback.mediumImpact();
        await Future.delayed(const Duration(milliseconds: 100));
        await HapticFeedback.mediumImpact();
        return;
    }
  }

  /// Multi-pulse alert vibration for rejected actions or errors.
  static Future<void> error() async {
    if (_intensity == 'off') return;
    switch (_intensity) {
      case 'light':
        await HapticFeedback.mediumImpact();
        await Future.delayed(const Duration(milliseconds: 80));
        await HapticFeedback.mediumImpact();
        return;
      case 'heavy':
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 80));
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 80));
        await HapticFeedback.vibrate();
        return;
      case 'medium':
      default:
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 80));
        await HapticFeedback.heavyImpact();
        return;
    }
  }
}
