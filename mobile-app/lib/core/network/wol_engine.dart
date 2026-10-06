import 'dart:io' if (dart.library.html) 'dart:html';
import 'package:flutter/foundation.dart';

/// Engine to generate and broadcast Wake-on-LAN (WoL) UDP Magic Packets.
class WolEngine {
  /// Sends a WoL Magic Packet to wake a target PC on the local network.
  ///
  /// [macAddress] format can be "AA:BB:CC:DD:EE:FF", "AA-BB-CC-DD-EE-FF", or "AABBCCDDEEFF".
  /// [port] defaults to UDP 9 (standard WoL port, or port 7).
  /// [broadcastIp] defaults to "255.255.255.255".
  /// [targetIp] optional known IP of target PC for directed unicast fallback.
  static Future<bool> sendMagicPacket(
    String macAddress, {
    int port = 9,
    String broadcastIp = '255.255.255.255',
    String? targetIp,
  }) async {
    if (kIsWeb) {
      debugPrint('[WoL] ⚠️ Wake-on-LAN raw UDP broadcast is not supported in browser sandbox (use Mobile or Desktop app).');
      return false;
    }

    try {
      final packet = buildMagicPacket(macAddress);
      final dynamic rawSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      rawSocket.broadcastEnabled = true;

      final targets = <InternetAddress>[
        InternetAddress(broadcastIp),
      ];
      if (targetIp != null && targetIp.isNotEmpty && targetIp != broadcastIp) {
        final parsed = tryParseInternetAddress(targetIp);
        if (parsed != null) targets.add(parsed);

        // Derive subnet broadcast (e.g. 192.168.1.255 for 192.168.1.155)
        final parts = targetIp.split('.');
        if (parts.length == 4) {
          final subnetIp = '${parts[0]}.${parts[1]}.${parts[2]}.255';
          final subnetParsed = tryParseInternetAddress(subnetIp);
          if (subnetParsed != null) targets.add(subnetParsed);
        }
      }

      final ports = [port, if (port != 7) 7];
      int totalSent = 0;

      // Send 3 rapid bursts to survive Wi-Fi packet drops
      for (int i = 0; i < 3; i++) {
        for (final addr in targets) {
          for (final p in ports) {
            try {
              final sent = rawSocket.send(packet, addr, p);
              if (sent == packet.length) totalSent++;
            } catch (_) {}
          }
        }
        if (i < 2) await Future.delayed(const Duration(milliseconds: 25));
      }

      rawSocket.close();
      return totalSent > 0;
    } catch (e) {
      return false;
    }
  }

  static InternetAddress? tryParseInternetAddress(String ip) {
    try {
      return InternetAddress(ip);
    } catch (_) {
      return null;
    }
  }

  /// Builds a 102-byte Magic Packet: 6 bytes of 0xFF followed by 16 repetitions of the MAC address.
  static Uint8List buildMagicPacket(String macAddress) {
    final cleaned = macAddress.replaceAll(RegExp(r'[^a-fA-F0-9]'), '');
    if (cleaned.length != 12) {
      throw FormatException('Invalid MAC address length (must be 12 hex digits): $macAddress');
    }

    final macBytes = Uint8List(6);
    for (int i = 0; i < 6; i++) {
      final hexByte = cleaned.substring(i * 2, (i * 2) + 2);
      macBytes[i] = int.parse(hexByte, radix: 16);
    }

    // Total payload: 6 + (16 * 6) = 102 bytes
    final packet = Uint8List(102);

    // 1. First 6 bytes: 0xFF
    for (int i = 0; i < 6; i++) {
      packet[i] = 0xFF;
    }

    // 2. 16 repetitions of the MAC address
    int offset = 6;
    for (int rep = 0; rep < 16; rep++) {
      for (int b = 0; b < 6; b++) {
        packet[offset++] = macBytes[b];
      }
    }

    return packet;
  }
}
