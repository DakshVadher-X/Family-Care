import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/services/vitals_service.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/family_chat_service.dart';
import 'package:familycare/services/support_ticket_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

class AuthService {
  static const bool allowOfflineLogin = kDebugMode;
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static const String _keyIsLoggedIn = 'fc_auth_is_logged_in';
  static const String _keyUserId = 'fc_auth_user_id';
  static const String _keyUserEmail = 'fc_auth_user_email';
  static const String _keyUserName = 'fc_auth_user_name';
  static const String _keyUserRole = 'fc_auth_user_role';
  static const String _keySessionToken = 'fc_auth_session_token';
  static const String _keySecureSessionToken = 'fc_auth_secure_session_token';
  static const String _keyRememberMe = 'fc_auth_remember_me';
  static const String _keyLastLogin = 'fc_auth_last_login';
  static const String _keyBiometrics = 'fc_auth_biometrics_enabled';
  static const String _keyLinkedMemberId = 'fc_auth_linked_member_id';
  static const String _keyAssignedMemberIds = 'fc_auth_assigned_member_ids';

  /// Reactive notifier for the currently authenticated user
  static final ValueNotifier<UserModel> currentUserNotifier =
      ValueNotifier<UserModel>(const UserModel(
    id: 'usr-guest',
    name: 'Sarah Johnson (Guest Admin)',
    email: 'sarah.johnson@familycare.health',
    role: 'FAMILY_ADMIN',
  ));

  /// Direct getter for the currently authenticated user
  static UserModel get currentUser => currentUserNotifier.value;

  /// Whether current session is in guest demo mode
  static bool get isGuest =>
      currentUser.id == 'usr-guest' || currentUser.id.isEmpty;

  /// Storage prefix for user data namespacing (A1)
  static String get storagePrefix =>
      isGuest ? 'guest_' : 'u_${currentUser.id}_';


