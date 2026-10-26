import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';

class FamilyService {
  static String get _keyFamilyMembers => '${AuthService.storagePrefix}fc_family_members_v1';
  static String get _keySeeded => '${AuthService.storagePrefix}fc_seeded_v1';

  static final List<FamilyMemberModel> _members = [];
  static final ValueNotifier<List<FamilyMemberModel>> membersNotifier =
      ValueNotifier<List<FamilyMemberModel>>(List.unmodifiable(_members));

  /// Filtered list based on role (Caregivers see ONLY assigned members)
  static List<FamilyMemberModel> get currentMembers {
    final user = AuthService.currentUser;
    if (user.role == 'CAREGIVER') {
      return List.unmodifiable(
        _members.where((m) => user.assignedMemberIds.contains(m.id)).toList(),
      );
    }
    return List.unmodifiable(_members);
  }

  /// All members in household regardless of role (for Admin management)
  static List<FamilyMemberModel> get rawAllMembers => List.unmodifiable(_members);

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    _members.clear();
    membersNotifier.value = List.unmodifiable(_members);
  }

  static void _updateNotifier() {
    membersNotifier.value = currentMembers;
  }

  /// Initialize FamilyService from persistent storage or seed data
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;
    final isGuest = AuthService.isGuest;

    _members.clear();
    if (!isSeeded) {
      if (isGuest && AppConfig.kSeedDemoData) {
        _members.addAll(MockDataStore.getInitialFamilyMembers());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyFamilyMembers);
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
        } catch (_) {
          if (isGuest && AppConfig.kSeedDemoData) {
            _members.addAll(MockDataStore.getInitialFamilyMembers());
          }
        }
      } else if (isGuest && AppConfig.kSeedDemoData) {
        _members.addAll(MockDataStore.getInitialFamilyMembers());
        await _persist();
      }
    }

    _updateNotifier();
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_members.map((m) => m.toJson()).toList());
      await prefs.setString(_keyFamilyMembers, jsonStr);
    } catch (_) {}
  }


  /// Fetch family members from backend or fallback to in-memory store
  static Future<List<FamilyMemberModel>> fetchMembers() async {
    final response = await ApiClient.request(ApiEndpoints.familyMembers);
    if (response != null && response is List) {
      _members.clear();
      for (final item in response) {
        if (item is Map<String, dynamic>) {
          _members.add(FamilyMemberModel.fromJson(item));
        }
      }
      _updateNotifier();
      await _persist();
    }
    return currentMembers;
  }

  /// Add a new family member
  static Future<bool> addMember(FamilyMemberModel newMember) async {
    _members.add(newMember);
    _updateNotifier();
    await _persist();

    // Sync with backend; if unreachable, enqueue for offline sync
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.addFamilyMember,
      method: 'POST',
      body: newMember.toJson(),
    );

    if (result.isNetworkError || result.statusCode == 0) {
      await SyncQueueService.enqueue(
        endpoint: ApiEndpoints.addFamilyMember,
        method: 'POST',
        body: newMember.toJson(),
      );
    }
    return true;
  }

  /// Assign caregiver to a specific member
  static Future<bool> assignCaregiver(String memberId, String caregiverName) async {
    final index = _members.indexWhere((m) => m.id == memberId);
    if (index != -1) {
      _members[index] = _members[index].copyWith(caregiver: caregiverName);
      _updateNotifier();
      await _persist();
      return true;
    }
    return false;
  }

  /// Get member by ID
  static FamilyMemberModel? getMemberById(String id) {
    try {
      return _members.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Get member by name
  static FamilyMemberModel? getMemberByName(String name) {
    try {
      return _members.firstWhere(
        (m) => m.name.toLowerCase() == name.toLowerCase() || m.name.toLowerCase().contains(name.toLowerCase()),
      );
    } catch (_) {
      return _members.isNotEmpty ? _members.first : null;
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
    final index = _members.indexWhere((m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase());
    if (index != -1) {
      final current = _members[index];
      _members[index] = current.copyWith(
        mood: mood ?? current.mood,
        waterCups: waterCups ?? current.waterCups,
        todaySymptoms: symptoms ?? current.todaySymptoms,
        mealsChecked: meals ?? current.mealsChecked,
      );
      _updateNotifier();
      _persist();
      return true;
    }
    return false;
  }

  /// Toggle tracker band pairing
  static bool toggleTrackerBand(String memberId, bool hasBand, {String? model}) {
    final index = _members.indexWhere((m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase());
    if (index != -1) {
      final current = _members[index];
      _members[index] = current.copyWith(
        hasTrackerBand: hasBand,
        trackerBandModel: hasBand ? (model ?? 'Fitbit Charge 6 (Senior Auto-Sync)') : null,
        lastSyncTime: hasBand ? 'Just now' : current.lastSyncTime,
      );
      _updateNotifier();
      _persist();
      return true;
    }
    return false;
  }

  /// Trigger simulated re-sync for tracker band
  static bool resyncTrackerBand(String memberId) {
    final index = _members.indexWhere((m) => m.id == memberId || m.name.toLowerCase() == memberId.toLowerCase());
    if (index != -1) {
      final current = _members[index];
      _members[index] = current.copyWith(
        lastSyncTime: 'Just now',
        stepsToday: current.stepsToday + 120,
      );
      _updateNotifier();
      _persist();
      return true;
    }
    return false;
  }

}
