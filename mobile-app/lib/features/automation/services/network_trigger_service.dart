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
    _connectivity.checkConnectivity().then((initial) {
      _wasWifiConnected = _hasWifi(initial);
    }).catchError((_) {});
    _subscription = _connectivity.onConnectivityChanged.listen(_handleConnectivityChange);
  }

  bool _hasWifi(dynamic result) {
    if (result is List<ConnectivityResult>) {
      return result.contains(ConnectivityResult.wifi);
    }
    return result == ConnectivityResult.wifi;
  }

  void _handleConnectivityChange(dynamic result) async {
    final isWifi = _hasWifi(result);
    final isAutoLockArmed = await _tokenStorage.isAutoLockArmed();

    // Trigger Layer 1 Emergency Sleep if user just disconnected from Wi-Fi while armed
    if (_wasWifiConnected && !isWifi && isAutoLockArmed) {
      _triggerEmergencySleep();
    }

    _wasWifiConnected = isWifi;
  }

  void _triggerEmergencySleep() {
    // If phone has already disconnected from Wi-Fi, the route to PC LAN IP is broken.
    // The desktop WatchdogService (Dead Man's Switch) actively monitors heartbeats
    // and puts the workstation to sleep when heartbeats cease.
    try {
      if (_wsClient.isAuthenticated) {
        _wsClient.send(MessageEnvelope.powerSleep());
      }
    } catch (_) {
      // Route broken: Handled by desktop WatchdogService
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
