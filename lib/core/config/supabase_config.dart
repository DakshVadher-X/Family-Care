import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const String defaultUrl = 'https://wzpvwcufdlipblfslafb.supabase.co';

  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envPublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _envKey = String.fromEnvironment('SUPABASE_KEY');

  static String _runtimePublishableKey = '';

  static String get url => _envUrl.isNotEmpty ? _envUrl : defaultUrl;
  static String get supabaseUrl => url;

  static String get publishableKey {
    if (_envPublishableKey.isNotEmpty) return _envPublishableKey;
    if (_envAnonKey.isNotEmpty) return _envAnonKey;
    if (_envKey.isNotEmpty) return _envKey;
    if (_runtimePublishableKey.isNotEmpty) return _runtimePublishableKey;
    return '';
  }

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;

  static bool _isInitialized = false;
  static bool get isInitialized => _isInitialized;

  static final ValueNotifier<bool> isConnectedNotifier = ValueNotifier<bool>(
    false,
  );
  static bool get isConnected => isConnectedNotifier.value;

  /// Returns the non-null SupabaseClient instance. Throws StateError if not initialized.
  static SupabaseClient get client {
    return Supabase.instance.client;
  }

  /// Returns the SupabaseClient instance if initialized, or null.
  static SupabaseClient? get clientOrNull {
    if (!_isInitialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Initializes the official supabase_flutter client before runApp.
  static Future<bool> init() async {
    // Check if key was saved in SharedPreferences if not passed via Dart define
    if (publishableKey.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final stored =
            prefs.getString('fc_supabase_publishable_key') ??
            prefs.getString('fc_supabase_anon_key');
        if (stored != null && stored.isNotEmpty) {
          _runtimePublishableKey = stored;
        }
      } catch (_) {}
    }

    if (!isConfigured) {
      debugPrint('SupabaseConfig: SUPABASE_PUBLISHABLE_KEY not provided.');
      _isInitialized = false;
      isConnectedNotifier.value = false;
      return false;
    }

    try {
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
        debug: kDebugMode,
      );
      _isInitialized = true;
      isConnectedNotifier.value = true;
      debugPrint('SupabaseConfig: Supabase client initialized ($url).');
      return true;
    } catch (e) {
      debugPrint('SupabaseConfig: initialization failed: $e');
      _isInitialized = false;
      isConnectedNotifier.value = false;
      return false;
    }
  }

  /// Set key dynamically and initialize if not already done
  static Future<void> setPublishableKey(String key) async {
    _runtimePublishableKey = key.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fc_supabase_publishable_key', key.trim());
    } catch (_) {}
    if (isConfigured && !_isInitialized) {
      await init();
    }
  }

  /// Quick network/auth ping to test live Supabase reachability
  static Future<bool> ping() async {
    final sb = clientOrNull;
    if (sb == null) {
      isConnectedNotifier.value = false;
      return false;
    }
    try {
      // Light probe to profiles table
      await sb.from('profiles').select('id').limit(1).maybeSingle();
      isConnectedNotifier.value = true;
      return true;
    } catch (e) {
      // If error is 401/PGRST301 (RLS denied) or empty, the server is still reached
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('socket') ||
          errStr.contains('timed out') ||
          errStr.contains('failed host lookup')) {
        isConnectedNotifier.value = false;
        return false;
      }
      isConnectedNotifier.value = true;
      return true;
    }
  }
}
