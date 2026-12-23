import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/network/wol_engine.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/services/home_widget_service.dart';
import '../../../../core/utils/debouncer.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../settings/presentation/controllers/settings_controller.dart';

class DashboardState {
  final SystemStats stats;
  final WsConnectionState connectionState;
  final bool isAutoLockArmed;
  final int volume;
  final bool isMuted;
  final String? activeApp;
  final String hostName;
  final String? actionFeedback;
  final List<AudioOutputDevice> audioDevices;
  final ScheduledPowerState? scheduledPower;
  final MediaInfo? mediaInfo;
  final String? screenPreviewBase64;
  final bool isLivePreviewEnabled;
  final String? lastErrorMessage;
  final DateTime? lastErrorTimestamp;

  const DashboardState({
    this.stats = const SystemStats(),
    this.connectionState = WsConnectionState.disconnected,
    this.isAutoLockArmed = false,
    this.volume = 50,
    this.isMuted = false,
    this.activeApp,
    this.hostName = 'My PC',
    this.actionFeedback,
    this.audioDevices = const [],
    this.scheduledPower,
    this.mediaInfo,
    this.screenPreviewBase64,
    this.isLivePreviewEnabled = false,
    this.lastErrorMessage,
    this.lastErrorTimestamp,
  });

  DashboardState copyWith({
    SystemStats? stats,
    WsConnectionState? connectionState,
    bool? isAutoLockArmed,
    int? volume,
    bool? isMuted,
    String? activeApp,
    String? hostName,
    String? actionFeedback,
    List<AudioOutputDevice>? audioDevices,
    ScheduledPowerState? scheduledPower,
    MediaInfo? mediaInfo,
    String? screenPreviewBase64,
    bool? isLivePreviewEnabled,
    String? lastErrorMessage,
    DateTime? lastErrorTimestamp,
    bool clearPowerTimer = false,
    bool clearMediaInfo = false,
    bool clearError = false,
  }) {
    return DashboardState(
      stats: stats ?? this.stats,
      connectionState: connectionState ?? this.connectionState,
      isAutoLockArmed: isAutoLockArmed ?? this.isAutoLockArmed,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      activeApp: activeApp ?? this.activeApp,
      hostName: hostName ?? this.hostName,
      actionFeedback: actionFeedback,
      audioDevices: audioDevices ?? this.audioDevices,
      scheduledPower:
          clearPowerTimer ? null : (scheduledPower ?? this.scheduledPower),
      mediaInfo: clearMediaInfo ? null : (mediaInfo ?? this.mediaInfo),
      screenPreviewBase64: screenPreviewBase64 ?? this.screenPreviewBase64,
      isLivePreviewEnabled: isLivePreviewEnabled ?? this.isLivePreviewEnabled,
      lastErrorMessage:
          clearError ? null : (lastErrorMessage ?? this.lastErrorMessage),
      lastErrorTimestamp:
          clearError ? null : (lastErrorTimestamp ?? this.lastErrorTimestamp),
    );
  }
}

class DashboardController extends StateNotifier<DashboardState> {
  final WebSocketClient _wsClient;
  final TokenStorage _tokenStorage;
  final int Function() _getStreamFps;
  final int Function() _getAutoLockTimeoutSec;
  final Debouncer _volumeDebouncer =
      Debouncer(duration: const Duration(milliseconds: 30));
  int _lastUserVolumeChangeTime = 0;
  bool _autoLockUserOverridden = false;
  Timer? _countdownTimer;
  Timer? _screenPreviewTimer;
  StreamSubscription<WsConnectionState>? _stateSub;
  StreamSubscription<SystemStats>? _telemetrySub;
  StreamSubscription<String>? _errorSub;

  DashboardController({
    required WebSocketClient wsClient,
    required TokenStorage tokenStorage,
    int Function()? getStreamFps,
    int Function()? getAutoLockTimeoutSec,
  })  : _wsClient = wsClient,
        _tokenStorage = tokenStorage,
        _getStreamFps = getStreamFps ?? (() => 2),
        _getAutoLockTimeoutSec = getAutoLockTimeoutSec ?? (() => 10),
        super(DashboardState(connectionState: wsClient.state)) {
    _init();
  }

  /// Computes the active live preview frame interval from the configured stream FPS setting.
  Duration get previewFrameDelay {
    final fps = _getStreamFps().clamp(1, 10);
    return Duration(milliseconds: (1000 / fps).round());
  }

