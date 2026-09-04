import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
import 'package:crypto/crypto.dart';

// --- Ed25519 Pure Dart Point Arithmetic ---

final BigInt _p = (BigInt.one << 255) - BigInt.from(19);
final BigInt _order = (BigInt.one << 252) + BigInt.parse('27742317777372353535851937790883648493');

BigInt _mod(BigInt a, BigInt m) => ((a % m) + m) % m;
BigInt _inv(BigInt a) => a.modPow(_p - BigInt.two, _p);

final BigInt _d = _mod(-BigInt.from(121665) * _inv(BigInt.from(121666)), _p);

class EdPoint {
  final BigInt x;
  final BigInt y;

  const EdPoint(this.x, this.y);

  static final EdPoint zero = EdPoint(BigInt.zero, BigInt.one);

  static final EdPoint base = () {
    final by = _mod(BigInt.from(4) * _inv(BigInt.from(5)), _p);
    final bx = _recoverX(by, 0);
    return EdPoint(bx, by);
  }();

  static BigInt _recoverX(BigInt y, int sign) {
    if (y >= _p) throw ArgumentError('y >= p');
    final u = (y * y - BigInt.one + _p) % _p;
    final v = (_d * y * y + BigInt.one) % _p;
    if (u == BigInt.zero) {
      if (sign != 0) throw ArgumentError('Zero point cannot have sign 1');
      return BigInt.zero;
    }

    final v3 = (v * v % _p) * v % _p;
    final v7 = (v3 * v3 % _p) * v % _p;
    final uv7 = (u * v7) % _p;
    final exp = (_p - BigInt.from(5)) ~/ BigInt.from(8);
    var x = ((u * v3 % _p) * uv7.modPow(exp, _p)) % _p;

    final vx2 = _mod(_mod(v * x, _p) * x, _p);
    if (vx2 == u) {
      // Valid root found
    } else if (vx2 == _mod(_p - u, _p)) {
      final iSqrt = BigInt.parse('19681161376707505956807079304988542015446066515923890162744021073123829784752');
      x = _mod(x * iSqrt, _p);
    } else {
      throw ArgumentError('Square root not found for y = $y');
    }

    if ((x.isOdd ? 1 : 0) != sign) {
      x = _mod(_p - x, _p);
    }
    return x;
  }

  EdPoint add(EdPoint other) {
    final x1 = x, y1 = y, x2 = other.x, y2 = other.y;
    final x3 = _mod((x1 * y2 + y1 * x2) * _inv(BigInt.one + _d * x1 * x2 * y1 * y2), _p);
    final y3 = _mod((y1 * y2 + x1 * x2) * _inv(BigInt.one - _d * x1 * x2 * y1 * y2), _p);
    return EdPoint(x3, y3);
  }

  EdPoint subtract(EdPoint other) {
    return add(EdPoint(_mod(_p - other.x, _p), other.y));
  }

  EdPoint multiply(BigInt scalar) {
    var s = scalar % _order;
    var result = EdPoint.zero;
    var baseP = this;
    while (s > BigInt.zero) {
      if (s.isOdd) {
        result = result.add(baseP);
      }
      baseP = baseP.add(baseP);
      s = s >> 1;
    }
    return result;
  }

  Uint8List toBytes() {
    final bytes = Uint8List(32);
    var tempY = y;
    for (int i = 0; i < 32; i++) {
      bytes[i] = (tempY & BigInt.from(0xff)).toInt();
      tempY = tempY >> 8;
    }
    if (x.isOdd) {
      bytes[31] |= 0x80;
    }
    return bytes;
  }

