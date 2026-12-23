import 'dart:convert';
import 'package:uuid/uuid.dart';

/// Message types matching the Go backend protocol contract.
class MessageType {
  static const String command = 'COMMAND';
  static const String ack = 'ACK';
  static const String telemetry = 'TELEMETRY';
  static const String heartbeat = 'HEARTBEAT';
  static const String error = 'ERROR';
}

/// Topics representing functional domains.
class Topic {
  static const String auth = 'auth';
  static const String system = 'system';
  static const String audio = 'audio';
  static const String media = 'media';
  static const String process = 'process';
  static const String session = 'session';
  static const String telemetry = 'telemetry';
  static const String input = 'input';
  static const String clipboard = 'clipboard';
}

/// Actions representing specific operations.
class Action {
  static const String pair = 'pair';
  static const String authenticate = 'authenticate';
  static const String spakeInit = 'spake_init';
  static const String spakeRespond = 'spake_respond';
  static const String spakeConfirm = 'spake_confirm';
  static const String powerLock = 'power_lock';
  static const String powerSleep = 'power_sleep';
  static const String powerShutdown = 'power_shutdown';
  static const String schedulePower = 'schedule_power';
  static const String cancelScheduledPower = 'cancel_scheduled_power';
  static const String getScheduledPower = 'get_scheduled_power';
  static const String getScreenPreview = 'get_screen_preview';

  static const String setVolume = 'set_volume';
  static const String getVolume = 'get_volume';
  static const String toggleMute = 'toggle_mute';
  static const String getAudioDevices = 'get_audio_devices';
  static const String setAudioDevice = 'set_audio_device';

  static const String mediaPlayPause = 'media_play_pause';
  static const String mediaNext = 'media_next';
  static const String mediaPrev = 'media_prev';
  static const String mediaSeekForward = 'media_seek_forward';
  static const String mediaSeekBackward = 'media_seek_backward';
  static const String mediaSeekTo = 'media_seek_to';
  static const String mediaRepeat = 'media_repeat';
  static const String mediaShuffle = 'media_shuffle';
  static const String mediaStop = 'media_stop';
  static const String getMediaInfo = 'get_media_info';

  // Input Actions
  static const String mouseMove = 'mouse_move';
  static const String mouseClick = 'mouse_click';
  static const String mouseDown = 'mouse_down';
  static const String mouseUp = 'mouse_up';
  static const String mouseScroll = 'mouse_scroll';
  static const String keyboardType = 'keyboard_type';
  static const String keyboardKey = 'keyboard_key';

  // Clipboard Actions
  static const String setClipboard = 'set_clipboard';
  static const String getClipboard = 'get_clipboard';
  static const String setClipboardImage = 'set_clipboard_image';
  static const String getScreenshot = 'get_screenshot';

  // Process & Window Management
  static const String launchApp = 'launch_app';
  static const String getWindowList = 'get_window_list';
  static const String focusWindow = 'focus_window';

  static const String armAutoLock = 'arm_autolock';
  static const String heartbeat = 'heartbeat';
  static const String systemStats = 'system_stats';
  static const String kicked = 'kicked';
}

/// Standard error codes matching the tech spec.
class ErrorCodes {
  static const String authInvalidPin = 'ERR_AUTH_INVALID_PIN';
  static const String authTokenExpired = 'ERR_AUTH_TOKEN_EXPIRED';
  static const String authInvalidToken = 'ERR_AUTH_INVALID_TOKEN';
  static const String kicked = 'ERR_KICKED';
  static const String authRequired = 'ERR_AUTH_REQUIRED';
  static const String permissionDenied = 'ERR_PERMISSION_DENIED';
  static const String cmdNotSupported = 'ERR_CMD_NOT_SUPPORTED';
  static const String execFailed = 'ERR_EXEC_FAILED';
  static const String rateLimited = 'ERR_RATE_LIMITED';
  static const String badRequest = 'ERR_BAD_REQUEST';
}

/// Standard Message Envelope for all bi-directional WebSocket communication.
class MessageEnvelope {
  final String version;
  final String id;
  final String type;
  final String topic;
  final String action;
  final Map<String, dynamic> payload;
  final int timestamp;
  final int? seq;

  MessageEnvelope({
    this.version = '1.0',
    String? id,
    required this.type,
    required this.topic,
    required this.action,
    Map<String, dynamic>? payload,
    int? timestamp,
    this.seq,
  })  : id = id ?? const Uuid().v4(),
        payload = payload ?? const {},
        timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;

  /// Parse from JSON map.
  factory MessageEnvelope.fromJson(Map<String, dynamic> json) {
    return MessageEnvelope(
      version: json['version'] as String? ?? '1.0',
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? '',
      topic: json['topic'] as String? ?? '',
      action: json['action'] as String? ?? '',
      payload: (json['payload'] is Map<String, dynamic>)
          ? json['payload'] as Map<String, dynamic>
          : <String, dynamic>{},
      timestamp: json['timestamp'] as int? ?? 0,
      seq: json['seq'] as int?,
    );
  }

