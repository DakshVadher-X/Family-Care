import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/family_chat_message.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class FamilyChatService {
  static String get _prefKey {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_family_chat_messages_v1_$uid'
        : 'fc_family_chat_messages_v1';
  }

  static final ValueNotifier<List<FamilyChatMessage>> messagesNotifier =
      ValueNotifier<List<FamilyChatMessage>>([]);

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);

      if (raw != null) {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        messagesNotifier.value = decoded
            .map(
              (item) =>
                  FamilyChatMessage.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      } else if (AppConfig.kSeedDemoData) {
        final now = DateTime.now();
        final currentUserName = AuthService.currentUser.name.isNotEmpty
            ? AuthService.currentUser.name
            : 'Family Admin';
        messagesNotifier.value = [
          FamilyChatMessage(
            id: 'msg-1',
            senderName: 'Family Caregiver',
            senderRole: 'Senior Caregiver',
            text:
                'Good morning everyone! Health vitals telemetry is synchronized.',
            timestamp: now.subtract(const Duration(minutes: 50)),
            isMe: false,
            quickTag: 'Vitals Sync',
          ),
          FamilyChatMessage(
            id: 'msg-2',
            senderName: currentUserName,
            senderRole: 'Family Admin',
            text: 'Welcome to FamilyCare Health Circle.',
            timestamp: now.subtract(const Duration(minutes: 42)),
            isMe: true,
          ),
        ];
        await _persist();
      } else {
        messagesNotifier.value = [];
      }
    } catch (e) {
      debugPrint('FamilyChatService: init error: $e');
      messagesNotifier.value = [];
    }

    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchMessages();
    }
  }

  static Future<List<FamilyChatMessage>> fetchMessages() async {
    final userId = AuthService.currentUser.id;
    if (SupabaseConfig.isConfigured && userId.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.familyChat)
            .select()
            .order('timestamp', ascending: true);

        if (rows.isNotEmpty) {
          final list = rows
              .map(
                (row) => SupabaseTables.familyChatFromRow(
                  row as Map<String, dynamic>,
                  userId,
                ),
              )
              .toList();
          messagesNotifier.value = list;
          await _persist();
          return list;
        }
      } catch (e) {
        debugPrint('FamilyChatService: fetchMessages error: $e');
      }
    }
    return messagesNotifier.value;
  }

  static Future<void> sendMessage(
    String text, {
    String? quickTag,
    String? targetMember,
  }) async {
    if (text.trim().isEmpty) return;

    final currentUser = AuthService.currentUser;
    final senderName = currentUser.name.isNotEmpty
        ? currentUser.name
        : 'Family Member';
    final senderRole = currentUser.role.isNotEmpty
        ? currentUser.role.replaceAll('_', ' ')
        : 'Family Admin';

    final newMsg = FamilyChatMessage(
      id: IdUtils.newUuid(),
      senderName: senderName,
      senderRole: senderRole,
      text: text.trim(),
      timestamp: DateTime.now(),
      isMe: true,
      quickTag: quickTag,
    );

    messagesNotifier.value = [...messagesNotifier.value, newMsg];
    await _persist();

    final userId = currentUser.id;
    if (userId.isNotEmpty) {
      final row = SupabaseTables.familyChatToRow(newMsg, userId);

      if (SupabaseConfig.isConfigured) {
        SupabaseConfig.client
            .from(SupabaseTables.familyChat)
            .upsert(row, onConflict: 'id')
            .catchError((e) {
              debugPrint('FamilyChatService: sendMessage remote error: $e');
              SyncQueueService.enqueue(
                table: SupabaseTables.familyChat,
                action: 'upsert',
                payload: row,
                recordId: newMsg.id,
              );
            });
      } else {
        SyncQueueService.enqueue(
          table: SupabaseTables.familyChat,
          action: 'upsert',
          payload: row,
          recordId: newMsg.id,
        );
      }
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        messagesNotifier.value.map((m) => m.toJson()).toList(),
      );
      await prefs.setString(_prefKey, encoded);
    } catch (e) {
      debugPrint('FamilyChatService: persist error: $e');
    }
  }

  static Future<void> clearHistory() async {
    messagesNotifier.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
    } catch (e) {
      debugPrint('FamilyChatService: clearHistory error: $e');
    }
  }

  /// Wipe all local family chat data
  static Future<void> clearData() async {
    await clearHistory();
  }
}
