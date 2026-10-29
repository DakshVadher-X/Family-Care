import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/activity_service.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/services/sync_queue_service.dart';

class MedicineService {
  static String get _keyMedicines {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_medicines_v1_$uid' : 'fc_medicines_v1';
  }

  static String get _keyAdherenceHistory {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_adherence_history_$uid'
        : 'fc_adherence_history';
  }

  static String get _keyLastRolloverDate {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty
        ? 'fc_last_rollover_date_$uid'
        : 'fc_last_rollover_date';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_meds_seeded_v1_$uid' : 'fc_meds_seeded_v1';
  }

  static final List<MedicineModel> _medicines = [];
  static final ValueNotifier<List<MedicineModel>> medicinesNotifier =
      ValueNotifier<List<MedicineModel>>(List.unmodifiable(_medicines));

  static List<MedicineModel> get currentMedicines =>
      List.unmodifiable(_medicines);

  static int get totalDoses => _medicines.length;
  static int get takenDoses => _medicines.where((m) => m.isTaken).length;
  static double get adherenceRate =>
      totalDoses == 0 ? 0.0 : (takenDoses / totalDoses).clamp(0.0, 1.0);

  static String get _todayDate =>
      DateFormat('yyyy-MM-dd').format(DateTime.now());

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      _medicines.clear();
      if (AppConfig.kSeedDemoData) {
        _medicines.addAll(MockDataStore.getInitialMedicines());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyMedicines);
      _medicines.clear();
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
        } catch (e) {
          debugPrint('MedicineService: parse error in stored medicines: $e');
          if (AppConfig.kSeedDemoData) {
            _medicines.addAll(MockDataStore.getInitialMedicines());
          }
        }
      } else if (AppConfig.kSeedDemoData) {
        _medicines.addAll(MockDataStore.getInitialMedicines());
        await _persist();
      }
    }

    medicinesNotifier.value = List.unmodifiable(_medicines);
    await rolloverIfNewDay();
    await NotificationService.rescheduleAll();

    // Pull from Supabase if online
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchMedicines();
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_medicines.map((m) => m.toJson()).toList());
      await prefs.setString(_keyMedicines, jsonStr);
    } catch (e) {
      debugPrint('MedicineService: persist error: $e');
    }
  }

  /// Wipe all local medicine data
  static Future<void> clearData() async {
    _medicines.clear();
    medicinesNotifier.value = List.unmodifiable(_medicines);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyMedicines);
      await prefs.remove(_keyAdherenceHistory);
      await prefs.remove(_keyLastRolloverDate);
      await prefs.remove(_keySeeded);
    } catch (e) {
      debugPrint('MedicineService: clearData error: $e');
    }
  }

  /// Daily rollover logic
  static Future<void> rolloverIfNewDay() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = _todayDate;
      final lastRollover = prefs.getString(_keyLastRolloverDate);

      final needsReset = _medicines.any(
        (m) => m.isTaken && m.takenOn != null && m.takenOn != today,
      );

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
    } catch (e) {
      debugPrint('MedicineService: rollover error: $e');
    }
  }

  static Future<void> _recordAdherence(
    String date,
    int taken,
    int total,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyStr = prefs.getString(_keyAdherenceHistory);
      Map<String, dynamic> history = {};
      if (historyStr != null && historyStr.isNotEmpty) {
        try {
          history = jsonDecode(historyStr) as Map<String, dynamic>;
        } catch (e) {
          debugPrint('MedicineService: parse error in adherence history: $e');
        }
      }
      history[date] = {'taken': taken, 'total': total};
      await prefs.setString(_keyAdherenceHistory, jsonEncode(history));
    } catch (e) {
      debugPrint('MedicineService: recordAdherence error: $e');
    }
  }

  /// Retrieve adherence history for the past N days
  static Future<Map<String, Map<String, int>>> adherenceHistory(
    int days,
  ) async {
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
    } catch (e) {
      debugPrint('MedicineService: adherenceHistory error: $e');
      return {};
    }
  }

  static Future<List<MedicineModel>> fetchMedicines() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.medicines)
            .select();

        if (rows.isNotEmpty) {
          _medicines.clear();
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              _medicines.add(SupabaseTables.medicineFromRow(row));
            }
          }
          medicinesNotifier.value = List.unmodifiable(_medicines);
          await _persist();
          await NotificationService.rescheduleAll();
          return currentMedicines;
        }
      } catch (e) {
        debugPrint('MedicineService: fetchMedicines error from Supabase: $e');
      }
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
          : (med.remainingStock < med.totalStock
                ? med.remainingStock + 1
                : med.remainingStock);
      final newTakenOn = newIsTaken ? _todayDate : null;

      _medicines[index] = med.copyWith(
        isTaken: newIsTaken,
        remainingStock: newRemaining,
        takenOn: newTakenOn,
      );
      medicinesNotifier.value = List.unmodifiable(_medicines);
      await _persist();

      // Log household activity
      final actor = AuthService.currentUser.name.isNotEmpty
          ? AuthService.currentUser.name
          : 'Household Caregiver';
      ActivityService.logActivity(
        title: newIsTaken ? 'Dose Taken' : 'Dose Reset',
        description:
            '${med.name} (${med.dosage}) marked as ${newIsTaken ? "TAKEN" : "PENDING"} for ${med.forWhom}. Stock: $newRemaining',
        actorName: actor,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );

      // Background Supabase update
      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.medicines)
            .update({
              'is_taken': newIsTaken,
              'remaining_stock': newRemaining,
              'taken_on': newTakenOn,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', med.id)
            .catchError((e) {
              debugPrint(
                'MedicineService: toggleMedicine remote update error: $e',
              );
            });
      }
    }
  }

  /// Mark medicine as refilled manually
  static Future<void> reorderMedicine(
    String id, {
    int refillQuantity = 30,
  }) async {
    DeviceUtils.hapticSuccess();
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index != -1) {
      final med = _medicines[index];
      final newRemaining = med.remainingStock + refillQuantity;
      final newTotal = newRemaining > med.totalStock
          ? newRemaining
          : med.totalStock;
      _medicines[index] = med.copyWith(
        remainingStock: newRemaining,
        totalStock: newTotal,
      );
      medicinesNotifier.value = List.unmodifiable(_medicines);
      await _persist();

      final actor = AuthService.currentUser.name.isNotEmpty
          ? AuthService.currentUser.name
          : 'Household Caregiver';
      ActivityService.logActivity(
        title: 'Stock Updated Manually',
        description:
            'Stock updated manually: +$refillQuantity tablets for ${med.name}. New balance: $newRemaining pills.',
        actorName: actor,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.medicines)
            .update({
              'remaining_stock': newRemaining,
              'total_stock': newTotal,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', med.id)
            .catchError((e) {
              debugPrint('MedicineService: reorderMedicine remote error: $e');
            });
      }
    }
  }

  /// Add new medication and schedule reminder
  static Future<bool> addMedicine(MedicineModel newMed) async {
    try {
      final medWithId = newMed.id.isEmpty
          ? newMed.copyWith(id: IdUtils.newUuid())
          : newMed;

      _medicines.add(medWithId);
      medicinesNotifier.value = List.unmodifiable(_medicines);
      await _persist();
      await NotificationService.scheduleMedicine(medWithId);

      final actor = AuthService.currentUser.name.isNotEmpty
          ? AuthService.currentUser.name
          : 'Caregiver Admin';
      ActivityService.logActivity(
        title: 'New Medication Added',
        description:
            '${medWithId.name} (${medWithId.dosage}) added to ${medWithId.slot} schedule for ${medWithId.forWhom}',
        actorName: actor,
        targetMember: medWithId.forWhom,
        type: 'MEDICINE',
      );

      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final row = SupabaseTables.medicineToRow(medWithId, userId);

        if (SupabaseConfig.isConfigured) {
          try {
            await SupabaseConfig.client
                .from(SupabaseTables.medicines)
                .upsert(row, onConflict: 'id');
            return true;
          } catch (e) {
            debugPrint('MedicineService: addMedicine remote sync failed: $e');
          }
        }

        await SyncQueueService.enqueue(
          table: SupabaseTables.medicines,
          action: 'upsert',
          payload: row,
          recordId: medWithId.id,
        );
      }
      return true;
    } catch (e) {
      debugPrint('MedicineService: addMedicine error: $e');
      return false;
    }
  }

  /// Remove medication and cancel its notification
  static Future<void> removeMedicine(String id) async {
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index != -1) {
      final med = _medicines.removeAt(index);
      medicinesNotifier.value = List.unmodifiable(_medicines);
      await _persist();
      await NotificationService.cancelMedicine(id);

      final actor = AuthService.currentUser.name.isNotEmpty
          ? AuthService.currentUser.name
          : 'Caregiver Admin';
      ActivityService.logActivity(
        title: 'Medication Removed',
        description: '${med.name} removed from schedule for ${med.forWhom}',
        actorName: actor,
        targetMember: med.forWhom,
        type: 'MEDICINE',
      );

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        try {
          await SupabaseConfig.client
              .from(SupabaseTables.medicines)
              .delete()
              .eq('id', id);
        } catch (e) {
          debugPrint(
            'MedicineService: removeMedicine remote delete failed: $e',
          );
          await SyncQueueService.enqueue(
            table: SupabaseTables.medicines,
            action: 'delete',
            payload: {'id': id},
            recordId: id,
          );
        }
      }
    }
  }

  /// Get medicines for a specific member
  static List<MedicineModel> getMedicinesForMember(
    String memberName, {
    String? memberId,
  }) {
    if (memberName == 'All' ||
        memberName == 'All Family' ||
        (memberName.trim().isEmpty && (memberId == null || memberId.isEmpty))) {
      return currentMedicines;
    }
    final targetName = memberName.trim().toLowerCase();
    return _medicines.where((m) {
      if (memberId != null &&
          memberId.isNotEmpty &&
          m.memberId != null &&
          m.memberId!.isNotEmpty) {
        return m.memberId == memberId;
      }
      return m.forWhom.trim().toLowerCase() == targetName;
    }).toList();
  }

  /// Get medicines by slot ('Morning', 'Afternoon', 'Evening', 'Night')
  static List<MedicineModel> getMedicinesBySlot(
    String slot, {
    String? memberFilter,
    String? memberId,
  }) {
    final list = ((memberFilter == null ||
                memberFilter == 'All' ||
                memberFilter == 'All Family') &&
            (memberId == null || memberId.isEmpty))
        ? _medicines
        : getMedicinesForMember(memberFilter ?? '', memberId: memberId);
    return list
        .where((m) => m.slot.toLowerCase() == slot.toLowerCase())
        .toList();
  }

  /// Get low-stock medicines for a specific member or all family members
  static List<MedicineModel> getLowStockForMember(
    String? memberFilter, {
    String? memberId,
  }) {
    final list = ((memberFilter == null ||
                memberFilter == 'All' ||
                memberFilter == 'All Family') &&
            (memberId == null || memberId.isEmpty))
        ? _medicines
        : getMedicinesForMember(memberFilter ?? '', memberId: memberId);
    return list.where((m) => m.isLowStock).toList();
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
