import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/family_chat_message.dart';
import 'package:familycare/services/auth_service.dart';

class FamilyChatService {
  static String get _prefKey => '${AuthService.storagePrefix}familycare_family_chat_messages';

  static final ValueNotifier<List<FamilyChatMessage>> messagesNotifier =
      ValueNotifier<List<FamilyChatMessage>>([]);

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    messagesNotifier.value = [];
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);

    if (raw != null) {
      try {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        messagesNotifier.value = decoded
            .map((item) => FamilyChatMessage.fromJson(item as Map<String, dynamic>))
            .toList();
        return;
      } catch (_) {}
    }

    // Default conversational starter messages only for Guest Demo mode
    if (AuthService.isGuest) {
      final now = DateTime.now();
      messagesNotifier.value = [
        FamilyChatMessage(
          id: 'msg-1',
          senderName: 'Grandma Rose',
          senderRole: 'Senior Parent',
          text: 'Good morning everyone! Just took my morning Metformin with breakfast ☕💊',
          timestamp: now.subtract(const Duration(minutes: 50)),
          isMe: false,
          quickTag: 'Took Medicine 💊',
        ),
        FamilyChatMessage(
          id: 'msg-2',
          senderName: 'Sarah Johnson',
          senderRole: 'Family Admin',
          text: 'Wonderful Grandma! Don\'t forget your 11 AM light walk in the garden 🌸',
          timestamp: now.subtract(const Duration(minutes: 42)),
          isMe: true,
        ),
        FamilyChatMessage(
          id: 'msg-3',
          senderName: 'Michael Johnson',
          senderRole: 'Spouse',
          text: 'Consultation with Dr. Sarah Lin is confirmed for Thursday 10:30 AM 🏥',
          timestamp: now.subtract(const Duration(minutes: 25)),
          isMe: false,
          quickTag: 'Doctor Visit 🏥',
        ),
        FamilyChatMessage(
          id: 'msg-4',
          senderName: 'Grandma Rose',
          senderRole: 'Senior Parent',
          text: 'Thank you dear! Feeling healthy and well today ❤️',
          timestamp: now.subtract(const Duration(minutes: 10)),
          isMe: false,
          quickTag: 'Feeling Good 😊',
        ),
      ];
      await _persist();
    } else {
      messagesNotifier.value = [];
    }
  }


  static Future<void> sendMessage(String text, {String? quickTag, String? targetMember}) async {
    if (text.trim().isEmpty) return;

    final currentUser = AuthService.currentUser;
    final newMsg = FamilyChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      senderName: currentUser.name,
      senderRole: currentUser.role == 'FAMILY_ADMIN'
          ? 'Admin'
          : (currentUser.role == 'CAREGIVER' ? 'Caregiver' : 'Family'),
      text: text.trim(),
      timestamp: DateTime.now(),
      isMe: true,
      quickTag: quickTag,
    );

    messagesNotifier.value = [...messagesNotifier.value, newMsg];
    await _persist();
  }

  static Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(messagesNotifier.value.map((m) => m.toJson()).toList());
    await prefs.setString(_prefKey, encoded);
  }

  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
    await init();
  }
}
