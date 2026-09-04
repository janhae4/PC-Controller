import 'package:flutter_test/flutter_test.dart';
import 'package:pc_controller_mobile/core/network/mdns_scanner.dart';
import 'package:pc_controller_mobile/core/network/protocol_envelope.dart';

void main() {
  group('Phase 4: Flutter End-to-End System QA Integration Suite', () {
    test('Scenario 1: Discovery & Deduplication Logic Verification', () {
      const recentHost = '192.168.1.100';
      final discoveredList = [
        DiscoveredDevice(id: '1', name: 'My Primary PC', host: '192.168.1.100', ip: '192.168.1.100', port: 8080),
        DiscoveredDevice(id: '2', name: 'Workstation PC', host: '192.168.1.105', ip: '192.168.1.105', port: 8080),
        DiscoveredDevice(id: '3', name: 'Media Server', host: '192.168.1.120', ip: '192.168.1.120', port: 8080),
      ];

      // Filter out recent paired PC so it is not duplicated in the finding section
      final otherDevices = discoveredList.where((d) => d.ip != recentHost && d.host != recentHost).toList();

      expect(otherDevices.length, 2);
      expect(otherDevices.any((d) => d.ip == recentHost), isFalse);
      expect(otherDevices[0].name, 'Workstation PC');
      expect(otherDevices[1].name, 'Media Server');
    });

    test('Scenario 2: Real-time Telemetry & Live Media Info Extraction', () {
      final sampleStatsJson = {
        'cpu': 14.5,
        'ram': 42.8,
        'active_app': 'Spotify',
        'volume': 60,
        'is_muted': false,
        'current_audio_device': 'Realtek HD Audio',
        'media_info': {
          'title': 'Starboy',
          'artist': 'The Weeknd',
          'album': 'Starboy',
          'source_app': 'Spotify',
          'playback_status': 'Playing',
          'position': 45.0,
          'duration': 230.0,
        },
        'scheduled_power': {
          'is_active': true,
          'mode': 'sleep',
          'remaining_seconds': 1800,
          'total_seconds': 1800,
          'target_time': 1772580000,
        },
      };

      final stats = SystemStats.fromJson(sampleStatsJson);

      expect(stats.cpu, 14.5);
      expect(stats.ram, 42.8);
      expect(stats.activeApp, 'Spotify');
      expect(stats.volume, 60);
      expect(stats.isMuted, isFalse);
      expect(stats.mediaInfo, isNotNull);
      expect(stats.mediaInfo!.title, 'Starboy');
      expect(stats.mediaInfo!.artist, 'The Weeknd');
      expect(stats.scheduledPower, isNotNull);
      expect(stats.scheduledPower!.isActive, isTrue);
      expect(stats.scheduledPower!.mode, 'sleep');
      expect(stats.scheduledPower!.progressRatio, 1.0);
    });

    test('Scenario 3: Media Control & Seek Envelopes Dispatch', () {
      final playPause = MessageEnvelope.mediaPlayPause();
      expect(playPause.topic, Topic.media);
      expect(playPause.action, Action.mediaPlayPause);

      final nextTrack = MessageEnvelope.mediaNext();
      expect(nextTrack.topic, Topic.media);
      expect(nextTrack.action, Action.mediaNext);

      final prevTrack = MessageEnvelope.mediaPrev();
      expect(prevTrack.topic, Topic.media);
      expect(prevTrack.action, Action.mediaPrev);

      final seekForward = MessageEnvelope.mediaSeekForward(seconds: 10);
      expect(seekForward.topic, Topic.media);
      expect(seekForward.action, Action.mediaSeekForward);
      expect(seekForward.payload['seconds'], 10);

      final seekBackward = MessageEnvelope.mediaSeekBackward(seconds: 5);
      expect(seekBackward.topic, Topic.media);
      expect(seekBackward.action, Action.mediaSeekBackward);
      expect(seekBackward.payload['seconds'], 5);

      final screenPreview = MessageEnvelope.getScreenPreview();
      expect(screenPreview.topic, Topic.system);
      expect(screenPreview.action, Action.getScreenPreview);
    });

    test('Scenario 4: Stepped Power Timer Scheduling & Calculation', () {
      final scheduleEnv = MessageEnvelope.schedulePower(mode: 'sleep', durationSeconds: 1800);
      expect(scheduleEnv.topic, Topic.system);
      expect(scheduleEnv.action, Action.schedulePower);
      expect(scheduleEnv.payload['mode'], 'sleep');
      expect(scheduleEnv.payload['duration_seconds'], 1800);

      final cancelEnv = MessageEnvelope.cancelScheduledPower();
      expect(cancelEnv.topic, Topic.system);
      expect(cancelEnv.action, Action.cancelScheduledPower);

      // Verify progress calculation at 50% elapsed
      const halfwayState = ScheduledPowerState(
        isActive: true,
        mode: 'sleep',
        remainingSeconds: 900,
        totalSeconds: 1800,
        targetTime: 1772580000,
      );
      expect(halfwayState.progressRatio, 0.5);
    });

    test('Scenario 5: Departure Auto-Lock & Audio Device Switching', () {
      final armEnv = MessageEnvelope.armAutoLock(enabled: true, timeoutSec: 10);
      expect(armEnv.topic, Topic.session);
      expect(armEnv.action, Action.armAutoLock);
      expect(armEnv.payload['enabled'], isTrue);
      expect(armEnv.payload['timeout_sec'], 10);

      final getAudio = MessageEnvelope.getAudioDevices();
      expect(getAudio.topic, Topic.audio);
      expect(getAudio.action, Action.getAudioDevices);

      final setAudio = MessageEnvelope.setAudioDevice('{0.0.0.00000000}.{device-id}');
      expect(setAudio.topic, Topic.audio);
      expect(setAudio.action, Action.setAudioDevice);
      expect(setAudio.payload['device_id'], '{0.0.0.00000000}.{device-id}');
    });

    test('Scenario 6: SPAKE2+ Protocol Salt & Share Request-Response Envelopes', () {
      final saltReq = MessageEnvelope.command(
        topic: Topic.auth,
        action: Action.spakeInit,
        payload: {'get_salt': true},
      );
      expect(saltReq.topic, equals(Topic.auth));
      expect(saltReq.action, equals(Action.spakeInit));

      // Simulate Desktop Server ACK with matching correlation ID
      final simulatedServerAck = MessageEnvelope(
        id: saltReq.id,
        type: MessageType.ack,
        topic: Topic.auth,
        action: Action.spakeInit,
        payload: {
          'success': true,
          'salt': '0102030405060708090a0b0c0d0e0f10',
        },
      );

      expect(simulatedServerAck.id, equals(saltReq.id));
      expect(simulatedServerAck.isAck, isTrue);
      expect(simulatedServerAck.payload['salt'], equals('0102030405060708090a0b0c0d0e0f10'));
    });
  });
}
