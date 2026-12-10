import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/features/auth/presentation/screens/forgot_password_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ForgotPasswordScreen.lastSentEmail = null;
    ForgotPasswordScreen.lastSentTimestamp = null;
  });

  group('AuthRateLimitHelper Tests', () {
    test('parses "security purposes ... 45 seconds" as AuthRateLimitException with 45s', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        message: 'For security purposes, you can only request this once every 45 seconds.',
        statusCode: '429',
      );

      expect(ex, isA<AuthRateLimitException>());
      final rateLimitEx = ex as AuthRateLimitException;
      expect(rateLimitEx.retryAfterSeconds, 45);
      expect(
        rateLimitEx.message,
        'Please wait 45 seconds before requesting another code.',
      );
      expect(rateLimitEx.statusCode, '429');
    });

    test('parses "security purposes ... seconds" with default 60s when no number is given', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        message: 'For security purposes, you can only request this once every minute or few seconds.',
        statusCode: '429',
      );

      expect(ex, isA<AuthRateLimitException>());
      final rateLimitEx = ex as AuthRateLimitException;
      expect(rateLimitEx.retryAfterSeconds, 60);
      expect(
        rateLimitEx.message,
        'Please wait 60 seconds before requesting another code.',
      );
    });

    test('parses over_email_send_rate_limit without seconds as hourly limit AuthException', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        code: 'over_email_send_rate_limit',
        message: 'Email rate limit exceeded',
        statusCode: '429',
      );

      expect(ex, isA<AuthException>());
      expect(ex is AuthRateLimitException, isFalse);
      expect(
        ex!.message,
        "We've reached the email sending limit. Please try again in about an hour, or contact support.",
      );
      expect(ex.code, 'over_email_send_rate_limit');
    });

    test('parses rate limit 429 without seconds hint as hourly limit AuthException', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        code: 'too_many_requests',
        message: 'Rate limit exceeded for project',
        statusCode: '429',
      );

      expect(ex, isA<AuthException>());
      expect(ex is AuthRateLimitException, isFalse);
      expect(
        ex!.message,
        "We've reached the email sending limit. Please try again in about an hour, or contact support.",
      );
    });

    test('returns null for generic 5xx error (not a rate limit)', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        message: 'Internal server error 500',
        statusCode: '500',
        code: 'unexpected_failure',
      );

      expect(ex, isNull);
    });

    test('returns null for network error (not a rate limit)', () {
      final ex = AuthRateLimitHelper.parseRateLimit(
        message: 'SocketException: Failed host lookup for auth.supabase.co',
        statusCode: null,
      );

      expect(ex, isNull);
    });
  });

  group('ForgotPasswordScreen Cooldown and Memory Persistence Tests', () {
    testWidgets('resumes cooldown countdown if previous send occurred within 60s', (tester) async {
      // Simulate that a code was sent 25 seconds ago
      ForgotPasswordScreen.lastSentEmail = 'user@familycare.io';
      ForgotPasswordScreen.lastSentTimestamp =
          DateTime.now().subtract(const Duration(seconds: 25));

      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(initialEmail: 'user@familycare.io'),
        ),
      );
      await tester.pump();

      // Button should be disabled during cooldown and show remaining cooldown
      expect(find.textContaining('You can request another code in 3'), findsOneWidget);

      // Shortcut to jump to step 2 should be visible
      expect(find.text('Already requested a code? Enter it here'), findsOneWidget);

      // Tapping shortcut jumps straight to step 2
      await tester.tap(find.text('Already requested a code? Enter it here'));
      await tester.pumpAndSettle();

      expect(find.text('Enter Verification Code'), findsOneWidget);
    });

    testWidgets('shows normal Send Verification Code button when no active cooldown', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Send Verification Code'), findsOneWidget);
      expect(find.text('Already requested a code? Enter it here'), findsNothing);
    });

    testWidgets('step 2 displays spam folder hint and debug template guidance in debug mode', (tester) async {
      // Set timestamp and open directly or jump to step 2
      ForgotPasswordScreen.lastSentEmail = 'member@familycare.io';
      ForgotPasswordScreen.lastSentTimestamp = DateTime.now();

      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(initialEmail: 'member@familycare.io'),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Already requested a code? Enter it here'));
      await tester.pumpAndSettle();

      expect(find.text("Didn't get the email? Check your spam folder."), findsOneWidget);
      expect(
        find.textContaining('FamilyCare backend server'),
        findsOneWidget,
      );
      expect(
        find.textContaining('6-digit verification code'),
        findsOneWidget,
      );
    });
  });
}

