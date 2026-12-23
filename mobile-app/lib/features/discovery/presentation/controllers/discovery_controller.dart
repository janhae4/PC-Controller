import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app.dart';
import '../../../../core/network/mdns_scanner.dart';
import '../../../../core/network/websocket_client.dart';
import '../../../../core/network/wol_engine.dart';
import '../../../../core/security/token_storage.dart';
import '../../../../core/utils/haptic_engine.dart';
import '../../../settings/presentation/controllers/settings_controller.dart';

class DiscoveryState {
  final List<DiscoveredDevice> devices;
  final bool isScanning;
  final bool isConnecting;
  final bool isWaking;
  final String? errorMessage;
  final DiscoveredDevice? selectedDevice;
  final String? lastPairedHost;
  final int? lastPairedPort;
  final String? lastPairedName;
  final String? lastPairedMac;
  final bool? isRecentOnline;

  const DiscoveryState({
    this.devices = const [],
    this.isScanning = false,
    this.isConnecting = false,
    this.isWaking = false,
    this.errorMessage,
    this.selectedDevice,
    this.lastPairedHost,
    this.lastPairedPort,
    this.lastPairedName,
    this.lastPairedMac,
    this.isRecentOnline,
  });

  DiscoveryState copyWith({
    List<DiscoveredDevice>? devices,
    bool? isScanning,
    bool? isConnecting,
    bool? isWaking,
    String? errorMessage,
    DiscoveredDevice? selectedDevice,
    String? lastPairedHost,
    int? lastPairedPort,
    String? lastPairedName,
    String? lastPairedMac,
    bool? isRecentOnline,
    bool clearRecent = false,
  }) {
    return DiscoveryState(
      devices: devices ?? this.devices,
      isScanning: isScanning ?? this.isScanning,
      isConnecting: isConnecting ?? this.isConnecting,
      isWaking: isWaking ?? this.isWaking,
      errorMessage: errorMessage,
      selectedDevice: selectedDevice ?? this.selectedDevice,
      lastPairedHost: clearRecent ? null : (lastPairedHost ?? this.lastPairedHost),
      lastPairedPort: clearRecent ? null : (lastPairedPort ?? this.lastPairedPort),
      lastPairedName: clearRecent ? null : (lastPairedName ?? this.lastPairedName),
      lastPairedMac: clearRecent ? null : (lastPairedMac ?? this.lastPairedMac),
      isRecentOnline: clearRecent ? null : (isRecentOnline ?? this.isRecentOnline),
    );
  }
}

class DiscoveryController extends StateNotifier<DiscoveryState> {
  final MdnsScanner _scanner;
  final WebSocketClient _wsClient;
  final TokenStorage _tokenStorage;
  final bool Function() _getAutoReconnect;
  Timer? _scanTimeoutTimer;

  DiscoveryController({
    required MdnsScanner scanner,
    required WebSocketClient wsClient,
    required TokenStorage tokenStorage,
    bool Function()? getAutoReconnect,
  })  : _scanner = scanner,
        _wsClient = wsClient,
        _tokenStorage = tokenStorage,
        _getAutoReconnect = getAutoReconnect ?? (() => true),
        super(const DiscoveryState()) {
    _init();
  }

