import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/protocol_envelope.dart';
import '../network/websocket_client.dart';
import '../network/wol_engine.dart';
import '../security/token_storage.dart';

/// Top-level background entry point invoked by Android `HomeWidgetBackgroundReceiver`.
@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  if (uri == null) return;
  await HomeWidgetService.executeBackgroundAction(uri);
}

/// Bridges Flutter state & commands with Android Home Screen Widgets:
/// - `OriginQuickDeckWidgetProvider` (4x2: Lock, Mute, Media, Sleep, Power + Volume)
/// - `OriginPowerWolWidgetProvider` (2x2: WoL, Lock, Sleep, Power)
class HomeWidgetService {
  static const String quickDeckProviderName = 'OriginQuickDeckWidgetProvider';
  static const String powerWolProviderName = 'OriginPowerWolWidgetProvider';

  static const String keyHostName = 'origin_host_name';
  static const String keyIsOnline = 'origin_is_online';
  static const String keyVolume = 'origin_volume';
  static const String keyIsMuted = 'origin_is_muted';
  static const String keyIsPlaying = 'origin_is_playing';
  static const String keyPowerArmed = 'origin_power_armed';
  static const String keyMediaTitle = 'origin_media_title';
  static const String keyMediaArtist = 'origin_media_artist';
  static const String keyMediaSource = 'origin_media_source';
  static const String keyHasThumb = 'origin_has_thumb';
  static const String keyTimerActive = 'origin_timer_active';
  static const String keyTimerMode = 'origin_timer_mode';
  static const String keyTimerRemainingSec = 'origin_timer_remaining_sec';
  static const String keyTimerTargetEpoch = 'origin_timer_target_epoch';

  static const String _keyHost = 'origin_host';
  static const String _keyPort = 'origin_port';
  static const String _keyToken = 'origin_token';
  static const String _keyFingerprint = 'origin_fingerprint';
  static const String _keyMac = 'origin_mac';
  static const String _thumbFileName = 'widget_media_thumb.jpg';

  static const String _prefPowerArmedUntilMs = 'widget_power_armed_until_ms';
  static const int powerConfirmWindowMs = 3500;

  static bool _initialized = false;
  static String? _lastSyncSignature;
  static String? _lastThumbB64;

  /// Syncs paired PC LAN connection credentials so native Android widgets work directly without Flutter.
  static Future<void> syncCredentialsFromStorage(TokenStorage storage) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final host = await storage.getPairedHost();
      final port = await storage.getPairedPort() ?? 8080;
      final token = await storage.getToken();
      final fingerprint = await storage.getPairedFingerprint();
      final mac = await storage.getPairedMac();
      if (host == null || host.isEmpty || token == null || token.isEmpty) return;

