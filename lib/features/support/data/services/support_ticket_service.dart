import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/support/data/models/support_ticket_model.dart';
import 'package:familycare/services/sync_queue_service.dart';

class SupportTicketService {
  static String get _keyStorage {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_support_tickets_$uid' : 'fc_support_tickets_v1';
  }

  static final ValueNotifier<List<SupportTicketModel>> ticketsNotifier =
      ValueNotifier<List<SupportTicketModel>>([]);

  static List<SupportTicketModel> get currentTickets => ticketsNotifier.value;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyStorage);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        ticketsNotifier.value = decoded
            .map((e) => SupportTicketModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        ticketsNotifier.value = [];
      }

      if (ApiClient.baseUrl.isNotEmpty && AuthService.currentUser.id.isNotEmpty) {
        unawaited(syncWithBackend());
      }
    } catch (e) {
      debugPrint('SupportTicketService init error: $e');
    }
  }

  static String _mapCategoryToBackend(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.contains('med') || clean.contains('refill')) return 'MEDICINES';
    if (clean.contains('appoint')) return 'APPOINTMENTS';
    if (clean.contains('tech') || clean.contains('bug')) return 'BUG';
    if (clean.contains('caregiver') || clean.contains('account')) return 'ACCOUNT';
    return 'OTHER';
  }

  static String _mapCategoryFromBackend(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'MEDICINES':
        return 'Medication Refill';
      case 'APPOINTMENTS':
        return 'Appointments';
      case 'BUG':
        return 'Technical Issue';
      case 'ACCOUNT':
        return 'Caregiver Question';
      default:
        return 'General Support';
    }
  }

  static String _mapPriorityToBackend(String raw) {
    switch (raw.trim().toUpperCase()) {
      case 'LOW':
        return 'LOW';
      case 'HIGH':
      case 'URGENT':
        return 'HIGH';
      default:
        return 'MEDIUM';
    }
  }

  static SupportTicketModel _fromApiDto(Map<String, dynamic> dto, {SupportTicketModel? existing}) {
    final messages = dto['messages'] as List?;
    final description = (messages != null && messages.isNotEmpty)
        ? messages.first['body']?.toString() ?? existing?.description ?? ''
        : existing?.description ?? '';
    return SupportTicketModel(
      id: dto['id']?.toString() ?? '',
      userName: AuthService.currentUser.name,
      userEmail: AuthService.currentUser.email,
      category: _mapCategoryFromBackend(dto['category']?.toString()),
      priority: dto['priority']?.toString() ?? 'MEDIUM',
      subject: dto['subject']?.toString() ?? '',
      description: description,
      status: dto['status']?.toString() ?? 'OPEN',
      createdAt: DateTime.tryParse(dto['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  static Future<void> syncWithBackend() async {
    try {
      final userId = AuthService.currentUser.id;
      final token = await AuthService.getSessionToken();
      if (ApiClient.baseUrl.isNotEmpty && userId.isNotEmpty && token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(ApiEndpoints.supportTickets, token: token);
        if (res.isSuccess && res.data is Map && res.data['items'] is List) {
          final existingById = {for (final t in ticketsNotifier.value) t.id: t};
          final serverItems = (res.data['items'] as List)
              .map((e) {
                final map = Map<String, dynamic>.from(e as Map);
                return _fromApiDto(map, existing: existingById[map['id']?.toString()]);
              })
              .toList();

          final serverIds = serverItems.map((t) => t.id).toSet();
          final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.supportTickets);
          for (final local in ticketsNotifier.value) {
            if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
              serverItems.add(local);
            }
          }

          ticketsNotifier.value = serverItems;
          await _persist();
        }
      }
    } catch (e) {
      debugPrint('SupportTicketService: syncWithBackend error (keeping local cache): $e');
    }
  }

  static Future<bool> submitTicket({
    required String userName,
    required String userEmail,
    required String category,
    required String priority,
    required String subject,
    required String description,
  }) async {
    SyncQueueService.lastOperationQueuedOffline = false;
    final normalizedSubject = subject.trim().length < 5
        ? '${subject.trim()} - Support'
        : subject.trim();
    final localId = IdUtils.newUuid();
    final ticket = SupportTicketModel(
      id: localId,
      userName: userName,
      userEmail: userEmail,
      category: category,
      priority: priority,
      subject: normalizedSubject,
      description: description,
      status: 'OPEN',
      createdAt: DateTime.now(),
    );

    final updatedList = [ticket, ...ticketsNotifier.value];
    ticketsNotifier.value = updatedList;
    await _persist();

    final payload = {
      'subject': normalizedSubject,
      'category': _mapCategoryToBackend(category),
      'priority': _mapPriorityToBackend(priority),
      'message': description.trim().isEmpty ? normalizedSubject : description.trim(),
    };

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty) {
      final res = await ApiClient.requestDetailed(
        ApiEndpoints.supportTickets,
        method: 'POST',
        body: payload,
        token: token,
        extraHeaders: {'Idempotency-Key': localId},
      );
      if (res.isSuccess && res.data is Map) {
        final serverTicket = _fromApiDto(
          Map<String, dynamic>.from(res.data as Map),
          existing: ticket,
        );
        final list = List<SupportTicketModel>.from(ticketsNotifier.value);
        final idx = list.indexWhere((t) => t.id == localId);
        if (idx != -1) {
          list[idx] = serverTicket;
          ticketsNotifier.value = list;
          await _persist();
        }
        return true;
      }
      if (!res.isNetworkError) {
        ticketsNotifier.value = ticketsNotifier.value.where((t) => t.id != localId).toList();
        await _persist();
        return false;
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.supportTickets,
      action: 'upsert',
      recordId: localId,
      payload: payload,
    );
    return true;
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyStorage,
        jsonEncode(ticketsNotifier.value.map((t) => t.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('SupportTicketService persist error: $e');
    }
  }

  static void resetMemory() {
    ticketsNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) await prefs.remove(_keyStorage);
    resetMemory();
  }
}
