import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';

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

  Map<String, String> get fieldErrors {
    if (data is Map && data['fieldErrors'] is Map) {
      final raw = data['fieldErrors'] as Map;
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }
}

class ApiClient {
  static const String _keyBaseUrl = 'fc_api_base_url';
  static const String _envBaseUrl = AppConfig.envApiBaseUrl;

  static http.Client? testClient;
  static bool allowNetworkInTests = false;

  static bool get _shouldShortCircuitTestHttp =>
      !kIsWeb &&
      Platform.environment.containsKey('FLUTTER_TEST') &&
      testClient == null &&
      !allowNetworkInTests;

  static bool get hasActiveEndpoint =>
      baseUrl.isNotEmpty && !_shouldShortCircuitTestHttp;

  static String get defaultBaseUrl {
    if (_envBaseUrl.trim().isNotEmpty) {
      return _normalizeUrl(_envBaseUrl);
    }
    return AppConfig.neonFunctionApiUrl;
  }

  static String baseUrl = defaultBaseUrl;
  static final ValueNotifier<bool> isLiveNotifier = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> lastErrorNotifier = ValueNotifier<String?>(null);

  static bool get isLive => isLiveNotifier.value;

  static String _normalizeUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_keyBaseUrl);
      if (saved != null && saved.trim().isNotEmpty) {
        final normalizedSaved = _normalizeUrl(saved);
        final isLocalhost = normalizedSaved.contains('localhost') ||
            normalizedSaved.contains('127.0.0.1') ||
            normalizedSaved.contains('10.0.2.2') ||
            normalizedSaved.contains('192.168.');
        baseUrl = normalizedSaved;
        final healthy = isLocalhost ? false : await checkHealth();
        if (!healthy && baseUrl != AppConfig.neonFunctionApiUrl) {
          baseUrl = AppConfig.neonFunctionApiUrl;
          await prefs.remove(_keyBaseUrl);
          await checkHealth();
        }
      } else {
        baseUrl = defaultBaseUrl;
        await checkHealth();
      }
    } catch (e) {
      debugPrint('ApiClient init error: $e');
    }
  }

  static Future<void> setBaseUrl(String newUrl) async {
    final normalized = _normalizeUrl(newUrl);
    baseUrl = normalized;
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_keyBaseUrl);
    } else {
      await prefs.setString(_keyBaseUrl, normalized);
    }
    await checkHealth();
  }

  static Future<bool> checkHealth() async {
    if (baseUrl.isEmpty || _shouldShortCircuitTestHttp) {
      isLiveNotifier.value = false;
      lastErrorNotifier.value = baseUrl.isEmpty
          ? 'Server address is not configured.'
          : 'Offline in widget test environment.';
      return false;
    }

    final client = testClient ?? http.Client();
    final shouldClose = testClient == null;
    try {
      final uri = Uri.parse('$baseUrl${ApiEndpoints.health}');
      final res = await client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final ok = decoded is Map && decoded['status']?.toString().toUpperCase() == 'UP';
        isLiveNotifier.value = ok;
        lastErrorNotifier.value = ok ? null : 'Backend reported unhealthy status.';
        return ok;
      }
      isLiveNotifier.value = false;
      lastErrorNotifier.value = 'Health check failed (${res.statusCode}).';
      return false;
    } catch (e) {
      debugPrint('ApiClient checkHealth error: $e');
      isLiveNotifier.value = false;
      lastErrorNotifier.value = e.toString();
      return false;
    } finally {
      if (shouldClose) client.close();
    }
  }

  static Future<bool> ping() => checkHealth();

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
    return detail.data;
  }

  static Map<String, String> _defaultHeaders(String? authToken, {Map<String, String>? extra}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Client-Platform': _clientPlatformHeader(),
      if (authToken != null && authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
    };
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  static String _clientPlatformHeader() {
    if (kIsWeb) return 'WEB';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'IOS';
      case TargetPlatform.android:
        return 'ANDROID';
      default:
        return 'MOBILE';
    }
  }

  /// Structured HTTP request helper with JWT header attachment and transparent refresh on 401.
  static Future<ApiResponse> requestDetailed(
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
    Duration? timeout,
    Map<String, String>? extraHeaders,
    bool allowTokenRefresh = true,
  }) async {
    if (baseUrl.isEmpty) {
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage:
            'Server is not configured. Set the server address in Settings.',
      );
    }
    if (_shouldShortCircuitTestHttp) {
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Cannot reach server in offline test mode.',
      );
    }

    final client = testClient ?? http.Client();
    final shouldClose = testClient == null;
    try {
      String? authToken = token;
      if (authToken == null && !endpoint.startsWith('/api/auth/')) {
        authToken = await AuthService.getSessionToken();
      }

      final uri = Uri.parse('$baseUrl$endpoint');
      final headers = _defaultHeaders(authToken, extra: extraHeaders);

      final upperMethod = method.toUpperCase();
      final effTimeout = timeout ?? const Duration(seconds: 25);
      late http.Response response;
      switch (upperMethod) {
        case 'POST':
          response = await client
              .post(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effTimeout);
          break;
        case 'PUT':
          response = await client
              .put(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effTimeout);
          break;
        case 'PATCH':
          response = await client
              .patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effTimeout);
          break;
        case 'DELETE':
          response = await client
              .delete(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effTimeout);
          break;
        default:
          response = await client.get(uri, headers: headers).timeout(effTimeout);
      }

      final isAuthEndpoint = endpoint.startsWith('/api/auth/');
      if (response.statusCode == 401 && !isAuthEndpoint) {
        if (allowTokenRefresh) {
          final refreshed = await AuthService.tryRefreshAccessToken();
          if (refreshed) {
            return await requestDetailed(
              endpoint,
              method: method,
              body: body,
              timeout: timeout,
              extraHeaders: extraHeaders,
              allowTokenRefresh: false,
            );
          }
        }
        await AuthService.signOut(
          keepLocalData: true,
          reasonMessage: 'Session expired. Please sign in again.',
        );
        return const ApiResponse(
          statusCode: 401,
          isNetworkError: false,
          errorMessage: 'Session expired. Please sign in again.',
        );
      }

      dynamic parsedData;
      if (response.bodyBytes.isNotEmpty) {
        final rawText = utf8.decode(response.bodyBytes, allowMalformed: true);
        try {
          parsedData = jsonDecode(rawText);
        } catch (_) {
          parsedData = rawText;
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        isLiveNotifier.value = true;
        lastErrorNotifier.value = null;
        return ApiResponse(
          statusCode: response.statusCode,
          data: parsedData ?? {'success': true},
        );
      }

      String? err;
      if (parsedData is Map) {
        if (parsedData['fieldErrors'] is Map && (parsedData['fieldErrors'] as Map).isNotEmpty) {
          final firstEntry = (parsedData['fieldErrors'] as Map).entries.first;
          err = firstEntry.value?.toString();
        }
        err ??= parsedData['message']?.toString() ??
            parsedData['detail']?.toString() ??
            parsedData['error']?.toString();
      } else if (parsedData is String && parsedData.isNotEmpty) {
        err = parsedData;
      }

      return ApiResponse(
        statusCode: response.statusCode,
        data: parsedData,
        errorMessage:
            err ?? 'Request failed with status ${response.statusCode}',
      );
    } on TimeoutException catch (e) {
      debugPrint('ApiClient requestDetailed timeout ($endpoint): $e');
      isLiveNotifier.value = false;
      lastErrorNotifier.value = 'Connection timed out';
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Connection timed out, please try again',
      );
    } on SocketException catch (e) {
      debugPrint('ApiClient requestDetailed socket error ($endpoint): $e');
      isLiveNotifier.value = false;
      lastErrorNotifier.value = e.message;
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Cannot reach server, check your connection',
      );
    } catch (e) {
      debugPrint('ApiClient requestDetailed error ($endpoint): $e');
      lastErrorNotifier.value = e.toString();
      final msg = e.toString().toLowerCase();
      final isNet = msg.contains('socket') ||
          msg.contains('connection') ||
          msg.contains('timeout') ||
          msg.contains('clientexception');
      return ApiResponse(
        statusCode: 0,
        isNetworkError: isNet,
        errorMessage: isNet
            ? 'Cannot reach server, check your connection'
            : e.toString(),
      );
    } finally {
      if (shouldClose) client.close();
    }
  }

  /// Sends a multipart/form-data request (used for health record file uploads).
  static Future<ApiResponse> uploadMultipart(
    String endpoint, {
    String method = 'POST',
    Map<String, String>? fields,
    String fileField = 'file',
    String? filePath,
    Uint8List? fileBytes,
    String? fileName,
    String? contentType,
    String? token,
    bool allowTokenRefresh = true,
  }) async {
    if (baseUrl.isEmpty || _shouldShortCircuitTestHttp) {
      return const ApiResponse(
        statusCode: 0,
        isNetworkError: true,
        errorMessage: 'Server is not configured.',
      );
    }
    final client = testClient ?? http.Client();
    final shouldClose = testClient == null;
    try {
      final authToken = token ?? await AuthService.getSessionToken();
      final uri = Uri.parse('$baseUrl$endpoint');
      final req = http.MultipartRequest(method.toUpperCase(), uri);
      req.headers['X-Client-Platform'] = _clientPlatformHeader();
      if (authToken != null && authToken.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $authToken';
      }
      if (fields != null) {
        fields.forEach((k, v) {
          if (v.isNotEmpty) req.fields[k] = v;
        });
      }
      if (filePath != null && filePath.isNotEmpty) {
        final file = File(filePath);
        if (await file.exists()) {
          req.files.add(await http.MultipartFile.fromPath(
            fileField,
            filePath,
            filename: fileName,
          ));
        }
      } else if (fileBytes != null) {
        req.files.add(http.MultipartFile.fromBytes(
          fileField,
          fileBytes,
          filename: fileName ?? 'upload.bin',
        ));
      }

      final streamed = await client.send(req).timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 401 && allowTokenRefresh) {
        final refreshed = await AuthService.tryRefreshAccessToken();
        if (refreshed) {
          return await uploadMultipart(
            endpoint,
            method: method,
            fields: fields,
            fileField: fileField,
            filePath: filePath,
            fileBytes: fileBytes,
            fileName: fileName,
            contentType: contentType,
            allowTokenRefresh: false,
          );
        }
      }

      dynamic parsedData;
      if (response.bodyBytes.isNotEmpty) {
        final rawText = utf8.decode(response.bodyBytes, allowMalformed: true);
        try {
          parsedData = jsonDecode(rawText);
        } catch (_) {
          parsedData = rawText;
        }
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        isLiveNotifier.value = true;
        return ApiResponse(statusCode: response.statusCode, data: parsedData);
      }
      String? err;
      if (parsedData is Map) {
        err = parsedData['message']?.toString() ?? parsedData['error']?.toString();
      }
      return ApiResponse(
        statusCode: response.statusCode,
        data: parsedData,
        errorMessage: err ?? 'Upload failed (${response.statusCode})',
      );
    } catch (e) {
      debugPrint('ApiClient uploadMultipart error: $e');
      return ApiResponse(statusCode: 0, isNetworkError: true, errorMessage: e.toString());
    } finally {
      if (shouldClose) client.close();
    }
  }

  /// Downloads binary bytes from a protected backend endpoint.
  static Future<Uint8List?> downloadBytes(
    String endpoint, {
    String? token,
    bool allowTokenRefresh = true,
  }) async {
    if (baseUrl.isEmpty || _shouldShortCircuitTestHttp) return null;
    final client = testClient ?? http.Client();
    final shouldClose = testClient == null;
    try {
      final authToken = token ?? await AuthService.getSessionToken();
      final uri = Uri.parse('$baseUrl$endpoint');
      final res = await client.get(uri, headers: {
        'X-Client-Platform': _clientPlatformHeader(),
        if (authToken != null && authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
      }).timeout(const Duration(seconds: 25));

      if (res.statusCode == 401 && allowTokenRefresh) {
        final refreshed = await AuthService.tryRefreshAccessToken();
        if (refreshed) {
          return await downloadBytes(endpoint, allowTokenRefresh: false);
        }
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return res.bodyBytes;
      }
      return null;
    } catch (e) {
      debugPrint('ApiClient downloadBytes error ($endpoint): $e');
      return null;
    } finally {
      if (shouldClose) client.close();
    }
  }
}
