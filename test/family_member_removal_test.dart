import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/record_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/features/family/presentation/screens/family_tab.dart';
import 'package:familycare/features/family/presentation/screens/member_detail_screen.dart';
import 'package:familycare/features/dashboard/presentation/screens/dashboard_tab.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LanguageService.init();

    // Default admin user
    AuthService.currentUserNotifier.value = const UserModel(
      id: 'admin-1',
      name: 'Family Admin',
      email: 'admin@familycare.app',
      role: 'FAMILY_ADMIN',
    );

    await FamilyService.init();
    await FamilyService.clearData();
    for (final m in MockDataStore.getInitialFamilyMembers()) {
      await FamilyService.addMember(m);
    }

    await MedicineService.init();
    await MedicineService.clearData();
    for (final med in MockDataStore.getInitialMedicines()) {
      await MedicineService.addMedicine(med);
    }

    await RecordService.init();
    await RecordService.clearData();
    for (final doc in MockDataStore.getInitialRecords()) {
      await RecordService.addRecord(doc);
    }
  });

  group('Scenario 1 & 2: Authorization Enforcement in UI and Data Layer', () {
    testWidgets('Authorized admin sees Remove Member button on member cards', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AuthService.currentUserNotifier.value = const UserModel(
        id: 'admin-1',
        name: 'Family Admin',
        email: 'admin@familycare.app',
        role: 'FAMILY_ADMIN',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      // Delete icon button is visible for admin
      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsWidgets);
    });

    testWidgets('Unauthorized family member CANNOT see Remove Member button', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Ordinary member login
      AuthService.currentUserNotifier.value = const UserModel(
        id: 'member-10',
        name: 'Regular Member',
        email: 'member@familycare.app',
        role: 'FAMILY_MEMBER',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      // Delete icon button is completely hidden
      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsNothing);
    });

    testWidgets('Unauthorized caregiver CANNOT see Remove Member button', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AuthService.currentUserNotifier.value = const UserModel(
        id: 'caregiver-1',
        name: 'Nurse Nancy',
        email: 'nancy@caregiver.org',
        role: 'CAREGIVER',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsNothing);
    });

    test('Data layer rejects removal attempt by unauthorized user', () async {
      const unauthorizedMember = UserModel(
        id: 'member-10',
        name: 'Regular Member',
        email: 'member@familycare.app',
        role: 'FAMILY_MEMBER',
      );

      // Attempt to remove member as an unauthorized user
      final success = await FamilyService.removeMember(
        'mem-1',
        performingUser: unauthorizedMember,
      );

      expect(success, isFalse);
      expect(FamilyService.getMemberById('mem-1'), isNotNull);
    });

    testWidgets('Gojo (with role FAMILY_MEMBER) managing mom (caregiver: Gojo (Admin)) CAN see Remove Member button', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // User Gojo as shown in screenshots
      AuthService.currentUserNotifier.value = const UserModel(
        id: 'gojo-1',
        name: 'Gojo',
        email: 'gojo@familycare.app',
        role: 'FAMILY_MEMBER',
      );

      // Add mom with Gojo (Admin) as caregiver
      await FamilyService.addMember(
        FamilyMemberModel(
          id: 'mem-mom',
          name: 'mom',
          relation: 'Parent',
          age: 58,
          bloodType: 'B+',
          condition: 'Under Evaluation',
          allergies: const [],
          caregiver: 'Gojo (Admin)',
          status: 'Profile Active',
          metric: 'Normal',
          color: const Color(0xFF0D9488),
          icon: Icons.person_rounded,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      // Delete icon button is visible for mom's card
      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsWidgets);
    });
  });

  group('Scenario 3: Cancel Confirmation Dialog', () {
    testWidgets('Selecting Cancel leaves member and data unchanged', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsWidgets);

      // Tap delete on first member (Grandma Rose)
      await tester.tap(deleteButtons.first);
      await tester.pumpAndSettle();

      // Dialog opens
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Remove Family Member?'), findsOneWidget);
      expect(
        find.textContaining('Are you sure you want to remove Grandma Rose'),
        findsOneWidget,
      );

      // Tap Cancel
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Dialog is dismissed
      expect(find.byType(AlertDialog), findsNothing);

      // Member still exists
      expect(FamilyService.getMemberById('mem-1'), isNotNull);
      expect(find.text('Grandma Rose'), findsWidgets);
    });
  });

  group('Scenario 4 & 5: Confirming Removal and Preserving Other Members', () {
    testWidgets('Confirming removal removes only selected member and leaves others intact', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final initialCount = FamilyService.currentMembers.length;
      expect(FamilyService.getMemberById('mem-1'), isNotNull);
      expect(FamilyService.getMemberById('mem-2'), isNotNull);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      // Tap remove on Grandma Rose
      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      await tester.tap(deleteButtons.first);
      await tester.pumpAndSettle();

      // Tap Confirm Remove Member
      await tester.tap(find.widgetWithText(ElevatedButton, 'Remove Member'));
      await tester.pumpAndSettle();

      // Dialog closes
      expect(find.byType(AlertDialog), findsNothing);

      // Member count decreased by 1
      expect(FamilyService.currentMembers.length, initialCount - 1);
      expect(FamilyService.getMemberById('mem-1'), isNull);

      // Arthur Johnson (mem-2) remains intact and visible
      expect(FamilyService.getMemberById('mem-2'), isNotNull);
      expect(find.text('Arthur Johnson'), findsWidgets);

      // Success snackbar displayed
      expect(find.text('Grandma Rose removed from Family Circle'), findsOneWidget);
    });
  });

  group('Scenario 6 & 7: Filter and Dropdown Synchronization and Reload Persistence', () {
    test('Removed member no longer appears in uniqueMemberNames', () async {
      expect(FamilyService.uniqueMemberNames().contains('Grandma Rose'), isTrue);

      final success = await FamilyService.removeMember('mem-1');
      expect(success, isTrue);

      final updatedNames = FamilyService.uniqueMemberNames();
      expect(updatedNames.contains('Grandma Rose'), isFalse);
      expect(updatedNames.contains('Arthur Johnson'), isTrue);
    });

    test('Removed member stays removed after re-initializing FamilyService from storage', () async {
      await FamilyService.removeMember('mem-1');
      expect(FamilyService.getMemberById('mem-1'), isNull);

      // Simulate app reopen / refresh
      await FamilyService.init();
      expect(FamilyService.getMemberById('mem-1'), isNull);
      expect(FamilyService.getMemberById('mem-2'), isNotNull);
    });

    testWidgets('Dashboard member filter resets to All if selected member is removed', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardTab(
              onNavigateToFamily: () {},
              onNavigateToAppointments: () {},
              onNavigateToRecords: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Select Grandma Rose
      final grandmaFinder = find.text('Grandma Rose');
      expect(grandmaFinder, findsWidgets);
      await tester.tap(grandmaFinder.first);
      await tester.pumpAndSettle();

      // Now remove Grandma Rose from FamilyService
      await FamilyService.removeMember('mem-1');
      await tester.pumpAndSettle();

      // Quick filter pill for Grandma Rose is gone from horizontal list
      final filterListFinder = find.byType(ListView).first;
      expect(
        find.descendant(of: filterListFinder, matching: find.text('Grandma Rose')),
        findsNothing,
      );
      // 'All' filter pill is present and selected
      expect(
        find.descendant(of: filterListFinder, matching: find.text('All')),
        findsOneWidget,
      );
    });
  });

  group('Scenario 10: Preserving Associated Health Records and Medication History', () {
    test('Removing member association does NOT delete historical prescriptions or documents', () async {
      // Grandma Rose has prescriptions and medical records
      final medsBefore = MedicineService.getMedicinesForMember('Grandma Rose');
      expect(medsBefore.isNotEmpty, isTrue);

      final docsBefore = RecordService.getForMember('Grandma Rose');
      expect(docsBefore.isNotEmpty, isTrue);

      // Remove member from family circle
      await FamilyService.removeMember('mem-1');
      expect(FamilyService.getMemberById('mem-1'), isNull);

      // Prescriptions and medical records remain preserved in history
      final medsAfter = MedicineService.getMedicinesForMember('Grandma Rose');
      expect(medsAfter.length, medsBefore.length);

      final docsAfter = RecordService.getForMember('Grandma Rose');
      expect(docsAfter.length, docsBefore.length);
    });
  });

  group('Scenario 11: Existing Card Actions Continue Working', () {
    testWidgets('Chat and Call icons function without hindrance', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: FamilyTab()),
        ),
      );
      await tester.pumpAndSettle();

      final chatButtons = find.byIcon(Icons.chat_bubble_rounded);
      final callButtons = find.byIcon(Icons.phone_in_talk_rounded);

      expect(chatButtons, findsWidgets);
      expect(callButtons, findsWidgets);

      // Tap call icon to open options modal
      await tester.tap(callButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Call Grandma Rose'), findsOneWidget);
      expect(find.text('Direct Phone Call'), findsOneWidget);

      // Dismiss bottom sheet
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('Call Grandma Rose'), findsNothing);
    });

    testWidgets('MemberDetailScreen displays Remove Member buttons for authorized user', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final member = FamilyService.getMemberById('mem-1')!;

      await tester.pumpWidget(
        MaterialApp(
          home: MemberDetailScreen(member: member),
        ),
      );
      await tester.pumpAndSettle();

      // Top bar trash icon and bottom outlined button are both present
      final deleteIcons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteIcons, findsWidgets);
      expect(find.text('Remove Grandma Rose from Family Circle'), findsOneWidget);
    });
  });
}
