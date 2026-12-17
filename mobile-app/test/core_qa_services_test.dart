import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/network/protocol_envelope.dart';
import 'package:pc_controller_mobile/core/network/websocket_client.dart';
import 'package:pc_controller_mobile/core/utils/haptic_engine.dart';
import 'package:pc_controller_mobile/core/utils/screen_awake_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deviceChannel = MethodChannel('com.pccontroller/device');
  final List<MethodCall> hapticCalls = [];
  final List<MethodCall> deviceCalls = [];

  setUp(() {
    hapticCalls.clear();
    deviceCalls.clear();
    HapticEngine.setIntensity('medium');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        hapticCalls.add(call);
      }
      return null;
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, (call) async {
      deviceCalls.add(call);
      return call.arguments;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, null);
    HapticEngine.setIntensity('medium');
  });

  group('HapticEngine intensity gating', () {
    test('intensity "off" suppresses all haptic feedback calls', () async {
      HapticEngine.setIntensity('off');
      expect(HapticEngine.intensity, equals('off'));

      await HapticEngine.light();
      await HapticEngine.medium();
      await HapticEngine.heavy();
      await HapticEngine.selection();
      await HapticEngine.success();
      await HapticEngine.error();

      expect(hapticCalls, isEmpty);
    });

    test('intensity "light" scales down haptic calls', () async {
      HapticEngine.setIntensity('light');
      expect(HapticEngine.intensity, equals('light'));

      await HapticEngine.light();
      await HapticEngine.medium();
      await HapticEngine.heavy();
      await HapticEngine.selection();

      expect(
        hapticCalls.map((c) => c.arguments).toList(),
        equals([
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.selectionClick',
        ]),
      );
    });

    test('intensity "medium" uses standard haptic mapping', () async {
      HapticEngine.setIntensity('medium');

      await HapticEngine.light();
      await HapticEngine.medium();
      await HapticEngine.heavy();
      await HapticEngine.selection();

      expect(
        hapticCalls.map((c) => c.arguments).toList(),
        equals([
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.heavyImpact',
          'HapticFeedbackType.selectionClick',
        ]),
      );
    });

    test('intensity "heavy" amplifies haptic calls including triple-pulse error', () async {
      HapticEngine.setIntensity('heavy');

      await HapticEngine.light();
      await HapticEngine.medium();
      await HapticEngine.heavy();
      await HapticEngine.selection();
      await HapticEngine.error();

      expect(
        hapticCalls.map((c) => c.arguments).toList(),
        equals([
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.heavyImpact',
          null, // HapticFeedback.vibrate()
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.heavyImpact',
          'HapticFeedbackType.heavyImpact',
          null, // third pulse vibrate()
        ]),
      );
    });

    test('invalid intensity falls back to "medium"', () {
      HapticEngine.setIntensity('turbo_invalid');
      expect(HapticEngine.intensity, equals('medium'));
    });
  });

  group('ScreenAwakeService native MethodChannel', () {
    test('invokes com.pccontroller/device setKeepScreenOn with bool arg', () async {
      await ScreenAwakeService.setKeepScreenOn(true);
      expect(ScreenAwakeService.isEnabled, isTrue);
      expect(deviceCalls.length, equals(1));
      expect(deviceCalls.first.method, equals('setKeepScreenOn'));
      expect(deviceCalls.first.arguments, isTrue);

      await ScreenAwakeService.setKeepScreenOn(false);
      expect(ScreenAwakeService.isEnabled, isFalse);
      expect(deviceCalls.length, equals(2));
      expect(deviceCalls.last.arguments, isFalse);
    });

    test('safely catches MissingPluginException when handler is absent', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deviceChannel, null);

      await expectLater(
        ScreenAwakeService.setKeepScreenOn(true),
        completes,
      );
      expect(ScreenAwakeService.isEnabled, isTrue);
    });
  });

  group('WebSocketClient serverErrorStream & autoReconnect', () {
    test('emits server message for ERR_PERMISSION_DENIED and ERR_CMD_NOT_SUPPORTED', () async {
      final wsClient = WebSocketClient();
      final errors = <String>[];
      final sub = wsClient.serverErrorStream.listen(errors.add);

      // 1. Permission denied with server-provided message
      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'err-1',
        'type': MessageType.error,
        'topic': Topic.input,
        'action': Action.keyboardKey,
        'payload': {
          'code': ErrorCodes.permissionDenied,
          'message': 'Windows key shortcuts are disabled on PC host.',
        },
        'timestamp': 1700000001,
      }));

      // 2. Permission denied without message -> friendly fallback
      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'err-2',
        'type': MessageType.error,
        'topic': Topic.clipboard,
        'action': Action.setClipboard,
        'payload': {
          'code': ErrorCodes.permissionDenied,
        },
        'timestamp': 1700000002,
      }));

      // 3. Unsupported command without message -> friendly fallback
      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'err-3',
        'type': MessageType.error,
        'topic': Topic.system,
        'action': 'custom_cmd',
        'payload': {
          'code': ErrorCodes.cmdNotSupported,
        },
        'timestamp': 1700000003,
      }));

      // 4. Normal ACK should NOT emit on serverErrorStream
      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'ack-1',
        'type': MessageType.ack,
        'topic': Topic.audio,
        'action': Action.setVolume,
        'payload': {'ok': true},
        'timestamp': 1700000004,
      }));

      await Future<void>.delayed(Duration.zero);

      expect(errors.length, equals(3));
      expect(errors[0], equals('Windows key shortcuts are disabled on PC host.'));
      expect(errors[1], contains('Permission denied'));
      expect(errors[2], contains('custom_cmd'));

      await sub.cancel();
      wsClient.dispose();
    });

    test('ERR_KICKED routes to kickedStream and does not emit on serverErrorStream', () async {
      final wsClient = WebSocketClient();
      final errors = <String>[];
      final kicks = <String>[];
      final errSub = wsClient.serverErrorStream.listen(errors.add);
      final kickSub = wsClient.kickedStream.listen(kicks.add);

      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'kick-1',
        'type': MessageType.error,
        'topic': Topic.auth,
        'action': Action.kicked,
        'payload': {
          'code': ErrorCodes.kicked,
          'message': 'Revoked by host',
        },
        'timestamp': 1700000010,
      }));

      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(errors, isEmpty);
      expect(kicks, equals(['Revoked by host']));

      await errSub.cancel();
      await kickSub.cancel();
      wsClient.dispose();
    });

    test('setAutoReconnect dynamically updates autoReconnect flag', () {
      final wsClient = WebSocketClient();
      expect(wsClient.autoReconnect, isTrue);

      wsClient.setAutoReconnect(false);
      expect(wsClient.autoReconnect, isFalse);

      wsClient.setAutoReconnect(true);
      expect(wsClient.autoReconnect, isTrue);

      wsClient.dispose();
    });
  });
}
