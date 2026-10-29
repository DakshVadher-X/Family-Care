import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/services/vitals_service.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/support_ticket_service.dart';
import 'package:familycare/services/family_chat_service.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/services/shake_detector_service.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

class AuthService {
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
  static const String _keyHasAccountOnDevice = 'fc_has_account_on_device';

  /// Reactive notifier for the currently authenticated user
  /// Empty unauthenticated placeholder on app start
  static final ValueNotifier<UserModel> currentUserNotifier =
      ValueNotifier<UserModel>(
        const UserModel(id: '', name: '', email: '', role: ''),
      );

  /// Direct getter for the currently authenticated user
  static UserModel get currentUser => currentUserNotifier.value;

  /// Whether the currently authenticated user has administrative permission to manage family members.
  static bool get canManageFamily => currentUser.canManageFamily;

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
    if (SupabaseConfig.isConfigured) {
      final session = SupabaseConfig.client.auth.currentSession;
      if (session != null && !session.isExpired) {
        return session.accessToken;
      }
    }

    try {
      final secureToken = await _secureStorage.read(
        key: _keySecureSessionToken,
      );
      if (secureToken != null && secureToken.isNotEmpty) {
        return secureToken;
      }
    } catch (e) {
      debugPrint('AuthService: secure storage read failed: $e');
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keySessionToken);
    } catch (_) {
      return null;
    }
  }

  /// Check whether an authenticated session currently exists and user ID is valid
  static Future<bool> isLoggedIn() async {
    try {
      // 1. If Supabase is configured, check active Supabase Auth session
      if (SupabaseConfig.isConfigured) {
        final session = SupabaseConfig.client.auth.currentSession;
        final user = SupabaseConfig.client.auth.currentUser;

        if (session != null &&
            !session.isExpired &&
            user != null &&
            user.id.isNotEmpty) {
          final userModel = await _loadProfileForUser(
            user.id,
            user.email ?? '',
            user.userMetadata,
            session.accessToken,
          );
          currentUserNotifier.value = userModel;
          return true;
        }
      }

      // 2. Fallback to cached local preferences
      final prefs = await SharedPreferences.getInstance();
      final loggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;

      if (loggedIn) {
        final user = await getUserModel();
        if (user.id.isNotEmpty) {
          currentUserNotifier.value = user;
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('AuthService: isLoggedIn error: $e');
      return false;
    }
  }

  /// Check if any account previously existed on this device
  static Future<bool> hasExistingAccount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasFlag = prefs.getBool(_keyHasAccountOnDevice) ?? false;
      final email = prefs.getString(_keyUserEmail);
      return hasFlag || (email != null && email.isNotEmpty);
    } catch (_) {
      return false;
    }
  }

  /// Helper to load user profile from profiles table or fall back to userMetadata/cache
  static Future<UserModel> _loadProfileForUser(
    String userId,
    String email,
    Map<String, dynamic>? metadata,
    String? token,
  ) async {
    String name =
        metadata?['full_name']?.toString() ??
        metadata?['name']?.toString() ??
        formatNameFromEmail(email);
    String role = 'FAMILY_MEMBER'; // Safe default role

    if (SupabaseConfig.isConfigured) {
      try {
        dynamic row;
        try {
          row = await SupabaseConfig.client
              .from(SupabaseTables.profiles)
              .select()
              .eq('id', userId)
              .maybeSingle();
        } catch (_) {
          try {
            row = await SupabaseConfig.client
                .from(SupabaseTables.profiles)
                .select()
                .eq('user_id', userId)
                .maybeSingle();
          } catch (_) {}
        }

        if (row != null) {
          name =
              row['full_name']?.toString() ?? row['name']?.toString() ?? name;
          role = row['role']?.toString() ?? role;
        }
      } catch (e) {
        debugPrint('AuthService: load profile error: $e');
      }
    }

    return UserModel(
      id: userId,
      name: name,
      email: email,
      role: role,
      sessionToken: token,
    );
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

    final userId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : IdUtils.newUuid();
    final sessionToken = (token != null && token.isNotEmpty)
        ? token
        : 'fc_sess_${userId.replaceAll("-", "")}';
    final displayName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : formatNameFromEmail(email);
    final userRole = (role != null && role.trim().isNotEmpty)
        ? role
        : 'FAMILY_ADMIN';

    await prefs.setBool(_keyIsLoggedIn, true);
    await prefs.setString(_keyUserId, userId);
    await prefs.setString(_keyUserEmail, email);
    await prefs.setString(_keyUserName, displayName);
    await prefs.setString(_keyUserRole, userRole);
    await prefs.setBool(_keyRememberMe, rememberMe);
    await prefs.setBool(_keyHasAccountOnDevice, true);
    await prefs.setString(_keyLastLogin, DateTime.now().toIso8601String());

    bool secureSaved = false;
    if (sessionToken.isNotEmpty) {
      try {
        await _secureStorage.write(
          key: _keySecureSessionToken,
          value: sessionToken,
        );
        secureSaved = true;
      } catch (e) {
        debugPrint('AuthService: secure storage write failed: $e');
      }
    }

    if (secureSaved) {
      await prefs.remove(_keySessionToken);
    } else if (sessionToken.isNotEmpty) {
      await prefs.setString(_keySessionToken, sessionToken);
    }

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

  /// Retrieve stored UserModel without hard-coded defaults
  static Future<UserModel> getUserModel() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await getSessionToken();
    return UserModel(
      id: prefs.getString(_keyUserId) ?? '',
      name: prefs.getString(_keyUserName) ?? '',
      email: prefs.getString(_keyUserEmail) ?? '',
      role: prefs.getString(_keyUserRole) ?? '',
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

  /// Validate current session with Supabase Auth or backend
  /// Returns false on expired/invalid session or any error.
  static Future<bool> validateSession() async {
    if (SupabaseConfig.isConfigured) {
      try {
        final session = SupabaseConfig.client.auth.currentSession;
        if (session == null || session.isExpired) {
          return false;
        }
        final user = SupabaseConfig.client.auth.currentUser;
        if (user == null || user.id.isEmpty) {
          return false;
        }

        final model = await _loadProfileForUser(
          user.id,
          user.email ?? currentUser.email,
          user.userMetadata,
          session.accessToken,
        );
        currentUserNotifier.value = model;
        return true;
      } catch (e) {
        debugPrint('AuthService: validateSession failed: $e');
        return false;
      }
    }

    // When server connection is unconfigured or offline, unverified session returns false
    return false;
  }

  static bool lastRegistrationRequiresConfirmation = false;

  /// Attempt Login with Supabase Auth, validating credentials and tokens.
  /// Saves role and name returned by the SERVER/profiles table, never the client role.
  static Future<bool> login({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AuthException(
        'Supabase authentication is not configured. Provide SUPABASE_PUBLISHABLE_KEY via --dart-define.',
      );
    }

    try {
      final response = await SupabaseConfig.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final user = response.user;
      final session = response.session;
      if (user == null || session == null) {
        throw const AuthException('Invalid email or password');
      }

      final userId = user.id; // Supabase user UUID

      // Fetch profile from server table
      String userName =
          user.userMetadata?['full_name']?.toString() ??
          user.userMetadata?['name']?.toString() ??
          formatNameFromEmail(email);
      String userRole =
          'FAMILY_MEMBER'; // safe default; never trust client role metadata

      try {
        dynamic profileRow;
        try {
          profileRow = await SupabaseConfig.client
              .from(SupabaseTables.profiles)
              .select()
              .eq('id', userId)
              .maybeSingle();
        } catch (_) {
          try {
            profileRow = await SupabaseConfig.client
                .from(SupabaseTables.profiles)
                .select()
                .eq('user_id', userId)
                .maybeSingle();
          } catch (_) {}
        }

        if (profileRow != null) {
          userName =
              profileRow['full_name']?.toString() ??
              profileRow['name']?.toString() ??
              userName;
          userRole = profileRow['role']?.toString() ?? userRole;
        } else {
          // Idempotent upsert if signup trigger has not executed yet
          try {
            await SupabaseConfig.client.from(SupabaseTables.profiles).upsert({
              'id': userId,
              'email': email.trim(),
              'full_name': userName,
              'role': 'FAMILY_MEMBER',
              'updated_at': DateTime.now().toIso8601String(),
            });
          } catch (_) {
            try {
              await SupabaseConfig.client.from(SupabaseTables.profiles).upsert({
                'user_id': userId,
                'email': email.trim(),
                'name': userName,
                'role': 'FAMILY_MEMBER',
                'updated_at': DateTime.now().toIso8601String(),
              });
            } catch (_) {}
          }
        }
      } catch (pe) {
        debugPrint('AuthService: profile fetch/upsert note: $pe');
      }

      await saveSession(
        id: userId,
        email: email.trim(),
        name: userName,
        role: userRole,
        rememberMe: rememberMe,
        token: session.accessToken,
      );

      // Initialize per-user isolated data services
      await initUserData();
      return true;
    } on sb.AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('invalid login') ||
          msg.contains('invalid credentials') ||
          msg.contains('invalid email or password')) {
        throw const AuthException('Invalid email or password');
      }
      if (msg.contains('user not found') || msg.contains('no account')) {
        throw const AuthException(
          'No account found with this email. Please sign up first',
        );
      }
      if (msg.contains('disabled') ||
          msg.contains('banned') ||
          msg.contains('deactivated')) {
        throw const AuthException(
          'Account is disabled. Please contact support',
        );
      }
      if (msg.contains('email not confirmed')) {
        throw const AuthException(
          'Please verify your email address before logging in.',
        );
      }
      throw AuthException(e.message);
    } catch (e) {
      if (e is AuthException) rethrow;
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('socket') ||
          errStr.contains('network') ||
          errStr.contains('timeout') ||
          errStr.contains('failed to connect')) {
        throw const AuthException('Cannot reach server, check your connection');
      }
      throw AuthException('Login failed: $e');
    }
  }

  /// Attempt Register with Supabase Auth.
  /// On 2xx, does NOT call saveSession and does NOT return a token or user to the client.
  /// User must log in explicitly with credentials to ensure verified flow.
  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String role = 'FAMILY_ADMIN',
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw const AuthException(
        'Supabase authentication is not configured. Provide SUPABASE_PUBLISHABLE_KEY via --dart-define.',
      );
    }

    try {
      final response = await SupabaseConfig.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': name.trim(), 'role': role},
      );

      if (response.user == null) {
        throw const AuthException(
          'Registration failed. Please verify your details.',
        );
      }

      // Track if confirmation email is required
      final bool emailConfirmed =
          response.user?.emailConfirmedAt != null || response.session != null;
      lastRegistrationRequiresConfirmation = !emailConfirmed;

      // If Supabase project has email confirmations disabled and created a session,
      // explicitly sign out so the user must follow the required flow: Sign Up FIRST -> Sign In SECOND.
      if (SupabaseConfig.client.auth.currentSession != null) {
        try {
          await SupabaseConfig.client.auth.signOut();
        } catch (_) {}
      }

      // Mark device as having had an account created
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_keyHasAccountOnDevice, true);
      } catch (_) {}

      // On 2xx do NOT call saveSession, do NOT log in. Return success only!
      return true;
    } on sb.AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('already in use') ||
          msg.contains('unique constraint')) {
        throw const AuthException(
          'An account with this email already exists. Please log in.',
        );
      }
      if (msg.contains('weak password') ||
          msg.contains('password should be at least')) {
        throw AuthException(e.message);
      }
      throw AuthException(e.message);
    } catch (e) {
      if (e is AuthException) rethrow;
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('socket') ||
          errStr.contains('network') ||
          errStr.contains('timeout') ||
          errStr.contains('failed to connect')) {
        throw const AuthException('Cannot reach server, check your connection');
      }
      throw AuthException('Registration failed: $e');
    }
  }

  /// Initialize all per-user services after a real login
  static Future<void> initUserData() async {
    try {
      await SyncQueueService.init();
      await FamilyService.init();
      await MedicineService.init();
      await AppointmentService.init();
      await RecordService.init();
      await VitalsService.init();
      await ActivityService.init();
      await SupportTicketService.init();
      await FamilyChatService.init();
      await ShakeDetectorService.init();
    } catch (e) {
      debugPrint('AuthService: initUserData error: $e');
    }
  }

  /// Wipe all per-user local data, queues, and notifiers so the next account starts clean
  static Future<void> clearUserData() async {
    try {
      await FamilyService.clearData();
      await MedicineService.clearData();
      await AppointmentService.clearData();
      await RecordService.clearData();
      await VitalsService.clearData();
      await ActivityService.clearData();
      await SupportTicketService.clearData();
      await FamilyChatService.clearData();
      await SyncQueueService.clearData();
      await ShakeDetectorService.clearData();
      await NotificationService.cancelAll();
    } catch (e) {
      debugPrint('AuthService: clearUserData error: $e');
    }
  }

  /// Clear session and wipe all user data
  static Future<void> clearSession() async {
    if (SupabaseConfig.isConfigured) {
      try {
        await SupabaseConfig.client.auth.signOut();
      } catch (e) {
        debugPrint('AuthService: Supabase signOut error: $e');
      }
    }

    await clearUserData();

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
      id: '',
      name: '',
      email: '',
      role: '',
    );
  }
}
