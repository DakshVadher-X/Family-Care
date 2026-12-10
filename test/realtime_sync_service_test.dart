import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/realtime_sync_service.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'fc_auth_is_logged_in': true,
      'fc_auth_user_id': '101',
      'fc_auth_user_email': 'family@example.com',
      'fc_auth_user_name': 'Test User',
      'fc_auth_user_role': 'FAMILY_ADMIN',
      'fc_auth_household_id': '12',
    });
    ApiClient.setBaseUrl('http://10.0.2.2:8080');
  });

  tearDown(() async {
    await RealtimeSyncService.disconnect();
  });

  group('RealtimeSyncService STOMP Frame and Event Tests', () {
    test('RealtimeEvent.fromJson correctly parses Spring Boot event schema', () {
      final json = {
        'type': 'MEDICINE',
        'action': 'TAKEN',
        'householdId': '12',
        'entityId': '45',
        'timestamp': '2026-11-27T01:00:00Z',
        'payload': {'medicineName': 'Metformin', 'dose': '500mg'},
      };

      final event = RealtimeEvent.fromJson(json);

      expect(event.type, 'MEDICINE');
      expect(event.action, 'TAKEN');
      expect(event.householdId, '12');
      expect(event.entityId, '45');
      expect(event.timestamp, '2026-11-27T01:00:00Z');
      expect(event.payload['medicineName'], 'Metformin');
    });

    test('STOMP CONNECTED frame updates connection status', () async {
      expect(RealtimeSyncService.isConnected, isFalse);

      const connectedFrame = 'CONNECTED\nversion:1.2\nheart-beat:0,0\n\n\x00';
      await RealtimeSyncService.handleRawStompMessage(connectedFrame);

      expect(RealtimeSyncService.isConnected, isTrue);
    });

    test('STOMP MESSAGE frame parses JSON and broadcasts to events stream', () async {
      final eventsReceived = <RealtimeEvent>[];
      final sub = RealtimeSyncService.events.listen(eventsReceived.add);

      const stompMsg = 'MESSAGE\n'
          'destination:/topic/household/12\n'
          'content-type:application/json;charset=UTF-8\n'
          'subscription:sub-household-12\n'
          'message-id:msg-1\n'
          '\n'
          '{"type":"APPOINTMENT","action":"CREATED","householdId":"12","entityId":"88","timestamp":"2026-11-27T01:05:00Z","payload":{"doctor":"Dr. Rao"}}\x00';

      await RealtimeSyncService.handleRawStompMessage(stompMsg);
      await pumpEventQueue();

      expect(eventsReceived.length, 1);
      final event = eventsReceived.first;
      expect(event.type, 'APPOINTMENT');
      expect(event.action, 'CREATED');
      expect(event.householdId, '12');
      expect(event.entityId, '88');
      expect(event.payload['doctor'], 'Dr. Rao');

      await sub.cancel();
    });

    test('STOMP MESSAGE frame dispatches all domains safely without throwing', () async {
      final domains = [
        'MEDICINE',
        'APPOINTMENT',
        'RECORD',
        'VITAL',
        'FAMILY',
        'CHAT',
        'NOTIFICATION',
        'SUPPORT',
        'TICKET',
      ];

      for (final domain in domains) {
        final frame = 'MESSAGE\n'
            'destination:/topic/household/12\n'
            '\n'
            '{"type":"$domain","action":"UPDATED","householdId":"12","entityId":"1","timestamp":"2026-11-27T01:10:00Z","payload":{}}\x00';

        await expectLater(
          RealtimeSyncService.handleRawStompMessage(frame),
          completes,
        );
      }
    });

    test('Heartbeat whitespaces and empty frames do not crash parser', () async {
      const heartbeats = '\n\r\n\n\x00\x00\n';
      await expectLater(
        RealtimeSyncService.handleRawStompMessage(heartbeats),
        completes,
      );
    });

    test('AuthService saves and exposes householdId', () async {
      final hhId = await AuthService.getHouseholdId();
      expect(hhId, '12');

      await AuthService.saveSession(
        email: 'user2@example.com',
        id: '102',
        householdId: '99',
      );

      final updatedHhId = await AuthService.getHouseholdId();
      expect(updatedHhId, '99');
    });

    test('RealtimeSyncService disconnect resets isConnectedNotifier', () async {
      const connectedFrame = 'CONNECTED\nversion:1.2\n\n\x00';
      await RealtimeSyncService.handleRawStompMessage(connectedFrame);
      expect(RealtimeSyncService.isConnected, isTrue);

      await RealtimeSyncService.disconnect();
      expect(RealtimeSyncService.isConnected, isFalse);
    });
  });
}
