import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/screens/splash_screen.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:familycare/screens/login_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuthService persistence tests', () {
    test('isLoggedIn returns false initially', () async {
      final loggedIn = await AuthService.isLoggedIn();
      expect(loggedIn, isFalse);
    });

    test('saveSession correctly stores user information and activates session',
        () async {
      await AuthService.saveSession(
        email: 'test@familycare.health',
        name: 'Sarah Johnson',
        role: 'Primary Caregiver',
        rememberMe: true,
      );

      expect(await AuthService.isLoggedIn(), isTrue);

      final user = await AuthService.getCurrentUser();
      expect(user['email'], 'test@familycare.health');
      expect(user['name'], 'Sarah Johnson');
      expect(user['role'], 'Primary Caregiver');
      expect(user['sessionToken'], isNotNull);

      expect(
          await AuthService.getRememberedEmail(), 'test@familycare.health');
    });

    test('clearSession removes session and invalidates login status', () async {
      await AuthService.saveSession(
        email: 'test@familycare.health',
        name: 'Sarah Johnson',
        role: 'Primary Caregiver',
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
    testWidgets('navigates to LoginScreen when no session exists',
        (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
      expect(find.byType(SplashScreen), findsOneWidget);

      // Advance past splash delay & navigation transition
      await tester.pumpAndSettle(const Duration(milliseconds: 3000));

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    testWidgets(
        'automatically navigates to HomeScreen when session exists without showing LoginScreen',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthService.saveSession(
        email: 'sarah.johnson@familycare.health',
        name: 'Sarah Johnson',
        role: 'Primary Caregiver',
        rememberMe: true,
      );

      await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
      expect(find.byType(SplashScreen), findsOneWidget);

      // Advance past splash delay & navigation transition
      await tester.pumpAndSettle(const Duration(milliseconds: 3000));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });
  });

  group('HomeScreen logout tests', () {
    testWidgets('tapping logout clears session and navigates to LoginScreen',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthService.saveSession(
        email: 'sarah.johnson@familycare.health',
        name: 'Sarah Johnson',
        role: 'Primary Caregiver',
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
      await tester.pumpAndSettle();

      // Verify user is now on LoginScreen
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);

      // Verify session was cleared
      expect(await AuthService.isLoggedIn(), isFalse);
    });
  });
}
