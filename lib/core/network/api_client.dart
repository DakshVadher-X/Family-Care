import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/main.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/core/network/api_endpoints.dart';

class ApiResponse {
  final int statusCode;
  final dynamic data;
  final bool isNetworkError;
  final String? errorMessage;

  const ApiResponse({
    required this.statusCode,
    this.data,
    this.isNetworkError = false,
    this.errorMessage,
  });

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

class ApiClient {
  static const String _keyBaseUrl = 'fc_api_base_url';
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static http.Client? testClient;

  static String baseUrl = _envBaseUrl;
  static final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);
  static bool get isLive => isLiveNotifier.value;

  static String get defaultBaseUrl => _envBaseUrl;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      baseUrl = prefs.getString(_keyBaseUrl) ?? _envBaseUrl;
    } catch (e) {
      debugPrint('ApiClient: init SharedPreferences read failed: $e');
      baseUrl = _envBaseUrl;
    }

    if (SupabaseConfig.isConfigured) {
      SupabaseConfig.isConnectedNotifier.addListener(() {
        isLiveNotifier.value = SupabaseConfig.isConnected;
      });
      await SupabaseConfig.ping();
      isLiveNotifier.value = SupabaseConfig.isConnected;
    } else if (baseUrl.isNotEmpty) {
      checkHealth();
    } else {
      isLiveNotifier.value = false;
    }
  }

  static Future<void> setBaseUrl(String newUrl) async {
    baseUrl = newUrl.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyBaseUrl, baseUrl);
    } catch (e) {
      debugPrint('ApiClient: setBaseUrl failed to persist: $e');
    }
    await checkHealth();
  }

  static Future<bool> checkHealth() async {
    if (SupabaseConfig.isConfigured) {
      final live = await SupabaseConfig.ping();
      isLiveNotifier.value = live;
      if (live) {
        SyncQueueService.processQueue();
      }
      return live;
    }

    if (baseUrl.isEmpty) {
      isLiveNotifier.value = false;
      return false;
    }
    try {
      final client = testClient ?? http.Client();
      final uri = Uri.parse('$baseUrl/api/health');
      final res = await client
          .get(uri)
          .timeout(const Duration(milliseconds: 1500));
      final live = res.statusCode == 200;
      isLiveNotifier.value = live;
      if (live) {
        SyncQueueService.processQueue();
      }
      return live;
    } catch (e) {
      debugPrint('ApiClient: health check failed: $e');
      isLiveNotifier.value = false;
      return false;
    }
  }

  static Future<bool> ping() => checkHealth();

  /// Legacy request method kept for backward compatibility.
  static Future<dynamic> request(
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final detail = await requestDetailed(
      endpoint,
      method: method,
      body: body,
      token: token,
    );
    if (detail.isSuccess) {
      return detail.data;
    }
    return null;
  }

  /// Detailed request method returning status code, parsed body, error message, and network error state.
  /// Automatically attaches Authorization header from secure store when no explicit token is passed,
  /// EXCEPT for login and register endpoints.
  /// Handles 401 Unauthorized for authenticated endpoints by clearing session and redirecting to LoginScreen.
  /// Does NOT touch session or navigator on 401 for login or register endpoints.
  static Future<ApiResponse> requestDetailed(
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
    Duration? timeout,
  }) async {
    if (baseUrl.isEmpty) {
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage:
            'Server is not configured. Set the server address in Settings.',
      );
    }

    final uri = Uri.parse('$baseUrl$endpoint');
    final isAuthEndpoint =
        endpoint == ApiEndpoints.login || endpoint == ApiEndpoints.register;
    final authToken = token ?? await AuthService.getSessionToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (!isAuthEndpoint && authToken != null && authToken.isNotEmpty)
        'Authorization': 'Bearer $authToken',
    };

    try {
      final client = testClient ?? http.Client();
      http.Response response;
      final effectiveTimeout =
          timeout ??
          (isAuthEndpoint
              ? const Duration(seconds: 15)
              : const Duration(seconds: 10));

      switch (method.toUpperCase()) {
        case 'POST':
          response = await client
              .post(
                uri,
                headers: headers,
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(effectiveTimeout);
          break;
        case 'PUT':
          response = await client
              .put(
                uri,
                headers: headers,
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(effectiveTimeout);
          break;
        case 'DELETE':
          response = await client
              .delete(uri, headers: headers)
              .timeout(effectiveTimeout);
          break;
        case 'GET':
        default:
          response = await client
              .get(uri, headers: headers)
              .timeout(effectiveTimeout);
          break;
      }

      // Handle 401: Unauthorized -> Clear session and navigate to LoginScreen
      // ONLY for authenticated endpoints! For login/register, return normal response.
      if (response.statusCode == 401 && !isAuthEndpoint) {
        await AuthService.clearSession();
        FamilyCareApp.navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
        );
        return const ApiResponse(
          statusCode: 401,
          isNetworkError: false,
          errorMessage: 'Session expired. Please log in again.',
        );
      }

      dynamic parsedData;
      if (response.body.isNotEmpty) {
        try {
          parsedData = jsonDecode(response.body);
        } catch (_) {
          parsedData = response.body;
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        isLiveNotifier.value = true;
        return ApiResponse(
          statusCode: response.statusCode,
          data: parsedData ?? {'success': true},
        );
      }

      String? err;
      if (parsedData is Map && parsedData['message'] != null) {
        err = parsedData['message'].toString();
      } else if (parsedData is Map && parsedData['error'] != null) {
        err = parsedData['error'].toString();
      }

      return ApiResponse(
        statusCode: response.statusCode,
        data: parsedData,
        errorMessage:
            err ?? 'Request failed with status ${response.statusCode}',
      );
    } on TimeoutException catch (e) {
      debugPrint('ApiClient: request to $endpoint timed out: $e');
      isLiveNotifier.value = false;
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Connection timed out, please try again',
      );
    } on SocketException catch (e) {
      debugPrint('ApiClient: request to $endpoint socket error: $e');
      isLiveNotifier.value = false;
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Cannot reach server, check your connection',
      );
    } catch (e) {
      debugPrint('ApiClient: request to $endpoint unexpected error: $e');
      isLiveNotifier.value = false;
      final msg = e.toString().toLowerCase();
      final userMsg =
          msg.contains('socket') ||
              msg.contains('failed host lookup') ||
              msg.contains('connection refused')
          ? 'Cannot reach server, check your connection'
          : (msg.contains('timed out')
                ? 'Connection timed out, please try again'
                : e.toString());
      return ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: userMsg,
      );
    }
  }
}
