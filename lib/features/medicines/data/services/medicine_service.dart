import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart' show TimeOfDay, ValueNotifier, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/medicines/data/models/medicine_model.dart';
import 'package:familycare/features/notifications/data/services/notification_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class MedicineService {
  static String get _keyMedicines {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_medicines_$uid' : 'fc_medicines_v1';
  }

  static String get _keyAdherenceHistory {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_adherence_history_$uid' : 'fc_adherence_history_v1';
  }

  static String get _keyLastRolloverDate {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_med_last_rollover_$uid' : 'fc_med_last_rollover_date';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_meds_seeded_$uid' : 'fc_meds_seeded_v1';
  }

  static final List<MedicineModel> _medicines = [];
  static final ValueNotifier<List<MedicineModel>> medicinesNotifier =
      ValueNotifier<List<MedicineModel>>([]);

  static List<MedicineModel> get currentMedicines => List.unmodifiable(_medicines);
  static int get totalDoses => _medicines.length;
  static int get takenDoses => _medicines.where((m) => m.isTaken).length;
  static double get adherenceRate => totalDoses == 0 ? 0.0 : takenDoses / totalDoses;

  static String get _todayDate => DateTime.now().toIso8601String().substring(0, 10);

  static const List<String> slots = ['Morning', 'Afternoon', 'Evening', 'Night'];

  static String normalizeSlot(String? raw, {String? time}) =>
      MedicineModel.normalizeSlot(raw, time: time);

  static String slotForHour(int hour) => MedicineModel.slotForHour(hour);

  static String? parseTimeFromLabel(String label) {
    final parenMatch = RegExp(r'\((\d{1,2}:\d{2}\s*[AaPp][Mm])\)').firstMatch(label);
    if (parenMatch != null) {
      return parenMatch.group(1)!.trim().replaceFirst(RegExp(r'^0(?=\d:)'), '');
    }
    final directMatch = RegExp(r'\b(\d{1,2}:\d{2}\s*[AaPp][Mm])\b').firstMatch(label);
    if (directMatch != null) {
      return directMatch.group(1)!.trim().replaceFirst(RegExp(r'^0(?=\d:)'), '');
    }
    return null;
  }

  static String defaultTimeForSlot(String slot) {
    switch (normalizeSlot(slot)) {
      case 'Afternoon':
        return '1:00 PM';
      case 'Evening':
        return '6:00 PM';
      case 'Night':
        return '9:00 PM';
      case 'Morning':
      default:
        return '8:00 AM';
    }
  }

  static TimeOfDay defaultTimeOfDayForSlot(String slot) {
    switch (normalizeSlot(slot)) {
      case 'Afternoon':
        return const TimeOfDay(hour: 13, minute: 0);
      case 'Evening':
        return const TimeOfDay(hour: 18, minute: 0);
      case 'Night':
        return const TimeOfDay(hour: 21, minute: 0);
      case 'Morning':
      default:
        return const TimeOfDay(hour: 8, minute: 0);
    }
  }

  static String _formatTimeForBackend(String rawTime, String slot) {
    final parsed = parseTimeFromLabel(rawTime) ?? defaultTimeForSlot(slot);
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*([AaPp][Mm])$').firstMatch(parsed);
    if (match != null) {
      final hh = match.group(1)!.padLeft(2, '0');
      final mm = match.group(2)!;
      final ampm = match.group(3)!.toUpperCase();
      return '$hh:$mm $ampm';
    }
    return '08:00 AM';
  }

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyMedicines);

      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        _medicines
          ..clear()
          ..addAll(decoded.map((e) {
            final med = MedicineModel.fromJson(Map<String, dynamic>.from(e as Map));
            final parsedTime = parseTimeFromLabel(med.slot);
            final effectiveTime = (parsedTime != null && parsedTime.isNotEmpty) ? parsedTime : med.time;
            return med.copyWith(
              time: effectiveTime,
              slot: normalizeSlot(med.slot, time: effectiveTime),
            );
          }));
      } else {
        _medicines.clear();
        await prefs.setBool(_keySeeded, true);
      }

      await rolloverIfNewDay();
      medicinesNotifier.value = List.from(_medicines);
      unawaited(NotificationService.rescheduleAll());

      if (ApiClient.hasActiveEndpoint && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchMedicines());
      }
    } catch (e) {
      debugPrint('MedicineService init error: $e');
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyMedicines,
        jsonEncode(_medicines.map((m) => m.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('MedicineService persist error: $e');
    }
  }

  static void resetMemory() {
    _medicines.clear();
    medicinesNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) {
      await prefs.remove(_keyMedicines);
      await prefs.remove(_keyAdherenceHistory);
      await prefs.remove(_keyLastRolloverDate);
      await prefs.remove(_keySeeded);
    }
    resetMemory();
  }

  static Future<void> rolloverIfNewDay() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayDate;
    final lastRollover = prefs.getString(_keyLastRolloverDate);
    bool changed = false;

    if (lastRollover != today) {
      for (int i = 0; i < _medicines.length; i++) {
        if (_medicines[i].isTaken && _medicines[i].takenOn != today) {
          _medicines[i] = _medicines[i].copyWith(isTaken: false);
          changed = true;
        }
      }
      await prefs.setString(_keyLastRolloverDate, today);
      if (changed) await _persist();
    }
    await _recordAdherence(today);
  }

  static Future<void> _recordAdherence(String date) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyAdherenceHistory);
      final Map<String, dynamic> history =
          jsonStr != null ? Map<String, dynamic>.from(jsonDecode(jsonStr) as Map) : {};
      history[date] = {'taken': takenDoses, 'total': totalDoses};
      if (history.length > 30) {
        final keys = history.keys.toList()..sort();
        while (history.length > 30) {
          history.remove(keys.first);
          keys.removeAt(0);
        }
      }
      await prefs.setString(_keyAdherenceHistory, jsonEncode(history));
    } catch (e) {
      debugPrint('MedicineService recordAdherence error: $e');
    }
  }

  static Future<Map<String, Map<String, int>>> adherenceHistory({int days = 7}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyAdherenceHistory);
      if (jsonStr == null) return {};
      final raw = jsonDecode(jsonStr) as Map<String, dynamic>;
      final result = <String, Map<String, int>>{};
      final keys = raw.keys.toList()..sort();
      final recentKeys = keys.length > days ? keys.sublist(keys.length - days) : keys;
      for (final k in recentKeys) {
        final v = raw[k] as Map;
        result[k] = {
          'taken': (v['taken'] as num?)?.toInt() ?? 0,
          'total': (v['total'] as num?)?.toInt() ?? 0,
        };
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  static MedicineModel _fromApiDto(Map<String, dynamic> dto, {MedicineModel? existing}) {
    final timeStr = dto['timeOfDay']?.toString() ?? '08:00 AM';
    final parsed = parseTimeFromLabel(timeStr);
    final slot = normalizeSlot(timeStr, time: parsed);
    final memberName = dto['memberName']?.toString() ?? existing?.forWhom ?? 'Self / Family';
    final stock = (dto['stockCount'] as num?)?.toInt() ?? 0;
    final takenToday = dto['takenToday'] == true;
    final matchedMember = FamilyService.getMemberByName(memberName);

    return MedicineModel(
      id: dto['id']?.toString() ?? '',
      name: dto['name']?.toString() ?? '',
      dosage: dto['dosage']?.toString() ?? '',
      time: parsed ?? timeStr,
      slot: slot,
      forWhom: memberName,
      memberId: dto['familyMemberId']?.toString() ?? matchedMember?.id,
      isTaken: takenToday,
      takenOn: takenToday ? _todayDate : null,
      remainingStock: stock,
      totalStock: existing != null && existing.totalStock >= stock
          ? existing.totalStock
          : (stock > 30 ? stock : 30),
      instructions: existing?.instructions ?? 'Take as directed',
      colorValue: existing?.colorValue ?? (matchedMember?.color.toARGB32() ?? 0xFF2563EB),
      pharmacyPhone: existing?.pharmacyPhone ?? '',
    );
  }

  static Map<String, dynamic> _toApiPayload(MedicineModel m) {
    final matchedMember = (m.memberId != null && IdUtils.isServerId(m.memberId))
        ? m.memberId
        : FamilyService.getMemberByName(m.forWhom)?.id;
    return {
      if (matchedMember != null && IdUtils.isServerId(matchedMember)) 'familyMemberId': matchedMember,
      'name': m.name.trim(),
      'dosage': m.dosage.trim(),
      'timeOfDay': _formatTimeForBackend(m.time, m.slot),
      'stockCount': m.remainingStock,
      'lowStockThreshold': 5,
    };
  }

  static Future<List<MedicineModel>> fetchMedicines() async {
    try {
      final userId = AuthService.currentUser.id;
      if (ApiClient.hasActiveEndpoint && userId.isNotEmpty) {
        final token = await AuthService.getSessionToken();
        if (token != null && token.isNotEmpty) {
          final res = await ApiClient.requestDetailed(ApiEndpoints.medicines, token: token);
          if (res.isSuccess && res.data is Map && res.data['items'] is List) {
            final existingById = {for (final m in _medicines) m.id: m};
            final serverItems = <MedicineModel>[];
            for (final raw in (res.data['items'] as List)) {
              final map = Map<String, dynamic>.from(raw as Map);
              if (map['active'] == false) continue;
              final id = map['id']?.toString() ?? '';
              serverItems.add(_fromApiDto(map, existing: existingById[id]));
            }

            final serverIds = serverItems.map((m) => m.id).toSet();
            final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.medicines);
            for (final local in _medicines) {
              if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
                serverItems.add(local);
              }
            }

            _medicines
              ..clear()
              ..addAll(serverItems);
            await _persist();
            medicinesNotifier.value = List.from(_medicines);
            await _recordAdherence(_todayDate);
            unawaited(NotificationService.rescheduleAll());
          }
        }
      }
    } catch (e) {
      debugPrint('MedicineService: fetchMedicines error (keeping local cache): $e');
    }
    return List.from(_medicines);
  }

  static List<MedicineModel> get lowStockMedicines =>
      _medicines.where((m) => m.remainingStock <= 5).toList();

  static Future<void> toggleMedicine(String id) async {
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index == -1) return;

    final med = _medicines[index];
    final newIsTaken = !med.isTaken;
    var updatedStock = med.remainingStock;
    if (newIsTaken && updatedStock > 0) {
      updatedStock -= 1;
    } else if (!newIsTaken) {
      updatedStock += 1;
    }

    _medicines[index] = med.copyWith(
      isTaken: newIsTaken,
      takenOn: newIsTaken ? _todayDate : null,
      remainingStock: updatedStock,
    );
    medicinesNotifier.value = List.from(_medicines);
    await _persist();
    await _recordAdherence(_todayDate);

    if (ApiClient.hasActiveEndpoint && IdUtils.isServerId(id)) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.medicineTake(id),
          method: 'POST',
          body: {'taken': newIsTaken},
          token: token,
        );
        if (res.isSuccess && res.data is Map) {
          final serverStock = (res.data['stockCount'] as num?)?.toInt();
          final serverTaken = res.data['takenToday'] == true;
          final currentIdx = _medicines.indexWhere((m) => m.id == id);
          if (currentIdx != -1) {
            _medicines[currentIdx] = _medicines[currentIdx].copyWith(
              isTaken: serverTaken,
              takenOn: serverTaken ? _todayDate : null,
              remainingStock: serverStock ?? _medicines[currentIdx].remainingStock,
            );
            medicinesNotifier.value = List.from(_medicines);
            await _persist();
          }
          SyncQueueService.lastOperationQueuedOffline = false;
          return;
        }
        if (!res.isNetworkError) return;
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.medicines,
      action: 'upsert',
      recordId: id,
      payload: {'_action': 'take', 'taken': newIsTaken},
    );
  }

  static Future<void> reorderMedicine(String id, {int refillQuantity = 30}) async {
    final index = _medicines.indexWhere((m) => m.id == id);
    if (index == -1) return;

    final med = _medicines[index];
    final newRemaining = med.remainingStock + refillQuantity;
    final newTotal = newRemaining > med.totalStock ? newRemaining : med.totalStock;
    _medicines[index] = med.copyWith(
      remainingStock: newRemaining,
      totalStock: newTotal,
    );
    medicinesNotifier.value = List.from(_medicines);
    await _persist();

    if (ApiClient.hasActiveEndpoint && IdUtils.isServerId(id)) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.medicineRestock(id),
          method: 'POST',
          body: {'amount': refillQuantity},
          token: token,
        );
        if (res.isSuccess && res.data is Map) {
          final idx = _medicines.indexWhere((m) => m.id == id);
          if (idx != -1) {
            _medicines[idx] = _fromApiDto(
              Map<String, dynamic>.from(res.data as Map),
              existing: _medicines[idx],
            );
            medicinesNotifier.value = List.from(_medicines);
            await _persist();
          }
          SyncQueueService.lastOperationQueuedOffline = false;
          return;
        }
        if (!res.isNetworkError) return;
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.medicines,
      action: 'upsert',
      recordId: id,
      payload: {'_action': 'restock', 'amount': refillQuantity},
    );
  }

  static Future<bool> addMedicine(MedicineModel newMed) async {
    final cleanName = newMed.name.trim();
    if (cleanName.isEmpty) return false;

    final normalizedId = IdUtils.ensureId(newMed.id);
    final normalizedSlot = normalizeSlot(newMed.slot, time: newMed.time);
    final resolvedTotal = newMed.totalStock > 0
        ? newMed.totalStock
        : (newMed.remainingStock > 0 ? newMed.remainingStock : 30);
    final resolvedRemaining =
        (newMed.totalStock <= 0 && newMed.remainingStock <= 0)
            ? 30
            : newMed.remainingStock;
    var medWithId = newMed.copyWith(
      id: normalizedId,
      slot: normalizedSlot,
      remainingStock: resolvedRemaining,
      totalStock: resolvedTotal,
    );
    final payload = _toApiPayload(medWithId);

    _medicines.add(medWithId);
    medicinesNotifier.value = List.from(_medicines);
    await _persist();
    await _recordAdherence(_todayDate);
    unawaited(NotificationService.scheduleMedicine(medWithId));

    if (ApiClient.hasActiveEndpoint) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.medicines,
          method: 'POST',
          body: payload,
          token: token,
        );
        if (res.isSuccess && res.data is Map) {
          final serverMed = _fromApiDto(
            Map<String, dynamic>.from(res.data as Map),
            existing: medWithId,
          );
          final idx = _medicines.indexWhere((m) => m.id == normalizedId);
          if (idx != -1) _medicines[idx] = serverMed;
          medicinesNotifier.value = List.from(_medicines);
          await _persist();
          SyncQueueService.lastOperationQueuedOffline = false;
          return true;
        }
        if (!res.isNetworkError) {
          _medicines.removeWhere((m) => m.id == normalizedId);
          medicinesNotifier.value = List.from(_medicines);
          await _persist();
          return false;
        }
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.medicines,
      action: 'upsert',
      recordId: normalizedId,
      payload: payload,
    );
    return true;
  }

  static Future<void> removeMedicine(String id) async {
    _medicines.removeWhere((m) => m.id == id);
    medicinesNotifier.value = List.from(_medicines);
    await _persist();
    await _recordAdherence(_todayDate);
    unawaited(NotificationService.cancelMedicine(id));

    if (ApiClient.hasActiveEndpoint && IdUtils.isServerId(id)) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.medicineById(id),
          method: 'DELETE',
          token: token,
        );
        if (res.isNetworkError) {
          await SyncQueueService.enqueue(
            table: SyncTables.medicines,
            action: 'delete',
            recordId: id,
            payload: {'id': id},
          );
        } else {
          SyncQueueService.lastOperationQueuedOffline = false;
        }
      } else {
        await SyncQueueService.enqueue(
          table: SyncTables.medicines,
          action: 'delete',
          recordId: id,
          payload: {'id': id},
        );
      }
    } else if (IdUtils.isServerId(id)) {
      await SyncQueueService.enqueue(
        table: SyncTables.medicines,
        action: 'delete',
        recordId: id,
        payload: {'id': id},
      );
    }
  }

  static List<MedicineModel> getMedicinesForMember(
    String memberName, {
    String? memberId,
  }) {
    if (memberName == 'All' || memberName == 'All Family') return _medicines;
    final clean = memberName.trim().toLowerCase();
    return _medicines.where((m) {
      if (memberId != null && memberId.isNotEmpty && m.memberId == memberId) {
        return true;
      }
      return m.forWhom.trim().toLowerCase() == clean;
    }).toList();
  }

  static List<MedicineModel> getMedicinesBySlot(
    String slot, {
    String? memberFilter,
    String? memberId,
  }) {
    final targetSlot = normalizeSlot(slot);
    return _medicines.where((m) {
      final slotMatch = m.slot == targetSlot;
      if (!slotMatch) return false;
      if (memberFilter == null || memberFilter == 'All' || memberFilter == 'All Family') {
        return true;
      }
      if (memberId != null && memberId.isNotEmpty && m.memberId == memberId) {
        return true;
      }
      return m.forWhom.trim().toLowerCase() == memberFilter.trim().toLowerCase();
    }).toList();
  }

  static List<MedicineModel> getLowStockForMember(
    String? memberFilter, {
    String? memberId,
  }) {
    return _medicines.where((m) {
      final isLow = m.remainingStock <= 5;
      if (!isLow) return false;
      if (memberFilter == null || memberFilter == 'All' || memberFilter == 'All Family') {
        return true;
      }
      if (memberId != null && memberId.isNotEmpty && m.memberId == memberId) {
        return true;
      }
      return m.forWhom.trim().toLowerCase() == memberFilter.trim().toLowerCase();
    }).toList();
  }
}
