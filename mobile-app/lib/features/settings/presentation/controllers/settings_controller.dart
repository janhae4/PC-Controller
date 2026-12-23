import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../../core/utils/screen_awake_service.dart';

class SettingsState {
  final bool autoReconnect;
  final bool keepScreenAwake;
  final String hapticIntensity;
  final int autoLockTimeoutSec;
  final bool biometricLock;
  final int streamFps;
  final String accentTheme;
  final String themePresetId;
  final String themeMode;
  final String deviceName;

  const SettingsState({
    this.autoReconnect = true,
    this.keepScreenAwake = false,
    this.hapticIntensity = 'medium',
    this.autoLockTimeoutSec = 10,
    this.biometricLock = false,
    this.streamFps = 2,
    this.accentTheme = 'cyan',
    this.themePresetId = 'studio',
    this.themeMode = 'dark',
    this.deviceName = 'My Phone',
  });

  /// Active visual design preset ('origin', 'studio', 'quiet', 'sentinel').
  AppThemePreset get themePreset => AppThemePreset.fromId(themePresetId);

  /// Convenience mapper from string `themeMode` ('system', 'dark', 'light') to Flutter [ThemeMode].
  ThemeMode get flutterThemeMode {
    switch (themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  SettingsState copyWith({
    bool? autoReconnect,
    bool? keepScreenAwake,
    String? hapticIntensity,
    int? autoLockTimeoutSec,
    bool? biometricLock,
    int? streamFps,
    String? accentTheme,
    String? themePresetId,
    String? themeMode,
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
      themePresetId: themePresetId ?? this.themePresetId,
      themeMode: themeMode ?? this.themeMode,
      deviceName: deviceName ?? this.deviceName,
    );
  }
}

class SettingsController extends StateNotifier<SettingsState> {
  final TokenStorage _tokenStorage;
  final WebSocketClient? _wsClient;
  late final Future<void> _initFuture;

  SettingsController({
    TokenStorage? tokenStorage,
    WebSocketClient? wsClient,
  })  : _tokenStorage = tokenStorage ?? TokenStorage(),
        _wsClient = wsClient,
        super(const SettingsState()) {
    _initFuture = _loadSettings();
  }

  /// Completes once initial persisted settings have been loaded and applied.
  Future<void> get initialized => _initFuture;

  static const _keyAutoReconnect = 'setting_auto_reconnect';
  static const _keyKeepAwake = 'setting_keep_awake';
  static const _keyHaptic = 'setting_haptic_intensity';
  static const _keyAutoLockTimeout = 'setting_autolock_timeout';
  static const _keyBiometric = 'setting_biometric_lock';
  static const _keyStreamFps = 'setting_stream_fps';
  static const _keyAccentTheme = 'setting_accent_theme';
  static const _keyThemePreset = 'setting_theme_preset';
  static const _keyThemeMode = 'setting_theme_mode';

  static const _validThemeModes = {'system', 'dark', 'light'};
  static const _validHapticIntensities = {'off', 'light', 'medium', 'heavy'};

  static String _normalizeThemeMode(String mode) {
    final normalized = mode.toLowerCase().trim();
    return _validThemeModes.contains(normalized) ? normalized : 'dark';
  }

  static String _normalizeHapticIntensity(String intensity) {
    final normalized = intensity.toLowerCase().trim();
    return _validHapticIntensities.contains(normalized) ? normalized : 'medium';
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String savedDeviceName = 'My Phone';
      try {
        final name = await _tokenStorage.getCustomDeviceName();
        if (name.trim().isNotEmpty) {
          savedDeviceName = name.trim();
        }
      } catch (_) {}

      final autoReconnect = prefs.getBool(_keyAutoReconnect) ?? true;
      final keepScreenAwake = prefs.getBool(_keyKeepAwake) ?? false;
      final hapticIntensity =
          _normalizeHapticIntensity(prefs.getString(_keyHaptic) ?? 'medium');
      final autoLockTimeoutSec = prefs.getInt(_keyAutoLockTimeout) ?? 10;
      final biometricLock = prefs.getBool(_keyBiometric) ?? false;
      final streamFps = prefs.getInt(_keyStreamFps) ?? 2;
      final accentTheme = prefs.getString(_keyAccentTheme) ?? 'cyan';
      final themePresetId = AppThemePreset.fromId(
        prefs.getString(_keyThemePreset) ?? 'studio',
      ).id;
      final themeMode =
          _normalizeThemeMode(prefs.getString(_keyThemeMode) ?? 'dark');

      if (!mounted) return;
      state = SettingsState(
        autoReconnect: autoReconnect,
        keepScreenAwake: keepScreenAwake,
        hapticIntensity: hapticIntensity,
        autoLockTimeoutSec: autoLockTimeoutSec,
        biometricLock: biometricLock,
        streamFps: streamFps,
        accentTheme: accentTheme,
        themePresetId: themePresetId,
        themeMode: themeMode,
        deviceName: savedDeviceName,
      );

      HapticEngine.setIntensity(hapticIntensity);
      _wsClient?.setAutoReconnect(autoReconnect);
      await ScreenAwakeService.setKeepScreenOn(keepScreenAwake);
    } catch (_) {}
  }

  Future<void> setAutoReconnect(bool value) async {
    state = state.copyWith(autoReconnect: value);
    _wsClient?.setAutoReconnect(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoReconnect, value);
    HapticEngine.selection();
  }

  Future<void> setKeepScreenAwake(bool value) async {
    state = state.copyWith(keepScreenAwake: value);
    await ScreenAwakeService.setKeepScreenOn(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyKeepAwake, value);
    HapticEngine.selection();
  }

  Future<void> setHapticIntensity(String intensity) async {
    final normalized = _normalizeHapticIntensity(intensity);
    state = state.copyWith(hapticIntensity: normalized);
    HapticEngine.setIntensity(normalized);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHaptic, normalized);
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

  Future<void> setThemePreset(AppThemePreset preset) async {
    state = state.copyWith(themePresetId: preset.id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemePreset, preset.id);
    HapticEngine.selection();
  }

  Future<void> setThemeMode(String mode) async {
    final normalized = _normalizeThemeMode(mode);
    state = state.copyWith(themeMode: normalized);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeMode, normalized);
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
  final wsClient = ref.watch(webSocketClientProvider);
  final tokenStorage = ref.watch(tokenStorageProvider);
  return SettingsController(
    tokenStorage: tokenStorage,
    wsClient: wsClient,
  );
});
