import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/family_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/services/sync_queue_service.dart';

class MedicineService {
  static String get _keyMedicines => '${AuthService.storagePrefix}fc_medicines_v1';
  static String get _keyAdherenceHistory => '${AuthService.storagePrefix}fc_adherence_history';
  static String get _keyLastRolloverDate => '${AuthService.storagePrefix}fc_last_rollover_date';
  static String get _keySeeded => '${AuthService.storagePrefix}fc_seeded_v1';

  static final List<MedicineModel> _medicines = [];
  static final ValueNotifier<List<MedicineModel>> medicinesNotifier =
      ValueNotifier<List<MedicineModel>>(List.unmodifiable(_medicines));

  /// Filtered list of medicines (Caregivers see only assigned members' meds)
  static List<MedicineModel> get currentMedicines {
    final user = AuthService.currentUser;
    if (user.role == 'CAREGIVER') {
      final assignedNames = FamilyService.currentMembers.map((m) => m.name.toLowerCase()).toList();
      return List.unmodifiable(
        _medicines.where((m) => assignedNames.any((n) => m.forWhom.toLowerCase().contains(n))).toList(),
      );
    }
    return List.unmodifiable(_medicines);
  }

  /// Raw full medicine list
  static List<MedicineModel> get rawAllMedicines => List.unmodifiable(_medicines);

  /// Clear in-memory cache on sign-out
  static void clearMemory() {
    _medicines.clear();
    medicinesNotifier.value = List.unmodifiable(_medicines);
  }

  static void _updateNotifier() {
    medicinesNotifier.value = currentMedicines;
  }

  static int get totalDoses => currentMedicines.length;
  static int get takenDoses => currentMedicines.where((m) => m.isTaken).length;
  static double get adherenceRate =>
      totalDoses == 0 ? 0.0 : (takenDoses / totalDoses).clamp(0.0, 1.0);

  static String get _todayDate => DateFormat('yyyy-MM-dd').format(DateTime.now());

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;
    final isGuest = AuthService.isGuest;

