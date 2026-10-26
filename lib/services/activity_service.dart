import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/models/activity_log_model.dart';
import 'package:familycare/services/mock_data.dart';

class ActivityService {
  static const String _keyActivities = 'fc_activities_v1';
  static const String _keySeeded = 'fc_seeded_v1';
  static const int _maxActivities = 200;

  static final ValueNotifier<List<ActivityLogModel>> activityNotifier =
      ValueNotifier<List<ActivityLogModel>>([]);

  static List<ActivityLogModel> get allActivities => activityNotifier.value;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      if (AppConfig.kSeedDemoData) {
        activityNotifier.value = List.from(MockDataStore.initialActivities);
        await _persist();
      }
    } else {
      final jsonStr = prefs.getString(_keyActivities);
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
        } catch (_) {
          activityNotifier.value = List.from(MockDataStore.initialActivities);
        }
      } else if (AppConfig.kSeedDemoData) {
        activityNotifier.value = List.from(MockDataStore.initialActivities);
        await _persist();
      }
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final capped = activityNotifier.value.take(_maxActivities).toList();
      final jsonStr = jsonEncode(capped.map((a) => a.toJson()).toList());
      await prefs.setString(_keyActivities, jsonStr);
    } catch (_) {}
  }

  static List<ActivityLogModel> getRecent({int limit = 5, String? memberFilter}) {
    var list = activityNotifier.value;
    if (memberFilter != null && memberFilter != 'All' && memberFilter != 'All Family') {
      list = list.where((a) => a.targetMember.toLowerCase().contains(memberFilter.toLowerCase())).toList();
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
      id: 'act-${DateTime.now().millisecondsSinceEpoch}',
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
  }
}
