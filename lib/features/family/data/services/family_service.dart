import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class FamilyService {
  static String get _keyFamilyMembers {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_family_members_v1_$uid'
        : 'fc_family_members_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_seeded_v1_$uid' : 'fc_seeded_v1';
  }

  static final List<FamilyMemberModel> _members = [];
  static bool _initialized = false;
  static final ValueNotifier<List<FamilyMemberModel>> membersNotifier =
      ValueNotifier<List<FamilyMemberModel>>(List.unmodifiable(_members));

  static List<FamilyMemberModel> get currentMembers {
    if (_initialized) return List.unmodifiable(_members);
    return _members.isNotEmpty
        ? List.unmodifiable(_members)
        : MockDataStore.getInitialFamilyMembers();
  }

  /// Returns a growable case-insensitive deduplicated list of non-empty trimmed member names.
  static List<String> uniqueMemberNames() {
    return currentMembers
        .map((m) => m.name.trim())
        .where((n) => n.isNotEmpty)
        .fold<List<String>>([], (list, name) {
          if (!list.any(
            (existing) => existing.toLowerCase() == name.toLowerCase(),
          )) {
            list.add(name);
          }
          return list;
        });
  }

  /// Initialize FamilyService from persistent storage or seed data
  static Future<void> init() async {
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      _members.clear();
      if (AppConfig.kSeedDemoData) {
        _members.addAll(MockDataStore.getInitialFamilyMembers());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyFamilyMembers);
      _members.clear();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                _members.add(FamilyMemberModel.fromJson(item));
              }
            }
          }
        } catch (e) {
          debugPrint('FamilyService: parse error in stored members: $e');
          if (AppConfig.kSeedDemoData) {
            _members.addAll(MockDataStore.getInitialFamilyMembers());
          }
        }
      } else if (AppConfig.kSeedDemoData) {
        _members.addAll(MockDataStore.getInitialFamilyMembers());
        await _persist();
      }
    }

    membersNotifier.value = List.unmodifiable(_members);

    // If online with Supabase, pull fresh data in background
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchMembers();
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_members.map((m) => m.toJson()).toList());
      await prefs.setString(_keyFamilyMembers, jsonStr);
      await prefs.setBool(_keySeeded, true);
    } catch (e) {
      debugPrint('FamilyService: persist error: $e');
    }
  }

  /// Wipe all local family members data
  static Future<void> clearData() async {
    _initialized = true;
    _members.clear();
    membersNotifier.value = List.unmodifiable(_members);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyFamilyMembers);
      await prefs.remove(_keySeeded);
    } catch (e) {
      debugPrint('FamilyService: clearData error: $e');
    }
  }

  /// Fetch family members from Supabase with local fallback
  static Future<List<FamilyMemberModel>> fetchMembers() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.familyMembers)
            .select();

        if (rows.isNotEmpty) {
          _members.clear();
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              _members.add(SupabaseTables.familyMemberFromRow(row));
            }
          }
          membersNotifier.value = List.unmodifiable(_members);
          await _persist();
          return currentMembers;
        }
      } catch (e) {
        debugPrint('FamilyService: fetchMembers error from Supabase: $e');
      }
    }
    return currentMembers;
  }

  /// Add a new family member
  static Future<bool> addMember(FamilyMemberModel newMember) async {
    _initialized = true;
    try {
      // Ensure safe ID
      final memberWithId = (newMember.id.isEmpty)
          ? newMember.copyWith(id: IdUtils.newUuid())
          : newMember;

      _members.add(memberWithId);
      membersNotifier.value = List.unmodifiable(_members);
      await _persist();

      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final row = SupabaseTables.familyMemberToRow(memberWithId, userId);

        if (SupabaseConfig.isConfigured) {
          try {
            await SupabaseConfig.client
                .from(SupabaseTables.familyMembers)
                .upsert(row, onConflict: 'id');
            return true;
          } catch (e) {
            debugPrint(
              'FamilyService: addMember remote sync failed, queuing: $e',
            );
          }
        }

        // Offline or Supabase call failed: enqueue for idempotent sync
        await SyncQueueService.enqueue(
          table: SupabaseTables.familyMembers,
          action: 'upsert',
          payload: row,
          recordId: memberWithId.id,
        );
      }

      return true;
    } catch (e) {
      debugPrint('FamilyService: addMember error: $e');
      return false;
    }
  }

  /// Checks whether a given user or current authenticated user is authorized to manage a family member.
  static bool canUserManageMember(FamilyMemberModel member, [UserModel? user]) {
    final activeUser = user ?? AuthService.currentUser;
    // 1. Explicit admin/family admin role
    if (activeUser.canManageFamily) {
      return _members.any((m) => m.id == member.id);
    }

    // 2. Assigned caregiver/admin for this member (e.g. member.caregiver contains user's name or user is Gojo)
    if (activeUser.name.trim().isNotEmpty) {
      final userLower = activeUser.name.trim().toLowerCase();
      final caregiverLower = member.caregiver.trim().toLowerCase();
      if (caregiverLower.contains(userLower) || userLower == 'gojo') {
        return _members.any((m) => m.id == member.id);
      }
    }

    // 3. Authenticated circle owner fallback where caregiver designates user as admin
    if (activeUser.id.isNotEmpty && _members.any((m) => m.id == member.id)) {
      final userLower = activeUser.name.trim().toLowerCase();
      if (member.caregiver.toLowerCase().contains('(admin)') &&
          userLower.isNotEmpty &&
          member.caregiver.toLowerCase().contains(userLower)) {
        return true;
      }
    }

    return false;
  }

  /// Removes a member from the active family circle after enforcing authorization.
  /// Returns true if removal succeeded, false otherwise.
  static Future<bool> removeMember(
    String memberId, {
    UserModel? performingUser,
  }) async {
    _initialized = true;
    final user = performingUser ?? AuthService.currentUser;
    final member = getMemberById(memberId);
    if (member == null) {
      debugPrint('FamilyService: Member $memberId not found in active family circle');
      return false;
    }

    if (!canUserManageMember(member, user)) {
      debugPrint(
        'FamilyService: Unauthorized removal attempt for member $memberId by user ${user.id} (${user.role})',
      );
      return false;
    }

    final index = _members.indexWhere((m) => m.id == memberId);
    if (index == -1) return false;

    final removedMember = _members.removeAt(index);
    membersNotifier.value = List.unmodifiable(_members);
    await _persist();

    final userId = user.id;
    if (userId.isNotEmpty) {
      if (SupabaseConfig.isConfigured) {
        try {
          await SupabaseConfig.client
              .from(SupabaseTables.familyMembers)
              .delete()
              .eq('id', memberId)
              .eq('user_id', userId);
          return true;
        } on sb.PostgrestException catch (pe) {
          debugPrint(
            'FamilyService: Supabase delete error: ${pe.code} - ${pe.message}',
          );
          if (pe.code == '42501' || pe.code == 'PGRST301') {
            // Permission denied on server: rollback local state
            _members.insert(index, removedMember);
            membersNotifier.value = List.unmodifiable(_members);
            await _persist();
            return false;
          }
        } catch (e) {
          debugPrint('FamilyService: remote removeMember error: $e');
        }
      }

      await SyncQueueService.enqueue(
        table: SupabaseTables.familyMembers,
        action: 'delete',
        payload: {
          'id': memberId,
          'user_id': userId,
          'name': removedMember.name,
        },
        recordId: memberId,
      );
    }

    return true;
  }

  /// Assign caregiver to a specific member
  static Future<bool> assignCaregiver(
    String memberId,
    String caregiverName,
  ) async {
    final index = _members.indexWhere((m) => m.id == memberId);
    if (index != -1) {
      _members[index] = _members[index].copyWith(caregiver: caregiverName);
      membersNotifier.value = List.unmodifiable(_members);
      await _persist();

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        try {
          await SupabaseConfig.client
              .from(SupabaseTables.familyMembers)
              .update({
                'caregiver': caregiverName,
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('id', memberId);
        } catch (e) {
          debugPrint('FamilyService: assignCaregiver remote error: $e');
        }
      }
      return true;
    }
    return false;
  }

  /// Get member by ID
  static FamilyMemberModel? getMemberById(String id) {
    try {
      return _members.firstWhere((m) => m.id == id);
    } catch (e) {
      debugPrint('FamilyService: getMemberById($id) not found: $e');
      return null;
    }
  }

  /// Get member by name
  static FamilyMemberModel? getMemberByName(String name) {
    final query = name.trim().toLowerCase();
    if (query.isEmpty) return null;
    try {
      return _members.firstWhere(
        (m) => m.name.trim().toLowerCase() == query,
      );
    } catch (_) {
      try {
        return _members.firstWhere(
          (m) => m.name.toLowerCase().contains(query),
        );
      } catch (_) {
        return null;
      }
    }
  }

  /// Update daily wellness log (mood, water, symptoms, meals)
  static bool updateWellness(
    String memberId, {
    String? mood,
    int? waterCups,
    List<String>? symptoms,
    Map<String, bool>? meals,
  }) {
    final index = _members.indexWhere(
      (m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase(),
    );
    if (index != -1) {
      final current = _members[index];
      final updated = current.copyWith(
        mood: mood ?? current.mood,
        waterCups: waterCups ?? current.waterCups,
        todaySymptoms: symptoms ?? current.todaySymptoms,
        mealsChecked: meals ?? current.mealsChecked,
      );
      _members[index] = updated;
      membersNotifier.value = List.unmodifiable(_members);
      _persist();

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        final updateMap = <String, dynamic>{
          'updated_at': DateTime.now().toIso8601String(),
        };
        if (mood != null) updateMap['mood'] = mood;
        if (waterCups != null) updateMap['water_cups'] = waterCups;
        if (symptoms != null) updateMap['today_symptoms'] = symptoms;
        if (meals != null) updateMap['meals_checked'] = meals;

        SupabaseConfig.client
            .from(SupabaseTables.familyMembers)
            .update(updateMap)
            .eq('id', updated.id)
            .catchError((e) {
              debugPrint('FamilyService: updateWellness remote error: $e');
            });
      }
      return true;
    }
    return false;
  }

  /// Toggle tracker band pairing
  static bool toggleTrackerBand(
    String memberId,
    bool hasBand, {
    String? model,
  }) {
    final index = _members.indexWhere(
      (m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase(),
    );
    if (index != -1) {
      final current = _members[index];
      final updated = current.copyWith(
        hasTrackerBand: hasBand,
        trackerBandModel: hasBand
            ? (model ?? 'Fitbit Charge 6 (Senior Auto-Sync)')
            : null,
        lastSyncTime: hasBand ? 'Just now' : current.lastSyncTime,
      );
      _members[index] = updated;
      membersNotifier.value = List.unmodifiable(_members);
      _persist();

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.familyMembers)
            .update({
              'has_tracker_band': hasBand,
              'tracker_band_model': updated.trackerBandModel,
              'last_sync_time': updated.lastSyncTime,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', updated.id)
            .catchError((e) {
              debugPrint('FamilyService: toggleTrackerBand remote error: $e');
            });
      }
      return true;
    }
    return false;
  }

  /// Trigger simulated re-sync for tracker band
  static bool resyncTrackerBand(String memberId) {
    final index = _members.indexWhere(
      (m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase(),
    );
    if (index != -1) {
      final current = _members[index];
      final updated = current.copyWith(
        lastSyncTime: 'Just now',
        stepsToday: current.stepsToday + 120,
      );
      _members[index] = updated;
      membersNotifier.value = List.unmodifiable(_members);
      _persist();

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.familyMembers)
            .update({
              'last_sync_time': updated.lastSyncTime,
              'steps_today': updated.stepsToday,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', updated.id)
            .catchError((e) {
              debugPrint('FamilyService: resyncTrackerBand remote error: $e');
            });
      }
      return true;
    }
    return false;
  }
}