    _medicines.clear();
    if (!isSeeded) {
      if (isGuest && AppConfig.kSeedDemoData) {
        _medicines.addAll(MockDataStore.getInitialMedicines());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyMedicines);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                _medicines.add(MedicineModel.fromJson(item));
              }
            }
          }
        } catch (_) {
          if (isGuest && AppConfig.kSeedDemoData) {
            _medicines.addAll(MockDataStore.getInitialMedicines());
          }
        }
      } else if (isGuest && AppConfig.kSeedDemoData) {
        _medicines.addAll(MockDataStore.getInitialMedicines());
        await _persist();
      }
    }

    _updateNotifier();
    await rolloverIfNewDay();
    await NotificationService.rescheduleAll();
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_medicines.map((m) => m.toJson()).toList());
      await prefs.setString(_keyMedicines, jsonStr);
    } catch (_) {}
  }


  /// Daily rollover logic:
  /// If a medicine has isTaken == true and takenOn != today, reset isTaken to false.
  /// Also records daily adherence history into SharedPreferences JSON.
  static Future<void> rolloverIfNewDay() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayDate;
    final lastRollover = prefs.getString(_keyLastRolloverDate);

    final needsReset = _medicines.any((m) => m.isTaken && m.takenOn != null && m.takenOn != today);

    if (lastRollover != today || needsReset) {
      if (lastRollover != null && lastRollover != today) {
        final taken = _medicines.where((m) => m.isTaken).length;
        final total = _medicines.length;
        await _recordAdherence(lastRollover, taken, total);
      }

      bool changed = false;
      for (int i = 0; i < _medicines.length; i++) {
        final m = _medicines[i];
        if (m.isTaken && m.takenOn != today) {
          _medicines[i] = m.copyWith(isTaken: false);
          changed = true;
        }
      }

      await prefs.setString(_keyLastRolloverDate, today);
      if (changed) {
        medicinesNotifier.value = List.unmodifiable(_medicines);
      }
    }
  }

  static Future<void> _recordAdherence(String date, int taken, int total) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyStr = prefs.getString(_keyAdherenceHistory);
      Map<String, dynamic> history = {};
      if (historyStr != null && historyStr.isNotEmpty) {
        try {
          history = jsonDecode(historyStr) as Map<String, dynamic>;
        } catch (_) {}
      }
      history[date] = {'taken': taken, 'total': total};
      await prefs.setString(_keyAdherenceHistory, jsonEncode(history));
    } catch (_) {}
  }

  /// Retrieve adherence history for the past N days
  static Future<Map<String, Map<String, int>>> adherenceHistory(int days) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyStr = prefs.getString(_keyAdherenceHistory);
      if (historyStr == null || historyStr.isEmpty) return {};
      final decoded = jsonDecode(historyStr) as Map<String, dynamic>;
      final result = <String, Map<String, int>>{};
      decoded.forEach((key, val) {
        if (val is Map) {
          result[key] = {
            'taken': (val['taken'] as num?)?.toInt() ?? 0,
            'total': (val['total'] as num?)?.toInt() ?? 0,
          };
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<List<MedicineModel>> fetchMedicines() async {
    final response = await ApiClient.request(ApiEndpoints.medicines);
    if (response != null && response is List) {
      _medicines.clear();
      for (final item in response) {
        if (item is Map<String, dynamic>) {
          _medicines.add(MedicineModel.fromJson(item));
        }
      }
      medicinesNotifier.value = List.unmodifiable(_medicines);
      await NotificationService.rescheduleAll();
    }
    return currentMedicines;
  }

  static List<MedicineModel> get lowStockMedicines =>
      _medicines.where((m) => m.isLowStock).toList();

  /// Toggle medicine taken status with haptic feedback, stock decrement/restore, and date tagging
  static Future<void> toggleMedicine(String id) async {
    DeviceUtils.hapticLight();
    await rolloverIfNewDay();
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index != -1) {
      final med = _medicines[index];
      final newIsTaken = !med.isTaken;
      final newRemaining = newIsTaken
          ? (med.remainingStock > 0 ? med.remainingStock - 1 : 0)
          : (med.remainingStock < med.totalStock ? med.remainingStock + 1 : med.remainingStock);
      final newTakenOn = newIsTaken ? _todayDate : null;

      _medicines[index] = med.copyWith(
        isTaken: newIsTaken,
        remainingStock: newRemaining,
        takenOn: newTakenOn,
      );
      _updateNotifier();
      await _persist();

      // Log household activity
      ActivityService.logActivity(
        title: newIsTaken ? 'Dose Taken' : 'Dose Reset',
        description: '${med.name} (${med.dosage}) marked as ${newIsTaken ? "TAKEN" : "PENDING"} for ${med.forWhom}. Stock: $newRemaining',
        actorName: AuthService.currentUser.name,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );

      // Background backend sync
      await ApiClient.request(
        ApiEndpoints.toggleMedicine(id),
        method: 'POST',
        body: {'isTaken': newIsTaken},
      );
    }
  }

  /// Mark medicine as refilled manually
  static Future<void> reorderMedicine(String id, {int refillQuantity = 30}) async {
    DeviceUtils.hapticSuccess();
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index != -1) {
      final med = _medicines[index];
      final newRemaining = med.remainingStock + refillQuantity;
      _medicines[index] = med.copyWith(
        remainingStock: newRemaining,
        totalStock: newRemaining > med.totalStock ? newRemaining : med.totalStock,
      );
      _updateNotifier();
      await _persist();

      ActivityService.logActivity(
        title: 'Stock Updated Manually',
        description: 'Stock updated manually: +$refillQuantity tablets for ${med.name}. New balance: $newRemaining pills.',
        actorName: AuthService.currentUser.name,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );
    }
  }

  /// Add new medication and schedule reminder
  static Future<bool> addMedicine(MedicineModel newMed) async {
    _medicines.add(newMed);
    _updateNotifier();
    await _persist();
    await NotificationService.scheduleMedicine(newMed);

    ActivityService.logActivity(
      title: 'New Medication Added',
      description: '${newMed.name} (${newMed.dosage}) added to ${newMed.slot} schedule for ${newMed.forWhom}',
      actorName: AuthService.currentUser.name,
      targetMember: newMed.forWhom,
      type: 'MEDICINE',
    );

    // Sync with backend; queue if offline
    final res = await ApiClient.requestDetailed(
      ApiEndpoints.addMedicine,
      method: 'POST',
      body: newMed.toJson(),
    );
    if (res.isNetworkError || res.statusCode == 0) {
      await SyncQueueService.enqueue(
        endpoint: ApiEndpoints.addMedicine,
        method: 'POST',
        body: newMed.toJson(),
      );
    }
    return true;
  }

  /// Remove medication and cancel its notification
  static Future<void> removeMedicine(String id) async {
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index != -1) {
      final med = _medicines.removeAt(index);
      _updateNotifier();
      await _persist();
      await NotificationService.cancelMedicine(id);

      ActivityService.logActivity(
        title: 'Medication Removed',
        description: '${med.name} removed from schedule for ${med.forWhom}',
        actorName: AuthService.currentUser.name,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );
    }
  }


  /// Get medicines for a specific member
  static List<MedicineModel> getMedicinesForMember(String memberName) {
    if (memberName == 'All' || memberName == 'All Family' || memberName.isEmpty) {
      return currentMedicines;
    }
    return _medicines.where((m) => m.forWhom.toLowerCase().contains(memberName.toLowerCase())).toList();
  }

  /// Get medicines by slot ('Morning', 'Afternoon', 'Evening', 'Night')
  static List<MedicineModel> getMedicinesBySlot(String slot, {String? memberFilter}) {
    final list = (memberFilter == null || memberFilter == 'All' || memberFilter == 'All Family')
        ? _medicines
        : getMedicinesForMember(memberFilter);
    return list.where((m) => m.slot.toLowerCase() == slot.toLowerCase()).toList();
  }

  /// Default scheduled time string for each dosing slot
  static String defaultTimeForSlot(String slot) {
    switch (slot.trim().toLowerCase()) {
      case 'morning':
        return '8:00 AM';
      case 'afternoon':
        return '1:00 PM';
      case 'evening':
        return '6:00 PM';
      case 'night':
        return '9:00 PM';
      default:
        return '8:00 AM';
    }
  }

  /// Default TimeOfDay for each dosing slot
  static TimeOfDay defaultTimeOfDayForSlot(String slot) {
    switch (slot.trim().toLowerCase()) {
      case 'morning':
        return const TimeOfDay(hour: 8, minute: 0);
      case 'afternoon':
        return const TimeOfDay(hour: 13, minute: 0);
      case 'evening':
        return const TimeOfDay(hour: 18, minute: 0);
      case 'night':
        return const TimeOfDay(hour: 21, minute: 0);
      default:
        return const TimeOfDay(hour: 8, minute: 0);
    }
  }
}
