import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/utils/haptic_engine.dart';

class SettingsState {
  final bool autoReconnect;
  final bool keepScreenAwake;
  final String hapticIntensity;
  final int autoLockTimeoutSec;
  final bool biometricLock;
  final int streamFps;
  final String accentTheme;
  final String deviceName;

  const SettingsState({
    this.autoReconnect = true,
    this.keepScreenAwake = false,
    this.hapticIntensity = 'medium',
    this.autoLockTimeoutSec = 10,
    this.biometricLock = false,
    this.streamFps = 2,
    this.accentTheme = 'cyan',
    this.deviceName = 'My Phone',
  });

  SettingsState copyWith({
    bool? autoReconnect,
    bool? keepScreenAwake,
    String? hapticIntensity,
    int? autoLockTimeoutSec,
    bool? biometricLock,
    int? streamFps,
    String? accentTheme,
    String? deviceName,
  }) {
    return SettingsState(
      autoReconnect: autoReconnect ?? this.autoReconnect,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      hapticIntensity: hapticIntensity ?? this.hapticIntensity,
      autoLockTimeoutSec: autoLockTimeoutSec ?? this.autoLockTimeoutSec,
      biometricLock: biometricLock ?? this.biometricLock,
      streamFps: streamFps ?? this.streamFps,
      accentTheme: accentTheme ?? this.accentTheme,
      deviceName: deviceName ?? this.deviceName,
    );
  }
}

class SettingsController extends StateNotifier<SettingsState> {
  final TokenStorage _tokenStorage = TokenStorage();

  SettingsController() : super(const SettingsState()) {
    _loadSettings();
  }

  static const _keyAutoReconnect = 'setting_auto_reconnect';
  static const _keyKeepAwake = 'setting_keep_awake';
  static const _keyHaptic = 'setting_haptic_intensity';
  static const _keyAutoLockTimeout = 'setting_autolock_timeout';
  static const _keyBiometric = 'setting_biometric_lock';
  static const _keyStreamFps = 'setting_stream_fps';
  static const _keyAccentTheme = 'setting_accent_theme';

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDeviceName = await _tokenStorage.getCustomDeviceName();
      state = SettingsState(
        autoReconnect: prefs.getBool(_keyAutoReconnect) ?? true,
        keepScreenAwake: prefs.getBool(_keyKeepAwake) ?? false,
        hapticIntensity: prefs.getString(_keyHaptic) ?? 'medium',
        autoLockTimeoutSec: prefs.getInt(_keyAutoLockTimeout) ?? 10,
        biometricLock: prefs.getBool(_keyBiometric) ?? false,
        streamFps: prefs.getInt(_keyStreamFps) ?? 2,
        accentTheme: prefs.getString(_keyAccentTheme) ?? 'cyan',
        deviceName: savedDeviceName ?? 'My Phone',
      );
    } catch (_) {}
  }

  Future<void> setAutoReconnect(bool value) async {
    state = state.copyWith(autoReconnect: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoReconnect, value);
    HapticEngine.selection();
  }

  Future<void> setKeepScreenAwake(bool value) async {
    state = state.copyWith(keepScreenAwake: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKeepAwake, value);
    HapticEngine.selection();
  }

  Future<void> setHapticIntensity(String intensity) async {
    state = state.copyWith(hapticIntensity: intensity);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHaptic, intensity);
    HapticEngine.medium();
  }

  Future<void> setAutoLockTimeout(int timeoutSec) async {
    state = state.copyWith(autoLockTimeoutSec: timeoutSec);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAutoLockTimeout, timeoutSec);
    HapticEngine.selection();
  }

  Future<void> setBiometricLock(bool value) async {
    state = state.copyWith(biometricLock: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometric, value);
    HapticEngine.selection();
  }

  Future<void> setStreamFps(int fps) async {
    state = state.copyWith(streamFps: fps);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyStreamFps, fps);
    HapticEngine.selection();
  }

  Future<void> setAccentTheme(String theme) async {
    state = state.copyWith(accentTheme: theme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccentTheme, theme);
    HapticEngine.selection();
  }

  Future<void> setDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    state = state.copyWith(deviceName: trimmed);
    await _tokenStorage.setCustomDeviceName(trimmed);
    HapticEngine.success();
  }
}

final settingsControllerProvider =
    StateNotifierProvider<SettingsController, SettingsState>((ref) {
  return SettingsController();
});
