import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/services/auth_service.dart';

class PendingSyncItem {
  final String id;
  final String userId;
  final String table;
  final String action; // 'upsert' | 'delete'
  final Map<String, dynamic> payload;
  final String? recordId;
  final DateTime createdAt;

  PendingSyncItem({
    required this.id,
    required this.userId,
    required this.table,
    this.action = 'upsert',
    required this.payload,
    this.recordId,
    required this.createdAt,
  });

  factory PendingSyncItem.fromJson(Map<String, dynamic> json) {
    final table =
        json['table']?.toString() ??
        _tableFromEndpoint(json['endpoint']?.toString() ?? '') ??
        SupabaseTables.activityLogs;

    final action =
        json['action']?.toString() ??
        ((json['method']?.toString().toUpperCase() == 'DELETE')
            ? 'delete'
            : 'upsert');

    final payload = json['payload'] is Map
        ? Map<String, dynamic>.from(json['payload'] as Map)
        : (json['body'] is Map
              ? Map<String, dynamic>.from(json['body'] as Map)
              : <String, dynamic>{});

    return PendingSyncItem(
      id: json['id']?.toString() ?? '',
      userId: json['userId']?.toString() ?? '',
      table: table,
      action: action,
      payload: payload,
      recordId: json['recordId']?.toString() ?? payload['id']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'table': table,
      'action': action,
      'payload': payload,
      'recordId': recordId,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  static String? _tableFromEndpoint(String endpoint) {
    if (endpoint.contains('family')) return SupabaseTables.familyMembers;
    if (endpoint.contains('medicine')) return SupabaseTables.medicines;
    if (endpoint.contains('appointment')) return SupabaseTables.appointments;
    if (endpoint.contains('record')) return SupabaseTables.healthRecords;
    if (endpoint.contains('vital')) return SupabaseTables.vitals;
    if (endpoint.contains('activity')) return SupabaseTables.activityLogs;
    if (endpoint.contains('support') || endpoint.contains('ticket'))
      return SupabaseTables.supportTickets;
    if (endpoint.contains('chat')) return SupabaseTables.familyChat;
    if (endpoint.contains('emergency') || endpoint.contains('sos'))
      return SupabaseTables.emergencyEvents;
    return null;
  }
}

class SyncQueueService {
  static String get _keyQueue {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_pending_sync_queue_$uid'
        : 'fc_pending_sync_queue';
  }

  static final List<PendingSyncItem> _queue = [];
  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  static int get pendingCount => _queue.length;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyQueue);
      _queue.clear();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          final currentUid = AuthService.currentUser.id;
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final parsed = PendingSyncItem.fromJson(item);
              // Only load items for the logged-in user
              if (currentUid.isEmpty ||
                  parsed.userId.isEmpty ||
                  parsed.userId == currentUid) {
                _queue.add(parsed);
              }
            }
          }
        }
      }
      pendingCountNotifier.value = _queue.length;
    } catch (e) {
      debugPrint('SyncQueueService: init error: $e');
      _queue.clear();
      pendingCountNotifier.value = 0;
    }
  }

  /// Enqueue an idempotent Supabase table operation
  static Future<void> enqueue({
    String? table,
    String? endpoint,
    String action = 'upsert',
    String method = 'POST',
    Map<String, dynamic>? payload,
    Map<String, dynamic>? body,
    String? recordId,
  }) async {
    final targetTable =
        table ??
        PendingSyncItem._tableFromEndpoint(endpoint ?? '') ??
        SupabaseTables.activityLogs;

    final targetAction =
        (action == 'delete' || method.toUpperCase() == 'DELETE')
        ? 'delete'
        : 'upsert';
    final targetPayload = payload ?? body ?? {};

    final item = PendingSyncItem(
      id: 'sync-${DateTime.now().millisecondsSinceEpoch}-${_queue.length}',
      userId: AuthService.currentUser.id,
      table: targetTable,
      action: targetAction,
      payload: targetPayload,
      recordId: recordId ?? targetPayload['id']?.toString(),
      createdAt: DateTime.now(),
    );
    _queue.add(item);
    pendingCountNotifier.value = _queue.length;
    await _persist();
  }

  /// Process queue by replaying writes to Supabase using upsert (idempotent, prevents duplicates)
  static Future<void> processQueue() async {
    if (_queue.isEmpty) return;

    final currentUid = AuthService.currentUser.id;
    if (currentUid.isEmpty) return;

    if (!SupabaseConfig.isConfigured) {
      debugPrint(
        'SyncQueueService: Supabase not configured, delaying queue replay.',
      );
      return;
    }

    final isConnected = await SupabaseConfig.ping();
    if (!isConnected) return;

    final itemsToProcess = _queue
        .where((i) => i.userId == currentUid || i.userId.isEmpty)
        .toList();

    for (final item in itemsToProcess) {
      try {
        final client = SupabaseConfig.client;

        if (item.action == 'delete') {
          final delId = item.recordId ?? item.payload['id']?.toString();
          if (delId != null && delId.isNotEmpty) {
            await client.from(item.table).delete().eq('id', delId);
          }
        } else {
          // Idempotent upsert matching on 'id' primary key
          final row = Map<String, dynamic>.from(item.payload);
          if (!row.containsKey('user_id') && currentUid.isNotEmpty) {
            row['user_id'] = currentUid;
          }
          await client.from(item.table).upsert(row, onConflict: 'id');
        }

        _queue.removeWhere((i) => i.id == item.id);
      } on sb.PostgrestException catch (pe) {
        debugPrint(
          'SyncQueueService Postgrest error for item ${item.id}: ${pe.message}',
        );
        // If it's a fatal schema/permission error that cannot be resolved by retry, remove it
        if (pe.code == '42501' || pe.code == '23503') {
          // RLS violation or foreign key violation
          _queue.removeWhere((i) => i.id == item.id);
        } else {
          break; // Transient error or network issue
        }
      } catch (e) {
        debugPrint('SyncQueueService error processing item ${item.id}: $e');
        final err = e.toString().toLowerCase();
        if (err.contains('socket') ||
            err.contains('network') ||
            err.contains('timeout') ||
            err.contains('connection')) {
          break; // Stop loop while offline
        }
        // Non-transient item error, remove to prevent queue stalling
        _queue.removeWhere((i) => i.id == item.id);
      }
    }

    pendingCountNotifier.value = _queue.length;
    await _persist();
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_queue.map((i) => i.toJson()).toList());
      await prefs.setString(_keyQueue, encoded);
    } catch (e) {
      debugPrint('SyncQueueService: persist error: $e');
    }
  }

  static Future<void> clearData() async {
    _queue.clear();
    pendingCountNotifier.value = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyQueue);
    } catch (e) {
      debugPrint('SyncQueueService: clearData error: $e');
    }
  }
}
