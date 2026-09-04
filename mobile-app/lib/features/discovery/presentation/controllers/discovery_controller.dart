import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/network/protocol_envelope.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/utils/haptic_engine.dart';

class DiscoveryState {
  final List<DiscoveredDevice> devices;
  final bool isScanning;
  final bool isConnecting;
  final String? errorMessage;
  final DiscoveredDevice? selectedDevice;
  final String? lastPairedHost;
  final int? lastPairedPort;
  final String? lastPairedName;
  final bool? isRecentOnline;

  const DiscoveryState({
    this.devices = const [],
    this.isScanning = false,
    this.isConnecting = false,
    this.errorMessage,
    this.selectedDevice,
    this.lastPairedHost,
    this.lastPairedPort,
    this.lastPairedName,
    this.isRecentOnline,
  });

  DiscoveryState copyWith({
    List<DiscoveredDevice>? devices,
    bool? isScanning,
    bool? isConnecting,
    String? errorMessage,
    DiscoveredDevice? selectedDevice,
    String? lastPairedHost,
    int? lastPairedPort,
    String? lastPairedName,
    bool? isRecentOnline,
    bool clearRecent = false,
  }) {
    return DiscoveryState(
      devices: devices ?? this.devices,
      isScanning: isScanning ?? this.isScanning,
      isConnecting: isConnecting ?? this.isConnecting,
      errorMessage: errorMessage,
      selectedDevice: selectedDevice ?? this.selectedDevice,
      lastPairedHost: clearRecent ? null : (lastPairedHost ?? this.lastPairedHost),
      lastPairedPort: clearRecent ? null : (lastPairedPort ?? this.lastPairedPort),
      lastPairedName: clearRecent ? null : (lastPairedName ?? this.lastPairedName),
      isRecentOnline: clearRecent ? null : (isRecentOnline ?? this.isRecentOnline),
    );
  }
}

class DiscoveryController extends StateNotifier<DiscoveryState> {
  final MdnsScanner _scanner;
  final WebSocketClient _wsClient;
  final TokenStorage _tokenStorage;
  Timer? _scanTimeoutTimer;

  DiscoveryController({
    required MdnsScanner scanner,
    required WebSocketClient wsClient,
    required TokenStorage tokenStorage,
  })  : _scanner = scanner,
        _wsClient = wsClient,
        _tokenStorage = tokenStorage,
        super(const DiscoveryState()) {
    _init();
  }

  Future<void> _init() async {
    // Load last paired device
    final host = await _tokenStorage.getPairedHost();
    final port = await _tokenStorage.getPairedPort();
    final name = await _tokenStorage.getPairedHostName();

    state = state.copyWith(
      lastPairedHost: host,
      lastPairedPort: port,
      lastPairedName: name,
    );

    // Listen to discovery stream and update online status
    _scanner.devicesStream.listen((devices) {
      final isOnline = state.lastPairedHost != null &&
          devices.any((d) => d.ip == state.lastPairedHost || d.host == state.lastPairedHost);
      state = state.copyWith(
        devices: devices,
        isRecentOnline: isOnline ? true : state.isRecentOnline,
      );
    });

    startDiscovery();
    checkRecentOnlineStatus();
  }

