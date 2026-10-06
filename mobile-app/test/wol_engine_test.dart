import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/network/wol_engine.dart';

void main() {
  group('WolEngine Magic Packet Generator Tests', () {
    test('Builds valid 102-byte Magic Packet with colon-delimited MAC', () {
      const mac = '00:1A:2B:3C:4D:5E';
      final packet = WolEngine.buildMagicPacket(mac);

      expect(packet.length, equals(102));

      // First 6 bytes must be 0xFF
      for (int i = 0; i < 6; i++) {
        expect(packet[i], equals(0xFF));
      }

      // Expected MAC bytes: [0x00, 0x1A, 0x2B, 0x3C, 0x4D, 0x5E]
      final expectedMac = [0x00, 0x1A, 0x2B, 0x3C, 0x4D, 0x5E];

      // Next 16 repetitions of 6 bytes
      for (int rep = 0; rep < 16; rep++) {
        final offset = 6 + (rep * 6);
        for (int b = 0; b < 6; b++) {
          expect(packet[offset + b], equals(expectedMac[b]));
        }
      }
    });

    test('Builds valid Magic Packet with hyphen-delimited or plain hex MAC', () {
      const macHyphen = '00-1A-2B-3C-4D-5E';
      final packet1 = WolEngine.buildMagicPacket(macHyphen);
      expect(packet1.length, equals(102));

      const macPlain = '001A2B3C4D5E';
      final packet2 = WolEngine.buildMagicPacket(macPlain);
      expect(packet2.length, equals(102));

      expect(packet1, equals(packet2));
    });

    test('Throws FormatException for invalid MAC address length', () {
      expect(
        () => WolEngine.buildMagicPacket('00:11:22'),
        throwsFormatException,
      );
    });
  });
}
