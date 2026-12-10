import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/dashboard/data/models/activity_log_model.dart';

class ActivityService {
  static String get _keyActivities {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_activity_logs_$uid' : 'fc_activity_logs_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_activities_seeded_$uid' : 'fc_activities_seeded_v1';
  }

  static const int _maxActivities = 200;

  static final ValueNotifier<List<ActivityLogModel>> activityNotifier =
      ValueNotifier<List<ActivityLogModel>>([]);

  static List<ActivityLogModel> get allActivities => List.unmodifiable(activityNotifier.value);

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyActivities);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        activityNotifier.value = decoded
            .map((e) => ActivityLogModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        activityNotifier.value = [];
        await prefs.setBool(_keySeeded, true);
      }

      if (ApiClient.baseUrl.isNotEmpty && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchActivities());
      }
    } catch (e) {
      debugPrint('ActivityService init error: $e');
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyActivities,
        jsonEncode(activityNotifier.value.map((a) => a.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('ActivityService persist error: $e');
    }
  }

  static void resetMemory() {
    activityNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) {
      await prefs.remove(_keyActivities);
      await prefs.remove(_keySeeded);
    }
    resetMemory();
  }

  static ActivityLogModel _fromApiDto(Map<String, dynamic> dto) {
    final subtitle = dto['subtitle']?.toString() ?? '';
    final targetMember = subtitle.contains('•') ? subtitle.split('•').last.trim() : 'All Family';
    final ts = DateTime.tryParse(dto['timestamp']?.toString() ?? '') ?? DateTime.now();
    final title = dto['title']?.toString() ?? 'Activity';
    return ActivityLogModel(
      id: 'srv-${dto['type']}-${ts.millisecondsSinceEpoch}-${title.hashCode}',
      title: title,
      description: subtitle,
      actorName: AuthService.currentUser.name.isNotEmpty ? AuthService.currentUser.name : 'Family Care',
      targetMember: targetMember.isEmpty ? 'All Family' : targetMember,
      timestamp: ts,
      type: dto['type']?.toString() ?? 'MEDICINE',
    );
  }

  static Future<List<ActivityLogModel>> fetchActivities() async {
    try {
      final userId = AuthService.currentUser.id;
      final token = await AuthService.getSessionToken();
      if (ApiClient.baseUrl.isNotEmpty && userId.isNotEmpty && token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(ApiEndpoints.activities, token: token);
        if (res.isSuccess && res.data is Map && res.data['items'] is List) {
          final serverItems = (res.data['items'] as List)
              .map((e) => _fromApiDto(Map<String, dynamic>.from(e as Map)))
              .toList();

          final existingKeys = serverItems
              .map((e) => '${e.title}|${e.timestamp.toIso8601String().substring(0, 16)}')
              .toSet();
          for (final local in activityNotifier.value) {
            final key = '${local.title}|${local.timestamp.toIso8601String().substring(0, 16)}';
            if (!local.id.startsWith('srv-') && !existingKeys.contains(key)) {
              serverItems.add(local);
            }
          }
          serverItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          activityNotifier.value = serverItems.take(_maxActivities).toList();
          await _persist();
        }
      }
    } catch (e) {
      debugPrint('ActivityService: fetchActivities error (keeping local cache): $e');
    }
    return List.from(activityNotifier.value);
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
      final clean = memberFilter.trim().toLowerCase();
      list = list.where((a) {
        return a.targetMember.trim().toLowerCase() == clean ||
            a.actorName.trim().toLowerCase() == clean ||
            a.targetMember == 'All Family';
      }).toList();
    }
    if (list.length <= limit) return List.from(list);
    return list.sublist(0, limit);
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
      timestamp: DateTime.now(),
      type: type,
    );

    final updated = [entry, ...activityNotifier.value];
    activityNotifier.value =
        updated.length > _maxActivities ? updated.sublist(0, _maxActivities) : updated;
    unawaited(_persist());
  }
}
