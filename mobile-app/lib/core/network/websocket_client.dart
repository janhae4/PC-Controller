import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../security/spake2p.dart';
import '../security/token_storage.dart';
import '../utils/device_utils.dart';
import 'protocol_envelope.dart';

enum WsConnectionState {
  disconnected,
  connecting,
  connected,
  authenticating,
  authenticated,
  reconnecting,
  error,
  kicked,
}

/// Pure WebSocket Connection Manager handling real-time stream, in-band auth, and fail-safe heartbeats.
class WebSocketClient {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;

  String? _host;
  int? _port;
  String? _token;
  String? _fingerprint;
  bool _useTls = true;
  bool _shouldReconnect = true;
  int _reconnectAttempts = 0;

  WsConnectionState _state = WsConnectionState.disconnected;
  final TokenStorage _tokenStorage;

  WebSocketClient({TokenStorage? tokenStorage})
      : _tokenStorage = tokenStorage ?? TokenStorage();

  // Reactive Stream Controllers
  final _stateController = StreamController<WsConnectionState>.broadcast();
  final _messagesController = StreamController<MessageEnvelope>.broadcast();
  final _telemetryController = StreamController<SystemStats>.broadcast();
  final _responsesController = StreamController<MessageEnvelope>.broadcast();
  final _kickedController = StreamController<String>.broadcast();
  final _serverErrorController = StreamController<String>.broadcast();

  // Pending Completers for request-response pairing (by correlation ID or auth action)
  final Map<String, Completer<MessageEnvelope>> _pendingRequests = {};
  Completer<AuthResult>? _pendingAuthCompleter;

  // Monotonically incrementing sequence counter (Anti-Replay defense)
  int _outgoingSeq = 0;

  Stream<WsConnectionState> get stateStream => _stateController.stream;
  Stream<MessageEnvelope> get messagesStream => _messagesController.stream;
  Stream<SystemStats> get telemetryStream => _telemetryController.stream;
  Stream<MessageEnvelope> get responsesStream => _responsesController.stream;
  Stream<String> get kickedStream => _kickedController.stream;
  Stream<String> get serverErrorStream => _serverErrorController.stream;

  WsConnectionState get state => _state;
  bool get isAuthenticated => _state == WsConnectionState.authenticated;
  bool get autoReconnect => _shouldReconnect;
  String? get currentHost => _host;
  int? get currentPort => _port;
  String? get currentToken => _token;
  String? get currentFingerprint => _fingerprint;
  bool get isTls => _useTls;

  void _setState(WsConnectionState newState) {
    if (_state != newState) {
      _state = newState;
      _stateController.add(_state);
    }
  }

