import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/screens/home_screen.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/theme_service.dart';
import 'package:familycare/services/senior_mode_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await FamilyService.init();
    await FamilyService.addMember(
      MockDataStore.getInitialFamilyMembers().first,
    );
  });

  group('ThemeService tests', () {
    test('defaults to dark mode and switches correctly', () async {
      await ThemeService.init();
      expect(ThemeService.isDark, isTrue);

      await ThemeService.setThemeMode(ThemeMode.light);
      expect(ThemeService.isDark, isFalse);
      expect(ThemeService.themeModeNotifier.value, ThemeMode.light);

      await ThemeService.toggleTheme();
      expect(ThemeService.isDark, isTrue);
      expect(ThemeService.themeModeNotifier.value, ThemeMode.dark);
    });
  });

  group('HomeScreen 4-tab clean architecture navigation tests', () {
    testWidgets('switches between all 4 tabs and shows respective screens', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          home: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tab 0: Dashboard (initial tab)
      expect(find.text('Family Wellness Status'), findsOneWidget);
      expect(find.text('Live Health Metrics'), findsNothing);

      // Switch to Tab 1: Family
      await tester.tap(find.text('Family'));
      await tester.pumpAndSettle();

      expect(find.text('Family Circle'), findsOneWidget);
      expect(find.text('Add Member'), findsOneWidget);
      expect(find.text('Grandma Rose'), findsOneWidget);

      // Switch to Tab 2: Appointments
      await tester.tap(find.text('Appointments'));
      await tester.pumpAndSettle();

      expect(find.text('Doctor Appointments'), findsOneWidget);
      expect(find.text('Book Doctor'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);

      // Verify opening Book Consultation sheet does not trigger DropdownButton assertion
      await tester.tap(find.text('Book Doctor'));
      await tester.pumpAndSettle();
      expect(find.text('Book Consultation & Reminder'), findsOneWidget);
      // Dismiss the bottom sheet
      await tester.tapAt(const Offset(20, 50));
      await tester.pumpAndSettle();

      // Switch to Tab 3: Records Vault
      await tester.tap(find.text('Records'));
      await tester.pumpAndSettle();

      expect(find.text('Health Records Vault'), findsOneWidget);
      expect(find.text('Upload'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);

      // Switch to Settings via Vault Options Menu
      await tester.tap(find.byTooltip('Vault Options'));
      await tester.pumpAndSettle();

      expect(find.text('Settings & Vault'), findsOneWidget);
      await tester.tap(find.text('Settings & Vault'));
      await tester.pumpAndSettle();

      expect(find.text('Appearance & Language'), findsOneWidget);
      expect(find.text('Theme Mode'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      expect(find.text('Log Out of FamilyCare Vault'), findsOneWidget);
    });

    testWidgets('theme switch in Settings changes ThemeService mode', (
      tester,
    ) async {
      await ThemeService.setThemeMode(ThemeMode.dark);
      expect(ThemeService.isDark, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          home: const HomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings Screen from header Vault Options
      await tester.tap(find.byTooltip('Vault Options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings & Vault'));
      await tester.pumpAndSettle();

      // Tap Theme Mode switch tile in Settings
      final themeSwitch = find.byType(Switch);
      expect(themeSwitch, findsWidgets);
      await tester.tap(themeSwitch.first);
      await tester.pumpAndSettle();

      expect(ThemeService.isDark, isFalse);

      // Tap switch back to dark mode
      await tester.tap(themeSwitch.first);
      await tester.pumpAndSettle();

      expect(ThemeService.isDark, isTrue);
    });
  });

  group('Senior Mode tests', () {
    testWidgets(
      'enables Senior Mode, displays 2-button navigation and performs morning check-in',
      (tester) async {
        await SeniorModeService.init();
        await SeniorModeService.setSeniorMode(false);

        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Family'), findsOneWidget);

        // Toggle Senior Mode via Vault Options popup
        await tester.tap(find.byTooltip('Vault Options'));
        await tester.pumpAndSettle();

        final seniorToggle = find.text('Senior Mode');
        expect(seniorToggle, findsOneWidget);
        await tester.tap(seniorToggle);
        await tester.pumpAndSettle();

        // In Senior Mode: 2-button bottom navigation
        expect(find.text('My Daily Pills'), findsOneWidget);
        expect(find.text('SOS & Family'), findsOneWidget);

        // And Senior Check-in card is displayed on Dashboard
        expect(find.text('Daily Family Check-In'), findsOneWidget);
        expect(find.text("I'm OK & Feeling Good Today!"), findsOneWidget);

        // Tap Check-In button
        await tester.tap(find.text("I'm OK & Feeling Good Today!"));
        await tester.pumpAndSettle();

        expect(find.text('Family Notified!'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Toggle back to standard mode
        await SeniorModeService.setSeniorMode(false);
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsOneWidget);
      },
    );
  });
}
