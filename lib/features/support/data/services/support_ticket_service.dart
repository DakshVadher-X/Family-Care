import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/support_ticket_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class SupportTicketService {
  static String get _keyStorage {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_support_tickets_v1_$uid'
        : 'fc_support_tickets_v1';
  }

  static final ValueNotifier<List<SupportTicketModel>> ticketsNotifier =
      ValueNotifier<List<SupportTicketModel>>([]);

  static List<SupportTicketModel> get currentTickets => ticketsNotifier.value;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyStorage);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        ticketsNotifier.value = decoded
            .map(
              (item) =>
                  SupportTicketModel.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      } else {
        if (AppConfig.kSeedDemoData) {
          final currentUser = AuthService.currentUser;
          final userName = currentUser.name.isNotEmpty
              ? currentUser.name
              : 'Family Member';
          final userEmail = currentUser.email.isNotEmpty
              ? currentUser.email
              : 'user@familycare.health';
          ticketsNotifier.value = [
            SupportTicketModel(
              id: 'ticket-101',
              userName: userName,
              userEmail: userEmail,
              category: 'Medication Refill',
              priority: 'High',
              subject: 'Metformin supply low',
              description: 'Prescription refill request for upcoming week.',
              status: 'IN_PROGRESS',
              createdAt: DateTime.now().subtract(const Duration(hours: 3)),
            ),
          ];
          await _persist();
        } else {
          ticketsNotifier.value = [];
        }
      }
    } catch (e) {
      debugPrint('SupportTicketService: init error: $e');
      ticketsNotifier.value = [];
    }

    // Synchronize with Supabase if online
    syncWithBackend();
  }

  static Future<void> syncWithBackend() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.supportTickets)
            .select()
            .order('created_at', ascending: false);

        if (rows.isNotEmpty) {
          final backendTickets = rows
              .map(
                (item) => SupabaseTables.supportTicketFromRow(
                  item as Map<String, dynamic>,
                ),
              )
              .toList();
          ticketsNotifier.value = backendTickets;
          await _persist();
        }
      } catch (e) {
        debugPrint('SupportTicketService: syncWithBackend error: $e');
      }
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
    final ticket = SupportTicketModel(
      id: IdUtils.newUuid(),
      userName: userName,
      userEmail: userEmail,
      category: category,
      priority: priority,
      subject: subject,
      description: description,
      status: 'OPEN',
      createdAt: DateTime.now(),
    );

    // Save locally immediately
    final updated = List<SupportTicketModel>.from(ticketsNotifier.value)
      ..insert(0, ticket);
    ticketsNotifier.value = updated;
    await _persist();

    final userId = AuthService.currentUser.id;
    if (userId.isNotEmpty) {
      final row = SupabaseTables.supportTicketToRow(ticket, userId);

      if (SupabaseConfig.isConfigured) {
        try {
          await SupabaseConfig.client
              .from(SupabaseTables.supportTickets)
              .upsert(row, onConflict: 'id');
          return true;
        } catch (e) {
          debugPrint('SupportTicketService: submitTicket remote error: $e');
        }
      }

      await SyncQueueService.enqueue(
        table: SupabaseTables.supportTickets,
        action: 'upsert',
        payload: row,
        recordId: ticket.id,
      );
    }

    return true;
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        ticketsNotifier.value.map((t) => t.toJson()).toList(),
      );
      await prefs.setString(_keyStorage, encoded);
    } catch (e) {
      debugPrint('SupportTicketService: persist error: $e');
    }
  }

  /// Wipe all local support tickets data
  static Future<void> clearData() async {
    ticketsNotifier.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyStorage);
    } catch (e) {
      debugPrint('SupportTicketService: clearData error: $e');
    }
  }
}