  void _init() async {
    // Subscribe synchronously before awaiting storage so no stream events are missed.
    _stateSub = _wsClient.stateStream.listen((connState) {
      if (!mounted) return;
      state = state.copyWith(connectionState: connState);
      if (connState == WsConnectionState.authenticated) {
        fetchAudioDevices();
        fetchVolume();
        _syncArmedStateToHost();
        HomeWidgetService.syncCredentialsFromStorage(_tokenStorage);
      }
    });

    // Listen to real-time telemetry stream
    _telemetrySub = _wsClient.telemetryStream.listen((stats) {
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final shouldUpdateVolume = (now - _lastUserVolumeChangeTime) > 1500;
      final incomingHost = stats.hostName?.trim();
      final hasRealHost = incomingHost != null && incomingHost.isNotEmpty;

      if (hasRealHost && incomingHost != state.hostName) {
        _persistRealHostName(incomingHost);
      }

      state = state.copyWith(
        stats: stats,
        hostName: hasRealHost ? incomingHost : state.hostName,
        volume: shouldUpdateVolume ? stats.volume : state.volume,
        isMuted: shouldUpdateVolume ? stats.isMuted : state.isMuted,
        activeApp: stats.activeApp,
        mediaInfo: stats.mediaInfo,
        clearMediaInfo: stats.mediaInfo == null,
      );
    });

    // Listen to server ERROR envelopes (e.g., ERR_PERMISSION_DENIED, ERR_CMD_NOT_SUPPORTED)
    _errorSub = _wsClient.serverErrorStream.listen((message) {
      if (!mounted) return;
      final now = DateTime.now();
      final ts = (state.lastErrorTimestamp != null &&
              !now.isAfter(state.lastErrorTimestamp!))
          ? state.lastErrorTimestamp!.add(const Duration(microseconds: 1))
          : now;
      HapticEngine.heavy();
      state = state.copyWith(
        lastErrorMessage: message,
        lastErrorTimestamp: ts,
      );
    });

    // Start local 1-second countdown ticker for active power timer
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (state.scheduledPower != null && state.scheduledPower!.isActive) {
        final remaining = state.scheduledPower!.remainingSeconds - 1;
        if (remaining <= 0) {
          state = state.copyWith(clearPowerTimer: true);
        } else {
          state = state.copyWith(
            scheduledPower: ScheduledPowerState(
              isActive: true,
              mode: state.scheduledPower!.mode,
              remainingSeconds: remaining,
              totalSeconds: state.scheduledPower!.totalSeconds > 0
                  ? state.scheduledPower!.totalSeconds
                  : (remaining + 1),
              targetTime: state.scheduledPower!.targetTime,
            ),
          );
        }
      }
    });

    if (_wsClient.isAuthenticated) {
      fetchAudioDevices();
      fetchVolume();
      HomeWidgetService.syncCredentialsFromStorage(_tokenStorage);
    }

    final hostName = await _tokenStorage.getPairedHostName() ?? 'PC';
    final isArmed = await _tokenStorage.isAutoLockArmed();
    if (!mounted) return;
    final effectiveArmed =
        _autoLockUserOverridden ? state.isAutoLockArmed : isArmed;
    state = state.copyWith(
      connectionState: _wsClient.state,
      hostName: state.hostName != 'My PC' ? state.hostName : hostName,
      isAutoLockArmed: effectiveArmed,
    );
    if (_wsClient.isAuthenticated && effectiveArmed) {
      _syncArmedStateToHost();
    }
  }

  void _syncArmedStateToHost() {
    if (!_wsClient.isAuthenticated || !state.isAutoLockArmed) return;
    final effectiveTimeout = _getAutoLockTimeoutSec().clamp(1, 3600);
    _wsClient.send(
      MessageEnvelope.armAutoLock(enabled: true, timeoutSec: effectiveTimeout),
    );
  }

  Future<void> _persistRealHostName(String realHostName) async {
    try {
      final host = await _tokenStorage.getPairedHost();
      final port = await _tokenStorage.getPairedPort() ?? 8080;
      if (host != null && host.isNotEmpty) {
        await _tokenStorage.savePairedPC(
          host: host,
          port: port,
          hostName: realHostName,
        );
      }
    } catch (_) {}
  }

  /// Clears the last surfaced server error from state.
  void clearLastError() {
    state = state.copyWith(clearError: true);
  }

  bool _isFetchingPreview = false;

  // --- Screen & Video Live Preview ---

  void toggleLivePreview(bool enabled) {
    HapticEngine.selection();
    state = state.copyWith(isLivePreviewEnabled: enabled);
    _screenPreviewTimer?.cancel();
    _screenPreviewTimer = null;
    _isFetchingPreview = false;

    if (enabled) {
      _startAdaptivePreviewLoop();
    }
  }

  void _startAdaptivePreviewLoop() {
    if (!mounted || !state.isLivePreviewEnabled || !_wsClient.isAuthenticated) {
      return;
    }

    fetchScreenPreview().then((_) {
      // Client-paced: Only schedule next frame AFTER previous frame has arrived and rendered
      if (mounted && state.isLivePreviewEnabled && _wsClient.isAuthenticated) {
        _screenPreviewTimer = Timer(previewFrameDelay, () {
          _startAdaptivePreviewLoop();
        });
      }
    });
  }

  Future<void> fetchScreenPreview() async {
    if (_isFetchingPreview) return; // Prevent concurrent request pileup
    _isFetchingPreview = true;

    try {
      final env = MessageEnvelope.getScreenPreview();
      final res = await _wsClient.sendRequest(env);
      if (!mounted) return;
      if (res != null && res.isAck) {
        final payload = res.payload;
        final dynamic rawData = payload['data'] ?? payload;
        if (rawData is Map<String, dynamic>) {
          final b64 =
              (rawData['image_base64'] ?? payload['image_base64']) as String?;
          if (b64 != null && b64.isNotEmpty) {
            state = state.copyWith(screenPreviewBase64: b64);
          }
        } else if (payload['image_base64'] is String &&
            (payload['image_base64'] as String).isNotEmpty) {
          state = state.copyWith(
              screenPreviewBase64: payload['image_base64'] as String);
        }
      }
    } finally {
      _isFetchingPreview = false;
    }
  }

  // --- Media & YouTube Controls ---

  int _lastPlayPauseTapTime = 0;

  Future<void> mediaPlayPause() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPlayPauseTapTime < 350) {
      return; // Ignore rapid accidental double tap
    }
    _lastPlayPauseTapTime = now;

    await HapticEngine.medium();
    debugPrint('[Mobile Media ⏯️] Tapping Play/Pause');

    // Instant smooth optimistic toggle
    final currentStatus =
        state.mediaInfo?.playbackStatus.toLowerCase() ?? 'stopped';
    final newStatus = currentStatus == 'playing' ? 'Paused' : 'Playing';

    if (state.mediaInfo != null) {
      state = state.copyWith(
        mediaInfo: MediaInfo(
          title: state.mediaInfo!.title,
          artist: state.mediaInfo!.artist,
          sourceApp: state.mediaInfo!.sourceApp,
          playbackStatus: newStatus,
          position: state.mediaInfo!.position,
          duration: state.mediaInfo!.duration,
        ),
        actionFeedback: newStatus == 'Playing' ? 'Playing' : 'Paused',
      );
    } else {
      state = state.copyWith(
        mediaInfo: MediaInfo(
          title: state.activeApp ?? 'Media Player',
          artist: 'Local PC',
          sourceApp: state.activeApp ?? 'System',
          playbackStatus: newStatus,
        ),
        actionFeedback: newStatus == 'Playing' ? 'Playing' : 'Paused',
      );
    }

    _wsClient.send(MessageEnvelope.mediaPlayPause());
  }

  Future<void> mediaNext() async {
    await HapticEngine.medium();
    debugPrint('[Mobile Media ⏭️] Tapping Next Track / Video');
    state = state.copyWith(actionFeedback: 'Skipped to next track / video');
    _wsClient.send(MessageEnvelope.mediaNext());
  }

  Future<void> mediaPrev() async {
    await HapticEngine.medium();
    debugPrint('[Mobile Media ⏮️] Tapping Previous Track / Video');
    state =
        state.copyWith(actionFeedback: 'Returned to previous track / video');
    _wsClient.send(MessageEnvelope.mediaPrev());
  }

  Future<void> mediaSeekForward({int seconds = 5}) async {
    await HapticEngine.light();
    debugPrint('[Mobile Media ⏩] Seeking forward +${seconds}s');
    state = state.copyWith(actionFeedback: 'Seeked +${seconds}s');
    _wsClient.send(MessageEnvelope.mediaSeekForward(seconds: seconds));
  }

  Future<void> mediaSeekBackward({int seconds = 5}) async {
    await HapticEngine.light();
    debugPrint('[Mobile Media ⏪] Seeking backward -${seconds}s');
    state = state.copyWith(actionFeedback: 'Seeked -${seconds}s');
    _wsClient.send(MessageEnvelope.mediaSeekBackward(seconds: seconds));
  }

  Future<void> fetchAudioDevices() async {
    final env = MessageEnvelope.getAudioDevices();
    final response = await _wsClient.sendRequest(env);
    if (response != null && response.isAck) {
      final rawList = response.payload['devices'] ?? response.payload['data'];
      if (rawList is List) {
        final devices = rawList
            .map((item) =>
                AudioOutputDevice.fromJson(item as Map<String, dynamic>))
            .toList();
        state = state.copyWith(audioDevices: devices);
      }
    }
  }

  Future<void> setAudioDevice(String deviceId) async {
    await HapticEngine.medium();
    // Optimistic device selection
    final optimisticList = state.audioDevices.map((d) {
      return AudioOutputDevice(
        id: d.id,
        name: d.name,
        isDefault: d.id == deviceId,
      );
    }).toList();

    state = state.copyWith(
      audioDevices: optimisticList,
      actionFeedback: 'Switched audio output',
    );

    final env = MessageEnvelope.setAudioDevice(deviceId);
    debugPrint('[Mobile Audio] Switching to device: $deviceId');
    await _wsClient.sendRequest(env);
    await fetchAudioDevices();
  }

  Future<void> fetchVolume() async {
    final env = MessageEnvelope.getVolume();
    final response = await _wsClient.sendRequest(env);
    if (response != null && response.isAck) {
      final vol = (response.payload['volume'] as num?)?.toInt();
      final muted = response.payload['is_muted'] as bool?;
      if (vol != null) {
        state = state.copyWith(
          volume: vol,
          isMuted: muted ?? state.isMuted,
        );
      }
    }
  }

  // --- Power Countdown Timers ---

  Future<void> schedulePower(String mode, int durationSeconds) async {
    await HapticEngine.heavy();
    final env = MessageEnvelope.schedulePower(
        mode: mode, durationSeconds: durationSeconds);
    _wsClient.send(env);

    state = state.copyWith(
      actionFeedback: 'Timer set: $mode in ${(durationSeconds / 60).round()}m',
      scheduledPower: ScheduledPowerState(
        isActive: true,
        mode: mode,
        remainingSeconds: durationSeconds,
        totalSeconds: durationSeconds,
        targetTime:
            DateTime.now().millisecondsSinceEpoch ~/ 1000 + durationSeconds,
      ),
    );
  }

  Future<void> extendPowerTimer(int extraSeconds) async {
    if (state.scheduledPower == null || !state.scheduledPower!.isActive) return;
    await HapticEngine.medium();
    final newRemaining = state.scheduledPower!.remainingSeconds + extraSeconds;
    schedulePower(state.scheduledPower!.mode, newRemaining);
  }

  Future<void> cancelScheduledPower() async {
    await HapticEngine.medium();
    final env = MessageEnvelope.cancelScheduledPower();
    _wsClient.send(env);

    state = state.copyWith(
      actionFeedback: 'Power timer cancelled',
      clearPowerTimer: true,
    );
  }

  // --- System Power Controls ---

  Future<void> lockWorkstation() async {
    await HapticEngine.heavy();
    state = state.copyWith(actionFeedback: 'Locking PC...');
    final env = MessageEnvelope.powerLock();
    _wsClient.send(env);
  }

  Future<void> sleepWorkstation() async {
    await HapticEngine.heavy();
    state = state.copyWith(actionFeedback: 'Suspending PC...');
    final env = MessageEnvelope.powerSleep();
    _wsClient.send(env);
  }

  Future<void> shutdownWorkstation(
      {int delaySeconds = 0, bool force = false}) async {
    await HapticEngine.heavy();
    state = state.copyWith(actionFeedback: 'Shutting down PC...');
    final env =
        MessageEnvelope.powerShutdown(delaySeconds: delaySeconds, force: force);
    _wsClient.send(env);
  }

  Future<bool> wakePc([String? macAddress]) async {
    final mac = macAddress ?? await _tokenStorage.getPairedMac();
    final host = await _tokenStorage.getPairedHost();
    if (mac == null || mac.isEmpty) {
      state = state.copyWith(actionFeedback: 'No MAC address saved for PC');
      return false;
    }

    if (macAddress != null && macAddress.isNotEmpty) {
      final port = await _tokenStorage.getPairedPort() ?? 8080;
      await _tokenStorage.savePairedPC(
        host: host ?? '',
        port: port,
        macAddress: macAddress,
      );
    }

    await HapticEngine.medium();
    state = state.copyWith(actionFeedback: 'Sending WoL Packet...');

    final success = await WolEngine.sendMagicPacket(mac, targetIp: host);
    if (success) {
      await HapticEngine.success();
      state = state.copyWith(actionFeedback: '⚡ WoL Packet Sent!');
    } else {
      await HapticEngine.error();
      state = state.copyWith(actionFeedback: 'Failed to send WoL packet');
    }
    return success;
  }

  Future<bool> sendWakeOnLan(String macAddress) => wakePc(macAddress);

  Future<String?> getSavedMacAddress() => _tokenStorage.getPairedMac();

  void setVolume(int level) {
    final clamped = level.clamp(0, 100);
    _lastUserVolumeChangeTime = DateTime.now().millisecondsSinceEpoch;
    state = state.copyWith(volume: clamped, isMuted: false);

    _volumeDebouncer.run(() {
      final env = MessageEnvelope.setVolume(clamped);
      _wsClient.send(env);
    });
  }

  void toggleMute() {
    HapticEngine.medium();
    final newMute = !state.isMuted;
    state = state.copyWith(isMuted: newMute);

    final env = MessageEnvelope.toggleMute();
    _wsClient.send(env);
  }

  Future<void> toggleAutoLock(bool enabled, {int? timeoutSec}) async {
    _autoLockUserOverridden = true;
    HapticEngine.medium();
    state = state.copyWith(isAutoLockArmed: enabled);
    await _tokenStorage.setAutoLockArmed(enabled);

    final effectiveTimeout = (timeoutSec ?? _getAutoLockTimeoutSec()).clamp(1, 3600);
    final env = MessageEnvelope.armAutoLock(
      enabled: enabled,
      timeoutSec: effectiveTimeout,
    );
    _wsClient.send(env);
  }

  /// Syncs an updated auto-lock timeout to the PC host if auto-lock is currently armed.
  Future<void> syncAutoLockTimeout(int timeoutSec) async {
    if (!state.isAutoLockArmed) return;
    final effectiveTimeout = timeoutSec.clamp(1, 3600);
    final env = MessageEnvelope.armAutoLock(
      enabled: true,
      timeoutSec: effectiveTimeout,
    );
    _wsClient.send(env);
  }

  // --- Virtual Stream Deck & Process Actions ---

  Future<void> launchApp(String appId) async {
    await HapticEngine.medium();
    state = state.copyWith(actionFeedback: 'Launching $appId...');
    final env = MessageEnvelope.launchApp(appId);
    _wsClient.send(env);
  }

  Future<void> sendKeyShortcut(String key, {List<String> modifiers = const []}) async {
    await HapticEngine.light();
    final env = MessageEnvelope.keyboardKey(key, modifiers: modifiers);
    _wsClient.send(env);
  }

  Future<List<Map<String, dynamic>>> fetchWindowList() async {
    try {
      final env = MessageEnvelope.getWindowList();
      final response = await _wsClient.sendRequest(env, timeout: const Duration(seconds: 3));
      if (response != null && response.isAck) {
        final list = response.payload['windows'];
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (e) {
      debugPrint('[DashboardController] fetchWindowList error: $e');
    }
    return [];
  }

  Future<bool> focusWindow(int windowId) async {
    await HapticEngine.selection();
    try {
      final env = MessageEnvelope.focusWindow(windowId);
      final response = await _wsClient.sendRequest(env, timeout: const Duration(seconds: 2));
      return response != null && response.isAck && response.payload['success'] == true;
    } catch (e) {
      debugPrint('[DashboardController] focusWindow error: $e');
      return false;
    }
  }

  Future<void> disconnect() async {
    _screenPreviewTimer?.cancel();
    if (_wsClient.isAuthenticated && state.isAutoLockArmed) {
      _wsClient.send(MessageEnvelope.armAutoLock(enabled: false));
    }
    await _wsClient.disconnect();
  }

  void mediaSeekTo(double positionSeconds) {
    final clamped = positionSeconds < 0 ? 0.0 : positionSeconds;
    HapticEngine.sliderTick();
    if (state.mediaInfo != null) {
      final m = state.mediaInfo!;
      state = state.copyWith(
        mediaInfo: MediaInfo(
          title: m.title,
          artist: m.artist,
          album: m.album,
          sourceApp: m.sourceApp,
          playbackStatus: m.playbackStatus,
          position: clamped,
          duration: m.duration,
          thumbnailBase64: m.thumbnailBase64,
        ),
      );
    }
    _wsClient.send(MessageEnvelope.mediaSeekTo(clamped));
  }

  void mediaCycleRepeat() {
    HapticEngine.tileTap();
    if (state.mediaInfo != null) {
      final m = state.mediaInfo!;
      final nextMode = switch (m.repeatMode) {
        'none' => 'list',
        'list' => 'track',
        _ => 'none',
      };
      state = state.copyWith(
        mediaInfo: MediaInfo(
          title: m.title,
          artist: m.artist,
          album: m.album,
          sourceApp: m.sourceApp,
          playbackStatus: m.playbackStatus,
          position: m.position,
          duration: m.duration,
          thumbnailBase64: m.thumbnailBase64,
          repeatMode: nextMode,
          isShuffle: m.isShuffle,
        ),
      );
    }
    _wsClient.send(MessageEnvelope.mediaRepeat());
  }

  void mediaToggleShuffle() {
    HapticEngine.tileTap();
    if (state.mediaInfo != null) {
      final m = state.mediaInfo!;
      state = state.copyWith(
        mediaInfo: MediaInfo(
          title: m.title,
          artist: m.artist,
          album: m.album,
          sourceApp: m.sourceApp,
          playbackStatus: m.playbackStatus,
          position: m.position,
          duration: m.duration,
          thumbnailBase64: m.thumbnailBase64,
          repeatMode: m.repeatMode,
          isShuffle: !m.isShuffle,
        ),
      );
    }
    _wsClient.send(MessageEnvelope.mediaShuffle());
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _telemetrySub?.cancel();
    _errorSub?.cancel();
    _countdownTimer?.cancel();
    _screenPreviewTimer?.cancel();
    _volumeDebouncer.cancel();
    super.dispose();
  }
}

final dashboardControllerProvider =
    StateNotifierProvider<DashboardController, DashboardState>((ref) {
  final wsClient = ref.watch(webSocketClientProvider);
  final storage = ref.watch(tokenStorageProvider);

  final controller = DashboardController(
    wsClient: wsClient,
    tokenStorage: storage,
    getStreamFps: () => ref.read(settingsControllerProvider).streamFps,
    getAutoLockTimeoutSec: () =>
        ref.read(settingsControllerProvider).autoLockTimeoutSec,
  );

  // If auto-lock is already armed and user changes the timeout in Settings, sync immediately with PC.
  ref.listen<int>(
    settingsControllerProvider.select((s) => s.autoLockTimeoutSec),
    (prev, next) {
      if (prev != null && prev != next) {
        controller.syncAutoLockTimeout(next);
      }
    },
  );

  // Sync live PC control state (media, thumbnail, volume, timer) out to Android Home Widgets.
  controller.addListener((dashState) {
    final media = dashState.mediaInfo;
    final sched = dashState.scheduledPower;
    HomeWidgetService.syncState(
      hostName: dashState.hostName,
      isOnline: dashState.connectionState == WsConnectionState.authenticated,
      volume: dashState.volume,
      isMuted: dashState.isMuted,
      isPlaying: media?.playbackStatus.toLowerCase() == 'playing',
      mediaTitle: media?.title ?? '',
      mediaArtist: media?.artist ?? '',
      mediaSource: media?.sourceApp ?? '',
      mediaThumbBase64: media?.thumbnailBase64,
      timerActive: sched?.isActive ?? false,
      timerMode: sched?.mode ?? '',
      timerRemainingSec: sched?.remainingSeconds ?? 0,
      timerTargetEpoch: sched?.targetTime ?? 0,
    );
  });

  return controller;
});
