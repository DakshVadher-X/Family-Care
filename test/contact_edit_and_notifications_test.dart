import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/user_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/language_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/features/family/presentation/screens/family_tab.dart';
import 'package:familycare/features/notifications/presentation/widgets/notifications_sheet.dart';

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
    await MedicineService.init();
    await MedicineService.clearData();
    await AppointmentService.init();
    await AppointmentService.clearData();
  });

  group('PART 1: Contact Number Field and Validation', () {
    test('Phone number validation rejects letters, short numbers, and empty inputs', () {
      expect(FamilyMemberModel.isValidPhone(''), isFalse);
      expect(FamilyMemberModel.isValidPhone('   '), isFalse);
      expect(FamilyMemberModel.isValidPhone('12345'), isFalse); // too short (<7 digits)
      expect(FamilyMemberModel.isValidPhone('abcdefghijk'), isFalse); // letters
      expect(FamilyMemberModel.isValidPhone('+91 98765abcde'), isFalse); // contains letters
      expect(FamilyMemberModel.isValidPhone('12345678901234567'), isFalse); // too long (>15 digits)
    });

    test('Phone number validation accepts valid Indian and international formats', () {
      expect(FamilyMemberModel.isValidPhone('+91 98765 43210'), isTrue);
      expect(FamilyMemberModel.isValidPhone('+919876543210'), isTrue);
      expect(FamilyMemberModel.isValidPhone('9876543210'), isTrue);
      expect(FamilyMemberModel.isValidPhone('+1 (555) 911-2048'), isTrue);
      expect(FamilyMemberModel.isValidPhone('+44 20 7946 0991'), isTrue);
    });

    test('FamilyMemberModel contactNumber getter and copyWith preserve contact info', () {
      const member = FamilyMemberModel(
        id: 'test-mem-1',
        name: 'Grandma Mary',
        relation: 'Grandparent',
        age: 78,
        bloodType: 'O+',
        condition: 'Hypertension',
        allergies: ['Penicillin'],
        caregiver: 'Family Admin',
        status: 'STABLE',
        metric: 'Normal',
        color: Colors.blue,
        icon: Icons.person_rounded,
        emergencyPhone: '+91 98765 43210',
      );

      expect(member.contactNumber, equals('+91 98765 43210'));

      final updated = member.copyWith(contactNumber: '+91 91234 56789');
      expect(updated.contactNumber, equals('+91 91234 56789'));
      expect(updated.emergencyPhone, equals('+91 91234 56789'));
      // Preserved unedited fields
      expect(updated.condition, equals('Hypertension'));
      expect(updated.allergies, equals(['Penicillin']));
      expect(updated.caregiver, equals('Family Admin'));
    });

    testWidgets('Add Member form includes Contact Number field and rejects invalid numbers', (tester) async {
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

      // Tap Add Member button in FamilyTab
      final addMemberBtn = find.text('Add Member');
      expect(addMemberBtn, findsOneWidget);
      await tester.tap(addMemberBtn);
      await tester.pumpAndSettle();

      // Verify Contact Number field with hint +91 XXXXX XXXXX exists
      expect(find.text('Contact Number'), findsOneWidget);
      expect(find.text('+91 XXXXX XXXXX'), findsOneWidget);
      expect(find.byIcon(Icons.phone_outlined), findsOneWidget);

      // Attempt to save with invalid contact number
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'Uncle Bob');
      await tester.enterText(textFields.at(1), '123'); // Invalid phone
      await tester.pumpAndSettle();

      final dialogAddBtn = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(ElevatedButton, 'Add Member'),
      );
      await tester.tap(dialogAddBtn);
      await tester.pumpAndSettle();

      // Error message should be shown and dialog must remain open
      expect(find.textContaining('valid phone number'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      // Enter valid contact number
      await tester.enterText(textFields.at(1), '+91 98765 43210');
      await tester.pumpAndSettle();

      await tester.tap(dialogAddBtn);
      await tester.pumpAndSettle();

      // Dialog should close and member should be added
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Uncle Bob'), findsOneWidget);

      final added = FamilyService.getMemberByName('Uncle Bob');
      expect(added, isNotNull);
      expect(added!.contactNumber, equals('+91 98765 43210'));
    });
  });

  group('PART 2: Edit Member Functionality & Permissions', () {
    setUp(() async {
      await FamilyService.addMember(
        const FamilyMemberModel(
          id: 'mem-edit-test',
          name: 'Sarah Connor',
          relation: 'Parent',
          age: 45,
          bloodType: 'A+',
          condition: 'Asthma',
          allergies: ['Dust'],
          caregiver: 'Family Admin',
          status: 'STABLE',
          metric: 'Normal',
          color: Colors.teal,
          icon: Icons.person_rounded,
          emergencyPhone: '+91 98765 43210',
        ),
      );
    });

    test('Data layer updateMember enforces authorization strictly', () async {
      final existing = FamilyService.getMemberById('mem-edit-test')!;

      // 1. Authorized admin can update
      final adminUser = const UserModel(
        id: 'admin-1',
        name: 'Family Admin',
        email: 'admin@familycare.app',
        role: 'FAMILY_ADMIN',
      );
      final updateAttempt1 = existing.copyWith(
        contactNumber: '+91 99999 88888',
      );
      final successAdmin = await FamilyService.updateMember(
        updateAttempt1,
        performingUser: adminUser,
      );
      expect(successAdmin, isTrue);
      expect(
        FamilyService.getMemberById('mem-edit-test')!.contactNumber,
        equals('+91 99999 88888'),
      );

      // 2. Unauthorized ordinary member CANNOT update
      final ordinaryUser = const UserModel(
        id: 'member-99',
        name: 'Stranger Member',
        email: 'stranger@familycare.app',
        role: 'FAMILY_MEMBER',
      );
      final updateAttempt2 = existing.copyWith(
        contactNumber: '+91 11111 22222',
      );
      final successUnauthorized = await FamilyService.updateMember(
        updateAttempt2,
        performingUser: ordinaryUser,
      );
      expect(successUnauthorized, isFalse);
      // Contact number remains unchanged
      expect(
        FamilyService.getMemberById('mem-edit-test')!.contactNumber,
        equals('+91 99999 88888'),
      );
    });

    testWidgets('Edit button is visible for Admin and hidden for ordinary Member', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Admin login -> Edit button visible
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

      final editIcon = find.byIcon(Icons.edit_outlined);
      expect(editIcon, findsOneWidget);

      // 2. Ordinary member login -> Edit button hidden
      AuthService.currentUserNotifier.value = const UserModel(
        id: 'member-99',
        name: 'Ordinary Member',
        email: 'member@familycare.app',
        role: 'FAMILY_MEMBER',
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('Edit Member dialog pre-populates details and updates contact number without overwriting profile', (tester) async {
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

      // Tap Edit button on Sarah Connor card
      final editBtn = find.byIcon(Icons.edit_outlined);
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // Check dialog fields are pre-populated
      expect(find.text('Edit Member'), findsOneWidget);
      expect(find.text('Sarah Connor'), findsWidgets);
      expect(find.text('+91 98765 43210'), findsOneWidget);
      expect(find.text('Dust'), findsOneWidget);

      // Update contact number
      final textFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      // Index 1 is phoneCtrl
      await tester.enterText(textFields.at(1), '+91 90000 12345');
      await tester.pumpAndSettle();

      // Tap Save Changes
      final saveBtn = find.text('Save Changes');
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Dialog closed
      expect(find.byType(AlertDialog), findsNothing);

      // Verify data updated in service and preserved other fields
      final updated = FamilyService.getMemberById('mem-edit-test')!;
      expect(updated.contactNumber, equals('+91 90000 12345'));
      expect(updated.condition, equals('Asthma'));
      expect(updated.allergies, equals(['Dust']));
      expect(updated.caregiver, equals('Family Admin'));
    });
  });

  group('PART 3: Notifications & Alarms Overflow Fixes', () {
    final testSizes = [
      const Size(320, 640),
      const Size(360, 640),
      const Size(375, 667),
      const Size(390, 844),
      const Size(412, 915),
    ];

    for (final size in testSizes) {
      testWidgets('NotificationsSheet renders without RenderFlex overflow at ${size.width}x${size.height}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Add an appointment within 24h with long title/date and a pending medicine dose
        await AppointmentService.addAppointment(
          AppointmentModel(
            id: 'apt-overflow-test',
            doctorName: 'Dr. Johnathan Alexander Montgomery',
            specialty: 'Cardiovascular Thoracic Surgery',
            clinicAddress: 'St. Jude Heart Institute Specialist Center',
            dateTime: 'Tomorrow, 10:30 AM (Confirmed Session)',
            status: 'UPCOMING',
            memberTarget: 'Grandmother Mary',
            scheduledAt: DateTime.now().add(const Duration(hours: 3)),
          ),
        );

        final currentHour = DateTime.now().hour;
        final currentSlot = currentHour < 12
            ? 'Morning'
            : (currentHour < 17 ? 'Afternoon' : (currentHour < 21 ? 'Evening' : 'Night'));

        await MedicineService.addMedicine(
          MedicineModel(
            id: 'med-overflow-test',
            name: 'Atorvastatin Calcium High-Dose Extended',
            dosage: '40mg Tablet with Evening Dinner',
            time: '8:00 PM Tonight',
            slot: currentSlot,
            isTaken: false,
            forWhom: 'Grandmother Mary',
            instructions: 'Take with food after dinner',
            remainingStock: 2,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: NotificationsSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Must display elements without throwing layout overflow exception
        expect(find.text('Notifications & Alarms'), findsOneWidget);
        expect(find.textContaining('Appointment Within 24h'), findsOneWidget);
        expect(find.textContaining('Dose Due'), findsWidgets);
        expect(find.text('Take Dose'), findsWidgets);
        expect(find.text('Snooze 15m'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