  Future<void> _init() async {
    // Load last paired device
    final host = await _tokenStorage.getPairedHost();
    final port = await _tokenStorage.getPairedPort();
    final name = await _tokenStorage.getPairedHostName();
    final mac = await _tokenStorage.getPairedMac();

    state = state.copyWith(
      lastPairedHost: host,
      lastPairedPort: port,
      lastPairedName: name,
      lastPairedMac: mac,
    );

    // Listen to discovery stream and update online status / DHCP IP changes
    _scanner.devicesStream.listen((devices) {
      DiscoveredDevice? matchedRecent;
      for (final d in devices) {
        final sameIp = state.lastPairedHost != null &&
            (d.ip == state.lastPairedHost || d.host == state.lastPairedHost);
        final sameMac = state.lastPairedMac != null &&
            state.lastPairedMac!.isNotEmpty &&
            d.mac != null &&
            d.mac!.toLowerCase() == state.lastPairedMac!.toLowerCase();
        final savedName = state.lastPairedName?.trim() ?? '';
        final hasRealSavedName = savedName.isNotEmpty &&
            !savedName.startsWith('PC (') &&
            savedName != 'My PC';
        final sameName = hasRealSavedName &&
            (d.name.toLowerCase() == savedName.toLowerCase() ||
                d.host.toLowerCase() == savedName.toLowerCase());

        if (sameIp || sameMac || sameName) {
          matchedRecent = d;
          break;
        }
      }

      if (matchedRecent != null) {
        final ipChanged = matchedRecent.ip != state.lastPairedHost;
        final hasBetterName = !matchedRecent.name.startsWith('PC (') &&
            matchedRecent.name != state.lastPairedName;
        if (ipChanged || hasBetterName) {
          _tokenStorage.savePairedPC(
            host: matchedRecent.ip,
            port: matchedRecent.port,
            hostName: hasBetterName ? matchedRecent.name : state.lastPairedName,
            macAddress: matchedRecent.mac ?? state.lastPairedMac,
            fingerprint: matchedRecent.fingerprint,
          );
        }
        state = state.copyWith(
          devices: devices,
          lastPairedHost: matchedRecent.ip,
          lastPairedPort: matchedRecent.port,
          lastPairedName:
              hasBetterName ? matchedRecent.name : state.lastPairedName,
          isRecentOnline: true,
        );
      } else {
        state = state.copyWith(
          devices: devices,
          isRecentOnline: devices.isEmpty ? state.isRecentOnline : false,
        );
      }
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
        autoReconnect: _getAutoReconnect(),
      );

      // 2. If token was provided, authenticate
      if (token != null && token.isNotEmpty) {
        final authResult = await _wsClient.authenticate(token);
        if (authResult.success) {
          final macToSave = authResult.mac ?? state.lastPairedMac;
          final resolvedName =
              (authResult.hostName != null && authResult.hostName!.isNotEmpty)
                  ? authResult.hostName!
                  : state.lastPairedName;
          await _tokenStorage.savePairedPC(
            host: host,
            port: port,
            macAddress: macToSave,
            hostName: resolvedName,
            fingerprint: fingerprint,
          );
          await HapticEngine.success();
          state = state.copyWith(
            isConnecting: false,
            isRecentOnline: true,
            lastPairedMac: macToSave,
            lastPairedName: resolvedName,
          );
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

  Future<bool> pairWithPin(
    String pin, {
    DiscoveredDevice? targetDevice,
    VoidCallback? onAwaitingApproval,
  }) async {
    final device = targetDevice ?? state.selectedDevice;
    if (device == null) {
      state = state.copyWith(errorMessage: 'No target PC selected');
      return false;
    }

    state = state.copyWith(isConnecting: true, errorMessage: null);

    try {
      // 1. Connect unauthenticated with TLS and certificate pinning (do NOT auto-reconnect during pairing attempt)
      await _wsClient.connect(
        host: device.ip,
        port: device.port,
        fingerprint: device.fingerprint,
        useTls: device.tls,
        autoReconnect: false,
      );

      debugPrint('Connected to ${device.ip}:${device.port} with TLS=${device.tls}, fingerprint=${device.fingerprint}');

      // 2. Perform in-band pairing handshake with persistent client device ID & custom device name
      final clientDeviceId = await _tokenStorage.getOrCreateClientDeviceId();
      final customName = await _tokenStorage.getCustomDeviceName();
      final result = await _wsClient.pair(
        pin,
        clientName: customName,
        clientDeviceId: clientDeviceId,
        onAwaitingApproval: onAwaitingApproval,
      );

      debugPrint('Pairing result: success=${result.success}, message=${result.message}, token=${result.token}');

      if (result.success && result.token != null) {
        // Apply user's auto-reconnect preference now that pairing succeeded
        _wsClient.setAutoReconnect(_getAutoReconnect());

        // 3. Persist credentials, TLS fingerprint, and MAC address
        final activeFp = _wsClient.currentFingerprint ?? device.fingerprint;
        final macToSave = result.mac ?? device.mac ?? state.lastPairedMac;
        final resolvedName =
            (result.hostName != null && result.hostName!.isNotEmpty)
                ? result.hostName!
                : device.name;
        await _tokenStorage.saveToken(result.token!);
        await _tokenStorage.savePairedPC(
          host: device.ip,
          port: device.port,
          hostName: resolvedName,
          fingerprint: activeFp,
          macAddress: macToSave,
        );

        await HapticEngine.success();
        state = state.copyWith(
          isConnecting: false,
          isRecentOnline: true,
          lastPairedHost: device.ip,
          lastPairedPort: device.port,
          lastPairedName: resolvedName,
          lastPairedMac: macToSave,
        );
        return true;
      } else {
        await _wsClient.disconnect();
        await HapticEngine.error();
        state = state.copyWith(
          isConnecting: false,
          errorMessage: result.message ?? 'Invalid PIN. Please try again.',
        );
        return false;
      }
    } catch (e) {
      await _wsClient.disconnect();
      await HapticEngine.error();
      state = state.copyWith(
        isConnecting: false,
        errorMessage: 'Pairing connection error: $e',
      );
      return false;
    }
  }

  /// Parses QR payload and initiates pairing with automatic fallback across candidates.
  Future<bool> pairWithQr(String qrData) async {
    try {
      String ip = '';
      int port = 8080;
      String pin = '';
      String name = 'PC Host';
      String? fingerprint;
      String? mac;
      bool tls = true;
      List<String> altIps = [];

      if (qrData.startsWith('pcremote://')) {
        final uri = Uri.parse(qrData);
        ip = uri.host;
        port = uri.port != 0 ? uri.port : 8080;
        pin = uri.queryParameters['pin'] ?? '';
        name = uri.queryParameters['name'] ?? 'PC ($ip)';
        fingerprint = uri.queryParameters['fp'];
        mac = uri.queryParameters['mac'];
        tls = uri.queryParameters['tls'] == 'true' || (fingerprint != null && fingerprint.isNotEmpty);
        final altParam = uri.queryParameters['alt'];
        if (altParam != null && altParam.isNotEmpty) {
          altIps = altParam.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        }
      } else if (qrData.startsWith('{')) {
        final map = json.decode(qrData) as Map<String, dynamic>;
        ip = map['ip'] as String? ?? '';
        port = (map['port'] as num?)?.toInt() ?? 8080;
        pin = map['pin'] as String? ?? '';
        name = map['name'] as String? ?? 'PC ($ip)';
        fingerprint = map['fp'] as String?;
        mac = map['mac'] as String?;
        tls = map['tls'] == true || (fingerprint != null && fingerprint.isNotEmpty);
        if (map['alt'] is List) {
          altIps = (map['alt'] as List).map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
        }
      } else if (qrData.length == 4 && int.tryParse(qrData) != null) {
        pin = qrData;
        if (state.selectedDevice != null) {
          return await pairWithPin(pin);
        }
      }

      if (ip.isEmpty || pin.isEmpty) {
        state = state.copyWith(errorMessage: 'Invalid QR Code data format');
        return false;
      }

      // Check if this host is already discovered on local Wi-Fi (via mDNS or subnet probe)
      DiscoveredDevice? knownDevice;
      if (fingerprint != null && fingerprint.isNotEmpty) {
        final cleanFp = fingerprint.replaceAll(':', '').toLowerCase();
        for (final d in state.devices) {
          if (d.fingerprint != null && d.fingerprint!.replaceAll(':', '').toLowerCase() == cleanFp) {
            knownDevice = d;
            break;
          }
        }
      }
      if (knownDevice == null && name.isNotEmpty) {
        for (final d in state.devices) {
          if (d.name == name || d.host == name) {
            knownDevice = d;
            break;
          }
        }
      }

      // Prioritize candidate IPs:
      // If a known device answered on local Wi-Fi, try that IP first!
      final candidateIps = <String>[
        if (knownDevice != null && knownDevice.ip.isNotEmpty) knownDevice.ip,
        ip,
        ...altIps,
      ].toSet().where((addr) => addr.isNotEmpty && !addr.startsWith('127.')).toList();

      for (final candidateIp in candidateIps) {
        final device = DiscoveredDevice(
          id: '$candidateIp:$port',
          name: name,
          host: candidateIp,
          ip: candidateIp,
          port: port,
          tls: tls,
          fingerprint: fingerprint ?? knownDevice?.fingerprint,
          mac: mac ?? knownDevice?.mac,
        );

        debugPrint('[pairWithQr] 🔍 Trying candidate endpoint: $candidateIp:$port (MAC: ${device.mac})');
        final success = await pairWithPin(pin, targetDevice: device);
        if (success) {
          return true;
        }
      }

      return false;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to parse QR code: $e');
      return false;
    }
  }

  /// Sends a resilient multi-target Wake-on-LAN Magic Packet burst to wake the offline PC.
  Future<bool> wakeRecentPc({String? manualMac}) async {
    final mac = manualMac ?? state.lastPairedMac ?? await _tokenStorage.getPairedMac();
    final host = state.lastPairedHost;
    if (mac == null || mac.isEmpty) {
      state = state.copyWith(
        errorMessage: 'No MAC address saved for this PC. Connect once while PC is on, or enter MAC.',
      );
      return false;
    }

    if (manualMac != null && manualMac.isNotEmpty) {
      await _tokenStorage.savePairedPC(
        host: host ?? '',
        port: state.lastPairedPort ?? 8080,
        macAddress: manualMac,
      );
    }

    await HapticEngine.medium();
    state = state.copyWith(isWaking: true, errorMessage: null, lastPairedMac: mac);

    try {
      final success = await WolEngine.sendMagicPacket(mac, targetIp: host);
      if (success) {
        await HapticEngine.success();
      }
    } catch (_) {}

    // Trigger local Wi-Fi scan to detect when PC turns on
    startDiscovery();

    await Future.delayed(const Duration(milliseconds: 1500));
    state = state.copyWith(isWaking: false);
    return true;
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
    getAutoReconnect: () => ref.read(settingsControllerProvider).autoReconnect,
  );
});
