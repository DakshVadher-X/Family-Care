import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/services/auth_service.dart';

class PendingSyncItem {
  final String id;
  final String endpoint;
  final String method;
  final Map<String, dynamic> body;
  final DateTime createdAt;

  PendingSyncItem({
    required this.id,
    required this.endpoint,
    this.method = 'POST',
    required this.body,
    required this.createdAt,
  });

  factory PendingSyncItem.fromJson(Map<String, dynamic> json) {
    return PendingSyncItem(
      id: json['id']?.toString() ?? '',
      endpoint: json['endpoint']?.toString() ?? '',
      method: json['method']?.toString() ?? 'POST',
      body: json['body'] is Map ? Map<String, dynamic>.from(json['body'] as Map) : {},
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'endpoint': endpoint,
      'method': method,
      'body': body,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}

class SyncQueueService {
  static String get _keyQueue => '${AuthService.storagePrefix}fc_pending_sync_queue';
  static final List<PendingSyncItem> _queue = [];
  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  static int get pendingCount => _queue.length;

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    _queue.clear();
    pendingCountNotifier.value = 0;
  }

  static Future<void> init() async {
    _queue.clear();
    pendingCountNotifier.value = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyQueue);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _queue.add(PendingSyncItem.fromJson(item));
            }
          }
          pendingCountNotifier.value = _queue.length;
        }
      }
    } catch (_) {}
  }


  static Future<void> enqueue({
    required String endpoint,
    String method = 'POST',
    required Map<String, dynamic> body,
  }) async {
    final item = PendingSyncItem(
      id: 'sync-${DateTime.now().millisecondsSinceEpoch}-${_queue.length}',
      endpoint: endpoint,
      method: method,
      body: body,
      createdAt: DateTime.now(),
    );
    _queue.add(item);
    pendingCountNotifier.value = _queue.length;
    await _persist();
  }

  static Future<void> processQueue() async {
    if (_queue.isEmpty) return;

    final isHealthy = await ApiClient.checkHealth();
    if (!isHealthy) return;

    final itemsToProcess = List<PendingSyncItem>.from(_queue);
    for (final item in itemsToProcess) {
      try {
        final res = await ApiClient.requestDetailed(
          item.endpoint,
          method: item.method,
          body: item.body,
        );

        if (!res.isNetworkError && (res.statusCode < 500 || res.statusCode == 200 || res.statusCode == 201)) {
          _queue.removeWhere((i) => i.id == item.id);
        } else if (res.isNetworkError) {
          // Still offline, stop processing until next trigger
          break;
        }
      } catch (_) {
        break;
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
    } catch (_) {}
  }
}
