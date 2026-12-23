import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pc_controller_mobile/app.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/utils/haptic_engine.dart';

class TrackpadState {
  final double sensitivity;
  final bool isScrolling;
  final String? lastStatus;

  const TrackpadState({
    this.sensitivity = 1.6,
    this.isScrolling = false,
    this.lastStatus,
  });

  TrackpadState copyWith({
    double? sensitivity,
    bool? isScrolling,
    String? lastStatus,
  }) {
    return TrackpadState(
      sensitivity: sensitivity ?? this.sensitivity,
      isScrolling: isScrolling ?? this.isScrolling,
      lastStatus: lastStatus ?? this.lastStatus,
    );
  }
}

class TrackpadController extends StateNotifier<TrackpadState> {
  final WebSocketClient _wsClient;
  RawDatagramSocket? _udpSocket;
  InternetAddress? _targetAddress;
  int _targetUdpPort = 8081;
  double _accumulatedDx = 0;
  double _accumulatedDy = 0;
  Timer? _moveThrottleTimer;

  TrackpadController(this._wsClient) : super(const TrackpadState()) {
    _initUdpSocket();
  }

  Future<void> _initUdpSocket() async {
    try {
      final host = _wsClient.currentHost;
      if (host != null && host.isNotEmpty) {
        final addresses = await InternetAddress.lookup(host);
        if (addresses.isNotEmpty) {
          _targetAddress = addresses.first;
        }
      }
      _udpSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    } catch (_) {}
  }

  void setSensitivity(double value) {
    state = state.copyWith(sensitivity: value);
  }

  /// Non-linear ballistic acceleration curve:
  /// Δ_out = sign(Δ) * |Δ|^1.35 * multiplier
  double _applyBallistics(double delta, double sensitivity) {
    if (delta == 0) return 0;
    final sign = delta.sign;
    final abs = delta.abs();
    final accelerated = math.pow(abs, 1.35) * sensitivity;
    return sign * accelerated;
  }

  void onPanUpdate(double dx, double dy) {
    final sens = state.sensitivity;
    _accumulatedDx += _applyBallistics(dx, sens);
    _accumulatedDy += _applyBallistics(dy, sens);

    if (_moveThrottleTimer == null || !_moveThrottleTimer!.isActive) {
      _moveThrottleTimer = Timer(const Duration(milliseconds: 16), () {
        if (_accumulatedDx != 0 || _accumulatedDy != 0) {
          _dispatchMouseMove(_accumulatedDx, _accumulatedDy);
          _accumulatedDx = 0;
          _accumulatedDy = 0;
        }
      });
    }
  }

  void onPanEnd() {
    if (_accumulatedDx != 0 || _accumulatedDy != 0) {
      _dispatchMouseMove(_accumulatedDx, _accumulatedDy);
      _accumulatedDx = 0;
      _accumulatedDy = 0;
    }
  }

  void _dispatchMouseMove(double dx, double dy) {
    // Dispatch over the authenticated TLS WebSocket so Windows Firewall
    // blocking inbound UDP 8081 can never silently drop cursor movement.
    _wsClient.send(MessageEnvelope.mouseMove(dx, dy));
  }

  Future<void> clickLeft({bool isDouble = false}) async {
    await HapticEngine.selection();
    _wsClient.send(MessageEnvelope.mouseClick('left', isDouble: isDouble));
  }

  Future<void> mouseDown([String button = 'left']) async {
    await HapticEngine.light();
    _wsClient.send(MessageEnvelope.mouseDown(button));
  }

  Future<void> mouseUp([String button = 'left']) async {
    _wsClient.send(MessageEnvelope.mouseUp(button));
  }

  Future<void> clickRight() async {
    await HapticEngine.medium();
    _wsClient.send(MessageEnvelope.mouseClick('right'));
  }

  Future<void> clickMiddle() async {
    await HapticEngine.light();
    _wsClient.send(MessageEnvelope.mouseClick('middle'));
  }

  void onScrollUpdate(double dy) {
    // Standardize 2-finger / edge-strip scroll delta over authenticated WebSocket
    final scrollDelta = -dy * 0.08;
    _wsClient.send(MessageEnvelope.mouseScroll(scrollDelta));
  }

  Future<void> sendText(String text) async {
    if (text.isEmpty) return;
    await HapticEngine.light();
    _wsClient.send(MessageEnvelope.keyboardText(text));
  }

  Future<void> sendTextToClipboard(String text) async {
    if (text.isEmpty) return;
    await HapticEngine.success();
    _wsClient.send(MessageEnvelope.setClipboard(text));
    state = state.copyWith(lastStatus: 'Đã gửi vào Clipboard PC!');
  }

  Future<void> sendKey(String key, {List<String> modifiers = const []}) async {
    await HapticEngine.light();
    _wsClient.send(MessageEnvelope.keyboardKey(key, modifiers: modifiers));
  }

  Future<bool> pastePhoneClipboardToPc() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text != null && text.isNotEmpty) {
        await HapticEngine.success();
        _wsClient.send(MessageEnvelope.setClipboard(text));
        state = state.copyWith(lastStatus: 'Đã gửi vào Clipboard PC!');
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<String?> copyPcClipboardToPhone() async {
    try {
      final env = MessageEnvelope.getClipboard();
      final response = await _wsClient.sendCommandWithAck(env, timeout: const Duration(seconds: 3));
      if (response != null && response.payload['text'] != null) {
        final text = response.payload['text'] as String;
        await Clipboard.setData(ClipboardData(text: text));
        await HapticEngine.success();
        state = state.copyWith(lastStatus: 'Copied from PC to phone!');
        return text;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> sendImageBytesToPc(Uint8List bytes) async {
    if (bytes.isEmpty) return false;
    try {
      final env = MessageEnvelope.setClipboardImage(base64Encode(bytes));
      final response = await _wsClient.sendCommandWithAck(
        env,
        timeout: const Duration(seconds: 12),
      );
      if (response != null && response.isAck) {
        await HapticEngine.success();
        state = state.copyWith(lastStatus: 'Đã gửi ảnh vào Clipboard PC!');
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<Uint8List?> capturePcScreenshot() async {
    try {
      final env = MessageEnvelope.getScreenshot();
      final response = await _wsClient.sendCommandWithAck(
        env,
        timeout: const Duration(seconds: 10),
      );
      if (response != null && response.isAck) {
        final dynamic rawData = response.payload['data'] ?? response.payload;
        final b64 = (rawData is Map<String, dynamic>
                ? rawData['image_base64']
                : null) ??
            response.payload['image_base64'];
        if (b64 is String && b64.isNotEmpty) {
          await HapticEngine.success();
          return base64Decode(b64);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> sendEsc() => sendKey('esc');
  Future<void> sendEnter() => sendKey('enter');
  Future<void> sendTab() => sendKey('tab');
  Future<void> sendBackspace() => sendKey('backspace');
  Future<void> sendWin() => sendKey('win');
  Future<void> sendAltTab() => sendKey('tab', modifiers: ['alt']);
  Future<void> sendShowDesktop() => sendKey('d', modifiers: ['win']);
}

final trackpadControllerProvider =
    StateNotifierProvider.autoDispose<TrackpadController, TrackpadState>((ref) {
  final wsClient = ref.watch(webSocketClientProvider);
  return TrackpadController(wsClient);
});
