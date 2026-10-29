import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/appointment_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/vitals_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/features/dashboard/presentation/screens/dashboard_tab.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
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

    await AppointmentService.init();
    await AppointmentService.clearData();
    for (final apt in MockDataStore.getInitialAppointments()) {
      await AppointmentService.addAppointment(apt);
    }

    await VitalsService.init();
    await VitalsService.clearData();
    for (final v in MockDataStore.initialVitals) {
      await VitalsService.logVital(
        memberName: v.memberName,
        bloodPressureSys: v.bloodPressureSys,
        bloodPressureDia: v.bloodPressureDia,
        bloodGlucose: v.bloodGlucose,
        heartRate: v.heartRate,
        spo2: v.spo2,
        weight: v.weight,
      );
    }

    await ActivityService.init();
    await ActivityService.clearData();
  });

  group('Issue 1: Family Member Filtering and Data Isolation', () {
    test('MedicineService filters medicines accurately per member', () {
      final allMeds = MedicineService.getMedicinesForMember('All');
      expect(allMeds.isNotEmpty, isTrue);

      final grandmaMeds = MedicineService.getMedicinesForMember('Grandma Rose');
      expect(grandmaMeds.isNotEmpty, isTrue);
      for (final m in grandmaMeds) {
        expect(m.forWhom.toLowerCase(), contains('grandma rose'));
      }

      final arthurMeds = MedicineService.getMedicinesForMember('Arthur Johnson');
      expect(arthurMeds.isNotEmpty, isTrue);
      for (final m in arthurMeds) {
        expect(m.forWhom.toLowerCase(), contains('arthur johnson'));
      }

      // Ensure no crossover
      final grandmaNames = grandmaMeds.map((m) => m.name).toSet();
      final arthurNames = arthurMeds.map((m) => m.name).toSet();
      expect(grandmaNames.intersection(arthurNames).isEmpty, isTrue);

      // Low stock filtering
      final grandmaLowStock =
          MedicineService.getLowStockForMember('Grandma Rose');
      expect(grandmaLowStock.any((m) => m.name.contains('Metformin')), isTrue);

      final arthurLowStock =
          MedicineService.getLowStockForMember('Arthur Johnson');
      expect(arthurLowStock.isEmpty, isTrue);

      // New member with no prescriptions returns empty
      final newMemberMeds =
          MedicineService.getMedicinesForMember('Sophia Davis');
      expect(newMemberMeds.isEmpty, isTrue);
    });

    test('AppointmentService isolates upcoming consultations per member', () {
      final allUpcoming = AppointmentService.getByStatus('UPCOMING');
      expect(allUpcoming.isNotEmpty, isTrue);

      final grandmaUpcoming = AppointmentService.getByStatus(
        'UPCOMING',
        memberTarget: 'Grandma Rose',
      );
      expect(grandmaUpcoming.isNotEmpty, isTrue);
      for (final a in grandmaUpcoming) {
        expect(a.memberTarget, 'Grandma Rose');
      }

      // Arthur Johnson has only PAST appointments in initial data
      final arthurUpcoming = AppointmentService.getByStatus(
        'UPCOMING',
        memberTarget: 'Arthur Johnson',
      );
      expect(arthurUpcoming.isEmpty, isTrue);

      // New member has no appointments
      final newMemberUpcoming = AppointmentService.getByStatus(
        'UPCOMING',
        memberTarget: 'Sophia Davis',
      );
      expect(newMemberUpcoming.isEmpty, isTrue);
    });

    test('VitalsService isolates telemetry metrics per member', () {
      final grandmaVitals = VitalsService.getByMember('Grandma Rose');
      expect(grandmaVitals.isNotEmpty, isTrue);
      for (final v in grandmaVitals) {
        expect(v.memberName, 'Grandma Rose');
      }

      final arthurVitals = VitalsService.getByMember('Arthur Johnson');
      expect(arthurVitals.isNotEmpty, isTrue);
      for (final v in arthurVitals) {
        expect(v.memberName, 'Arthur Johnson');
      }

      final grandmaLatest = VitalsService.getLatestForMember('Grandma Rose');
      expect(grandmaLatest?.memberName, 'Grandma Rose');

      final arthurLatest = VitalsService.getLatestForMember('Arthur Johnson');
      expect(arthurLatest?.memberName, 'Arthur Johnson');

      // New member has no vitals recorded
      final newMemberVitals = VitalsService.getByMember('Sophia Davis');
      expect(newMemberVitals.isEmpty, isTrue);
      final newMemberLatest = VitalsService.getLatestForMember('Sophia Davis');
      expect(newMemberLatest, isNull);
    });

    test('ActivityService isolates recent activities per member', () {
      ActivityService.logActivity(
        title: 'Morning Dose',
        description: 'Lisinopril taken',
        actorName: 'Sarah Johnson',
        targetMember: 'Grandma Rose',
      );
      ActivityService.logActivity(
        title: 'Walk Completed',
        description: '4,000 steps logged',
        actorName: 'Arthur Johnson',
        targetMember: 'Arthur Johnson',
      );

      final grandmaRecent = ActivityService.getRecent(
        limit: 10,
        memberFilter: 'Grandma Rose',
      );
      expect(grandmaRecent.isNotEmpty, isTrue);
      for (final act in grandmaRecent) {
        final matches = act.targetMember == 'Grandma Rose' ||
            act.actorName == 'Grandma Rose';
        expect(matches, isTrue);
      }

      final arthurRecent = ActivityService.getRecent(
        limit: 10,
        memberFilter: 'Arthur Johnson',
      );
      expect(arthurRecent.isNotEmpty, isTrue);
      for (final act in arthurRecent) {
        final matches = act.targetMember == 'Arthur Johnson' ||
            act.actorName == 'Arthur Johnson';
        expect(matches, isTrue);
      }

      // New member has no activities
      final newMemberRecent = ActivityService.getRecent(
        limit: 10,
        memberFilter: 'Sophia Davis',
      );
      expect(newMemberRecent.isEmpty, isTrue);
    });

    test('Adding a new family member makes them available immediately', () async {
      final initialCount = FamilyService.uniqueMemberNames().length;

      const newMember = FamilyMemberModel(
        id: 'mem-new-1',
        name: 'Sophia Davis',
        relation: 'Sister',
        age: 32,
        bloodType: 'B+',
        condition: 'None',
        allergies: [],
        caregiver: 'Sarah Johnson',
        status: 'Active & Normal',
        metric: 'Normal',
        color: Color(0xFF10B981),
        icon: Icons.person_rounded,
      );

      final added = await FamilyService.addMember(newMember);
      expect(added, isTrue);

      final updatedNames = FamilyService.uniqueMemberNames();
      expect(updatedNames.length, initialCount + 1);
      expect(updatedNames.contains('Sophia Davis'), isTrue);

      final fetched = FamilyService.getMemberByName('Sophia Davis');
      expect(fetched?.id, 'mem-new-1');
      expect(fetched?.relation, 'Sister');
    });
  });

  group('Issue 2: Add Daily Prescription Modal UI and Overflow Verification', () {
    final testSizes = [
      const Size(320, 640), // small screen
      const Size(360, 640),
      const Size(390, 844),
      const Size(412, 915),
    ];

    for (final size in testSizes) {
      testWidgets(
        'Add Daily Prescription modal opens without overflow at ${size.width}x${size.height}',
        (tester) async {
          tester.view.physicalSize = size;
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

          // Tap Quick Action "Add Pill" / "Add Prescription"
          final addPillFinder = find.byIcon(Icons.medication_liquid_rounded);
          expect(addPillFinder, findsOneWidget);

          await tester.ensureVisible(addPillFinder);
          await tester.tap(addPillFinder);
          await tester.pumpAndSettle();

          // Modal is displayed
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.byIcon(Icons.medication_rounded), findsWidgets);
          expect(find.text('Add Daily Prescription'), findsOneWidget);
          expect(find.text('Schedule Time Slot'), findsOneWidget);
          expect(find.text('Family Member'), findsOneWidget);
          expect(find.text('Save Dose'), findsOneWidget);
          expect(find.text('Cancel'), findsOneWidget);

          // Close modal
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );
    }

    testWidgets('Dashboard member selection defaults in Add Prescription dialog', (tester) async {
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

      // Select "Grandma Rose" filter pill
      final grandmaPillFinder = find.text('Grandma Rose');
      expect(grandmaPillFinder, findsWidgets);
      await tester.tap(grandmaPillFinder.first);
      await tester.pumpAndSettle();

      // Open Add Daily Prescription dialog
      final addPillFinder = find.byIcon(Icons.medication_liquid_rounded);
      await tester.ensureVisible(addPillFinder);
      await tester.tap(addPillFinder);
      await tester.pumpAndSettle();

      // Dialog is open
      expect(find.byType(AlertDialog), findsOneWidget);

      // Save a dose for Grandma Rose
      final nameField = find.widgetWithText(TextField, 'Medication Name (e.g. Lisinopril)');
      await tester.enterText(nameField, 'Amlodipine');
      await tester.pump();

      await tester.tap(find.text('Save Dose'));
      await tester.pumpAndSettle();

      // Verify the new medicine is scheduled for Grandma Rose
      final amlodipineMeds = MedicineService.getMedicinesForMember('Grandma Rose')
          .where((m) => m.name == 'Amlodipine')
          .toList();
      expect(amlodipineMeds.isNotEmpty, isTrue);
      expect(amlodipineMeds.first.forWhom, 'Grandma Rose');

      // Verify it does NOT appear under Arthur Johnson
      final arthurAmlodipine = MedicineService.getMedicinesForMember('Arthur Johnson')
          .where((m) => m.name == 'Amlodipine')
          .toList();
      expect(arthurAmlodipine.isEmpty, isTrue);
    });
  });
}
