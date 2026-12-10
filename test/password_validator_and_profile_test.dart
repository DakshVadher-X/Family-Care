import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/features/auth/presentation/widgets/password_validator_helper.dart';
import 'package:familycare/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:familycare/features/profile/presentation/screens/profile_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PasswordValidatorHelper Tests', () {
    test('validatePassword requires non-empty value', () {
      expect(PasswordValidatorHelper.validatePassword(null), 'Password is required');
      expect(PasswordValidatorHelper.validatePassword(''), 'Password is required');
    });

    test('validatePassword requires at least 8 characters', () {
      expect(
        PasswordValidatorHelper.validatePassword('Pass1'),
        'Password must be at least 8 characters',
      );
    });

    test('validatePassword requires uppercase letter', () {
      expect(
        PasswordValidatorHelper.validatePassword('password123'),
        'Password must contain at least one uppercase letter',
      );
    });

    test('validatePassword requires a number', () {
      expect(
        PasswordValidatorHelper.validatePassword('PasswordNoNum'),
        'Password must contain at least one number',
      );
    });

    test('validatePassword succeeds on valid password', () {
      expect(PasswordValidatorHelper.validatePassword('Password123'), isNull);
      expect(PasswordValidatorHelper.validatePassword('FamilyCare2026!'), isNull);
    });

    test('calculateStrength returns 0 for empty string', () {
      expect(PasswordValidatorHelper.calculateStrength(''), 0.0);
    });

    test('calculateStrength and getStrengthInfo categorize correctly', () {
      // Weak
      final weakInfo = PasswordValidatorHelper.getStrengthInfo('pass');
      expect(weakInfo.label, 'Weak');

      // Medium: >=8 chars + uppercase, no number/special: 0.35 + 0.25 = 0.60
      final medInfo = PasswordValidatorHelper.getStrengthInfo('PasswordLong');
      expect(medInfo.label, 'Medium');

      // Strong: >=8 chars + uppercase + number + special: 0.35 + 0.25 + 0.2 + 0.2 = 1.0
      final strongInfo = PasswordValidatorHelper.getStrengthInfo('Password123!');
      expect(strongInfo.label, 'Strong (Vault Ready)');
      expect(strongInfo.score, 1.0);
    });
  });

  group('UserModel Backward-Compatible JSON Tests', () {
    test('fromJson handles legacy JSON without new profile fields', () {
      final legacyJson = {
        'id': 'user-123',
        'name': 'Legacy User',
        'email': 'legacy@example.com',
        'role': 'FAMILY_ADMIN',
        'sessionToken': 'token-xyz',
      };

      final user = UserModel.fromJson(legacyJson);
      expect(user.id, 'user-123');
      expect(user.name, 'Legacy User');
      expect(user.email, 'legacy@example.com');
      expect(user.role, 'FAMILY_ADMIN');
      expect(user.sessionToken, 'token-xyz');
      expect(user.avatarUrl, isNull);
      expect(user.phone, isNull);
      expect(user.dateOfBirth, isNull);
      expect(user.gender, isNull);
      expect(user.city, isNull);
      expect(user.createdAt, isNull);
      expect(user.friendlyRoleLabel, 'Family Admin');
    });

    test('fromJson parses snake_case database columns', () {
      final dbJson = {
        'id': 'user-uuid-456',
        'full_name': 'Sarah Connor',
        'email': 'sarah@example.com',
        'role': 'CAREGIVER',
        'avatar_url': 'https://storage.supabase.com/avatars/user-456.jpg',
        'phone': '+1234567890',
        'date_of_birth': '1985-05-20T00:00:00.000Z',
        'gender': 'Female',
        'city': 'San Francisco',
        'created_at': '2026-01-15T10:00:00.000Z',
      };

      final user = UserModel.fromJson(dbJson);
      expect(user.id, 'user-uuid-456');
      expect(user.name, 'Sarah Connor');
      expect(user.email, 'sarah@example.com');
      expect(user.role, 'CAREGIVER');
      expect(user.avatarUrl, 'https://storage.supabase.com/avatars/user-456.jpg');
      expect(user.phone, '+1234567890');
      expect(user.dateOfBirth, DateTime.parse('1985-05-20T00:00:00.000Z'));
      expect(user.gender, 'Female');
      expect(user.city, 'San Francisco');
      expect(user.createdAt, DateTime.parse('2026-01-15T10:00:00.000Z'));
      expect(user.friendlyRoleLabel, 'Caregiver');
    });

    test('toJson and fromJson round-trip preserves all fields', () {
      final dob = DateTime(1990, 3, 14);
      final createdAt = DateTime(2026, 1, 1);
      final original = UserModel(
        id: 'u-1',
        name: 'Alex Rivera',
        email: 'alex@example.com',
        role: 'FAMILY_MEMBER',
        sessionToken: 'sess-1',
        avatarUrl: 'https://example.com/avatar.jpg',
        phone: '555-0199',
        dateOfBirth: dob,
        gender: 'Male',
        city: 'New York',
        createdAt: createdAt,
      );

      final json = original.toJson();
      final revived = UserModel.fromJson(json);

      expect(revived.id, original.id);
      expect(revived.name, original.name);
      expect(revived.email, original.email);
      expect(revived.role, original.role);
      expect(revived.sessionToken, original.sessionToken);
      expect(revived.avatarUrl, original.avatarUrl);
      expect(revived.phone, original.phone);
      expect(revived.dateOfBirth, original.dateOfBirth);
      expect(revived.gender, original.gender);
      expect(revived.city, original.city);
      expect(revived.createdAt, original.createdAt);
      expect(revived.friendlyRoleLabel, 'Family Member');
    });

    test('copyWith updates fields without mutating originals', () {
      const original = UserModel(
        id: 'u-1',
        name: 'Original',
        email: 'orig@example.com',
        role: 'FAMILY_ADMIN',
      );

      final updated = original.copyWith(
        name: 'Updated Name',
        phone: '123-456',
        city: 'Boston',
      );

      expect(updated.id, 'u-1');
      expect(updated.name, 'Updated Name');
      expect(updated.phone, '123-456');
      expect(updated.city, 'Boston');
      expect(updated.email, 'orig@example.com');
      expect(original.name, 'Original');
    });
  });

  group('AppConfig and Diagnostics Tests', () {
    test('AppConfig.otpLength defaults to 6', () {
      expect(AppConfig.otpLength, 6);
    });

    test('verifyPasswordResetOtp rejects tokens with invalid length', () async {
      expect(
        () => AuthService.verifyPasswordResetOtp('test@example.com', '123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Please enter the full ${AppConfig.otpLength}-digit code.'),
          ),
        ),
      );
    });
  });

  group('UI Screens Widget Tests', () {
    testWidgets('ForgotPasswordScreen renders Step 1 with prefilled email', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(initialEmail: 'test@example.com'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Forgot Your Password?'), findsOneWidget);
      expect(find.text('Send Verification Code'), findsOneWidget);
      expect(find.text('test@example.com'), findsOneWidget);
    });

    testWidgets('ProfileScreen renders user information in view mode', (tester) async {
      AuthService.currentUserNotifier.value = UserModel(
        id: 'test-user-id',
        name: 'Dr. Jane Smith',
        email: 'jane.smith@familycare.io',
        role: 'FAMILY_ADMIN',
        phone: '+1 555-0144',
        city: 'Chicago, IL',
        dateOfBirth: DateTime(1982, 8, 15),
        createdAt: DateTime(2025, 11, 1),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dr. Jane Smith'), findsWidgets);
      expect(find.text('jane.smith@familycare.io'), findsOneWidget);
      expect(find.text('Family Admin'), findsWidgets);
      expect(find.text('+1 555-0144'), findsOneWidget);
      expect(find.text('Chicago, IL'), findsOneWidget);
      expect(find.text('Change Password'), findsOneWidget);
      expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    });

    testWidgets('ProfileScreen toggles edit mode and shows editable text fields', (tester) async {
      AuthService.currentUserNotifier.value = const UserModel(
        id: 'test-user-id',
        name: 'John Doe',
        email: 'john@example.com',
        role: 'FAMILY_MEMBER',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Edit
      await tester.tap(find.byIcon(Icons.edit_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });
  });
}

