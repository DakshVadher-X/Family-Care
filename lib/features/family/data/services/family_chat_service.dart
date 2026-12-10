import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/models/family_chat_message.dart';
import 'package:familycare/services/sync_queue_service.dart';

class FamilyChatService {
  static String get _prefKey {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_family_chat_messages_$uid' : 'fc_family_chat_messages';
  }

  static final ValueNotifier<List<FamilyChatMessage>> messagesNotifier =
      ValueNotifier<List<FamilyChatMessage>>([]);

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_prefKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        messagesNotifier.value = decoded
            .map((e) => FamilyChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        messagesNotifier.value = [];
      }

      if (ApiClient.baseUrl.isNotEmpty && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchMessages());
      }
    } catch (e) {
      debugPrint('FamilyChatService init error: $e');
    }
  }

  static FamilyChatMessage _fromApiDto(Map<String, dynamic> dto) {
    final rawRole = dto['senderRole']?.toString() ?? 'Family Member';
    final friendlyRole = rawRole == 'FAMILY_ADMIN'
        ? 'Family Admin'
        : (rawRole == 'CAREGIVER' ? 'Caregiver' : 'Family Member');
    return FamilyChatMessage(
      id: dto['id']?.toString() ?? IdUtils.newUuid(),
      senderName: dto['senderName']?.toString() ?? 'Family Member',
      senderRole: friendlyRole,
      text: dto['body']?.toString() ?? '',
      timestamp: DateTime.tryParse(dto['createdAt']?.toString() ?? '') ?? DateTime.now(),
      isMe: dto['ownMessage'] == true,
    );
  }

  static Future<List<FamilyChatMessage>> fetchMessages() async {
    try {
      final userId = AuthService.currentUser.id;
      final token = await AuthService.getSessionToken();
      if (ApiClient.baseUrl.isNotEmpty && userId.isNotEmpty && token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(ApiEndpoints.chatMessages, token: token);
        if (res.isSuccess && res.data is Map && res.data['messages'] is List) {
          final serverItems = (res.data['messages'] as List)
              .map((e) => _fromApiDto(Map<String, dynamic>.from(e as Map)))
              .toList();
          final serverIds = serverItems.map((m) => m.id).toSet();
          final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.familyChat);
          for (final local in messagesNotifier.value) {
            if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
              serverItems.add(local);
            }
          }
          serverItems.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          messagesNotifier.value = serverItems;
          await _persist();
        }
      }
    } catch (e) {
      debugPrint('FamilyChatService: fetchMessages error (keeping local cache): $e');
    }
    return List.from(messagesNotifier.value);
  }

  static Future<void> sendMessage(
    String text, {
    String? quickTag,
    String? targetMember,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final bodyText = quickTag != null && quickTag.trim().isNotEmpty
        ? '[${quickTag.trim()}] $trimmed'
        : trimmed;
    final current = AuthService.currentUser;
    final localId = IdUtils.newUuid();
    final newMsg = FamilyChatMessage(
      id: localId,
      senderName: current.name.isNotEmpty ? current.name : 'You',
      senderRole: current.role.isNotEmpty ? current.role : 'Family Admin',
      text: bodyText,
      timestamp: DateTime.now(),
      isMe: true,
      quickTag: quickTag,
    );

    messagesNotifier.value = [...messagesNotifier.value, newMsg];
    await _persist();

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty) {
      final res = await ApiClient.requestDetailed(
        ApiEndpoints.chatMessages,
        method: 'POST',
        body: {'body': bodyText},
        token: token,
      );
      if (res.isSuccess && res.data is Map) {
        final serverMsg = _fromApiDto(Map<String, dynamic>.from(res.data as Map));
        final list = List<FamilyChatMessage>.from(messagesNotifier.value);
        final idx = list.indexWhere((m) => m.id == localId);
        if (idx != -1) {
          list[idx] = serverMsg;
          messagesNotifier.value = list;
          await _persist();
        }
        SyncQueueService.lastOperationQueuedOffline = false;
        return;
      }
      if (!res.isNetworkError) return;
    }

    await SyncQueueService.enqueue(
      table: SyncTables.familyChat,
      action: 'upsert',
      recordId: localId,
      payload: {'body': bodyText},
    );
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        jsonEncode(messagesNotifier.value.map((m) => m.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('FamilyChatService persist error: $e');
    }
  }

  static void resetMemory() {
    messagesNotifier.value = [];
  }

  static Future<void> clearHistory() async {
    messagesNotifier.value = [];
    await _persist();
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) await prefs.remove(_prefKey);
    resetMemory();
  }
}
