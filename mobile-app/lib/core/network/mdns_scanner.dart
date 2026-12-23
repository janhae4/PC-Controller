import 'dart:async';
import 'dart:convert';
import 'dart:io' if (dart.library.html) 'dart:html';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Model representing a PC Controller discovered on the local network.
class DiscoveredDevice {
  final String id;
  final String name;
  final String host;
  final String ip;
  final int port;
  final String os;
  final String version;
  final bool tls;
  final String? fingerprint;
  final String? mac;
  final DateTime lastSeen;

  DiscoveredDevice({
    required this.id,
    required this.name,
    required this.host,
    required this.ip,
    required this.port,
    this.os = 'windows',
    this.version = '1.0.0',
    this.tls = true,
    this.fingerprint,
    this.mac,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  String get wsUrl => tls ? 'wss://$ip:$port/ws' : 'ws://$ip:$port/ws';

  factory DiscoveredDevice.fromTxt({
    required String name,
    required String ip,
    required int port,
    Map<String, String> txt = const {},
  }) {
    return DiscoveredDevice(
      id: '$ip:$port',
      name: name,
      host: txt['hostname'] ?? ip,
      ip: ip,
      port: port,
      os: txt['os'] ?? 'windows',
      version: txt['version'] ?? '1.0.0',
      tls: txt['tls'] == 'true' || txt.containsKey('fp'),
      fingerprint: txt['fp'],
      mac: txt['mac'],
      lastSeen: DateTime.now(),
    );
  }

  DiscoveredDevice copyWith({
    String? name,
    String? host,
    String? ip,
    int? port,
    String? os,
    String? version,
    bool? tls,
    String? fingerprint,
    String? mac,
    DateTime? lastSeen,
  }) {
    return DiscoveredDevice(
      id: id,
      name: name ?? this.name,
      host: host ?? this.host,
      ip: ip ?? this.ip,
      port: port ?? this.port,
      os: os ?? this.os,
      version: version ?? this.version,
      tls: tls ?? this.tls,
      fingerprint: fingerprint ?? this.fingerprint,
      mac: mac ?? this.mac,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }
}

/// Zero-Configuration Discovery Engine supporting Native (mDNS UDP) and Web Browser (WS Probing).
class MdnsScanner {
  final _deviceStreamController =
      StreamController<List<DiscoveredDevice>>.broadcast();
  final Map<String, DiscoveredDevice> _devices = {};
  dynamic _socket;
  Timer? _cleanupTimer;
  Timer? _queryTimer;
  bool _isScanning = false;

  Stream<List<DiscoveredDevice>> get devicesStream =>
      _deviceStreamController.stream;
  List<DiscoveredDevice> get currentDevices => _devices.values.toList();
  bool get isScanning => _isScanning;

  /// Starts discovery scanning.
  Future<void> startScan(
      {Duration timeout = const Duration(seconds: 10)}) async {
    if (_isScanning) return;
    _isScanning = true;

    // Clear stale/unreachable PCs from prior scans or old DHCP leases
    _devices.clear();
    _deviceStreamController.add(const []);

    debugPrint('[Discovery] 🔍 Starting discovery scan for PC Controllers...');

    // 1. Handle Web Browser Sandbox Environment
    if (kIsWeb) {
      debugPrint(
          '[Discovery] 🌐 Running on Flutter Web (Browser sandbox restricts raw UDP multicast).');
      debugPrint(
          '[Discovery] 🌐 Probing local WebSocket endpoints directly (127.0.0.1:8080 / localhost:8080)...');
      await _probeWebHosts();
      return;
    }

    // 2. Handle Native Platforms (Android, iOS, Windows, macOS, Linux)
    await _startNativeMdnsScan();
  }

  // --- Web Browser Environment Logic ---

  Future<void> _probeWebHosts() async {
    final candidateHosts = ['127.0.0.1', 'localhost'];

    for (final host in candidateHosts) {
      _probeWebSocketHost(host, 8080);
    }
  }

  Future<void> _probeWebSocketHost(String host, int port) async {
    try {
      final uri = Uri.parse('ws://$host:$port/ws');
      final channel = WebSocketChannel.connect(uri);

      // Wait briefly for connection or ready
      await channel.ready.timeout(const Duration(milliseconds: 800));
      await channel.sink.close();

      final device = DiscoveredDevice(
        id: '$host:$port',
        name: 'Localhost PC ($host)',
        host: host,
        ip: host,
        port: port,
        os: 'windows',
        version: '1.0.0',
        lastSeen: DateTime.now(),
      );

      final isNew = !_devices.containsKey(device.id);
      _devices[device.id] = device;

      if (isNew) {
        debugPrint('====================================================');
        debugPrint('[Discovery] ✨ PC FOUND via WebSocket Probe:');
        debugPrint('   * Name:     ${device.name}');
        debugPrint('   * Endpoint: ws://${device.ip}:${device.port}/ws');
        debugPrint('====================================================');
        _deviceStreamController.add(_devices.values.toList());
      }
    } catch (_) {
      // If direct WS probe fails, add default localhost entry for web convenience
      if (host == '127.0.0.1' && _devices.isEmpty) {
        final fallbackDevice = DiscoveredDevice(
          id: '127.0.0.1:8080',
          name: 'Local PC (127.0.0.1)',
          host: '127.0.0.1',
          ip: '127.0.0.1',
          port: 8080,
          os: 'windows',
          version: '1.0.0',
          lastSeen: DateTime.now(),
        );
        _devices[fallbackDevice.id] = fallbackDevice;
        _deviceStreamController.add(_devices.values.toList());
      }
    }
  }

  // --- Native Platform Logic (dart:io) ---

  Future<void> _startNativeMdnsScan() async {
    // Dynamically invoke native dart:io logic on non-web
    try {
      await _initNativeSocket();
      _probeNativeLocalSubnet();

      _queryTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
        if (!_isScanning) {
          timer.cancel();
          return;
        }
        _sendMdnsQuery();
      });

      _cleanupTimer = Timer.periodic(
          const Duration(seconds: 5), (_) => _cleanupStaleDevices());
    } catch (e) {
      debugPrint('[Discovery] ⚠️ Native mDNS scan initialization error: $e');
    }
  }

  Future<void> _initNativeSocket() async {
    if (kIsWeb) return;

    try {
      final rawSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
        reuseAddress: true,
      );
      rawSocket.broadcastEnabled = true;
      rawSocket.multicastHops = 255;
      _socket = rawSocket;

      debugPrint(
          '[mDNS Scanner] 🚀 mDNS socket bound on UDP port ${rawSocket.port}. Listening for responses...');

      rawSocket.listen((event) {
        if (event == RawSocketEvent.read) {
          final datagram = rawSocket.receive();
          if (datagram != null) {
            _processDatagram(datagram);
          }
        }
      });

      _sendMdnsQuery();
    } catch (e) {
      debugPrint(
          '[mDNS Scanner] ⚠️ Multicast bind failed ($e), falling back to interface scan...');
      await _fallbackBindInterfaces();
    }
  }

