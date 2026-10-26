import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/main.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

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
  
  static String baseUrl = 'http://localhost:8081';
  static final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);
  static bool get isLive => isLiveNotifier.value;

  static String get defaultBaseUrl {
    if (kIsWeb) return 'http://localhost:8081';
    try {
      if (Platform.isAndroid) return 'http://10.0.2.2:8081';
    } catch (_) {}
    return 'http://localhost:8081';
  }

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      baseUrl = prefs.getString(_keyBaseUrl) ?? defaultBaseUrl;
    } catch (_) {
      baseUrl = defaultBaseUrl;
    }
    // Check health asynchronously
    checkHealth();
  }

  static Future<void> setBaseUrl(String newUrl) async {
    baseUrl = newUrl.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyBaseUrl, baseUrl);
    } catch (_) {}
    await checkHealth();
  }

  static Future<bool> checkHealth() async {
    try {
      final uri = Uri.parse('$baseUrl/api/health');
      final res = await http.get(uri).timeout(const Duration(milliseconds: 1500));
      final live = res.statusCode == 200;
      isLiveNotifier.value = live;
      if (live) {
        SyncQueueService.processQueue();
      }
      return live;
    } catch (_) {
      isLiveNotifier.value = false;
      return false;
    }
  }

  static Future<bool> ping() => checkHealth();

  /// Legacy request method kept for backward compatibility.
  /// Automatically attaches Authorization Bearer token if not explicitly passed.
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
  /// Automatically attaches Authorization header from secure store when no explicit token is passed.
  /// Handles 401 Unauthorized by clearing session and redirecting to LoginScreen.
  static Future<ApiResponse> requestDetailed(
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    final authToken = token ?? await AuthService.getSessionToken();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (authToken != null && authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
    };

    try {
      http.Response response;
      const timeout = Duration(milliseconds: 3000);

      switch (method.toUpperCase()) {
        case 'POST':
          response = await http
              .post(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(timeout);
          break;
        case 'PUT':
          response = await http
              .put(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(timeout);
          break;
        case 'DELETE':
          response = await http.delete(uri, headers: headers).timeout(timeout);
          break;
        case 'GET':
        default:
          response = await http.get(uri, headers: headers).timeout(timeout);
          break;
      }

      // Handle 401: Unauthorized -> Clear session and navigate to LoginScreen
      if (response.statusCode == 401) {
        await AuthService.clearSession();
        FamilyCareApp.navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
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
        errorMessage: err ?? 'Request failed with status ${response.statusCode}',
      );
    } catch (e) {
      isLiveNotifier.value = false;
      return ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: e.toString(),
      );
    }
  }
}
