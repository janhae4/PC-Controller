import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/network/websocket_client.dart';

void main() {
  group('Short Authentication String (SAS) Tests', () {
    test('Derives 6-digit formatted SAS code (XXX-XXX)', () {
      const sampleFingerprint = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
      final sasCode = WebSocketClient.deriveSasCode(sampleFingerprint);

      expect(sasCode, matches(RegExp(r'^\d{3}-\d{3}$')));
      expect(sasCode.length, equals(7)); // 3 digits + hyphen + 3 digits
    });

    test('Derives 4 security emojis consistently', () {
      const sampleFingerprint = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
      final sasEmojis = WebSocketClient.deriveSasEmojis(sampleFingerprint);

      final parts = sasEmojis.split(' ');
      expect(parts.length, equals(4));
    });

    test('Handles edge cases gracefully', () {
      expect(WebSocketClient.deriveSasCode(''), equals('000-000'));
      expect(WebSocketClient.deriveSasCode('abc'), equals('000-000'));
      expect(WebSocketClient.deriveSasEmojis(''), equals('🔒 🛡️ 🔑 ⚡'));
    });
  });
}