  Future<void> _fallbackBindInterfaces() async {
    if (kIsWeb) return;

    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );

      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.isLoopback) continue;
          try {
            final rawSocket =
                await RawDatagramSocket.bind(addr, 0, reuseAddress: true);
            rawSocket.broadcastEnabled = true;
            rawSocket.multicastHops = 255;
            rawSocket.listen((event) {
              if (event == RawSocketEvent.read) {
                final datagram = rawSocket.receive();
                if (datagram != null) {
                  _processDatagram(datagram);
                }
              }
            });
            _socket = rawSocket;
            debugPrint(
                '[mDNS Scanner] 🚀 Bound mDNS socket on interface ${iface.name} (${addr.address})');
            _sendMdnsQuery();
            return;
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('[mDNS Scanner] ⚠️ Interface binding error: $e');
    }
  }

  Future<void> _probeNativeLocalSubnet() async {
    if (kIsWeb) return;

    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );

      // Probe standard development loopback & emulator host alias
      await _probeNativeHost('10.0.2.2', 8080);
      await _probeNativeHost('127.0.0.1', 8080);

      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.isLoopback) continue;
          final parts = addr.address.split('.');
          if (parts.length == 4) {
            final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';
            final selfLast = int.tryParse(parts[3]) ?? 1;

            // In Android Emulator (10.0.2.x), 10.0.2.2 is the only host gateway.
            // Avoid probing 10.0.2.3 / 10.0.2.1 which are emulator NAT aliases that duplicate host ports.
            if (subnet == '10.0.2') {
              continue;
            }

            // Batch probes to prevent blocking the UI event loop and skipping frames
            const batchSize = 16;
            for (int i = 1; i <= 254; i += batchSize) {
              if (!_isScanning) return;
              final futures = <Future>[];
              for (int j = i; j < i + batchSize && j <= 254; j++) {
                if (j == selfLast) continue;
                futures.add(_probeNativeHost('$subnet.$j', 8080));
              }
              await Future.wait(futures);
              // Small yield to UI thread
              await Future.delayed(const Duration(milliseconds: 10));
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _probeNativeHost(String ip, int port) async {
    if (kIsWeb) return;

    // Deduplicate emulator aliases: If 10.0.2.2 is already known, ignore 10.0.2.3/10.0.2.1
    if (ip != '10.0.2.2' &&
        ip.startsWith('10.0.2.') &&
        _devices.containsKey('10.0.2.2:$port')) {
      return;
    }

    try {
      final socket = await Socket.connect(
        ip,
        port,
        timeout: const Duration(milliseconds: 500),
      );
      socket.destroy();

      String deviceName = 'PC ($ip)';
      String deviceHost = ip;
      String deviceOs = 'windows';
      String deviceVersion = '1.0.0';
      bool isTls = true;

      // Fetch real PC hostname from HTTPS /api/v1/info (HostServerService uses TLS),
      // falling back to plain HTTP only if TLS fails.
      Future<Map<String, dynamic>?> fetchInfo(String scheme) async {
        final client = HttpClient()
          ..connectionTimeout = const Duration(milliseconds: 700)
          ..badCertificateCallback = (_, __, ___) => true;
        try {
          final request = await client
              .getUrl(Uri.parse('$scheme://$ip:$port/api/v1/info'))
              .timeout(const Duration(milliseconds: 700));
          final response =
              await request.close().timeout(const Duration(milliseconds: 700));
          if (response.statusCode == 200) {
            final body = await response.transform(utf8.decoder).join();
            final parsed = jsonDecode(body);
            if (parsed is Map<String, dynamic>) return parsed;
          }
        } catch (_) {
        } finally {
          client.close(force: true);
        }
        return null;
      }

      Map<String, dynamic>? data = await fetchInfo('https');
      if (data == null) {
        data = await fetchInfo('http');
        if (data != null) isTls = false;
      }

      if (data != null) {
        final rawName = data['name']?.toString().trim();
        final rawHost = data['hostname']?.toString().trim();
        if (rawName != null && rawName.isNotEmpty) {
          deviceName = rawName;
        } else if (rawHost != null && rawHost.isNotEmpty) {
          deviceName = rawHost;
        }
        if (rawHost != null && rawHost.isNotEmpty) {
          deviceHost = rawHost;
        }
        if (data['os'] != null) {
          deviceOs = data['os'].toString();
        }
        if (data['version'] != null) {
          deviceVersion = data['version'].toString();
        }
      }

      final device = DiscoveredDevice(
        id: '$ip:$port',
        name: deviceName,
        host: deviceHost,
        ip: ip,
        port: port,
        os: deviceOs,
        version: deviceVersion,
        tls: isTls,
        lastSeen: DateTime.now(),
      );

      // Remove any stale entry for the same PC hostname on a different old IP
      if (deviceHost != ip && deviceHost.isNotEmpty) {
        _devices.removeWhere(
          (existingId, existing) =>
              existingId != device.id &&
              existing.host.toLowerCase() == deviceHost.toLowerCase(),
        );
      }

      final isNew = !_devices.containsKey(device.id) ||
          _devices[device.id]?.name != device.name;
      _devices[device.id] = device;

      if (isNew) {
        debugPrint('====================================================');
        debugPrint('[Discovery] ✨ PC FOUND via Subnet Probe:');
        debugPrint('   * Name:     ${device.name}');
        debugPrint('   * Hostname: ${device.host}');
        debugPrint('   * Endpoint: ${device.wsUrl}');
        debugPrint('====================================================');
        _deviceStreamController.add(_devices.values.toList());
      }
    } catch (_) {}
  }

  void _sendMdnsQuery() {
    if (kIsWeb || _socket == null) return;

    try {
      final query = _buildMdnsQueryPacket('_pcremote._tcp.local');
      final multicastAddress = InternetAddress('224.0.0.251');
      _socket?.send(query, multicastAddress, 5353);
    } catch (_) {}
  }

  List<int> _buildMdnsQueryPacket(String serviceType) {
    final bytes = <int>[
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
    ];

    final parts = serviceType.split('.');
    for (final part in parts) {
      bytes.add(part.length);
      bytes.addAll(utf8.encode(part));
    }
    bytes.add(0x00);

    bytes.addAll([0x00, 0x0C]);
    bytes.addAll([0x00, 0x01]);

    return bytes;
  }

  void _processDatagram(Datagram datagram) {
    try {
      final raw = datagram.data;
      final ip = datagram.address.address;

      final text = String.fromCharCodes(raw);
      if (text.contains('_pcremote') || text.contains('port=')) {
        final port = _extractPort(raw) ?? 8080;
        final name = _extractName(text) ?? 'PC Remote ($ip)';
        final txt = _extractTxtRecords(text);

        final device = DiscoveredDevice.fromTxt(
          name: name,
          ip: ip,
          port: port,
          txt: txt,
        );

        final isNew = !_devices.containsKey(device.id);
        _devices[device.id] = device;

        debugPrint('====================================================');
        debugPrint(
            '[mDNS Scanner] ${isNew ? "✨ NEW PC DISCOVERED" : "🔄 UPDATED PC"}:');
        debugPrint('   * Name:     ${device.name}');
        debugPrint('   * Hostname: ${device.host}');
        debugPrint('   * Endpoint: ws://${device.ip}:${device.port}/ws');
        debugPrint('   * OS:       ${device.os}');
        debugPrint('   * Version:  ${device.version}');
        debugPrint('====================================================');

        _deviceStreamController.add(_devices.values.toList());
      }
    } catch (_) {}
  }

  int? _extractPort(List<int> raw) {
    final text = String.fromCharCodes(raw);
    final match = RegExp(r'port=(\d+)').firstMatch(text);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  String? _extractName(String text) {
    final match = RegExp(r'hostname=([a-zA-Z0-9_-]+)').firstMatch(text);
    if (match != null) {
      return match.group(1);
    }
    return null;
  }

  Map<String, String> _extractTxtRecords(String text) {
    final map = <String, String>{};
    final regex = RegExp(r'([a-zA-Z0-9_]+)=([a-zA-Z0-9_.-]+)');
    for (final match in regex.allMatches(text)) {
      map[match.group(1)!] = match.group(2)!;
    }
    return map;
  }

  /// Manually add a device by IP & Port (for direct connect fallback).
  void addManualDevice(String ip, int port,
      {String? name, String? fingerprint}) {
    final device = DiscoveredDevice(
      id: '$ip:$port',
      name: name ?? 'PC ($ip)',
      host: ip,
      ip: ip,
      port: port,
      tls: true,
      fingerprint: fingerprint,
      lastSeen: DateTime.now(),
    );
    debugPrint(
        '[Discovery] ➕ Manually added PC device: ${device.name} at wss://$ip:$port/ws (fp: $fingerprint)');
    _devices[device.id] = device;
    _deviceStreamController.add(_devices.values.toList());
  }

  void _cleanupStaleDevices() {
    final now = DateTime.now();
    bool changed = false;

    _devices.removeWhere((id, dev) {
      if (now.difference(dev.lastSeen).inSeconds > 30) {
        changed = true;
        return true;
      }
      return false;
    });

    if (changed) {
      _deviceStreamController.add(_devices.values.toList());
    }
  }

  /// Stops discovery scan.
  void stopScan() {
    debugPrint('[Discovery] ⏹️ Stopped discovery scanning.');
    _isScanning = false;
    _queryTimer?.cancel();
    _cleanupTimer?.cancel();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  void dispose() {
    stopScan();
    _deviceStreamController.close();
  }
}
