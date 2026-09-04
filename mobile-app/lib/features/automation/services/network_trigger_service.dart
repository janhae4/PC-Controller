import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/token_storage.dart';

/// Background network listener triggering emergency lock upon Wi-Fi disconnect.
class NetworkTriggerService {
  final Connectivity _connectivity;
  final WebSocketClient _wsClient;
  final TokenStorage _tokenStorage;
  StreamSubscription? _subscription;
  bool _wasWifiConnected = false;

  NetworkTriggerService({
    Connectivity? connectivity,
    required WebSocketClient wsClient,
    required TokenStorage tokenStorage,
  })  : _connectivity = connectivity ?? Connectivity(),
        _wsClient = wsClient,
        _tokenStorage = tokenStorage;

  /// Starts monitoring network state transitions.
  void startMonitoring() {
    _subscription?.cancel();
    _subscription = _connectivity.onConnectivityChanged.listen(_handleConnectivityChange);
  }

  void _handleConnectivityChange(dynamic result) async {
    // connectivity_plus 6.x can emit List<ConnectivityResult> or ConnectivityResult
    List<ConnectivityResult> results = [];
    if (result is List<ConnectivityResult>) {
      results = result;
    } else if (result is ConnectivityResult) {
      results = [result];
    }

    final isWifi = results.contains(ConnectivityResult.wifi);
    final isAutoLockArmed = await _tokenStorage.isAutoLockArmed();

    // Trigger Layer 1 Emergency Lock if user just disconnected from Wi-Fi while armed
    if (_wasWifiConnected && !isWifi && isAutoLockArmed) {
      _triggerEmergencyLock();
    }

    _wasWifiConnected = isWifi;
  }

  void _triggerEmergencyLock() {
    if (_wsClient.isAuthenticated) {
      // Fire immediate emergency lock envelope over WebSocket
      final lockEnv = MessageEnvelope.powerLock();
      _wsClient.send(lockEnv);
    }
  }

  void stopMonitoring() {
    _subscription?.cancel();
    _subscription = null;
  }

  void dispose() {
    stopMonitoring();
  }
}