  /// Dynamically enables or disables auto-reconnect behavior on this client.
  /// Cancels any pending reconnect timer when disabled.
  void setAutoReconnect(bool enabled) {
    _shouldReconnect = enabled;
    if (!enabled) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
    }
  }

  /// Connects to the PC App WebSocket endpoint with TLS / WSS and Certificate Pinning support.
  Future<void> connect({
    required String host,
    required int port,
    String? token,
    String? fingerprint,
    bool useTls = true,
    bool autoReconnect = true,
  }) async {
    _cleanupSocket();
    _setState(WsConnectionState.disconnected);

    _host = host;
    _port = port;
    _token = token;
    _fingerprint = fingerprint;
    _useTls = useTls;
    _shouldReconnect = autoReconnect;
    _reconnectAttempts = 0;

    await _initiateConnection();
  }

  Future<void> _initiateConnection() async {
    _setState(_reconnectAttempts > 0
        ? WsConnectionState.reconnecting
        : WsConnectionState.connecting);

    try {
      final protocol = _useTls ? 'wss' : 'ws';
      final uri = Uri.parse('$protocol://$_host:$_port/ws');

      // Create Custom HttpClient with TOFU SHA-256 Certificate Pinning
      final httpClient = HttpClient();
      httpClient.connectionTimeout = const Duration(seconds: 4);
      httpClient.badCertificateCallback = (X509Certificate cert, String host, int port) {
        final actualSha256 = sha256.convert(cert.der).toString().replaceAll(':', '').toLowerCase();

        if (_fingerprint != null && _fingerprint!.isNotEmpty) {
          final expected = _fingerprint!.replaceAll(':', '').toLowerCase();
          if (actualSha256 == expected) {
            return true; // Trusted pinned certificate
          }
          debugPrint('[TLS Pinning] ⚠️ Certificate fingerprint mismatch! Expected: $expected, Got: $actualSha256');
          return false;
        }

        // TOFU (Trust On First Use): Accept local self-signed cert and record fingerprint for session
        _fingerprint = actualSha256;
        debugPrint('[TLS] 🔒 Accepted self-signed TLS certificate with SHA-256 fingerprint: $actualSha256');
        return true;
      };

      final rawSocket = await WebSocket.connect(
        uri.toString(),
        customClient: httpClient,
      ).timeout(const Duration(seconds: 4));

      _channel = IOWebSocketChannel(rawSocket);

      _reconnectAttempts = 0;
      _subscription = _channel?.stream.listen(
        _onMessageReceived,
        onDone: _onDisconnected,
        onError: _onError,
      );

      _setState(WsConnectionState.connected);

      // If a saved token exists, authenticate in-band cleanly
      if (_token != null && _token!.isNotEmpty) {
        unawaited(authenticate(_token!));
      }

      _startHeartbeat();
    } catch (e) {
      _cleanupSocket();
      _setState(WsConnectionState.disconnected);
      _onError(e);
      rethrow;
    }
  }

  void _onMessageReceived(dynamic data) {
    try {
      final rawStr = data is String ? data : utf8.decode(data as List<int>);
      final envelope = MessageEnvelope.fromRawJson(rawStr);

      _messagesController.add(envelope);

      // 0. Check for Kicked notification / error from host
      if (envelope.isKicked) {
        final reason = (envelope.payload['message'] as String?) ??
            'You have been disconnected from PC.';
        unawaited(_handleKicked(reason));
        return;
      }

      // 1. Match pending request by correlation ID first (so sendCommandWithAck / sendRequest receives response)
      if (_pendingRequests.containsKey(envelope.id)) {
        _pendingRequests.remove(envelope.id)?.complete(envelope);
      }

      // 2. Handle Telemetry Stream
      if (envelope.isTelemetry) {
        final stats = envelope.extractTelemetryStats();
        if (stats != null) {
          _telemetryController.add(stats);
        }
        return;
      }

      // 3. Handle Terminal Auth Handshake Responses (In-band Pairing / Authenticate / SPAKE Confirm)
      if (envelope.topic == Topic.auth &&
          (envelope.action == Action.pair ||
           envelope.action == Action.authenticate ||
           envelope.action == Action.spakeConfirm)) {
        final authResult = envelope.extractAuthResult();
        if (authResult?.errorCode == ErrorCodes.kicked ||
            authResult?.errorCode == ErrorCodes.authInvalidToken) {
          final reason = authResult?.message ?? 'You have been disconnected from PC.';
          unawaited(_handleKicked(reason));
          return;
        }
        if (authResult?.success == true) {
          if (authResult?.token != null) {
            _token = authResult!.token;
          }
          _setState(WsConnectionState.authenticated);
        }
        _pendingAuthCompleter?.complete(authResult);
        _pendingAuthCompleter = null;
        return;
      }

      // 4. Surface server ERROR envelopes (e.g. ERR_PERMISSION_DENIED, ERR_CMD_NOT_SUPPORTED)
      if (envelope.isError) {
        final errorMessage = _formatServerErrorMessage(envelope);
        if (!_serverErrorController.isClosed) {
          _serverErrorController.add(errorMessage);
        }
      }

      // 5. Broadcast general ACK / ERROR
      _responsesController.add(envelope);
    } catch (e) {
      // Ignore malformed payloads
    }
  }

  String _formatServerErrorMessage(MessageEnvelope envelope) {
    final code = envelope.payload['code'] as String?;
    final rawMessage = (envelope.payload['message'] as String?)?.trim();

    if (rawMessage != null && rawMessage.isNotEmpty) {
      return rawMessage;
    }

    switch (code) {
      case ErrorCodes.permissionDenied:
        return 'Permission denied by PC host for this action.';
      case ErrorCodes.cmdNotSupported:
        return 'Command "${envelope.action}" is not supported by this PC host.';
      case ErrorCodes.rateLimited:
        return 'Too many requests. Please slow down.';
      case ErrorCodes.authRequired:
        return 'Authentication required. Please reconnect to PC.';
      case ErrorCodes.execFailed:
        return 'PC failed to execute "${envelope.action}".';
      case ErrorCodes.badRequest:
        return 'Invalid command request sent to PC.';
      default:
        return 'PC returned an error${code != null ? ' ($code)' : ''}.';
    }
  }

  /// Exposes incoming raw WebSocket payload processing for deterministic unit tests.
  @visibleForTesting
  void handleIncomingMessage(dynamic data) => _onMessageReceived(data);

  /// Sends a zero-knowledge SPAKE2+ or in-band PIN pairing request over the active WebSocket.
  Future<AuthResult> pair(
    String pin, {
    String? clientName,
    String? os,
    String? clientDeviceId,
    VoidCallback? onAwaitingApproval,
  }) async {
    debugPrint('Attempting to pair with PIN: $pin, clientName: $clientName, os: $os, deviceId: $clientDeviceId');
    if (_channel == null || _state == WsConnectionState.disconnected) {
      return const AuthResult(
        success: false,
        errorCode: ErrorCodes.badRequest,
        message: 'WebSocket is not connected',
      );
    }

    _setState(WsConnectionState.authenticating);
    _pendingAuthCompleter = Completer<AuthResult>();

    String detectedName = clientName ?? '';
    if (detectedName.isEmpty || detectedName == 'localhost') {
      detectedName = await DeviceUtils.getDeviceName();
    }

    debugPrint('Detected client name for pairing: $detectedName, OS: ${os ?? Platform.operatingSystem}');

    try {
      // 1. Try Zero-Knowledge SPAKE2+ Pairing Handshake (RFC 9383)
      final spakeClient = Spake2PlusClient(pin: pin);

      // Step 1: Request Salt from Server
      final saltEnv = MessageEnvelope.command(
        topic: Topic.auth,
        action: Action.spakeInit,
        payload: {'get_salt': true},
      );

      debugPrint('Sending SPAKE2+ salt request: ${saltEnv.toRawJson()}');
      final saltResp = await sendCommandWithAck(saltEnv, timeout: const Duration(seconds: 4));

      debugPrint('Received SPAKE2+ salt response: ${saltResp?.toRawJson()}');

      if (saltResp != null && saltResp.payload['salt'] != null) {
        final saltHex = saltResp.payload['salt'] as String;
        final saltBytes = Uint8List(saltHex.length ~/ 2);
        for (int i = 0; i < saltBytes.length; i++) {
          saltBytes[i] = int.parse(saltHex.substring(i * 2, i * 2 + 2), radix: 16);
        }

        // Step 2: Compute X and Send shareA
        final shareAHex = spakeClient.initShareAWithSalt(saltBytes);
        final shareAEnv = MessageEnvelope.spakeInit(shareA: shareAHex);
        final shareBResp = await sendCommandWithAck(shareAEnv, timeout: const Duration(seconds: 5));

        debugPrint('Received SPAKE2+ shareB response: ${shareBResp?.toRawJson()}');

        if (shareBResp != null &&
            shareBResp.payload['shareB'] != null &&
            shareBResp.payload['confirmB'] != null) {
          final shareBHex = shareBResp.payload['shareB'] as String;
          final confirmBHex = shareBResp.payload['confirmB'] as String;

          final validServer = spakeClient.handleServerResponse(shareBHex, confirmBHex);
          if (!validServer) {
            _setState(WsConnectionState.connected);
            return const AuthResult(
              success: false,
              errorCode: ErrorCodes.authInvalidPin,
              message: 'SPAKE2+ server verification failed (Invalid PIN)',
            );
          }

          final confirmAHex = spakeClient.getConfirmA();
          final confirmEnv = MessageEnvelope.spakeConfirm(
            confirmA: confirmAHex,
            clientName: detectedName,
            os: os ?? Platform.operatingSystem,
            clientDeviceId: clientDeviceId,
          );
          debugPrint('Sending SPAKE2+ confirmation: ${confirmEnv.toRawJson()}');
          send(confirmEnv);
          onAwaitingApproval?.call();
          debugPrint('Waiting for SPAKE2+ pairing approval from server...');

          return await _pendingAuthCompleter!.future.timeout(
            const Duration(seconds: 35),
            onTimeout: () {
              _setState(WsConnectionState.connected);
              return const AuthResult(
                success: false,
                errorCode: ErrorCodes.badRequest,
                message: 'Pairing approval timed out on PC',
              );
            },
          );
        }
      }
    } catch (e) {
      debugPrint('[SPAKE2+] Handshake error: $e. Falling back to standard pairing.');
    }

    // Fallback to standard pairing envelope if SPAKE2+ fails or is unsupported
    final pairEnvelope = MessageEnvelope.pair(
      pin,
      clientName: detectedName,
      os: os ?? Platform.operatingSystem,
      clientDeviceId: clientDeviceId,
    );
    send(pairEnvelope);
    onAwaitingApproval?.call();

    return _pendingAuthCompleter!.future.timeout(
      const Duration(seconds: 35),
      onTimeout: () {
        _setState(WsConnectionState.connected);
        return const AuthResult(
          success: false,
          errorCode: ErrorCodes.badRequest,
          message: 'Pairing request timed out or was not accepted on PC',
        );
      },
    );
  }

  /// Sends an in-band token authentication request.
  Future<AuthResult> authenticate(String token) async {
    if (_channel == null || _state == WsConnectionState.disconnected) {
      return const AuthResult(
        success: false,
        errorCode: ErrorCodes.badRequest,
        message: 'WebSocket is not connected',
      );
    }

    if (_state == WsConnectionState.authenticated) {
      return const AuthResult(success: true, message: 'Already authenticated');
    }

    if (_state == WsConnectionState.authenticating && _pendingAuthCompleter != null) {
      return _pendingAuthCompleter!.future;
    }

    _token = token;
    _setState(WsConnectionState.authenticating);
    _pendingAuthCompleter = Completer<AuthResult>();

    final authEnvelope = MessageEnvelope.authenticate(token);
    send(authEnvelope);

    return _pendingAuthCompleter!.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _setState(WsConnectionState.connected);
        return const AuthResult(
          success: false,
          errorCode: ErrorCodes.authTokenExpired,
          message: 'Authentication request timed out',
        );
      },
    );
  }

  /// Ensures the socket is connected and authenticated (e.g. right after resuming from Android Photo Picker).
  Future<bool> ensureAuthenticated({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (_state == WsConnectionState.authenticated) return true;
    if (_host == null || _port == null || _token == null || _token!.isEmpty) {
      return false;
    }

    if (_state == WsConnectionState.disconnected ||
        _state == WsConnectionState.error) {
      _reconnectTimer?.cancel();
      unawaited(_initiateConnection().catchError((_) {}));
    }

    try {
      await stateStream
          .firstWhere((s) => s == WsConnectionState.authenticated)
          .timeout(timeout);
      return true;
    } catch (_) {
      return _state == WsConnectionState.authenticated;
    }
  }

  /// Sends an envelope command and waits for server ACK.
  Future<MessageEnvelope?> sendCommandWithAck(
    MessageEnvelope envelope, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (envelope.topic != Topic.auth &&
        _state != WsConnectionState.authenticated) {
      final ready = await ensureAuthenticated();
      if (!ready) return null;
    }

    final completer = Completer<MessageEnvelope>();
    _pendingRequests[envelope.id] = completer;

    send(envelope);

    try {
      return await completer.future.timeout(timeout);
    } catch (_) {
      _pendingRequests.remove(envelope.id);
      return null;
    }
  }

  /// Transmits a message envelope over WebSocket with incrementing sequence counter.
  void send(MessageEnvelope envelope) {
    if (_channel != null && _state != WsConnectionState.disconnected) {
      if (envelope.seq == null) {
        _outgoingSeq++;
        envelope = envelope.copyWith(seq: _outgoingSeq);
      }
      _channel?.sink.add(envelope.toRawJson());
    }
  }

  /// Starts 3-second heartbeat pulse.
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_state == WsConnectionState.authenticated ||
          _state == WsConnectionState.connected) {
        send(MessageEnvelope.heartbeat());
      }
    });
  }

  void _onDisconnected() {
    final closeCode = _channel?.closeCode;
    final closeReason = _channel?.closeReason;
    final wasKicked = closeCode == 4003 ||
        (closeReason != null && closeReason.toLowerCase().contains('kick'));

    if (wasKicked) {
      unawaited(_handleKicked(closeReason ?? 'You have been disconnected from PC.'));
      return;
    }

    _cleanupSocket();
    _setState(WsConnectionState.disconnected);

    if (_shouldReconnect && _host != null && _port != null) {
      _scheduleReconnect();
    }
  }

  Future<void> _handleKicked(String reason) async {
    debugPrint('[WebSocket Client] 🚫 Kicked by PC host: $reason');
    _shouldReconnect = false;
    _reconnectTimer?.cancel();
    _token = null;
    try {
      await _tokenStorage.clearToken();
    } catch (_) {}
    _cleanupSocket();
    _setState(WsConnectionState.kicked);
    if (!_kickedController.isClosed) {
      _kickedController.add(reason);
    }
  }

  void _onError(dynamic error) {
    _cleanupSocket();
    _setState(WsConnectionState.error);

    if (_shouldReconnect && _host != null && _port != null) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();

    _reconnectAttempts++;
    // Exponential backoff: 1s, 2s, 4s, 8s, max 16s
    final delaySec = min(pow(2, _reconnectAttempts - 1).toInt(), 16);

    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (_shouldReconnect) {
        _initiateConnection().catchError((e) {
          debugPrint('[WebSocket Client] ⚠️ Auto-reconnect attempt failed ($e), will retry with backoff...');
        });
      }
    });
  }

  void _cleanupSocket() {
    _outgoingSeq = 0;
    _heartbeatTimer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
  }

  /// Closes connection and stops auto-reconnect.
  Future<void> disconnect() async {
    _shouldReconnect = false;
    _reconnectTimer?.cancel();
    _cleanupSocket();
    _setState(WsConnectionState.disconnected);
  }

  /// Sends a request envelope and waits for server ACK with matching ID.
  Future<MessageEnvelope?> sendRequest(
    MessageEnvelope envelope, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    return sendCommandWithAck(envelope, timeout: timeout);
  }

  /// Probes the remote host's TLS certificate to extract its SHA-256 fingerprint for SAS verification.
  static Future<String?> probeCertificateFingerprint({
    required String host,
    required int port,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    String? discoveredFp;
    try {
      final socket = await SecureSocket.connect(
        host,
        port,
        onBadCertificate: (X509Certificate cert) {
          discoveredFp = sha256.convert(cert.der).toString().replaceAll(':', '').toLowerCase();
          return true;
        },
        timeout: timeout,
      );
      socket.destroy();
    } catch (_) {}
    return discoveredFp;
  }

  /// Derives a 6-digit Short Authentication String (e.g. "782-194") from a certificate fingerprint.
  static String deriveSasCode(String fingerprintHex) {
    debugPrint('Deriving SAS code from fingerprint: $fingerprintHex');
    final clean = fingerprintHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    debugPrint('Clean fingerprint: $clean');
    if (clean.length < 8) return '000-000';
    final num = int.parse(clean.substring(0, 8), radix: 16) % 1000000;
    final str = num.toString().padLeft(6, '0');
    return '${str.substring(0, 3)}-${str.substring(3, 6)}';
  }

  static const List<String> sasEmojiList = [
    '🔒', '🚀', '⚡', '🛡️', '🔑', '🎯', '💎', '🌟',
    '🔥', '🌈', '🍀', '🍕', '🎸', '🪐', '🦊', '🐬',
    '🌸', '🍎', '⚽', '🎨', '⛵', '⏰', '💡', '🏆',
    '🌙', '☀️', '⭐', '🎈', '🎁', '🔔', '🕹️', '👑'
  ];

  /// Derives a 4-emoji Short Authentication String from a certificate fingerprint.
  static String deriveSasEmojis(String fingerprintHex) {
    final clean = fingerprintHex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (clean.length < 8) return '🔒 🛡️ 🔑 ⚡';
    final emojis = <String>[];
    for (int i = 0; i < 4; i++) {
      final byte = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
      emojis.add(sasEmojiList[byte % sasEmojiList.length]);
    }
    return emojis.join(' ');
  }

  void dispose() {
    disconnect();
    _stateController.close();
    _messagesController.close();
    _telemetryController.close();
    _responsesController.close();
    _kickedController.close();
    _serverErrorController.close();
  }
}
