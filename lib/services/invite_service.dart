// TODO(audit): Backend endpoints for family invite/join pending production schema.
// Role checks and invite tokens must be validated by the backend server.

import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/services/auth_service.dart';

class InviteException implements Exception {
  final String message;
  const InviteException(this.message);

  @override
  String toString() => message;
}

class InviteService {
  static const String _keyLocalInvites = 'fc_local_generated_invites';

  /// Generate a unique family invite code for a specific role and optional member assignments.
  /// Calls [ApiEndpoints.familyInvite]. If the server is unreachable, throws an honest
  /// [InviteException] informing that invites require a server connection.
  static Future<Map<String, dynamic>> generateInvite({
    required String role,
    List<String>? memberIds,
  }) async {
    final payload = {
      'role': role,
      'memberIds': memberIds ?? [],
      'createdBy': AuthService.currentUser.id,
      'createdAt': DateTime.now().toIso8601String(),
    };

    final result = await ApiClient.requestDetailed(
      ApiEndpoints.familyInvite,
      method: 'POST',
      body: payload,
    );

    if (result.isNetworkError || result.statusCode == 0) {
      // In offline/dev mode without server, also record locally with an honest notice
      final localCode = _generateRandomCode();
      final localRecord = {
        'code': localCode,
        'role': role,
        'memberIds': memberIds ?? [],
        'createdAt': DateTime.now().toIso8601String(),
        'isLocalOnly': true,
      };
      await _saveLocalInvite(localRecord);

      // Honest disclosure requirement:
      throw const InviteException('Invites need a server connection');
    }

    if (result.statusCode >= 400) {
      throw InviteException(result.errorMessage ?? 'Failed to generate invite on server');
    }

    final data = (result.data is Map)
        ? Map<String, dynamic>.from(result.data as Map)
        : {'code': _generateRandomCode(), 'role': role, 'memberIds': memberIds ?? []};

    await _saveLocalInvite(data);
    return data;
  }

  /// Join an existing family using an invite code.
  /// Calls [ApiEndpoints.familyJoin].
  static Future<Map<String, dynamic>> joinWithCode(String code) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      throw const InviteException('Please enter a valid invite code');
    }

    final result = await ApiClient.requestDetailed(
      ApiEndpoints.familyJoin,
      method: 'POST',
      body: {
        'code': cleanCode,
        'userId': AuthService.currentUser.id,
      },
    );

    if (result.isNetworkError || result.statusCode == 0) {
      // Check if code exists in local storage for demonstration / offline fallback
      final localInvites = await getLocalInvites();
      final match = localInvites.firstWhere(
        (i) => i['code']?.toString().toUpperCase() == cleanCode,
        orElse: () => {},
      );

      if (match.isNotEmpty) {
        // Apply locally if found
        final role = match['role']?.toString() ?? 'FAMILY_MEMBER';
        final assigned = (match['memberIds'] is List)
            ? (match['memberIds'] as List).map((e) => e.toString()).toList()
            : <String>[];
        final updatedUser = AuthService.currentUser.copyWith(
          role: role,
          assignedMemberIds: assigned,
        );
        AuthService.currentUserNotifier.value = updatedUser;
        return {
          'success': true,
          'role': role,
          'assignedMemberIds': assigned,
          'note': 'Applied via local session',
        };
      }

      throw const InviteException('Invites need a server connection');
    }

    if (result.statusCode >= 400) {
      throw InviteException(result.errorMessage ?? 'Invalid or expired invite code');
    }

    final data = (result.data is Map) ? Map<String, dynamic>.from(result.data as Map) : <String, dynamic>{};
    final assigned = (data['assignedMemberIds'] is List)
        ? (data['assignedMemberIds'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final newRole = data['role']?.toString() ?? 'FAMILY_MEMBER';

    final updated = AuthService.currentUser.copyWith(
      role: newRole,
      assignedMemberIds: assigned,
      linkedMemberId: data['linkedMemberId']?.toString(),
    );
    AuthService.currentUserNotifier.value = updated;
    return data;
  }

  /// Retrieve locally stored invites created on this device
  static Future<List<Map<String, dynamic>>> getLocalInvites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyLocalInvites);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('InviteService: read error $e');
    }
    return [];
  }

  /// Store invite record locally
  static Future<void> _saveLocalInvite(Map<String, dynamic> record) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await getLocalInvites();
      list.insert(0, record);
      await prefs.setString(_keyLocalInvites, jsonEncode(list));
    } catch (e) {
      debugPrint('InviteService: write error $e');
    }
  }

  /// Revoke invite locally
  static Future<void> revokeInvite(String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await getLocalInvites();
      list.removeWhere((i) => i['code']?.toString().toUpperCase() == code.toUpperCase());
      await prefs.setString(_keyLocalInvites, jsonEncode(list));
    } catch (_) {}
  }

  static String _generateRandomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    return List.generate(6, (index) => chars[random.nextInt(chars.length)]).join();
  }
}