  /// Checks if the saved recent PC is actively running and reachable.
  Future<void> checkRecentOnlineStatus() async {
    final host = state.lastPairedHost;
    final port = state.lastPairedPort ?? 8080;
    if (host == null) return;

    // 1. If actively discovered in LAN beacon
    if (state.devices.any((d) => d.ip == host || d.host == host)) {
      state = state.copyWith(isRecentOnline: true);
      return;
    }

    // 2. Fast HTTPS/HTTP health check
    try {
      final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 1500);
      client.badCertificateCallback = (cert, host, port) => true;
      final req = await client.getUrl(Uri.parse('https://$host:$port/health'));
      final res = await req.close();
      final isOk = res.statusCode == 200;
      client.close();
      state = state.copyWith(isRecentOnline: isOk);
    } catch (_) {
      try {
        final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 1500);
        final req = await client.getUrl(Uri.parse('http://$host:$port/health'));
        final res = await req.close();
        final isOk = res.statusCode == 200;
        client.close();
        state = state.copyWith(isRecentOnline: isOk);
      } catch (_) {
        final isSeen = state.devices.any((d) => d.ip == host || d.host == host);
        state = state.copyWith(isRecentOnline: isSeen);
      }
    }
  }

  /// Starts scanning with strict 10-second auto-stop timer.
  void startDiscovery() {
    _scanTimeoutTimer?.cancel();
    state = state.copyWith(isScanning: true, errorMessage: null);
    _scanner.startScan();
    checkRecentOnlineStatus();

    // Stop scanning strictly after 10 seconds (user reloads manually if needed)
    _scanTimeoutTimer = Timer(const Duration(seconds: 10), () {
      stopDiscovery();
    });
  }

  void stopDiscovery() {
    _scanTimeoutTimer?.cancel();
    _scanTimeoutTimer = null;
    _scanner.stopScan();
    state = state.copyWith(isScanning: false);
  }

  void selectDevice(DiscoveredDevice device) {
    HapticEngine.selection();
    state = state.copyWith(selectedDevice: device, errorMessage: null);
  }

  /// Forgets the saved recent PC and deletes stored auth tokens.
  Future<void> forgetRecentDevice() async {
    await HapticEngine.heavy();
    await _tokenStorage.clearPairedPC();
    state = state.copyWith(clearRecent: true);
  }

  /// Attempts to reconnect to a previously paired PC using saved token or active session.
  Future<bool> reconnectSavedDevice() async {
    final host = state.lastPairedHost;
    final port = state.lastPairedPort ?? 8080;
    final token = await _tokenStorage.getToken();
    final fingerprint = await _tokenStorage.getPairedFingerprint();

    if (host == null) {
      return false;
    }

    state = state.copyWith(isConnecting: true, errorMessage: null);

    try {
      // 1. Establish WebSocket connection with fingerprint pinning / TOFU fallback
      await _wsClient.connect(
        host: host,
        port: port,
        token: token,
        fingerprint: fingerprint,
      );

      // 2. If token was provided, authenticate
      if (token != null && token.isNotEmpty) {
        final authResult = await _wsClient.authenticate(token);
        if (authResult.success) {
          await HapticEngine.success();
          state = state.copyWith(isConnecting: false, isRecentOnline: true);
          return true;
        } else {
          // Token expired (PC agent was restarted)
          await _tokenStorage.clearToken();
          state = state.copyWith(
            isConnecting: false,
            isRecentOnline: true,
            errorMessage: 'PC agent restarted. Please tap below or enter 4-digit PIN.',
          );
          return false;
        }
      }

      if (_wsClient.isAuthenticated) {
        await HapticEngine.success();
        state = state.copyWith(isConnecting: false, isRecentOnline: true);
        return true;
      } else {
        state = state.copyWith(
          isConnecting: false,
          errorMessage: 'Authentication required. Please enter 4-digit PIN.',
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isConnecting: false,
        isRecentOnline: false,
        errorMessage: 'Cannot connect to PC ($host:$port). Make sure PC Agent is running.',
      );
      return false;
    }
  }

  Future<bool> pairWithPin(String pin, {DiscoveredDevice? targetDevice}) async {
    final device = targetDevice ?? state.selectedDevice;
    if (device == null) {
      state = state.copyWith(errorMessage: 'No target PC selected');
      return false;
    }

    state = state.copyWith(isConnecting: true, errorMessage: null);

    try {
      // 1. Connect unauthenticated with TLS and certificate pinning
      await _wsClient.connect(
        host: device.ip,
        port: device.port,
        fingerprint: device.fingerprint,
        useTls: device.tls,
      );

      debugPrint('Connected to ${device.ip}:${device.port} with TLS=${device.tls}, fingerprint=${device.fingerprint}');

      // 2. Perform in-band pairing handshake
      final result = await _wsClient.pair(pin);

      debugPrint('Pairing result: success=${result.success}, message=${result.message}, token=${result.token}');

      if (result.success && result.token != null) {
        // 3. Persist credentials and TLS fingerprint
        final activeFp = _wsClient.currentFingerprint ?? device.fingerprint;
        await _tokenStorage.saveToken(result.token!);
        await _tokenStorage.savePairedPC(
          host: device.ip,
          port: device.port,
          hostName: device.name,
          fingerprint: activeFp,
        );

        await HapticEngine.success();
        state = state.copyWith(
          isConnecting: false,
          isRecentOnline: true,
          lastPairedHost: device.ip,
          lastPairedPort: device.port,
          lastPairedName: device.name,
        );
        return true;
      } else {
        await HapticEngine.error();
        state = state.copyWith(
          isConnecting: false,
          errorMessage: result.message ?? 'Invalid PIN. Please try again.',
        );
        return false;
      }
    } catch (e) {
      await HapticEngine.error();
      state = state.copyWith(
        isConnecting: false,
        errorMessage: 'Pairing connection error: $e',
      );
      return false;
    }
  }

  /// Parses QR payload and initiates pairing.
  Future<bool> pairWithQr(String qrData) async {
    try {
      String ip = '';
      int port = 8080;
      String pin = '';
      String name = 'PC Host';
      String? fingerprint;
      bool tls = true;

      if (qrData.startsWith('pcremote://')) {
        final uri = Uri.parse(qrData);
        ip = uri.host;
        port = uri.port != 0 ? uri.port : 8080;
        pin = uri.queryParameters['pin'] ?? '';
        name = uri.queryParameters['name'] ?? 'PC ($ip)';
        fingerprint = uri.queryParameters['fp'];
        tls = uri.queryParameters['tls'] == 'true' || (fingerprint != null && fingerprint.isNotEmpty);
      } else if (qrData.startsWith('{')) {
        final map = json.decode(qrData) as Map<String, dynamic>;
        ip = map['ip'] as String? ?? '';
        port = (map['port'] as num?)?.toInt() ?? 8080;
        pin = map['pin'] as String? ?? '';
        name = map['name'] as String? ?? 'PC ($ip)';
        fingerprint = map['fp'] as String?;
        tls = map['tls'] == true || (fingerprint != null && fingerprint.isNotEmpty);
      } else if (qrData.length == 4 && int.tryParse(qrData) != null) {
        pin = qrData;
        if (state.selectedDevice != null) {
          return pairWithPin(pin);
        }
      }

      if (ip.isEmpty || pin.isEmpty) {
        state = state.copyWith(errorMessage: 'Invalid QR Code data format');
        return false;
      }

      final device = DiscoveredDevice(
        id: '$ip:$port',
        name: name,
        host: ip,
        ip: ip,
        port: port,
        tls: tls,
        fingerprint: fingerprint,
      );

      return pairWithPin(pin, targetDevice: device);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to parse QR code: $e');
      return false;
    }
  }

  /// Probes remote PC's TLS certificate to extract SHA-256 fingerprint for SAS verification.
  Future<String?> probeDeviceTlsFingerprint(String ip, int port) async {
    return await WebSocketClient.probeCertificateFingerprint(host: ip, port: port);
  }

  void addManualDevice(String ip, int port, {String? name, String? fingerprint}) {
    _scanner.addManualDevice(ip, port, name: name, fingerprint: fingerprint);
  }

  @override
  void dispose() {
    _scanTimeoutTimer?.cancel();
    super.dispose();
  }
}

final discoveryControllerProvider =
    StateNotifierProvider<DiscoveryController, DiscoveryState>((ref) {
  final scanner = ref.watch(mdnsScannerProvider);
  final wsClient = ref.watch(webSocketClientProvider);
  final storage = ref.watch(tokenStorageProvider);

  return DiscoveryController(
    scanner: scanner,
    wsClient: wsClient,
    tokenStorage: storage,
  );
});