  static String formatNameFromEmail(String email) {
    if (!email.contains('@')) return 'Family Member';
    final handle = email.split('@').first;
    final parts = handle.split(RegExp(r'[._\-]'));
    final formatted = parts
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase())
        .join(' ');
    return formatted.isNotEmpty ? formatted : 'Family Member';
  }

  /// Get the session token securely from FlutterSecureStorage with migration from SharedPreferences.
  static Future<String?> getSessionToken() async {
    try {
      final secureToken = await _secureStorage.read(key: _keySecureSessionToken);
      if (secureToken != null && secureToken.isNotEmpty) {
        return secureToken;
      }
      // Migration: check legacy token in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final oldToken = prefs.getString(_keySessionToken);
      if (oldToken != null && oldToken.isNotEmpty) {
        await _secureStorage.write(key: _keySecureSessionToken, value: oldToken);
        await prefs.remove(_keySessionToken);
        return oldToken;
      }
    } catch (e) {
      debugPrint('AuthService: secure storage read failed: $e');
    }
    return null;
  }

  /// Check whether an authenticated session currently exists
  static Future<bool> isLoggedIn() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;
      final token = await getSessionToken();

      if (loggedIn && token != null && token.isNotEmpty) {
        final user = await getUserModel();
        currentUserNotifier.value = user;
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Migrate any existing un-prefixed data once into the 'guest_' namespace (A2)
  static Future<void> migrateLegacyDataIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const legacyKeys = [
        'fc_family_members_v1',
        'fc_medicines_v1',
        'fc_adherence_history',
        'fc_last_rollover_date',
        'fc_appointments_v1',
        'fc_records_v1',
        'fc_vitals_v1',
        'fc_activities_v1',
        'familycare_family_chat_messages',
        'fc_support_tickets_v1',
        'fc_pending_sync_queue',
        'fc_seeded_v1',
      ];
      for (final key in legacyKeys) {
        if (prefs.containsKey(key)) {
          final val = prefs.get(key);
          final newKey = 'guest_$key';
          if (!prefs.containsKey(newKey)) {
            if (val is String) {
              await prefs.setString(newKey, val);
            } else if (val is bool) {
              await prefs.setBool(newKey, val);
            } else if (val is int) {
              await prefs.setInt(newKey, val);
            } else if (val is double) {
              await prefs.setDouble(newKey, val);
            } else if (val is List<String>) {
              await prefs.setStringList(newKey, val);
            }
          }
          await prefs.remove(key);
        }
      }
    } catch (e) {
      debugPrint('AuthService: migration error $e');
    }
  }

  /// Reload all services for the currently signed-in user's namespace (A1)
  static Future<void> reloadAllUserData() async {
    await SyncQueueService.init();
    await ActivityService.init();
    await FamilyService.init();
    await MedicineService.init();
    await AppointmentService.init();
    await RecordService.init();
    await VitalsService.init();
    await FamilyChatService.init();
    await SupportTicketService.init();
  }

  /// Clear all in-memory lists on sign-out (A1)
  static void clearAllUserData() {
    SyncQueueService.clearMemory();
    ActivityService.clearMemory();
    FamilyService.clearMemory();
    MedicineService.clearMemory();
    AppointmentService.clearMemory();
    RecordService.clearMemory();
    VitalsService.clearMemory();
    FamilyChatService.clearMemory();
    SupportTicketService.clearMemory();
  }

  /// Securely save session details
  static Future<void> saveSession({
    required String email,
    String? id,
    String? name,
    String? role,
    bool rememberMe = true,
    String? token,
    String? linkedMemberId,
    List<String>? assignedMemberIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final sessionToken = token ??
        'fc_sess_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000000).toString().padLeft(6, '0')}';

    final displayName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : formatNameFromEmail(email);
    final userRole = role ?? 'FAMILY_ADMIN';
    final userId = id ?? 'usr-${DateTime.now().millisecondsSinceEpoch}';

    await prefs.setBool(_keyIsLoggedIn, true);
    await prefs.setString(_keyUserId, userId);
    await prefs.setString(_keyUserEmail, email);
    await prefs.setString(_keyUserName, displayName);
    await prefs.setString(_keyUserRole, userRole);
    await prefs.setBool(_keyRememberMe, rememberMe);
    await prefs.setString(
      _keyLastLogin,
      DateTime.now().toIso8601String(),
    );

    if (linkedMemberId != null) {
      await prefs.setString(_keyLinkedMemberId, linkedMemberId);
    } else {
      await prefs.remove(_keyLinkedMemberId);
    }

    if (assignedMemberIds != null && assignedMemberIds.isNotEmpty) {
      await prefs.setStringList(_keyAssignedMemberIds, assignedMemberIds);
    } else {
      await prefs.remove(_keyAssignedMemberIds);
    }

    // Persist session token in FlutterSecureStorage and clear from SharedPreferences
    try {
      await _secureStorage.write(key: _keySecureSessionToken, value: sessionToken);
    } catch (e) {
      debugPrint('AuthService: secure storage write failed: $e');
    }
    await prefs.remove(_keySessionToken);

    currentUserNotifier.value = UserModel(
      id: userId,
      name: displayName,
      email: email,
      role: userRole,
      sessionToken: sessionToken,
      linkedMemberId: linkedMemberId,
      assignedMemberIds: assignedMemberIds ?? const [],
    );

    // Load newly active user's namespaced dataset
    await reloadAllUserData();
  }

  /// Retrieve stored user profile information as Map
  static Future<Map<String, String?>> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await getSessionToken();
    return {
      'id': prefs.getString(_keyUserId),
      'email': prefs.getString(_keyUserEmail),
      'name': prefs.getString(_keyUserName),
      'role': prefs.getString(_keyUserRole),
      'linkedMemberId': prefs.getString(_keyLinkedMemberId),
      'sessionToken': token,
    };
  }

  /// Retrieve stored UserModel
  static Future<UserModel> getUserModel() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await getSessionToken();
    final assigned = prefs.getStringList(_keyAssignedMemberIds) ?? const [];
    return UserModel(
      id: prefs.getString(_keyUserId) ?? 'usr-active',
      name: prefs.getString(_keyUserName) ?? 'Sarah Johnson',
      email: prefs.getString(_keyUserEmail) ?? 'sarah.johnson@familycare.health',
      role: prefs.getString(_keyUserRole) ?? 'FAMILY_ADMIN',
      linkedMemberId: prefs.getString(_keyLinkedMemberId),
      assignedMemberIds: assigned,
      sessionToken: token,
    );
  }

  /// Get remembered email if remember-me was chosen
  static Future<String?> getRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final rememberMe = prefs.getBool(_keyRememberMe) ?? false;
    if (rememberMe) {
      return prefs.getString(_keyUserEmail);
    }
    return null;
  }

  /// Biometric login toggle persistence
  static Future<bool> isBiometricsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometrics) ?? true;
  }

  static Future<void> setBiometricsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometrics, enabled);
  }

  /// Attempt Login with Spring Boot backend, validating credentials and tokens
  static Future<bool> login({
    required String email,
    required String password,
    String role = 'FAMILY_ADMIN',
    bool rememberMe = true,
  }) async {
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.login,
      method: 'POST',
      body: {'email': email, 'password': password},
    );

    if (result.isNetworkError) {
      if (!allowOfflineLogin) {
        throw const AuthException(
          'Cannot reach server - use Guest Demo mode or try again',
        );
      }
      // Offline fallback in debug mode
      await saveSession(
        email: email,
        name: formatNameFromEmail(email),
        role: role,
        rememberMe: rememberMe,
      );
      return true;
    }

    if (result.statusCode >= 400) {
      throw AuthException(
        result.errorMessage ?? 'Invalid email or password (status: ${result.statusCode})',
      );
    }

    final data = result.data;
    final token = (data is Map && data['token'] != null)
        ? data['token'].toString()
        : null;

    if (token == null || token.isEmpty) {
      throw const AuthException(
        'Server did not return a valid session token.',
      );
    }

    final userMap = (data is Map && data['user'] is Map) ? data['user'] : null;
    final userId = userMap?['id']?.toString() ??
        (data is Map ? data['id']?.toString() : null) ??
        'usr-${DateTime.now().millisecondsSinceEpoch}';
    final userName = userMap?['name']?.toString() ?? formatNameFromEmail(email);
    final userRole = userMap?['role']?.toString() ??
        (data is Map ? data['role']?.toString() : null) ??
        role;
    final linkedMemberId = userMap?['linkedMemberId']?.toString();
    final assignedMemberIds = (userMap?['assignedMemberIds'] is List)
        ? (userMap!['assignedMemberIds'] as List).map((e) => e.toString()).toList()
        : <String>[];

    await saveSession(
      id: userId,
      email: email,
      name: userName,
      role: userRole,
      rememberMe: rememberMe,
      token: token,
      linkedMemberId: linkedMemberId,
      assignedMemberIds: assignedMemberIds,
    );
    return true;
  }

  /// Attempt Register with Spring Boot backend, validating tokens.
  /// Any newly registered account becomes FAMILY_ADMIN of their new family (A5).
  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String role = 'FAMILY_ADMIN',
  }) async {
    const adminRole = 'FAMILY_ADMIN';
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.register,
      method: 'POST',
      body: {'fullName': name, 'email': email, 'password': password, 'role': adminRole},
    );

    if (result.isNetworkError) {
      if (!allowOfflineLogin) {
        throw const AuthException(
          'Cannot reach server - use Guest Demo mode or try again',
        );
      }
      // Offline fallback in debug mode
      await saveSession(
        email: email,
        name: name,
        role: adminRole,
        rememberMe: true,
      );
      return true;
    }

    if (result.statusCode >= 400) {
      throw AuthException(
        result.errorMessage ?? 'Registration failed (status: ${result.statusCode})',
      );
    }

    final data = result.data;
    final token = (data is Map && data['token'] != null)
        ? data['token'].toString()
        : null;

    if (token == null || token.isEmpty) {
      throw const AuthException(
        'Server did not return a valid session token.',
      );
    }

    final userMap = (data is Map && data['user'] is Map) ? data['user'] : null;
    final userId = userMap?['id']?.toString() ??
        (data is Map ? data['id']?.toString() : null) ??
        'usr-${DateTime.now().millisecondsSinceEpoch}';

    await saveSession(
      id: userId,
      email: email,
      name: name,
      role: adminRole,
      rememberMe: true,
      token: token,
    );
    return true;
  }

  /// Quick Demo / Guest entry
  static Future<void> loginAsGuest() async {
    await saveSession(
      id: 'usr-guest',
      email: 'demo.caregiver@familycare.health',
      name: 'Sarah Johnson (Guest Admin)',
      role: 'FAMILY_ADMIN',
      rememberMe: true,
    );
  }

  /// Clear session and flush in-memory lists (A1)
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyIsLoggedIn);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keySessionToken);
    await prefs.remove(_keyUserName);
    await prefs.remove(_keyUserRole);
    await prefs.remove(_keyLastLogin);
    await prefs.remove(_keyLinkedMemberId);
    await prefs.remove(_keyAssignedMemberIds);

    try {
      await _secureStorage.delete(key: _keySecureSessionToken);
    } catch (e) {
      debugPrint('AuthService: error deleting secure token: $e');
    }

    final rememberMe = prefs.getBool(_keyRememberMe) ?? false;
    if (!rememberMe) {
      await prefs.remove(_keyUserEmail);
      await prefs.remove(_keyRememberMe);
    }

    // Clear active in-memory lists from memory
    clearAllUserData();

    currentUserNotifier.value = const UserModel(
      id: 'usr-guest',
      name: 'Family Member',
      email: 'guest@familycare.health',
      role: 'FAMILY_ADMIN',
    );
  }
}

