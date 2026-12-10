import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

FamilyMemberModel _createTestMember({
  required String id,
  required String name,
  required String relation,
  required int age,
}) {
  return FamilyMemberModel(
    id: id,
    name: name,
    relation: relation,
    age: age,
    bloodType: 'O+',
    condition: 'Healthy',
    allergies: const ['None'],
    caregiver: 'Primary Caregiver',
    status: 'ACTIVE',
    metric: 'Normal',
    color: const Color(0xFF2563EB),
    icon: Icons.person_rounded,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Map<String, String> mockSecureStorage = {};

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'read') {
              final key = methodCall.arguments['key'] as String?;
              return key != null ? mockSecureStorage[key] : null;
            }
            if (methodCall.method == 'write') {
              final key = methodCall.arguments['key'] as String?;
              final value = methodCall.arguments['value'] as String?;
              if (key != null && value != null) {
                mockSecureStorage[key] = value;
              }
              return null;
            }
            if (methodCall.method == 'delete') {
              final key = methodCall.arguments['key'] as String?;
              if (key != null) mockSecureStorage.remove(key);
              return null;
            }
            if (methodCall.method == 'deleteAll') {
              mockSecureStorage.clear();
              return null;
            }
            return null;
          },
        );
    mockSecureStorage.clear();
    SharedPreferences.setMockInitialValues({});
  });

  group('TASK 1 & 3: In-Memory Reset vs Disk Storage Persistence', () {
    test('FamilyService.resetMemory clears in-memory state without deleting storage', () async {
      const testUid = 'user-test-persistence-1';
      AuthService.currentUserNotifier.value = const UserModel(
        id: testUid,
        name: 'Persist User',
        email: 'persist@familycare.app',
        role: 'FAMILY_ADMIN',
      );

      final member = _createTestMember(
        id: IdUtils.newUuid(),
        name: 'Elder John',
        relation: 'Grandfather',
        age: 78,
      );

      await FamilyService.init();
      await FamilyService.addMember(member);
      expect(FamilyService.currentMembers.length, 1);
      expect(FamilyService.currentMembers.first.id, member.id);

      // Verify on disk in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final key = 'fc_family_members_v1_$testUid';
      expect(prefs.getString(key), isNotNull);

      // Perform in-memory-only reset (simulating sign out)
      FamilyService.resetMemory();

      // Memory is cleared
      expect(FamilyService.currentMembers.isEmpty, isTrue);
      expect(FamilyService.membersNotifier.value.isEmpty, isTrue);

      // Disk storage is still intact!
      expect(prefs.getString(key), isNotNull);
      final storedList = jsonDecode(prefs.getString(key)!) as List;
      expect(storedList.length, 1);
      expect(storedList[0]['name'], 'Elder John');

      // Re-initialize: restored from local storage immediately!
      await FamilyService.init();
      expect(FamilyService.currentMembers.length, 1);
      expect(FamilyService.currentMembers.first.name, 'Elder John');
    });

    test('SyncQueueService.resetMemory clears memory but keeps pending and failed queues on disk', () async {
      const testUid = 'user-queue-test-1';
      AuthService.currentUserNotifier.value = const UserModel(
        id: testUid,
        name: 'Queue User',
        email: 'queue@familycare.app',
        role: 'FAMILY_ADMIN',
      );

      await SyncQueueService.init();
      await SyncQueueService.enqueue(
        table: SyncTables.familyMembers,
        action: 'upsert',
        payload: {'name': 'Queued Member'},
        recordId: IdUtils.newUuid(),
      );

      expect(SyncQueueService.pendingCount, 1);

      final prefs = await SharedPreferences.getInstance();
      final queueKey = 'fc_pending_sync_queue_$testUid';
      expect(prefs.getString(queueKey), isNotNull);

      // Perform memory-only reset
      SyncQueueService.resetMemory();

      expect(SyncQueueService.pendingCount, 0);
      expect(SyncQueueService.pendingCountNotifier.value, 0);

      // Disk storage is preserved
      expect(prefs.getString(queueKey), isNotNull);

      // Re-initializing loads user queue from disk
      await SyncQueueService.init();
      expect(SyncQueueService.pendingCount, 1);
    });
  });

  group('TASK 1: Sign-out preserves data while removeLocalData wipes disk', () {
    test('signOut(keepLocalData: true) preserves per-user data, queues, and hasAccountOnDevice', () async {
      const uid = 'signout-user-1';
      await AuthService.saveSession(
        id: uid,
        email: 'signout@familycare.app',
        name: 'Signout Tester',
        role: 'FAMILY_ADMIN',
        rememberMe: true,
      );

      await SyncQueueService.init();
      await SyncQueueService.enqueue(
        table: SyncTables.medicines,
        action: 'upsert',
        payload: {'name': 'Aspirin'},
        recordId: IdUtils.newUuid(),
      );

      final member = _createTestMember(
        id: IdUtils.newUuid(),
        name: 'Cousin Dave',
        relation: 'Cousin',
        age: 34,
      );
      await FamilyService.init();
      await FamilyService.addMember(member);

      // Normal sign out
      await AuthService.signOut(keepLocalData: true);

      // Session credentials are removed
      expect(await AuthService.isLoggedIn(), isFalse);
      expect(AuthService.currentUser.id.isEmpty, isTrue);

      // Account on device flag is PRESERVED
      expect(await AuthService.hasExistingAccount(), isTrue);

      // Disk data for uid is PRESERVED
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fc_family_members_v1_$uid'), isNotNull);
      expect(prefs.getString('fc_pending_sync_queue_$uid'), isNotNull);
    });

    test('removeLocalData() wipes per-user keys and queues completely', () async {
      const uid = 'remove-user-2';
      await AuthService.saveSession(
        id: uid,
        email: 'remove@familycare.app',
        name: 'Remove Tester',
        role: 'FAMILY_ADMIN',
        rememberMe: true,
      );

      await SyncQueueService.init();
      await SyncQueueService.enqueue(
        table: SyncTables.familyMembers,
        action: 'upsert',
        payload: {'name': 'Doomed Member'},
        recordId: IdUtils.newUuid(),
      );

      final member = _createTestMember(
        id: IdUtils.newUuid(),
        name: 'Temporary User',
        relation: 'Brother',
        age: 25,
      );
      await FamilyService.init();
      await FamilyService.addMember(member);

      // Explicit full wipe
      await AuthService.removeLocalData();

      expect(await AuthService.isLoggedIn(), isFalse);
      expect(AuthService.currentUser.id.isEmpty, isTrue);

      // Disk data for uid is deleted!
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('fc_family_members_v1_$uid'), isNull);
      expect(prefs.getString('fc_pending_sync_queue_$uid'), isNull);
    });
  });

  group('TASK 3: Merge and Fetch Error Resilience', () {
    test('Fetch error preserves local data unchanged', () async {
      const uid = 'fetch-error-uid';
      AuthService.currentUserNotifier.value = const UserModel(
        id: uid,
        name: 'Error Resilient User',
        email: 'resilient@familycare.app',
        role: 'FAMILY_ADMIN',
      );

      final member = _createTestMember(
        id: IdUtils.newUuid(),
        name: 'Safe Member',
        relation: 'Sister',
        age: 28,
      );
      await FamilyService.init();
      await FamilyService.addMember(member);
      expect(FamilyService.currentMembers.length, 1);

      // Calling fetchMembers when Supabase is uninitialized or throws
      final result = await FamilyService.fetchMembers();

      // Local list is NOT wiped out!
      expect(result.length, 1);
      expect(result.first.name, 'Safe Member');
      expect(FamilyService.currentMembers.length, 1);
      expect(FamilyService.currentMembers.first.id, member.id);
    });

    test('Local item pending in queue is preserved during merge', () async {
      const uid = 'merge-pending-uid';
      AuthService.currentUserNotifier.value = const UserModel(
        id: uid,
        name: 'Pending Merge User',
        email: 'merge@familycare.app',
        role: 'FAMILY_ADMIN',
      );

      final localMemberId = IdUtils.newUuid();
      final localMember = _createTestMember(
        id: localMemberId,
        name: 'Unsynced Local Cousin',
        relation: 'Cousin',
        age: 22,
      );

      await FamilyService.init();
      await FamilyService.addMember(localMember);

      // Enqueue as pending sync item
      await SyncQueueService.init();
      await SyncQueueService.enqueue(
        table: SyncTables.familyMembers,
        action: 'upsert',
        payload: {'fullName': localMember.name, 'relationship': localMember.relation},
        recordId: localMemberId,
      );

      expect(SyncQueueService.pendingRecordIdsForTable(SyncTables.familyMembers).contains(localMemberId), isTrue);

      // Even if fetchMembers runs without network or remote records, local pending item is preserved
      await FamilyService.fetchMembers();
      expect(FamilyService.currentMembers.any((m) => m.id == localMemberId), isTrue);
    });
  });
}
