import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/user_model.dart';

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

  /// Reactive notifier for the currently authenticated user
  static final ValueNotifier<UserModel> currentUserNotifier =
      ValueNotifier<UserModel>(const UserModel(
    id: 'usr-active',
    name: 'Sarah Johnson',
    email: 'sarah.johnson@familycare.health',
    role: 'FAMILY_ADMIN',
  ));

  /// Direct getter for the currently authenticated user
  static UserModel get currentUser => currentUserNotifier.value;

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

  /// Securely save session details
  static Future<void> saveSession({
    required String email,
    String? id,
    String? name,
    String? role,
    bool rememberMe = true,
    String? token,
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
    );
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
      'sessionToken': token,
    };
  }

  /// Retrieve stored UserModel
  static Future<UserModel> getUserModel() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await getSessionToken();
    return UserModel(
      id: prefs.getString(_keyUserId) ?? 'usr-active',
      name: prefs.getString(_keyUserName) ?? 'Sarah Johnson',
      email: prefs.getString(_keyUserEmail) ?? 'sarah.johnson@familycare.health',
      role: prefs.getString(_keyUserRole) ?? 'FAMILY_ADMIN',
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
      body: {'email': email, 'password': password, 'role': role},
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

    await saveSession(
      id: userId,
      email: email,
      name: userName,
      role: role,
      rememberMe: rememberMe,
      token: token,
    );
    return true;
  }

  /// Attempt Register with Spring Boot backend, validating tokens
  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String role = 'FAMILY_ADMIN',
  }) async {
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.register,
      method: 'POST',
      body: {'fullName': name, 'email': email, 'password': password, 'role': role},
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
        role: role,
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
      role: role,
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

  /// Clear session
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyIsLoggedIn);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keySessionToken);
    await prefs.remove(_keyUserName);
    await prefs.remove(_keyUserRole);
    await prefs.remove(_keyLastLogin);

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

    currentUserNotifier.value = const UserModel(
      id: 'usr-guest',
      name: 'Family Member',
      email: 'guest@familycare.health',
      role: 'FAMILY_ADMIN',
    );
  }
}
