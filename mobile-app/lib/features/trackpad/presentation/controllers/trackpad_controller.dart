import 'dart:async';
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
  double _accumulatedDx = 0;
  double _accumulatedDy = 0;
  Timer? _moveThrottleTimer;

  TrackpadController(this._wsClient) : super(const TrackpadState());

  void setSensitivity(double value) {
    state = state.copyWith(sensitivity: value);
  }

  void onPanUpdate(double dx, double dy) {
    final sens = state.sensitivity;
    _accumulatedDx += dx * sens;
    _accumulatedDy += dy * sens;

    if (_moveThrottleTimer == null || !_moveThrottleTimer!.isActive) {
      _moveThrottleTimer = Timer(const Duration(milliseconds: 16), () {
        if (_accumulatedDx != 0 || _accumulatedDy != 0) {
          _wsClient.send(MessageEnvelope.mouseMove(_accumulatedDx, _accumulatedDy));
          _accumulatedDx = 0;
          _accumulatedDy = 0;
        }
      });
    }
  }

  void onPanEnd() {
    if (_accumulatedDx != 0 || _accumulatedDy != 0) {
      _wsClient.send(MessageEnvelope.mouseMove(_accumulatedDx, _accumulatedDy));
      _accumulatedDx = 0;
      _accumulatedDy = 0;
    }
  }

  Future<void> clickLeft({bool isDouble = false}) async {
    await HapticEngine.selection();
    _wsClient.send(MessageEnvelope.mouseClick('left', isDouble: isDouble));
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
    // Standardize 2-finger scroll delta
    final scrollDelta = -dy * 0.08;
    _wsClient.send(MessageEnvelope.mouseScroll(scrollDelta));
  }

  Future<void> sendText(String text) async {
    if (text.isEmpty) return;
    await HapticEngine.light();
    _wsClient.send(MessageEnvelope.keyboardText(text));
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
        // Also inject Ctrl+V to paste immediately on PC
        _wsClient.send(MessageEnvelope.keyboardKey('v', modifiers: ['ctrl']));
        state = state.copyWith(lastStatus: 'Clipboard pasted to PC!');
        return true;
      }
    } catch (_) {}
    return false;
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
