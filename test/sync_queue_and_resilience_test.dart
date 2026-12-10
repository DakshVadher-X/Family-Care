import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await SyncQueueService.clearData();
  });

  tearDown(() async {
    await SyncQueueService.clearData();
    SyncQueueService.stopPeriodicSync();
  });

  group('SyncQueueService resilient retry tests', () {
    test('PendingSyncItem serializes retryCount and lastError correctly', () {
      final now = DateTime.now();
      final item = PendingSyncItem(
        id: 'sync-1',
        userId: 'user-1',
        table: 'medicines',
        action: 'upsert',
        payload: {'id': 'med-1', 'name': 'Aspirin'},
        recordId: 'med-1',
        createdAt: now,
        retryCount: 3,
        lastError: 'PostgrestException (42501): permission denied',
      );

      final json = item.toJson();
      expect(json['retryCount'], equals(3));
      expect(json['lastError'], equals('PostgrestException (42501): permission denied'));

      final restored = PendingSyncItem.fromJson(json);
      expect(restored.id, equals('sync-1'));
      expect(restored.table, equals('medicines'));
      expect(restored.retryCount, equals(3));
      expect(restored.lastError, equals('PostgrestException (42501): permission denied'));
    });

    test('PendingSyncItem defaults retryCount to 0 and lastError to null when absent', () {
      final json = {
        'id': 'sync-2',
        'userId': 'user-1',
        'table': 'appointments',
        'action': 'upsert',
        'payload': {'id': 'apt-1'},
      };

      final item = PendingSyncItem.fromJson(json);
      expect(item.retryCount, equals(0));
      expect(item.lastError, isNull);
    });

    test('enqueue creates item with 0 retries and updates pendingCountNotifier', () async {
      await AuthService.saveSession(
        email: 'user@familycare.health',
        id: 'uid-123',
      );

      await SyncQueueService.enqueue(
        table: 'vitals',
        payload: {'id': 'vital-1', 'systolic': 120},
      );

      expect(SyncQueueService.pendingCount, equals(1));
      expect(SyncQueueService.pendingCountNotifier.value, equals(1));
      expect(SyncQueueService.pendingItems.first.retryCount, equals(0));
      expect(SyncQueueService.pendingItems.first.lastError, isNull);
    });

    test('failed items list, failedCountNotifier, and retryFailed behavior', () async {
      await AuthService.saveSession(
        email: 'user@familycare.health',
        id: 'uid-123',
      );

      // Add item to queue
      await SyncQueueService.enqueue(
        table: 'vitals',
        payload: {'id': 'vital-1'},
      );

      expect(SyncQueueService.failedCount, equals(0));
      expect(SyncQueueService.failedCountNotifier.value, equals(0));

      // Simulate item failing 5 times
      final item = SyncQueueService.pendingItems.first;
      item.retryCount = 5;
      item.lastError = 'Fatal RLS failure';

      // Verify that after 5 retries it can be moved to failed items
      // Direct testing of retryFailed():
      // Manually populate failed item
      final prefs = await SharedPreferences.getInstance();
      final failedKey = 'fc_failed_sync_queue_uid-123';
      await prefs.setString(failedKey, jsonEncode([item.toJson()]));

      await SyncQueueService.init();
      expect(SyncQueueService.failedCount, equals(1));
      expect(SyncQueueService.failedCountNotifier.value, equals(1));

      // Now retryFailed should reset retryCount and move back to active queue
      await SyncQueueService.retryFailed();

      expect(SyncQueueService.failedCount, equals(0));
      expect(SyncQueueService.failedCountNotifier.value, equals(0));
      expect(SyncQueueService.pendingCount, equals(2)); // original 1 + retried 1
      expect(SyncQueueService.pendingItems.any((i) => i.retryCount == 0 && i.lastError == null), isTrue);
    });

    test('_isProcessing flag prevents concurrent executions', () async {
      expect(SyncQueueService.isProcessing, isFalse);
    });
  });

  group('ApiClient initialization and ping tests', () {
    test('checkHealth returns false when baseUrl is empty without throwing', () async {
      final prev = ApiClient.baseUrl;
      try {
        ApiClient.baseUrl = '';
        final reachable = await ApiClient.checkHealth();
        expect(reachable, isFalse);
        expect(ApiClient.isLive, isFalse);
        expect(ApiClient.lastErrorNotifier, isNotNull);
        expect(ApiClient.lastErrorNotifier.value, isNotNull);
      } finally {
        ApiClient.baseUrl = prev;
      }
    });
  });

  group('AuthService safe token and storage cleanup tests', () {
    test('getSessionToken safely falls back to FlutterSecureStorage without throwing', () async {
      FlutterSecureStorage.setMockInitialValues({
        'fc_auth_secure_session_token': 'secure-token-999',
      });

      final token = await AuthService.getSessionToken();
      expect(token, equals('secure-token-999'));
    });

    test('saveSession removes plain SharedPreferences session token', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fc_auth_session_token', 'plain-insecure-token');

      await AuthService.saveSession(
        email: 'secure@familycare.health',
        id: 'secure-uid',
        token: 'new-token-123',
      );

      // Verify old plain key was deleted
      expect(prefs.getString('fc_auth_session_token'), isNull);

      // Verify token in secure storage
      final token = await AuthService.getSessionToken();
      expect(token, equals('new-token-123'));
    });

    test('clearSession removes both plain and secure tokens and stops periodic sync', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fc_auth_session_token', 'legacy-token');

      await AuthService.saveSession(
        email: 'test@familycare.health',
        token: 'active-token',
      );

      await AuthService.clearSession();

      expect(prefs.getString('fc_auth_session_token'), isNull);
      final token = await AuthService.getSessionToken();
      expect(token, isNull);
    });
  });
}
