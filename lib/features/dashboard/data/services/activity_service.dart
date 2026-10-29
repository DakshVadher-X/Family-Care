import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/activity_log_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';

class ActivityService {
  static String get _keyActivities {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_activities_v1_$uid' : 'fc_activities_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_act_seeded_v1_$uid' : 'fc_act_seeded_v1';
  }

  static const int _maxActivities = 200;

  static final ValueNotifier<List<ActivityLogModel>> activityNotifier =
      ValueNotifier<List<ActivityLogModel>>([]);

  static List<ActivityLogModel> get allActivities => activityNotifier.value;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      activityNotifier.value = [];
      if (AppConfig.kSeedDemoData) {
        activityNotifier.value = List.from(MockDataStore.initialActivities);
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyActivities);
      activityNotifier.value = [];
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            final list = <ActivityLogModel>[];
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                list.add(ActivityLogModel.fromJson(item));
              }
            }
            activityNotifier.value = list.take(_maxActivities).toList();
          }
        } catch (e) {
          debugPrint('ActivityService: parse error in stored activities: $e');
          if (AppConfig.kSeedDemoData) {
            activityNotifier.value = List.from(MockDataStore.initialActivities);
          }
        }
      } else if (AppConfig.kSeedDemoData) {
        activityNotifier.value = List.from(MockDataStore.initialActivities);
        await _persist();
      }
    }

    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchActivities();
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final capped = activityNotifier.value.take(_maxActivities).toList();
      final jsonStr = jsonEncode(capped.map((a) => a.toJson()).toList());
      await prefs.setString(_keyActivities, jsonStr);
    } catch (e) {
      debugPrint('ActivityService: persist error: $e');
    }
  }

  /// Wipe all local activities data
  static Future<void> clearData() async {
    activityNotifier.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyActivities);
      await prefs.remove(_keySeeded);
    } catch (e) {
      debugPrint('ActivityService: clearData error: $e');
    }
  }

  static Future<List<ActivityLogModel>> fetchActivities() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.activityLogs)
            .select()
            .order('timestamp', ascending: false)
            .limit(_maxActivities);

        if (rows.isNotEmpty) {
          final list = <ActivityLogModel>[];
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              list.add(SupabaseTables.activityLogFromRow(row));
            }
          }
          activityNotifier.value = list;
          await _persist();
          return allActivities;
        }
      } catch (e) {
        debugPrint('ActivityService: fetchActivities error from Supabase: $e');
      }
    }
    return allActivities;
  }

  static List<ActivityLogModel> getRecent({
    int limit = 5,
    String? memberFilter,
  }) {
    var list = activityNotifier.value;
    if (memberFilter != null &&
        memberFilter.trim().isNotEmpty &&
        memberFilter != 'All' &&
        memberFilter != 'All Family') {
      final filter = memberFilter.trim().toLowerCase();
      list = list
          .where(
            (a) =>
                a.targetMember.trim().toLowerCase() == filter ||
                a.actorName.trim().toLowerCase() == filter,
          )
          .toList();
    }
    return list.take(limit).toList();
  }

  static void logActivity({
    required String title,
    required String description,
    required String actorName,
    required String targetMember,
    String type = 'MEDICINE',
  }) {
    final entry = ActivityLogModel(
      id: IdUtils.newUuid(),
      title: title,
      description: description,
      actorName: actorName,
      targetMember: targetMember,
      type: type,
      timestamp: DateTime.now(),
    );

    final updated = [entry, ...activityNotifier.value];
    activityNotifier.value = updated.take(_maxActivities).toList();
    _persist();

    final userId = AuthService.currentUser.id;
    if (userId.isNotEmpty) {
      final row = SupabaseTables.activityLogToRow(entry, userId);

      if (SupabaseConfig.isConfigured) {
        SupabaseConfig.client
            .from(SupabaseTables.activityLogs)
            .upsert(row, onConflict: 'id')
            .catchError((e) {
              debugPrint('ActivityService: logActivity remote sync error: $e');
              SyncQueueService.enqueue(
                table: SupabaseTables.activityLogs,
                action: 'upsert',
                payload: row,
                recordId: entry.id,
              );
            });
      } else {
        SyncQueueService.enqueue(
          table: SupabaseTables.activityLogs,
          action: 'upsert',
          payload: row,
          recordId: entry.id,
        );
      }
    }
  }
}
