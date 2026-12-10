import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/sync_queue_service.dart';
import 'package:familycare/core/utils/id_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SyncQueueService.resetMemory();
    await MedicineService.clearData(deleteStorage: true);
  });

  tearDown(() async {
    await MedicineService.clearData(deleteStorage: true);
  });

  group('MedicineModel and Slot Normalization Tests', () {
    test('normalizeSlot handles variants, brackets, and meal/bedtime phrases', () {
      expect(MedicineService.normalizeSlot('Morning'), 'Morning');
      expect(MedicineService.normalizeSlot('Morning (08:00 AM)'), 'Morning');
      expect(MedicineService.normalizeSlot('morning'), 'Morning');
      expect(MedicineService.normalizeSlot('Afternoon'), 'Afternoon');
      expect(MedicineService.normalizeSlot('Afternoon (01:00 PM)'), 'Afternoon');
      expect(MedicineService.normalizeSlot('Evening'), 'Evening');
      expect(MedicineService.normalizeSlot('Evening (06:00 PM)'), 'Evening');
      expect(MedicineService.normalizeSlot('Night'), 'Night');
      expect(MedicineService.normalizeSlot('Night (09:00 PM)'), 'Night');
      expect(MedicineService.normalizeSlot('Before Bed (10:30 PM)'), 'Night');
      expect(MedicineService.normalizeSlot('Before Bed'), 'Night');
      expect(MedicineService.normalizeSlot('bedtime'), 'Night');
      expect(MedicineService.normalizeSlot('bed'), 'Night');
      expect(MedicineService.normalizeSlot('lunch'), 'Afternoon');
      expect(MedicineService.normalizeSlot('noon'), 'Afternoon');
      expect(MedicineService.normalizeSlot('dinner'), 'Evening');
    });

    test('normalizeSlot derives slot from time when text is unknown', () {
      // 05:00 - 11:59 -> Morning
      expect(MedicineService.normalizeSlot('Custom pill', time: '8:00 AM'), 'Morning');
      expect(MedicineService.normalizeSlot('Custom pill', time: '05:30 AM'), 'Morning');
      expect(MedicineService.normalizeSlot('Custom pill', time: '11:45 AM'), 'Morning');

      // 12:00 - 16:59 -> Afternoon
      expect(MedicineService.normalizeSlot('Take with food', time: '12:00 PM'), 'Afternoon');
      expect(MedicineService.normalizeSlot('Take with food', time: '1:00 PM'), 'Afternoon');
      expect(MedicineService.normalizeSlot('Take with food', time: '16:30'), 'Afternoon');

      // 17:00 - 20:59 -> Evening
      expect(MedicineService.normalizeSlot('Daily supplement', time: '6:00 PM'), 'Evening');
      expect(MedicineService.normalizeSlot('Daily supplement', time: '18:45'), 'Evening');

      // 21:00 - 04:59 -> Night
      expect(MedicineService.normalizeSlot('Sedative', time: '9:00 PM'), 'Night');
      expect(MedicineService.normalizeSlot('Sedative', time: '10:30 PM'), 'Night');
      expect(MedicineService.normalizeSlot('Sedative', time: '2:00 AM'), 'Night');
      expect(MedicineService.normalizeSlot('Sedative', time: '23:15'), 'Night');

      // Empty and null fallback to Morning
      expect(MedicineService.normalizeSlot(null), 'Morning');
      expect(MedicineService.normalizeSlot(''), 'Morning');
      expect(MedicineService.normalizeSlot('Unknown arbitrary label'), 'Morning');
    });

    test('parseTimeFromLabel correctly extracts time inside parentheses', () {
      expect(MedicineService.parseTimeFromLabel('Afternoon (01:00 PM)'), '1:00 PM');
      expect(MedicineService.parseTimeFromLabel('Morning (08:00 AM)'), '8:00 AM');
      expect(MedicineService.parseTimeFromLabel('Evening (06:00 PM)'), '6:00 PM');
      expect(MedicineService.parseTimeFromLabel('Night (09:00 PM)'), '9:00 PM');
      expect(MedicineService.parseTimeFromLabel('Before Bed (10:30 PM)'), '10:30 PM');
      expect(MedicineService.parseTimeFromLabel('Morning'), isNull);
      expect(MedicineService.parseTimeFromLabel(''), isNull);
    });

    test('MedicineModel fromJson and toJson normalizes slot with time', () {
      final json = {
        'id': '11111111-1111-4111-8111-111111111111',
        'name': 'Metformin',
        'dosage': '500mg',
        'time': '8:00 AM',
        'slot': 'Morning (08:00 AM)',
        'forWhom': 'Grandma Rose',
        'remainingStock': 30,
        'totalStock': 30,
      };

      final med = MedicineModel.fromJson(json);
      expect(med.slot, 'Morning');

      final outputJson = med.toJson();
      expect(outputJson['slot'], 'Morning');
    });
  });

  group('MedicineService Add Pills and Queries Tests', () {
    test('addMedicine normalizes slot and sets default stock', () async {
      await MedicineService.init();

      final med = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'Lisinopril',
        dosage: '10mg',
        time: '8:00 AM',
        slot: 'Morning (08:00 AM)', // non-canonical slot variant
        forWhom: 'Grandma Rose',
        instructions: 'Take with food',
      );

      final success = await MedicineService.addMedicine(med);
      expect(success, isTrue);

      // Verify slot is normalized to Morning
      final added = MedicineService.currentMedicines
          .firstWhere((m) => m.name == 'Lisinopril');
      expect(added.slot, 'Morning');
      expect(added.remainingStock, 30);
      expect(added.totalStock, 30);

      // Verify dashboard getMedicinesBySlot finds it
      final morningMeds = MedicineService.getMedicinesBySlot(
        'Morning',
        memberFilter: 'Grandma Rose',
      );
      expect(morningMeds.any((m) => m.name == 'Lisinopril'), isTrue);

      // Verify it does NOT appear under Evening
      final eveningMeds = MedicineService.getMedicinesBySlot(
        'Evening',
        memberFilter: 'Grandma Rose',
      );
      expect(eveningMeds.any((m) => m.name == 'Lisinopril'), isFalse);
    });

    test('addMedicine with Before Bed maps to Night slot correctly', () async {
      await MedicineService.init();

      final med = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'Melatonin',
        dosage: '5mg',
        time: '10:30 PM',
        slot: 'Before Bed (10:30 PM)',
        forWhom: 'Grandma Rose',
        instructions: 'Take 30 mins before sleep',
        remainingStock: 60,
        totalStock: 60,
      );

      final success = await MedicineService.addMedicine(med);
      expect(success, isTrue);

      final added = MedicineService.currentMedicines
          .firstWhere((m) => m.name == 'Melatonin');
      expect(added.slot, 'Night');
      expect(added.remainingStock, 60);

      // getMedicinesBySlot('Night') finds it
      final nightMeds = MedicineService.getMedicinesBySlot(
        'Night',
        memberFilter: 'Grandma Rose',
      );
      expect(nightMeds.any((m) => m.name == 'Melatonin'), isTrue);
    });

    test('getMedicinesBySlot filters strictly per member and slot', () async {
      await MedicineService.init();

      final medRose = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'Rose Heart Med',
        dosage: '10mg',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'Grandma Rose',
        instructions: 'Daily',
      );

      final medJohn = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'John Allergy Med',
        dosage: '10mg',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'John Doe',
        instructions: 'Daily',
      );

      await MedicineService.addMedicine(medRose);
      await MedicineService.addMedicine(medJohn);

      // Filter for Grandma Rose
      final roseMorning = MedicineService.getMedicinesBySlot(
        'Morning',
        memberFilter: 'Grandma Rose',
      );
      expect(roseMorning.length, 1);
      expect(roseMorning.first.name, 'Rose Heart Med');

      // Filter for John Doe
      final johnMorning = MedicineService.getMedicinesBySlot(
        'Morning',
        memberFilter: 'John Doe',
      );
      expect(johnMorning.length, 1);
      expect(johnMorning.first.name, 'John Allergy Med');

      // Filter for All
      final allMorning = MedicineService.getMedicinesBySlot(
        'Morning',
        memberFilter: 'All',
      );
      expect(allMorning.length, 2);
    });

    test('toggleMedicine decrements and restores stock correctly', () async {
      await MedicineService.init();

      final med = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'Atorvastatin',
        dosage: '20mg',
        time: '9:00 PM',
        slot: 'Night',
        forWhom: 'Grandma Rose',
        instructions: 'Take at night',
        remainingStock: 10,
        totalStock: 10,
      );

      await MedicineService.addMedicine(med);

      // Toggle taken (dose taken)
      await MedicineService.toggleMedicine(med.id);
      final takenMed = MedicineService.currentMedicines
          .firstWhere((m) => m.id == med.id);
      expect(takenMed.isTaken, isTrue);
      expect(takenMed.remainingStock, 9);

      // Untoggle (dose reset)
      await MedicineService.toggleMedicine(med.id);
      final resetMed = MedicineService.currentMedicines
          .firstWhere((m) => m.id == med.id);
      expect(resetMed.isTaken, isFalse);
      expect(resetMed.remainingStock, 10);
    });

    test('reorderMedicine increases remaining and total stock', () async {
      await MedicineService.init();

      final med = MedicineModel(
        id: IdUtils.newUuid(),
        name: 'Aspirin',
        dosage: '81mg',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'Grandma Rose',
        instructions: 'Take daily',
        remainingStock: 3,
        totalStock: 30,
      );

      await MedicineService.addMedicine(med);
      expect(med.isLowStock, isTrue);

      await MedicineService.reorderMedicine(med.id, refillQuantity: 30);
      final refilled = MedicineService.currentMedicines
          .firstWhere((m) => m.id == med.id);
      expect(refilled.remainingStock, 33);
      expect(refilled.totalStock, 33);
      expect(refilled.isLowStock, isFalse);
    });
  });

  group('MedicineService init migration tests', () {
    test('init migrates legacy slots and wrongly defaulted 8:00 AM times', () async {
      final prefs = await SharedPreferences.getInstance();
      final medId = IdUtils.newUuid();
      final legacyList = [
        {
          'id': medId,
          'name': 'Afternoon Insulin',
          'dosage': '10 units',
          'time': '8:00 AM', // wrongly defaulted
          'slot': 'Afternoon (01:00 PM)', // legacy label with time
          'forWhom': 'Grandma Rose',
          'instructions': 'Before lunch',
          'remainingStock': 30,
          'totalStock': 30,
        }
      ];

      await prefs.setBool('fc_meds_seeded_v1', true);
      await prefs.setString('fc_medicines_v1', jsonEncode(legacyList));

      // Run init
      await MedicineService.init();

      final migrated = MedicineService.currentMedicines.firstWhere((m) => m.id == medId);
      expect(migrated.slot, 'Afternoon');
      expect(migrated.time, '1:00 PM'); // Re-derived from original slot label!
    });
  });

  group('REST Mapping and ID Validation Tests', () {
    test('IdUtils recognizes both local UUIDs and Spring Boot server IDs', () {
      final validUuid = IdUtils.newUuid();
      expect(IdUtils.isValidUuid(validUuid), isTrue);
      expect(IdUtils.isServerId(validUuid), isFalse);
      expect(IdUtils.isServerId('42'), isTrue);
      expect(IdUtils.ensureId('42'), '42');
      expect(IdUtils.isValidUuid(IdUtils.ensureId('')), isTrue);
    });

    test('MedicineModel JSON roundtrip preserves slot normalization and memberId', () {
      final med = MedicineModel(
        id: '42',
        name: 'Losartan',
        dosage: '50mg',
        time: '8:00 AM',
        slot: MedicineService.normalizeSlot('Morning (08:00 AM)', time: '8:00 AM'),
        forWhom: 'Grandma Rose',
        memberId: '7',
        instructions: 'Take in the morning',
        isTaken: true,
        remainingStock: 25,
        totalStock: 30,
        colorValue: 0xFF2563EB,
        pharmacyPhone: '+1 (555) 123-4567',
      );

      final restored = MedicineModel.fromJson(med.toJson());
      expect(restored.id, '42');
      expect(restored.name, 'Losartan');
      expect(restored.slot, 'Morning');
      expect(restored.isTaken, isTrue);
      expect(restored.memberId, '7');
      expect(restored.remainingStock, 25);
    });
  });
}
