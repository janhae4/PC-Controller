import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/security/spake2p.dart';

void main() {
  group('SPAKE2+ Client Mathematical Tests', () {
    test('Ed25519 Base Point and Addition', () {
      final base = EdPoint.base;
      print('Base in dart: ${base.toHex()}');
      print('M in dart:    ${mPoint.toHex()}');
      print('N in dart:    ${nPoint.toHex()}');
      expect(base.toHex(), equals('5866666666666666666666666666666666666666666666666666666666666666'));

      final a = BigInt.parse('777777777777777');
      final b = BigInt.parse('888888888888888');
      final ab = base.multiply(a).multiply(b);
      final ba = base.multiply(b).multiply(a);
      print('ab: x=${ab.x}, y=${ab.y}');
      print('ba: x=${ba.x}, y=${ba.y}');
      print('ab == ba: ${ab.x == ba.x && ab.y == ba.y}');
      expect(ab.x, equals(ba.x));
      expect(ab.y, equals(ba.y));

      final doubled = base.add(base);
      final multiplied = base.multiply(BigInt.two);
      expect(doubled.x, equals(multiplied.x));
      expect(doubled.y, equals(multiplied.y));

      final curveOrder = (BigInt.one << 252) + BigInt.parse('27742317777372353535851937790883648493');
      final baseOrder = base.multiply(curveOrder);
      print('baseOrder: x=${baseOrder.x}, y=${baseOrder.y}');
      expect(baseOrder.x, equals(BigInt.zero));
      expect(baseOrder.y, equals(BigInt.one));
    });

    test('Ed25519 Serialization / Deserialization toHex', () {
      final base = EdPoint.base;
      final hex = base.toHex();
      expect(hex.length, equals(64));

      final recovered = EdPoint.fromHex(hex);
      expect(recovered.x, equals(base.x));
      expect(recovered.y, equals(base.y));
    });

    test('PBKDF2-HMAC-SHA256 Derivation', () {
      final salt = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]);
      final wBytes = pbkdf2Sha256('5892', salt, iterations: 2000, dkLen: 64);
      expect(wBytes.length, equals(64));
    });

    test('Simulated End-to-End SPAKE2+ Handshake', () {
      final pin = '5892';
      final salt = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]);

      // 1. Client creates Share A (X)
      final client = Spake2PlusClient(pin: pin);
      final shareAHex = client.initShareAWithSalt(salt);
      expect(shareAHex.isNotEmpty, isTrue);

      // 2. Server setup (Simulated Server)
      final wBytes = pbkdf2Sha256(pin, salt, iterations: 2000, dkLen: 64);
      var w0Val = BigInt.zero;
      for (int i = 0; i < 32; i++) {
        w0Val = (w0Val << 8) | BigInt.from(wBytes[i]);
      }
      var w1Val = BigInt.zero;
      for (int i = 32; i < 64; i++) {
        w1Val = (w1Val << 8) | BigInt.from(wBytes[i]);
      }
      final curveOrder = (BigInt.one << 252) + BigInt.parse('27742317777372353535851937790883648493');
      final w0 = w0Val % curveOrder;
      final w1 = w1Val % curveOrder;
      final L = EdPoint.base.multiply(w1);

      // Server generates random y and share B (Y)
      final y = BigInt.parse('888888987654321');
      final Y = EdPoint.base.multiply(y).add(nPoint.multiply(w0));

      // Server computes Z and V
      final X = EdPoint.fromHex(shareAHex);
      final server_Z = X.subtract(mPoint.multiply(w0)).multiply(y);
      final server_V = L.multiply(y);
      final serverKeys = deriveSpakeKeys(server_Z, server_V, X, Y, salt);
      final confirmBHex = serverKeys.cB.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

      // 3. Client handles Server Response
      final clientSuccess = client.handleServerResponse(Y.toHex(), confirmBHex);
      expect(clientSuccess, isTrue);

      // 4. Server verifies Client Confirm A
      final confirmAHex = client.getConfirmA();
      final expectedConfirmAHex = serverKeys.cA.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(confirmAHex.toLowerCase(), equals(expectedConfirmAHex.toLowerCase()));
    });
  });
}