  String toHex() {
    return toBytes().map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static EdPoint fromBytes(Uint8List bytes) {
    if (bytes.length != 32) throw ArgumentError('Invalid point length');
    final sign = (bytes[31] & 0x80) != 0 ? 1 : 0;
    final cleanBytes = Uint8List.fromList(bytes);
    cleanBytes[31] &= 0x7f;
    var yVal = BigInt.zero;
    for (int i = 31; i >= 0; i--) {
      yVal = (yVal << 8) | BigInt.from(cleanBytes[i]);
    }
    final xVal = _recoverX(yVal, sign);
    return EdPoint(xVal, yVal);
  }

  static EdPoint fromHex(String hex) {
    final bytes = Uint8List(32);
    for (int i = 0; i < 32; i++) {
      bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return fromBytes(bytes);
  }
}

// Fixed generator points M and N
final EdPoint mPoint = EdPoint.base.multiply(BigInt.parse('12345678901234567890'));
final EdPoint nPoint = EdPoint.base.multiply(BigInt.parse('98765432109876543210'));

// PBKDF2-HMAC-SHA256 (64 bytes output)
Uint8List pbkdf2Sha256(String password, Uint8List salt, {int iterations = 2000, int dkLen = 64}) {
  final passBytes = utf8.encode(password);
  final hmac = Hmac(sha256, passBytes);
  final numBlocks = (dkLen + 31) ~/ 32;
  final result = BytesBuilder();

  for (int block = 1; block <= numBlocks; block++) {
    final blockBytes = Uint8List(salt.length + 4);
    blockBytes.setRange(0, salt.length, salt);
    blockBytes[salt.length] = (block >> 24) & 0xff;
    blockBytes[salt.length + 1] = (block >> 16) & 0xff;
    blockBytes[salt.length + 2] = (block >> 8) & 0xff;
    blockBytes[salt.length + 3] = block & 0xff;

    var u = hmac.convert(blockBytes).bytes;
    var xorSum = Uint8List.fromList(u);

    for (int iter = 1; iter < iterations; iter++) {
      u = hmac.convert(u).bytes;
      for (int k = 0; k < 32; k++) {
        xorSum[k] ^= u[k];
      }
    }
    result.add(xorSum);
  }

  final out = result.toBytes();
  return Uint8List.sublistView(out, 0, dkLen);
}

class SpakeKeys {
  final List<int> kShared;
  final List<int> cA;
  final List<int> cB;

  SpakeKeys(this.kShared, this.cA, this.cB);
}

SpakeKeys deriveSpakeKeys(EdPoint Z, EdPoint V, EdPoint X, EdPoint Y, Uint8List salt) {
  final ikm = BytesBuilder();
  ikm.add(Z.toBytes());
  ikm.add(V.toBytes());
  ikm.add(X.toBytes());
  ikm.add(Y.toBytes());

  final prk = Hmac(sha256, salt).convert(ikm.toBytes()).bytes;
  final kShared = Hmac(sha256, prk).convert(utf8.encode('SPAKE2+-SharedKey')).bytes;
  final cA = Hmac(sha256, kShared).convert(utf8.encode('Confirmation-Client-A')).bytes;
  final cB = Hmac(sha256, kShared).convert(utf8.encode('Confirmation-Server-B')).bytes;

  return SpakeKeys(kShared, cA, cB);
}

class Spake2PlusClient {
  final String pin;
  BigInt? _xScalar;
  BigInt? _w0;
  BigInt? _w1;
  EdPoint? _X_point;
  Uint8List? _salt;
  SpakeKeys? _keys;

  Spake2PlusClient({required this.pin});

  BigInt? get xScalar => _xScalar;
  BigInt? get w0 => _w0;
  BigInt? get w1 => _w1;
  EdPoint? get X_point => _X_point;

  /// Step 1: Generate Client Share X
  String generateShareA() {
    // Generate random scalar x
    final rand = Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    var x = BigInt.zero;
    for (int b in bytes) {
      x = (x << 8) | BigInt.from(b);
    }
    _xScalar = x % _order;
    if (_xScalar == BigInt.zero) _xScalar = BigInt.one;

    // Default temporary blind point before salt is received
    return '';
  }

  /// Calculates X = x * P + w0 * M given salt
  String initShareAWithSalt(Uint8List salt) {
    _salt = salt;
    final wBytes = pbkdf2Sha256(pin, salt, iterations: 2000, dkLen: 64);

    var w0Val = BigInt.zero;
    for (int i = 0; i < 32; i++) {
      w0Val = (w0Val << 8) | BigInt.from(wBytes[i]);
    }
    var w1Val = BigInt.zero;
    for (int i = 32; i < 64; i++) {
      w1Val = (w1Val << 8) | BigInt.from(wBytes[i]);
    }
    _w0 = w0Val % _order;
    _w1 = w1Val % _order;

    final rand = Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    var x = BigInt.zero;
    for (int b in bytes) {
      x = (x << 8) | BigInt.from(b);
    }
    _xScalar = x % _order;
    if (_xScalar == BigInt.zero) _xScalar = BigInt.one;

    _X_point = EdPoint.base.multiply(_xScalar!).add(mPoint.multiply(_w0!));
    return _X_point!.toHex();
  }

  /// Step 2: Handle Server Share B (Y) and verify confirmB
  bool handleServerResponse(String shareBHex, String confirmBHex) {
    if (_X_point == null || _xScalar == null || _w0 == null || _w1 == null || _salt == null) {
      return false;
    }

    try {
      final Y_point = EdPoint.fromHex(shareBHex);

      // Z = x * (Y - w0 * N)
      final Z_point = Y_point.subtract(nPoint.multiply(_w0!)).multiply(_xScalar!);
      // V = w1 * (Y - w0 * N)
      final V_point = Y_point.subtract(nPoint.multiply(_w0!)).multiply(_w1!);

      _keys = deriveSpakeKeys(Z_point, V_point, _X_point!, Y_point, _salt!);

      final expectedConfirmB = _keys!.cB.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      return expectedConfirmB.toLowerCase() == confirmBHex.toLowerCase();
    } catch (e) {
      return false;
    }
  }

  /// Step 3: Get Client Confirm Tag confirmA
  String getConfirmA() {
    if (_keys == null) throw StateError('SPAKE2+ keys not derived');
    return _keys!.cA.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
