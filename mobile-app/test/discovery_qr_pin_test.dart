import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('QR Code & PIN Payload Parsing Tests', () {
    test('Parses URL Scheme QR Format (pcremote://...)', () {
      const qrData = 'pcremote://192.168.1.50:8080?pin=4821&name=Workstation-PC';
      final uri = Uri.parse(qrData);

      expect(uri.scheme, equals('pcremote'));
      expect(uri.host, equals('192.168.1.50'));
      expect(uri.port, equals(8080));
      expect(uri.queryParameters['pin'], equals('4821'));
      expect(uri.queryParameters['name'], equals('Workstation-PC'));
    });

    test('Parses JSON QR Format ({"ip":..., "pin":...})', () {
      const qrJson = '{"ip":"192.168.1.100","port":9000,"pin":"9123","name":"Office-PC"}';
      final map = json.decode(qrJson) as Map<String, dynamic>;

      expect(map['ip'], equals('192.168.1.100'));
      expect(map['port'], equals(9000));
      expect(map['pin'], equals('9123'));
      expect(map['name'], equals('Office-PC'));
    });

    test('Validates 4-digit PIN regex pattern', () {
      final pinRegex = RegExp(r'^\d{4}$');

      expect(pinRegex.hasMatch('4821'), isTrue);
      expect(pinRegex.hasMatch('0000'), isTrue);
      expect(pinRegex.hasMatch('9999'), isTrue);

      expect(pinRegex.hasMatch('123'), isFalse);
      expect(pinRegex.hasMatch('12345'), isFalse);
      expect(pinRegex.hasMatch('12a4'), isFalse);
    });
  });
}