      await Future.wait([
        HomeWidget.saveWidgetData<String>(_keyHost, host),
        HomeWidget.saveWidgetData<int>(_keyPort, port),
        HomeWidget.saveWidgetData<String>(_keyToken, token),
        HomeWidget.saveWidgetData<String>(_keyFingerprint, fingerprint ?? ''),
        HomeWidget.saveWidgetData<String>(_keyMac, mac ?? ''),
      ]);
    } catch (e) {
      debugPrint('[HomeWidgetService] syncCredentials skipped: $e');
    }
  }

  /// Registers the Android Home Widget background callback (safe no-op on non-Android/tests).
  static Future<void> initialize() async {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    try {
      await HomeWidget.registerInteractivityCallback(
        homeWidgetBackgroundCallback,
      );
      _initialized = true;
    } catch (e) {
      debugPrint('[HomeWidgetService] init skipped: $e');
    }
  }

  /// Parses an action name from a widget URI such as `pccontrol://widget/lock`.
  static String? parseAction(Uri? uri) {
    if (uri == null) return null;
    if (uri.scheme != 'pccontrol' || uri.host != 'widget') return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return null;
    return segments.first.toLowerCase().trim();
  }

  /// Syncs live PC state (media, thumbnail, volume, timer) to Android Home Widgets.
  static Future<void> syncState({
    required String hostName,
    required bool isOnline,
    required int volume,
    required bool isMuted,
    required bool isPlaying,
    bool powerArmed = false,
    String mediaTitle = '',
    String mediaArtist = '',
    String mediaSource = '',
    String? mediaThumbBase64,
    bool timerActive = false,
    String timerMode = '',
    int timerRemainingSec = 0,
    int timerTargetEpoch = 0,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;

    final clampedVol = volume.clamp(0, 100);
    final timerMinBucket = timerActive ? ((timerRemainingSec + 59) ~/ 60) : 0;
    final thumbSig = mediaThumbBase64 == null
        ? ''
        : '${mediaThumbBase64.length}:${mediaThumbBase64.hashCode}';
    final sig =
        '$hostName|$isOnline|$clampedVol|$isMuted|$isPlaying|$powerArmed|'
        '$mediaTitle|$mediaArtist|$mediaSource|$thumbSig|'
        '$timerActive|$timerMode|$timerMinBucket';
    if (sig == _lastSyncSignature) return;
    _lastSyncSignature = sig;

    try {
      bool hasThumb = mediaThumbBase64 != null && mediaThumbBase64.isNotEmpty;
      if (mediaThumbBase64 != _lastThumbB64) {
        _lastThumbB64 = mediaThumbBase64;
        final dir = await getApplicationSupportDirectory();
        final file = File('${dir.path}/$_thumbFileName');
        if (hasThumb) {
          try {
            await file.writeAsBytes(base64Decode(mediaThumbBase64), flush: true);
          } catch (_) {
            hasThumb = false;
            if (await file.exists()) await file.delete();
          }
        } else if (await file.exists()) {
          await file.delete();
        }
      }

      await Future.wait([
        HomeWidget.saveWidgetData<String>(keyHostName, hostName),
        HomeWidget.saveWidgetData<bool>(keyIsOnline, isOnline),
        HomeWidget.saveWidgetData<int>(keyVolume, clampedVol),
        HomeWidget.saveWidgetData<bool>(keyIsMuted, isMuted),
        HomeWidget.saveWidgetData<bool>(keyIsPlaying, isPlaying),
        HomeWidget.saveWidgetData<bool>(keyPowerArmed, powerArmed),
        HomeWidget.saveWidgetData<String>(keyMediaTitle, mediaTitle),
        HomeWidget.saveWidgetData<String>(keyMediaArtist, mediaArtist),
        HomeWidget.saveWidgetData<String>(keyMediaSource, mediaSource),
        HomeWidget.saveWidgetData<bool>(keyHasThumb, hasThumb),
        HomeWidget.saveWidgetData<bool>(keyTimerActive, timerActive),
        HomeWidget.saveWidgetData<String>(keyTimerMode, timerMode),
        HomeWidget.saveWidgetData<int>(keyTimerRemainingSec, timerRemainingSec),
        HomeWidget.saveWidgetData<int>(keyTimerTargetEpoch, timerTargetEpoch),
      ]);
      await _refreshAllWidgets();
    } catch (e) {
      debugPrint('[HomeWidgetService] syncState skipped: $e');
    }
  }

  static Future<void> _refreshAllWidgets() async {
    try {
      await HomeWidget.updateWidget(androidName: quickDeckProviderName);
      await HomeWidget.updateWidget(androidName: powerWolProviderName);
    } catch (e) {
      debugPrint('[HomeWidgetService] updateWidget skipped: $e');
    }
  }

  /// Double-tap safety gate for the Home Widget `Power` button (3.5s confirmation window).
  /// Returns `true` if Power was already armed (safe to execute shutdown),
  /// or `false` on the first tap (arms Power and prompts confirmation on the widget).
  static Future<bool> checkOrArmPowerConfirmation({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final armedUntil = prefs.getInt(_prefPowerArmedUntilMs) ?? 0;

    if (armedUntil > currentMs) {
      await prefs.remove(_prefPowerArmedUntilMs);
      return true;
    }

    await prefs.setInt(
      _prefPowerArmedUntilMs,
      currentMs + powerConfirmWindowMs,
    );
    return false;
  }

  /// Executes a Home Widget button action in the background isolate.
  static Future<void> executeBackgroundAction(Uri uri) async {
    final action = parseAction(uri);
    if (action == null) return;

    final storage = TokenStorage();

    // Wake-on-LAN uses direct UDP magic packet — no WebSocket needed.
    if (action == 'wol') {
      final mac = await storage.getPairedMac();
      final host = await storage.getPairedHost();
      if (mac != null && mac.isNotEmpty) {
        await WolEngine.sendMagicPacket(mac, targetIp: host);
      }
      return;
    }

    // Power button requires double-tap confirmation within 3.5 seconds.
    if (action == 'power') {
      final confirmed = await checkOrArmPowerConfirmation();
      if (!confirmed) {
        if (!kIsWeb && Platform.isAndroid) {
          await HomeWidget.saveWidgetData<bool>(keyPowerArmed, true);
          await _refreshAllWidgets();
        }
        return;
      }
      if (!kIsWeb && Platform.isAndroid) {
        await HomeWidget.saveWidgetData<bool>(keyPowerArmed, false);
        await _refreshAllWidgets();
      }
    }

    // Optimistic instant widget UI feedback for direct slider seek before opening WebSocket
    int? targetVol;
    if (action == 'vol_set') {
      targetVol = (int.tryParse(uri.queryParameters['v'] ?? '') ?? 50).clamp(0, 100);
      if (!kIsWeb && Platform.isAndroid) {
        await HomeWidget.saveWidgetData<int>(keyVolume, targetVol);
        await HomeWidget.saveWidgetData<bool>(keyIsMuted, targetVol == 0);
        await _refreshAllWidgets();
      }
    }

    // Connect briefly to paired PC host over LAN WebSocket & dispatch command.
    final host = await storage.getPairedHost();
    final port = await storage.getPairedPort() ?? 8080;
    final token = await storage.getToken();
    final fingerprint = await storage.getPairedFingerprint();

    if (host == null || host.isEmpty || token == null || token.isEmpty) {
      return;
    }

    final wsClient = WebSocketClient();
    wsClient.setAutoReconnect(false);

    try {
      final authFuture = wsClient.stateStream
          .firstWhere((s) => s == WsConnectionState.authenticated)
          .timeout(const Duration(seconds: 3));

      await wsClient.connect(
        host: host,
        port: port,
        token: token,
        fingerprint: fingerprint,
        autoReconnect: false,
      );

      if (!wsClient.isAuthenticated) {
        await authFuture;
      }

      switch (action) {
        case 'lock':
          wsClient.send(MessageEnvelope.powerLock());
          break;
        case 'mute':
          final prevMuted =
              (await HomeWidget.getWidgetData<bool>(keyIsMuted)) ?? false;
          wsClient.send(MessageEnvelope.toggleMute());
          await HomeWidget.saveWidgetData<bool>(keyIsMuted, !prevMuted);
          await _refreshAllWidgets();
          break;
        case 'media':
        case 'media_toggle':
          final prevPlaying =
              (await HomeWidget.getWidgetData<bool>(keyIsPlaying)) ?? false;
          wsClient.send(MessageEnvelope.mediaPlayPause());
          await HomeWidget.saveWidgetData<bool>(keyIsPlaying, !prevPlaying);
          await _refreshAllWidgets();
          break;
        case 'sleep':
          wsClient.send(MessageEnvelope.powerSleep());
          break;
        case 'power':
          wsClient.send(
            MessageEnvelope.powerShutdown(delaySeconds: 0, force: false),
          );
          break;
        case 'vol_set':
          if (targetVol != null) {
            wsClient.send(MessageEnvelope.setVolume(targetVol));
          }
          break;
        case 'vol_down':
        case 'vol_up':
          final currentVol =
              (await HomeWidget.getWidgetData<int>(keyVolume)) ?? 50;
          final nextVol =
              (currentVol + (action == 'vol_up' ? 8 : -8)).clamp(0, 100);
          wsClient.send(MessageEnvelope.setVolume(nextVol));
          await HomeWidget.saveWidgetData<int>(keyVolume, nextVol);
          await HomeWidget.saveWidgetData<bool>(keyIsMuted, false);
          await _refreshAllWidgets();
          break;
      }

      // Allow socket flush before closing
      await Future.delayed(const Duration(milliseconds: 180));
    } catch (e) {
      debugPrint('[HomeWidgetService] background action failed ($action): $e');
    } finally {
      await wsClient.disconnect();
      wsClient.dispose();
    }
  }
}