  /// Parse from raw JSON string.
  factory MessageEnvelope.fromRawJson(String str) {
    return MessageEnvelope.fromJson(json.decode(str) as Map<String, dynamic>);
  }

  /// Convert to JSON map.
  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'version': version,
      'id': id,
      'type': type,
      'topic': topic,
      'action': action,
      'payload': payload,
      'timestamp': timestamp,
    };
    if (seq != null) {
      map['seq'] = seq;
    }
    return map;
  }

  MessageEnvelope copyWith({
    String? version,
    String? id,
    String? type,
    String? topic,
    String? action,
    Map<String, dynamic>? payload,
    int? timestamp,
    int? seq,
  }) {
    return MessageEnvelope(
      version: version ?? this.version,
      id: id ?? this.id,
      type: type ?? this.type,
      topic: topic ?? this.topic,
      action: action ?? this.action,
      payload: payload ?? this.payload,
      timestamp: timestamp ?? this.timestamp,
      seq: seq ?? this.seq,
    );
  }

  /// Convert to raw JSON string.
  String toRawJson() => json.encode(toJson());

  // --- Convenience Factory Constructors ---

  factory MessageEnvelope.command({
    required String topic,
    required String action,
    Map<String, dynamic>? payload,
    int? seq,
  }) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: topic,
      action: action,
      payload: payload,
      seq: seq,
    );
  }

  factory MessageEnvelope.pair(
    String pin, {
    String? clientName,
    String? os,
    String? clientDeviceId,
  }) {
    final payload = <String, dynamic>{'pin': pin};
    if (clientName != null && clientName.isNotEmpty) {
      payload['client_name'] = clientName;
    }
    if (os != null && os.isNotEmpty) {
      payload['os'] = os;
    }
    if (clientDeviceId != null && clientDeviceId.isNotEmpty) {
      payload['client_device_id'] = clientDeviceId;
    }
    return MessageEnvelope.command(
      topic: Topic.auth,
      action: Action.pair,
      payload: payload,
    );
  }

  factory MessageEnvelope.spakeInit({required String shareA}) {
    return MessageEnvelope.command(
      topic: Topic.auth,
      action: Action.spakeInit,
      payload: {'shareA': shareA},
    );
  }

  factory MessageEnvelope.spakeConfirm({
    required String confirmA,
    String? clientName,
    String? os,
    String? clientDeviceId,
  }) {
    final payload = <String, dynamic>{'confirmA': confirmA};
    if (clientName != null && clientName.isNotEmpty) {
      payload['client_name'] = clientName;
    }
    if (os != null && os.isNotEmpty) {
      payload['os'] = os;
    }
    if (clientDeviceId != null && clientDeviceId.isNotEmpty) {
      payload['client_device_id'] = clientDeviceId;
    }
    return MessageEnvelope.command(
      topic: Topic.auth,
      action: Action.spakeConfirm,
      payload: payload,
    );
  }

  factory MessageEnvelope.authenticate(String token) {
    return MessageEnvelope.command(
      topic: Topic.auth,
      action: Action.authenticate,
      payload: {'token': token},
    );
  }

  factory MessageEnvelope.powerLock() {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.powerLock,
    );
  }

  factory MessageEnvelope.powerSleep() {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.powerSleep,
    );
  }

  factory MessageEnvelope.powerShutdown({int delaySeconds = 0, bool force = false}) {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.powerShutdown,
      payload: {
        'delay_seconds': delaySeconds,
        'force': force,
      },
    );
  }

  factory MessageEnvelope.schedulePower({required String mode, required int durationSeconds}) {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.schedulePower,
      payload: {
        'mode': mode,
        'duration_seconds': durationSeconds,
      },
    );
  }

  factory MessageEnvelope.cancelScheduledPower() {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.cancelScheduledPower,
    );
  }

  factory MessageEnvelope.getScreenPreview() {
    return MessageEnvelope.command(
      topic: Topic.system,
      action: Action.getScreenPreview,
    );
  }

  factory MessageEnvelope.setVolume(int level, {int? seq}) {
    return MessageEnvelope.command(
      topic: Topic.audio,
      action: Action.setVolume,
      payload: {'level': level},
      seq: seq,
    );
  }

  factory MessageEnvelope.getVolume() {
    return MessageEnvelope.command(
      topic: Topic.audio,
      action: Action.getVolume,
    );
  }

  factory MessageEnvelope.toggleMute() {
    return MessageEnvelope.command(
      topic: Topic.audio,
      action: Action.toggleMute,
    );
  }

  factory MessageEnvelope.getAudioDevices() {
    return MessageEnvelope.command(
      topic: Topic.audio,
      action: Action.getAudioDevices,
    );
  }

  factory MessageEnvelope.setAudioDevice(String deviceId) {
    return MessageEnvelope.command(
      topic: Topic.audio,
      action: Action.setAudioDevice,
      payload: {'device_id': deviceId},
    );
  }

  // --- Media & YouTube Factories ---

  factory MessageEnvelope.mediaPlayPause() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaPlayPause,
    );
  }

  factory MessageEnvelope.mediaNext() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaNext,
    );
  }

  factory MessageEnvelope.mediaPrev() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaPrev,
    );
  }

  factory MessageEnvelope.mediaSeekForward({int seconds = 5}) {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaSeekForward,
      payload: {'seconds': seconds},
    );
  }

  factory MessageEnvelope.mediaSeekBackward({int seconds = 5}) {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaSeekBackward,
      payload: {'seconds': seconds},
    );
  }

  factory MessageEnvelope.mediaSeekTo(double positionSeconds) {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaSeekTo,
      payload: {'position': positionSeconds},
    );
  }

  factory MessageEnvelope.mediaRepeat() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaRepeat,
    );
  }

  factory MessageEnvelope.mediaShuffle() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaShuffle,
    );
  }

  factory MessageEnvelope.mediaStop() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.mediaStop,
    );
  }

  factory MessageEnvelope.getMediaInfo() {
    return MessageEnvelope.command(
      topic: Topic.media,
      action: Action.getMediaInfo,
    );
  }

  factory MessageEnvelope.armAutoLock({required bool enabled, int timeoutSec = 10}) {
    return MessageEnvelope.command(
      topic: Topic.session,
      action: Action.armAutoLock,
      payload: {
        'enabled': enabled,
        'timeout_sec': timeoutSec,
      },
    );
  }

  factory MessageEnvelope.heartbeat() {
    return MessageEnvelope(
      type: MessageType.heartbeat,
      topic: Topic.session,
      action: Action.heartbeat,
    );
  }

  factory MessageEnvelope.mouseMove(double dx, double dy) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.mouseMove,
      payload: {'dx': dx, 'dy': dy},
    );
  }

  factory MessageEnvelope.mouseClick(String button, {bool isDouble = false}) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.mouseClick,
      payload: {'button': button, 'double': isDouble},
    );
  }

  factory MessageEnvelope.mouseDown([String button = 'left']) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.mouseDown,
      payload: {'button': button},
    );
  }

  factory MessageEnvelope.mouseUp([String button = 'left']) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.mouseUp,
      payload: {'button': button},
    );
  }

  factory MessageEnvelope.mouseScroll(double dy) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.mouseScroll,
      payload: {'dy': dy},
    );
  }

  factory MessageEnvelope.keyboardText(String text) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.keyboardType,
      payload: {'text': text},
    );
  }

  factory MessageEnvelope.keyboardKey(String key, {List<String> modifiers = const []}) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.input,
      action: Action.keyboardKey,
      payload: {'key': key, 'modifiers': modifiers},
    );
  }

  factory MessageEnvelope.setClipboard(String text) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.clipboard,
      action: Action.setClipboard,
      payload: {'text': text},
    );
  }

  factory MessageEnvelope.getClipboard() {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.clipboard,
      action: Action.getClipboard,
    );
  }

  factory MessageEnvelope.setClipboardImage(String base64Image) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.clipboard,
      action: Action.setClipboardImage,
      payload: {'image_base64': base64Image},
    );
  }

  factory MessageEnvelope.getScreenshot() {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.clipboard,
      action: Action.getScreenshot,
    );
  }

  factory MessageEnvelope.launchApp(String appId) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.process,
      action: Action.launchApp,
      payload: {'app_id': appId},
    );
  }

  factory MessageEnvelope.getWindowList() {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.process,
      action: Action.getWindowList,
    );
  }

  factory MessageEnvelope.focusWindow(int windowId) {
    return MessageEnvelope(
      type: MessageType.command,
      topic: Topic.process,
      action: Action.focusWindow,
      payload: {'id': windowId},
    );
  }

  bool get isAck => type == MessageType.ack;
  bool get isError => type == MessageType.error;
  bool get isTelemetry => type == MessageType.telemetry;
  bool get isKicked =>
      action == Action.kicked ||
      payload['code'] == ErrorCodes.kicked ||
      (isError && payload['code'] == ErrorCodes.kicked);

  SystemStats? extractTelemetryStats() {
    if (topic == Topic.telemetry && action == Action.systemStats) {
      return SystemStats.fromJson(payload);
    }
    return null;
  }

  AuthResult? extractAuthResult() {
    if (topic == Topic.auth) {
      if (type == MessageType.ack) {
        return AuthResult(
          success: payload['success'] as bool? ?? true,
          token: payload['token'] as String?,
          expiresIn: payload['expires_in'] as int?,
          message: payload['message'] as String?,
          mac: payload['mac'] as String?,
          hostName: (payload['host_name'] ?? payload['hostname']) as String?,
        );
      } else if (type == MessageType.error) {
        return AuthResult(
          success: false,
          errorCode: payload['code'] as String?,
          message: payload['message'] as String?,
        );
      }
    }
    return null;
  }
}

