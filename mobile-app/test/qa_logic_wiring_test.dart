import 'dart:convert';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pc_controller_mobile/core/network/protocol_envelope.dart';
import 'package:pc_controller_mobile/core/network/websocket_client.dart';
import 'package:pc_controller_mobile/core/security/token_storage.dart';
import 'package:pc_controller_mobile/core/utils/haptic_engine.dart';
import 'package:pc_controller_mobile/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:pc_controller_mobile/features/settings/presentation/controllers/settings_controller.dart';

class _RecordingWebSocketClient extends WebSocketClient {
  final List<MessageEnvelope> sentEnvelopes = [];

  @override
  void send(MessageEnvelope envelope) {
    sentEnvelopes.add(envelope);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deviceChannel = MethodChannel('com.pccontroller/device');
  final List<MethodCall> hapticCalls = [];
  final List<MethodCall> deviceCalls = [];

  setUp(() {
    hapticCalls.clear();
    deviceCalls.clear();
    HapticEngine.setIntensity('medium');
    SharedPreferences.setMockInitialValues({});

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

  group('SettingsController persistence, defaults & side-effect wiring', () {
    test('loads default values and applies initial side effects', () async {
      final wsClient = WebSocketClient();
      final controller = SettingsController(wsClient: wsClient);
      await controller.initialized;

      expect(controller.state.autoReconnect, isTrue);
      expect(controller.state.keepScreenAwake, isFalse);
      expect(controller.state.hapticIntensity, equals('medium'));
      expect(controller.state.autoLockTimeoutSec, equals(10));
      expect(controller.state.biometricLock, isFalse);
      expect(controller.state.streamFps, equals(2));
      expect(controller.state.accentTheme, equals('cyan'));
      expect(controller.state.themeMode, equals('dark'));
      expect(controller.state.flutterThemeMode, equals(ThemeMode.dark));

      expect(HapticEngine.intensity, equals('medium'));
      expect(wsClient.autoReconnect, isTrue);
      expect(deviceCalls.last.method, equals('setKeepScreenOn'));
      expect(deviceCalls.last.arguments, isFalse);

      controller.dispose();
      wsClient.dispose();
    });

    test('loads persisted settings and syncs HapticEngine, ScreenAwakeService, and WebSocketClient', () async {
      SharedPreferences.setMockInitialValues({
        'setting_auto_reconnect': false,
        'setting_keep_awake': true,
        'setting_haptic_intensity': 'off',
        'setting_autolock_timeout': 30,
        'setting_biometric_lock': true,
        'setting_stream_fps': 4,
        'setting_accent_theme': 'emerald',
        'setting_theme_mode': 'light',
      });

      final wsClient = WebSocketClient();
      final controller = SettingsController(wsClient: wsClient);
      await controller.initialized;

      expect(controller.state.autoReconnect, isFalse);
      expect(controller.state.keepScreenAwake, isTrue);
      expect(controller.state.hapticIntensity, equals('off'));
      expect(controller.state.autoLockTimeoutSec, equals(30));
      expect(controller.state.biometricLock, isTrue);
      expect(controller.state.streamFps, equals(4));
      expect(controller.state.accentTheme, equals('emerald'));
      expect(controller.state.themeMode, equals('light'));
      expect(controller.state.flutterThemeMode, equals(ThemeMode.light));

      expect(HapticEngine.intensity, equals('off'));
      expect(wsClient.autoReconnect, isFalse);
      expect(deviceCalls.last.arguments, isTrue);

      controller.dispose();
      wsClient.dispose();
    });

    test('setters persist to SharedPreferences and update live dependencies', () async {
      final wsClient = WebSocketClient();
      final controller = SettingsController(wsClient: wsClient);
      await controller.initialized;

      await controller.setAutoReconnect(false);
      expect(controller.state.autoReconnect, isFalse);
      expect(wsClient.autoReconnect, isFalse);

      await controller.setKeepScreenAwake(true);
      expect(controller.state.keepScreenAwake, isTrue);
      expect(deviceCalls.last.arguments, isTrue);

      hapticCalls.clear();
      await controller.setHapticIntensity('off');
      expect(controller.state.hapticIntensity, equals('off'));
      expect(HapticEngine.intensity, equals('off'));
      // Switching to 'off' must apply before calling HapticEngine.medium(), so 0 calls!
      expect(hapticCalls, isEmpty);

      await controller.setThemeMode('system');
      expect(controller.state.themeMode, equals('system'));
      expect(controller.state.flutterThemeMode, equals(ThemeMode.system));

      await controller.setStreamFps(4);
      await controller.setAutoLockTimeout(60);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('setting_auto_reconnect'), isFalse);
      expect(prefs.getBool('setting_keep_awake'), isTrue);
      expect(prefs.getString('setting_haptic_intensity'), equals('off'));
      expect(prefs.getString('setting_theme_mode'), equals('system'));
      expect(prefs.getInt('setting_stream_fps'), equals(4));
      expect(prefs.getInt('setting_autolock_timeout'), equals(60));

      controller.dispose();
      wsClient.dispose();
    });
  });

  group('DashboardController settings & server error integration', () {
    test('previewFrameDelay scales dynamically with streamFps setting', () {
      int fps = 1;
      final wsClient = _RecordingWebSocketClient();
      final controller = DashboardController(
        wsClient: wsClient,
        tokenStorage: TokenStorage(),
        getStreamFps: () => fps,
      );

      expect(controller.previewFrameDelay, equals(const Duration(milliseconds: 1000)));

      fps = 2;
      expect(controller.previewFrameDelay, equals(const Duration(milliseconds: 500)));

      fps = 4;
      expect(controller.previewFrameDelay, equals(const Duration(milliseconds: 250)));

      // Clamping guard (0 -> 1 FPS, 100 -> 10 FPS)
      fps = 0;
      expect(controller.previewFrameDelay, equals(const Duration(milliseconds: 1000)));

      fps = 100;
      expect(controller.previewFrameDelay, equals(const Duration(milliseconds: 100)));

      controller.dispose();
      wsClient.dispose();
    });

    test('toggleAutoLock sends configured autoLockTimeoutSec to PC host', () async {
      int timeoutSec = 45;
      final wsClient = _RecordingWebSocketClient();
      final controller = DashboardController(
        wsClient: wsClient,
        tokenStorage: TokenStorage(),
        getAutoLockTimeoutSec: () => timeoutSec,
      );

      await controller.toggleAutoLock(true);

      expect(controller.state.isAutoLockArmed, isTrue);
      expect(wsClient.sentEnvelopes.length, equals(1));
      final sent = wsClient.sentEnvelopes.first;
      expect(sent.topic, equals(Topic.session));
      expect(sent.action, equals(Action.armAutoLock));
      expect(sent.payload['enabled'], isTrue);
      expect(sent.payload['timeout_sec'], equals(45));

      timeoutSec = 60;
      await controller.toggleAutoLock(false);
      expect(wsClient.sentEnvelopes.last.payload['enabled'], isFalse);
      expect(wsClient.sentEnvelopes.last.payload['timeout_sec'], equals(60));

      controller.dispose();
      wsClient.dispose();
    });

    test('syncAutoLockTimeout updates PC host only when armed', () async {
      final wsClient = _RecordingWebSocketClient();
      final controller = DashboardController(
        wsClient: wsClient,
        tokenStorage: TokenStorage(),
      );

      // Not armed -> should not send
      await controller.syncAutoLockTimeout(30);
      expect(wsClient.sentEnvelopes, isEmpty);

      // Arm, then sync new timeout -> should send updated timeout
      await controller.toggleAutoLock(true);
      await controller.syncAutoLockTimeout(30);
      expect(wsClient.sentEnvelopes.length, equals(2));
      expect(wsClient.sentEnvelopes.last.payload['enabled'], isTrue);
      expect(wsClient.sentEnvelopes.last.payload['timeout_sec'], equals(30));

      controller.dispose();
      wsClient.dispose();
    });

    test('serverErrorStream updates lastErrorMessage and unique lastErrorTimestamp', () async {
      final wsClient = _RecordingWebSocketClient();
      final controller = DashboardController(
        wsClient: wsClient,
        tokenStorage: TokenStorage(),
      );

      expect(controller.state.lastErrorMessage, isNull);
      expect(controller.state.lastErrorTimestamp, isNull);

      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'perm-1',
        'type': MessageType.error,
        'topic': Topic.clipboard,
        'action': Action.getClipboard,
        'payload': {
          'code': ErrorCodes.permissionDenied,
          'message': 'Clipboard sync is disabled on PC.',
        },
        'timestamp': 1700000100,
      }));

      await Future<void>.delayed(Duration.zero);

      final firstTs = controller.state.lastErrorTimestamp;
      expect(controller.state.lastErrorMessage, equals('Clipboard sync is disabled on PC.'));
      expect(firstTs, isNotNull);

      // Identical consecutive error still gets a strictly newer timestamp so UI can re-toast
      wsClient.handleIncomingMessage(jsonEncode({
        'version': '1.0',
        'id': 'perm-2',
        'type': MessageType.error,
        'topic': Topic.clipboard,
        'action': Action.getClipboard,
        'payload': {
          'code': ErrorCodes.permissionDenied,
          'message': 'Clipboard sync is disabled on PC.',
        },
        'timestamp': 1700000101,
      }));

      await Future<void>.delayed(Duration.zero);

      expect(controller.state.lastErrorTimestamp!.isAfter(firstTs!), isTrue);

      controller.clearLastError();
      expect(controller.state.lastErrorMessage, isNull);
      expect(controller.state.lastErrorTimestamp, isNull);

      controller.dispose();
      wsClient.dispose();
    });
  });
}
