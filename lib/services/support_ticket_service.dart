import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/support_ticket_model.dart';
import 'package:familycare/services/auth_service.dart';

class SupportTicketService {
  static String get _keyStorage => '${AuthService.storagePrefix}fc_support_tickets_v1';
  static final ValueNotifier<List<SupportTicketModel>> ticketsNotifier =
      ValueNotifier<List<SupportTicketModel>>([]);

  static List<SupportTicketModel> get currentTickets => ticketsNotifier.value;

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    ticketsNotifier.value = [];
  }

  static Future<void> init() async {
    ticketsNotifier.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyStorage);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        ticketsNotifier.value = decoded
            .map((item) => SupportTicketModel.fromJson(item as Map<String, dynamic>))
            .toList();
      } else if (AuthService.isGuest) {
        // Pre-populate with initial demonstration tickets in guest mode only
        ticketsNotifier.value = [
          SupportTicketModel(
            id: 'ticket-101',
            userName: 'Sarah Johnson',
            userEmail: 'sarah.johnson@familycare.health',
            category: 'Medication Refill',
            priority: 'High',
            subject: 'Metformin 500mg supply low for Grandma Rose',
            description: 'Grandma Rose has 4 tablets remaining. Please approve pharmacy refill.',
            status: 'IN_PROGRESS',
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
          SupportTicketModel(
            id: 'ticket-102',
            userName: 'Grandma Rose',
            userEmail: 'rose.johnson@familycare.health',
            category: 'Technical Issue',
            priority: 'Medium',
            subject: 'Bluetooth Band Auto-Sync question',
            description: 'How do I check if my Fitbit Charge 6 is synced with the clinic portal?',
            status: 'OPEN',
            createdAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ];
        await _persist();
      }
    } catch (_) {}


    // Synchronize with Spring Boot Backend if online
    syncWithBackend();
  }

  static Future<void> syncWithBackend() async {
    if (!ApiClient.isLive) return;
    try {
      final response = await ApiClient.request(ApiEndpoints.supportTickets);
      if (response != null && response is List) {
        final backendTickets = response
            .map((item) => SupportTicketModel.fromJson(item as Map<String, dynamic>))
            .toList();
        if (backendTickets.isNotEmpty) {
          ticketsNotifier.value = backendTickets;
          await _persist();
        }
      }
    } catch (_) {}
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
      id: 'ticket-${DateTime.now().millisecondsSinceEpoch}',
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
    final updated = List<SupportTicketModel>.from(ticketsNotifier.value)..insert(0, ticket);
    ticketsNotifier.value = updated;
    await _persist();

    // Send to Spring Boot Backend if live
    try {
      if (ApiClient.isLive) {
        await ApiClient.request(
          ApiEndpoints.supportTickets,
          method: 'POST',
          body: ticket.toJson(),
        );
      }
    } catch (_) {}

    return true;
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(ticketsNotifier.value.map((t) => t.toJson()).toList());
      await prefs.setString(_keyStorage, encoded);
    } catch (_) {}
  }
}