class MediaInfo {
  final String title;
  final String artist;
  final String album;
  final String sourceApp;
  final String playbackStatus;
  final double position;
  final double duration;
  final String? thumbnailBase64;
  final String repeatMode;
  final bool isShuffle;

  const MediaInfo({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.sourceApp = '',
    this.playbackStatus = '',
    this.position = 0.0,
    this.duration = 0.0,
    this.thumbnailBase64,
    this.repeatMode = 'none',
    this.isShuffle = false,
  });

  factory MediaInfo.fromJson(Map<String, dynamic> json) {
    return MediaInfo(
      title: json['title'] as String? ?? '',
      artist: json['artist'] as String? ?? '',
      album: json['album'] as String? ?? '',
      sourceApp: json['source_app'] as String? ?? '',
      playbackStatus: json['playback_status'] as String? ?? '',
      position: (json['position'] as num?)?.toDouble() ?? 0.0,
      duration: (json['duration'] as num?)?.toDouble() ?? 0.0,
      thumbnailBase64: json['thumbnail_base64'] as String?,
      repeatMode: json['repeat_mode'] as String? ?? 'none',
      isShuffle: json['is_shuffle'] as bool? ?? false,
    );
  }
}

class SystemStats {
  final String? hostName;
  final double cpu;
  final double ram;
  final String activeApp;
  final int volume;
  final bool isMuted;
  final String? currentAudioDevice;
  final MediaInfo? mediaInfo;
  final ScheduledPowerState? scheduledPower;

