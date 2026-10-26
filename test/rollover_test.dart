import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Daily Rollover Logic Tests', () {
    final String today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final String yesterday = DateFormat('yyyy-MM-dd').format(DateTime.now().subtract(const Duration(days: 1)));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthService.isLoggedIn();
      MedicineService.clearMemory();
    });

    test('Yesterday taken doses are reset to pending while today doses stay taken', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('${AuthService.storagePrefix}fc_last_rollover_date', yesterday);

      final medYesterday = MedicineModel(
        id: 'med-yesterday',
        name: 'Aspirin',
        dosage: '100mg',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'Grandma Rose',
        instructions: 'Take with water',
        isTaken: true,
        takenOn: yesterday,
      );

      final medToday = MedicineModel(
        id: 'med-today',
        name: 'Metformin',
        dosage: '500mg',
        time: '1:00 PM',
        slot: 'Afternoon',
        forWhom: 'Grandma Rose',
        instructions: 'Take with food',
        isTaken: true,
        takenOn: today,
      );

      await prefs.setString(
        '${AuthService.storagePrefix}fc_medicines_v1',
        jsonEncode([medYesterday.toJson(), medToday.toJson()]),
      );
      await prefs.setBool('${AuthService.storagePrefix}fc_seeded_v1', true);

      // Re-initialize MedicineService to load the mocked items
      await MedicineService.init();

      // Trigger rollover
      await MedicineService.rolloverIfNewDay();

      final current = MedicineService.currentMedicines;
      expect(current.length, equals(2));

      final checkedYesterday = current.firstWhere((m) => m.id == 'med-yesterday');
      final checkedToday = current.firstWhere((m) => m.id == 'med-today');

      // Yesterday's medicine should be reset to not taken
      expect(checkedYesterday.isTaken, isFalse);

      // Today's medicine should remain taken
      expect(checkedToday.isTaken, isTrue);

      // Adherence history for yesterday should be recorded
      final history = await MedicineService.adherenceHistory(7);
      expect(history.containsKey(yesterday), isTrue);
      expect(history[yesterday]?['taken'], greaterThanOrEqualTo(1));
    });
  });
}
