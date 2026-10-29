import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/screens/splash_screen.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:familycare/screens/login_screen.dart';
import 'package:familycare/screens/onboarding_screen.dart';

class MockTestHttpClient extends http.BaseClient {
  final Future<http.Response> Function(http.BaseRequest request)? handler;

  MockTestHttpClient([this.handler]);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (handler != null) {
      final res = await handler!(request);
      return http.StreamedResponse(
        Stream.value(res.bodyBytes),
        res.statusCode,
        headers: res.headers,
      );
    }
    // Default offline/unreachable in test environment
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"message": "Server unreachable in test"}')),
      503,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Map<String, String> mockSecureStorage = {};

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'read') {
              final key = methodCall.arguments['key'] as String?;
              return key != null ? mockSecureStorage[key] : null;
            }
            if (methodCall.method == 'write') {
              final key = methodCall.arguments['key'] as String?;
              final value = methodCall.arguments['value'] as String?;
              if (key != null && value != null) {
                mockSecureStorage[key] = value;
              }
              return null;
            }
            if (methodCall.method == 'delete') {
              final key = methodCall.arguments['key'] as String?;
              if (key != null) mockSecureStorage.remove(key);
              return null;
            }
            if (methodCall.method == 'deleteAll') {
              mockSecureStorage.clear();
              return null;
            }
            return null;
          },
        );
    mockSecureStorage.clear();
    SharedPreferences.setMockInitialValues({'fc_onboarding_done': true});
    ApiClient.testClient = MockTestHttpClient();
  });

  group('AuthService persistence tests', () {
    test('isLoggedIn returns false initially', () async {
      final loggedIn = await AuthService.isLoggedIn();
      expect(loggedIn, isFalse);
    });

    test(
      'saveSession correctly stores user information and activates session',
      () async {
        await AuthService.saveSession(
          email: 'test@familycare.health',
          name: 'Family User',
          role: 'FAMILY_ADMIN',
          rememberMe: true,
        );

        expect(await AuthService.isLoggedIn(), isTrue);

        final user = await AuthService.getCurrentUser();
        expect(user['email'], 'test@familycare.health');
        expect(user['name'], 'Family User');
        expect(user['role'], 'FAMILY_ADMIN');
        expect(user['sessionToken'], isNotNull);

        expect(
          await AuthService.getRememberedEmail(),
          'test@familycare.health',
        );
      },
    );

    test('clearSession removes session and invalidates login status', () async {
      await AuthService.saveSession(
        email: 'test@familycare.health',
        name: 'Family User',
        role: 'FAMILY_ADMIN',
        rememberMe: true,
      );

      expect(await AuthService.isLoggedIn(), isTrue);

      await AuthService.clearSession();

      expect(await AuthService.isLoggedIn(), isFalse);
      final user = await AuthService.getCurrentUser();
      expect(user['sessionToken'], isNull);
    });
  });

  group('Splash screen session restoration routing tests', () {
    testWidgets(
      'navigates to OnboardingScreen on fresh install (first launch)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});

        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        expect(find.byType(SplashScreen), findsOneWidget);

        // Advance past the 2200ms timer
        await tester.pump(const Duration(milliseconds: 2300));
        // Allow async navigation future and SharedPreferences to complete
        await tester.pump();
        // Advance past the 550ms page transition
        await tester.pump(const Duration(milliseconds: 700));

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
      },
    );

    testWidgets(
      'navigates to LoginScreen when no session exists and onboarding completed',
      (tester) async {
        SharedPreferences.setMockInitialValues({'fc_onboarding_done': true});

        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 2300));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
      },
    );

    testWidgets(
      'navigates to LoginScreen when session exists but server validation fails',
      (tester) async {
        SharedPreferences.setMockInitialValues({'fc_onboarding_done': true});
        await AuthService.saveSession(
          email: 'test@familycare.health',
          name: 'Family User',
          role: 'FAMILY_ADMIN',
          rememberMe: true,
        );

        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 2300));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));

        // With server offline, unverified session must never reach HomeScreen
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
      },
    );
  });

  group('HomeScreen logout tests', () {
    testWidgets('tapping logout clears session and navigates to LoginScreen', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'fc_onboarding_done': true});
      await AuthService.saveSession(
        email: 'test@familycare.health',
        name: 'Family User',
        role: 'FAMILY_ADMIN',
        rememberMe: true,
      );
      expect(await AuthService.isLoggedIn(), isTrue);

      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Open Vault Options popup menu and select Sign Out
      await tester.tap(find.byTooltip('Vault Options'));
      await tester.pumpAndSettle();

      final signOutMenuItem = find.text('Sign Out');
      expect(signOutMenuItem, findsOneWidget);
      await tester.tap(signOutMenuItem);
      await tester.pumpAndSettle();

      // Confirm sign out in dialog
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign Out'));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 600));

      // Verify user is now on LoginScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);

      // Verify session was cleared
      expect(await AuthService.isLoggedIn(), isFalse);
    });
  });

  group('ApiClient empty base URL tests', () {
    test(
      'checkHealth returns false immediately when baseUrl is empty',
      () async {
        ApiClient.baseUrl = '';
        final healthy = await ApiClient.checkHealth();
        expect(healthy, isFalse);
      },
    );

    test(
      'requestDetailed returns Server is not configured when baseUrl is empty',
      () async {
        ApiClient.baseUrl = '';
        final res = await ApiClient.requestDetailed(ApiEndpoints.login);
        expect(res.statusCode, 0);
        expect(res.isNetworkError, isTrue);
        expect(
          res.errorMessage,
          'Server is not configured. Set the server address in Settings.',
        );
      },
    );

    test(
      'login and register throw AuthException with clear not configured message',
      () async {
        expect(
          () => AuthService.login(
            email: 'test@example.com',
            password: 'Password123',
          ),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              contains('not configured'),
            ),
          ),
        );

        expect(
          () => AuthService.register(
            name: 'Test',
            email: 'test@example.com',
            password: 'Password123',
          ),
          throwsA(
            isA<AuthException>().having(
              (e) => e.message,
              'message',
              contains('not configured'),
            ),
          ),
        );
      },
    );

    testWidgets(
      'LoginScreen displays clear message on Sign In when unconfigured',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'fc_onboarding_done': true,
          'fc_has_account_on_device': true,
        });

        await tester.pumpWidget(
          const MaterialApp(home: LoginScreen(initialIsSignUp: false)),
        );
        await tester.pumpAndSettle();

        // Enter credentials
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'test@example.com',
        );
        await tester.enterText(find.byType(TextFormField).at(1), 'Password123');
        await tester.pump();

        // Tap Sign In button
        await tester.tap(
          find.widgetWithText(ElevatedButton, 'Sign In to Health Vault'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.textContaining('not configured'), findsOneWidget);
      },
    );

    testWidgets(
      'LoginScreen displays clear message on Sign Up when unconfigured',
      (tester) async {
        SharedPreferences.setMockInitialValues({'fc_onboarding_done': true});

        await tester.pumpWidget(
          const MaterialApp(home: LoginScreen(initialIsSignUp: true)),
        );
        await tester.pumpAndSettle();

        // Enter valid registration credentials
        await tester.enterText(find.byType(TextFormField).at(0), 'John Doe');
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'john@example.com',
        );
        await tester.enterText(find.byType(TextFormField).at(2), 'Password123');
        await tester.enterText(find.byType(TextFormField).at(3), 'Password123');
        await tester.pump();

        // Ensure button is scrolled into view and tap Create Family Account
        final createButton = find.widgetWithText(
          ElevatedButton,
          'Create Family Account',
        );
        await tester.ensureVisible(createButton);
        await tester.tap(createButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.textContaining('not configured'), findsOneWidget);
      },
    );
  });
}