  const SystemStats({
    this.hostName,
    this.cpu = 0.0,
    this.ram = 0.0,
    this.activeApp = '',
    this.volume = 50,
    this.isMuted = false,
    this.currentAudioDevice,
    this.mediaInfo,
    this.scheduledPower,
  });

  factory SystemStats.fromJson(Map<String, dynamic> json) {
    return SystemStats(
      hostName: (json['host_name'] ?? json['hostname']) as String?,
      cpu: (json['cpu'] as num?)?.toDouble() ?? 0.0,
      ram: (json['ram'] as num?)?.toDouble() ?? 0.0,
      activeApp: json['active_app'] as String? ?? '',
      volume: (json['volume'] as num?)?.toInt() ?? 50,
      isMuted: json['is_muted'] as bool? ?? false,
      currentAudioDevice: json['current_audio_device'] as String?,
      mediaInfo: json['media_info'] != null
          ? MediaInfo.fromJson(json['media_info'] as Map<String, dynamic>)
          : null,
      scheduledPower: json['scheduled_power'] != null
          ? ScheduledPowerState.fromJson(json['scheduled_power'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ScheduledPowerState {
  final bool isActive;
  final String mode;
  final int remainingSeconds;
  final int totalSeconds;
  final int targetTime;

  const ScheduledPowerState({
    this.isActive = false,
    this.mode = '',
    this.remainingSeconds = 0,
    this.totalSeconds = 0,
    this.targetTime = 0,
  });

  double get progressRatio {
    if (totalSeconds <= 0) return 0.0;
    return (remainingSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  factory ScheduledPowerState.fromJson(Map<String, dynamic> json) {
    final rem = (json['remaining_seconds'] as num?)?.toInt() ?? 0;
    final tot = (json['total_seconds'] as num?)?.toInt() ?? rem;
    return ScheduledPowerState(
      isActive: json['is_active'] as bool? ?? false,
      mode: json['mode'] as String? ?? '',
      remainingSeconds: rem,
      totalSeconds: tot,
      targetTime: (json['target_time'] as num?)?.toInt() ?? 0,
    );
  }
}

class AudioOutputDevice {
  final String id;
  final String name;
  final bool isDefault;

  const AudioOutputDevice({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  factory AudioOutputDevice.fromJson(Map<String, dynamic> json) {
    return AudioOutputDevice(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Audio Output',
      isDefault: json['is_default'] as bool? ?? false,
    );
  }
}

class AuthResult {
  final bool success;
  final String? token;
  final int? expiresIn;
  final String? errorCode;
  final String? message;
  final String? mac;
  final String? hostName;

  const AuthResult({
    required this.success,
    this.token,
    this.expiresIn,
    this.errorCode,
    this.message,
    this.mac,
    this.hostName,
  });
}
