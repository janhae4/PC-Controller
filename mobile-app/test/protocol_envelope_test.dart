import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/network/protocol_envelope.dart';

void main() {
  group('MessageEnvelope Protocol Tests', () {
    test('Standard Envelope serialization & deserialization', () {
      final env = MessageEnvelope.setVolume(85);

      expect(env.version, equals('1.0'));
      expect(env.type, equals(MessageType.command));
      expect(env.topic, equals(Topic.audio));
      expect(env.action, equals(Action.setVolume));
      expect(env.payload['level'], equals(85));
      expect(env.id.isNotEmpty, isTrue);

      final jsonStr = env.toRawJson();
      final decoded = MessageEnvelope.fromRawJson(jsonStr);

      expect(decoded.version, equals('1.0'));
      expect(decoded.type, equals(MessageType.command));
      expect(decoded.topic, equals(Topic.audio));
      expect(decoded.action, equals(Action.setVolume));
      expect(decoded.payload['level'], equals(85));
      expect(decoded.id, equals(env.id));
    });

    test('Pairing command envelope creation', () {
      final pairEnv = MessageEnvelope.pair('4821');

      expect(pairEnv.topic, equals(Topic.auth));
      expect(pairEnv.action, equals(Action.pair));
      expect(pairEnv.payload['pin'], equals('4821'));
    });

    test('Authentication command envelope creation', () {
      final authEnv = MessageEnvelope.authenticate('token-xyz-123');

      expect(authEnv.topic, equals(Topic.auth));
      expect(authEnv.action, equals(Action.authenticate));
      expect(authEnv.payload['token'], equals('token-xyz-123'));
    });

    test('Telemetry parsing extraction', () {
      final rawTelemetryJson = {
        'version': '1.0',
        'id': 'test-uuid-001',
        'type': MessageType.telemetry,
        'topic': Topic.telemetry,
        'action': Action.systemStats,
        'payload': {
          'cpu': 24.5,
          'ram': 58.2,
          'active_app': 'Code.exe',
          'volume': 70,
          'is_muted': false,
        },
        'timestamp': 1725177600,
      };

      final envelope = MessageEnvelope.fromJson(rawTelemetryJson);
      expect(envelope.isTelemetry, isTrue);

      final stats = envelope.extractTelemetryStats();
      expect(stats, isNotNull);
      expect(stats!.cpu, equals(24.5));
      expect(stats.ram, equals(58.2));
      expect(stats.activeApp, equals('Code.exe'));
      expect(stats.volume, equals(70));
      expect(stats.isMuted, isFalse);
    });

    test('Power Lock and ArmAutoLock creation', () {
      final lockEnv = MessageEnvelope.powerLock();
      expect(lockEnv.action, equals(Action.powerLock));

      final armEnv = MessageEnvelope.armAutoLock(enabled: true, timeoutSec: 15);
      expect(armEnv.action, equals(Action.armAutoLock));
      expect(armEnv.payload['enabled'], equals(true));
      expect(armEnv.payload['timeout_sec'], equals(15));
    });

    test('Sequence counter serialization & copyWith for anti-replay defense', () {
      final env = MessageEnvelope.setVolume(50, seq: 42);
      expect(env.seq, equals(42));

      final json = env.toJson();
      expect(json['seq'], equals(42));

      final decoded = MessageEnvelope.fromJson(json);
      expect(decoded.seq, equals(42));

      final updated = env.copyWith(seq: 43);
      expect(updated.seq, equals(43));
      expect(updated.id, equals(env.id));
    });
  });
}
