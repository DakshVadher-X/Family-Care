import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/vitals/data/models/vitals_model.dart';
import 'package:familycare/services/shake_detector_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class VitalsService {
  static String get _keyVitals {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_vitals_$uid' : 'fc_vitals_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_vitals_seeded_$uid' : 'fc_vitals_seeded_v1';
  }

  static final List<VitalsModel> _vitals = [];
  static final ValueNotifier<List<VitalsModel>> vitalsNotifier =
      ValueNotifier<List<VitalsModel>>([]);

  static List<VitalsModel> get allVitals => List.unmodifiable(_vitals);

  static String computeStatus({
    required int sys,
    required int dia,
    required int glucose,
    required int hr,
    required int spo2,
  }) {
    if ((sys > 0 && sys >= 160) ||
        (dia > 0 && dia >= 100) ||
        (spo2 > 0 && spo2 < 92) ||
        (glucose > 0 && glucose >= 240) ||
        (hr > 0 && (hr >= 120 || hr < 45))) {
      return 'CRITICAL';
    }
    if ((sys > 0 && sys >= 130) ||
        (dia > 0 && dia >= 85) ||
        (spo2 > 0 && spo2 < 95) ||
        (glucose > 0 && glucose >= 140) ||
        (hr > 0 && hr >= 100)) {
      return 'PRE_RISK';
    }
    return 'NORMAL';
  }

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyVitals);

      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        _vitals
          ..clear()
          ..addAll(decoded.map((e) => VitalsModel.fromJson(Map<String, dynamic>.from(e as Map))));
      } else {
        _vitals.clear();
        await prefs.setBool(_keySeeded, true);
      }

      vitalsNotifier.value = List.from(_vitals);

      if (ApiClient.baseUrl.isNotEmpty && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchVitals());
      }
    } catch (e) {
      debugPrint('VitalsService init error: $e');
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyVitals,
        jsonEncode(_vitals.map((v) => v.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('VitalsService persist error: $e');
    }
  }

  static void resetMemory() {
    _vitals.clear();
    vitalsNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) {
      await prefs.remove(_keyVitals);
      await prefs.remove(_keySeeded);
    }
    resetMemory();
  }

  static List<VitalsModel> _groupServerReadings(List<dynamic> rawItems) {
    final Map<String, _GroupedVitalBuilder> groups = {};
    for (final raw in rawItems) {
      final map = Map<String, dynamic>.from(raw as Map);
      final id = map['id']?.toString() ?? IdUtils.newUuid();
      final memberName = map['memberName']?.toString() ?? 'Self / Family';
      final recAtRaw = map['recordedAt']?.toString() ?? DateTime.now().toIso8601String();
      final recAt = DateTime.tryParse(recAtRaw) ?? DateTime.now();
      final bucket =
          '${memberName.trim().toLowerCase()}|${recAtRaw.length >= 16 ? recAtRaw.substring(0, 16) : recAtRaw}';

      final group = groups.putIfAbsent(
        bucket,
        () => _GroupedVitalBuilder(id: id, memberName: memberName, timestamp: recAt),
      );

      final type = (map['type']?.toString() ?? '').toUpperCase();
      final v1 = (map['value1'] as num?)?.toDouble();
      final v2 = (map['value2'] as num?)?.toDouble();
      final status = map['status']?.toString();
      if (status == 'CRITICAL') {
        group.status = 'CRITICAL';
      } else if (status == 'ELEVATED' || status == 'PRE_RISK') {
        if (group.status != 'CRITICAL') group.status = 'PRE_RISK';
      }

      switch (type) {
        case 'BP':
          if (v1 != null) group.sys = v1.round();
          if (v2 != null) group.dia = v2.round();
          break;
        case 'GLUCOSE':
          if (v1 != null) group.glucose = v1.round();
          break;
        case 'HEART_RATE':
          if (v1 != null) group.hr = v1.round();
          break;
        case 'SPO2':
          if (v1 != null) group.spo2 = v1.round();
          break;
        case 'WEIGHT':
          if (v1 != null) group.weight = v1;
          break;
      }
    }

    final result = groups.values.map((g) => g.build()).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return result;
  }

  static Future<List<VitalsModel>> fetchVitals() async {
    try {
      final userId = AuthService.currentUser.id;
      final token = await AuthService.getSessionToken();
      if (ApiClient.baseUrl.isNotEmpty && userId.isNotEmpty && token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(ApiEndpoints.vitals, token: token);
        if (res.isSuccess && res.data is Map && res.data['items'] is List) {
          final serverItems = _groupServerReadings(res.data['items'] as List);
          final serverIds = serverItems.map((v) => v.id).toSet();
          final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.vitals);
          for (final local in _vitals) {
            if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
              serverItems.add(local);
            }
          }
          serverItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          _vitals
            ..clear()
            ..addAll(serverItems);
          await _persist();
          vitalsNotifier.value = List.from(_vitals);
        }
      }
    } catch (e) {
      debugPrint('VitalsService: fetchVitals error (keeping local cache): $e');
    }
    return List.from(_vitals);
  }

  static List<VitalsModel> getByMember(String? memberName) {
    if (memberName == null || memberName == 'All' || memberName == 'All Family') {
      return List.from(_vitals);
    }
    final clean = memberName.trim().toLowerCase();
    return _vitals.where((v) => v.memberName.trim().toLowerCase() == clean).toList();
  }

  static VitalsModel? getLatestForMember(String? memberName) {
    final list = getByMember(memberName);
    if (list.isEmpty) return null;
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list.first;
  }

  static Future<void> logVital({
    required String memberName,
    required int bloodPressureSys,
    required int bloodPressureDia,
    required int bloodGlucose,
    String glucoseContext = 'Fasting',
    required int heartRate,
    required int spo2,
    required double weight,
    String notes = '',
    String source = 'manual',
  }) async {
    final now = DateTime.now();
    final localId = IdUtils.newUuid();
    final status = computeStatus(
      sys: bloodPressureSys,
      dia: bloodPressureDia,
      glucose: bloodGlucose,
      hr: heartRate,
      spo2: spo2,
    );
    final entry = VitalsModel(
      id: localId,
      memberName: memberName,
      timestamp: now,
      bloodPressureSys: bloodPressureSys,
      bloodPressureDia: bloodPressureDia,
      bloodGlucose: bloodGlucose,
      glucoseContext: glucoseContext,
      heartRate: heartRate,
      spo2: spo2,
      weight: weight,
      status: status,
      notes: notes,
      source: source,
    );

    _vitals.insert(0, entry);
    vitalsNotifier.value = List.from(_vitals);
    await _persist();

    final member = FamilyService.getMemberByName(memberName);
    final readings = <Map<String, dynamic>>[
      if (bloodPressureSys > 0 && bloodPressureDia > 0)
        {'type': 'BP', 'value1': bloodPressureSys.toDouble(), 'value2': bloodPressureDia.toDouble()},
      if (bloodGlucose > 0) {'type': 'GLUCOSE', 'value1': bloodGlucose.toDouble()},
      if (heartRate > 0) {'type': 'HEART_RATE', 'value1': heartRate.toDouble()},
      if (spo2 > 0) {'type': 'SPO2', 'value1': spo2.toDouble()},
      if (weight > 0) {'type': 'WEIGHT', 'value1': weight},
    ];
    if (readings.isEmpty) return;

    final batchPayload = {
      if (member != null && IdUtils.isServerId(member.id)) 'familyMemberId': member.id,
      'recordedAt': now.toIso8601String(),
      'readings': readings,
    };

    final token = await AuthService.getSessionToken();
    if (ApiClient.baseUrl.isNotEmpty && token != null && token.isNotEmpty) {
      final res = await ApiClient.requestDetailed(
        ApiEndpoints.vitalsBatch,
        method: 'POST',
        body: batchPayload,
        token: token,
      );
      if (res.isSuccess && res.data is Map && res.data['items'] is List && (res.data['items'] as List).isNotEmpty) {
        final firstId = (res.data['items'] as List).first['id']?.toString() ?? localId;
        final idx = _vitals.indexWhere((v) => v.id == localId);
        if (idx != -1) {
          _vitals[idx] = _vitals[idx].copyWith(id: firstId);
          vitalsNotifier.value = List.from(_vitals);
          await _persist();
        }
        SyncQueueService.lastOperationQueuedOffline = false;
        return;
      }
      if (!res.isNetworkError) return;
    }

    await SyncQueueService.enqueue(
      table: SyncTables.vitals,
      action: 'upsert',
      recordId: localId,
      payload: batchPayload,
    );
  }

  static Map<String, dynamic> calculate30DayAverages(String? memberName) {
    final records = getByMember(memberName);
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final recent = records.where((v) => v.timestamp.isAfter(cutoff)).toList();
    if (recent.isEmpty) {
      return {
        'avgSys': 120,
        'avgDia': 80,
        'avgGlucose': 95,
        'avgHr': 72,
        'avgSpo2': 98,
        'avgWeight': 65.0,
        'count': 0,
      };
    }

    int avgInt(Iterable<int> vals, int fallback) {
      final nonZero = vals.where((x) => x > 0).toList();
      if (nonZero.isEmpty) return fallback;
      return (nonZero.reduce((a, b) => a + b) / nonZero.length).round();
    }

    double avgDouble(Iterable<double> vals, double fallback) {
      final nonZero = vals.where((x) => x > 0).toList();
      if (nonZero.isEmpty) return fallback;
      return double.parse((nonZero.reduce((a, b) => a + b) / nonZero.length).toStringAsFixed(1));
    }

    return {
      'avgSys': avgInt(recent.map((v) => v.bloodPressureSys), 120),
      'avgDia': avgInt(recent.map((v) => v.bloodPressureDia), 80),
      'avgGlucose': avgInt(recent.map((v) => v.bloodGlucose), 95),
      'avgHr': avgInt(recent.map((v) => v.heartRate), 72),
      'avgSpo2': avgInt(recent.map((v) => v.spo2), 98),
      'avgWeight': avgDouble(recent.map((v) => v.weight), 65.0),
      'count': recent.length,
    };
  }

  static String generateDoctorSummaryReport({
    required String memberName,
    required String bloodType,
    required String age,
    required List<String> allergies,
    required String conditions,
    required List<String> activeMeds,
    String? emergencyContact,
  }) {
    final stats = calculate30DayAverages(memberName);
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final contact = (emergencyContact != null && emergencyContact.isNotEmpty)
        ? emergencyContact
        : (ShakeDetectorService.emergencyPhoneNumber.isNotEmpty
            ? ShakeDetectorService.emergencyPhoneNumber
            : 'Not Configured');

    return '''
==========================================
FAMILYCARE CLINICAL TELEMETRY SUMMARY
Generated: $dateStr
==========================================
Patient: $memberName (Age: $age)
Blood Group: $bloodType
Chronic Conditions: $conditions
Known Allergies: ${allergies.isEmpty ? 'None Reported' : allergies.join(', ')}

30-DAY AVERAGE VITALS (${stats['count']} Logs)
------------------------------------------
• Blood Pressure: ${stats['avgSys']}/${stats['avgDia']} mmHg
• Fasting Glucose: ${stats['avgGlucose']} mg/dL
• Heart Rate: ${stats['avgHr']} bpm
• SpO2 Oxygen: ${stats['avgSpo2']}%
• Weight: ${stats['avgWeight']} kg

ACTIVE PRESCRIPTIONS
------------------------------------------
${activeMeds.isEmpty ? '• No active prescriptions recorded' : activeMeds.map((m) => '• $m').join('\n')}

EMERGENCY CONTACT
------------------------------------------
Phone: $contact
==========================================
''';
  }
}

class _GroupedVitalBuilder {
  final String id;
  final String memberName;
  final DateTime timestamp;
  int sys = 0;
  int dia = 0;
  int glucose = 0;
  int hr = 0;
  int spo2 = 0;
  double weight = 0.0;
  String status = 'NORMAL';

  _GroupedVitalBuilder({
    required this.id,
    required this.memberName,
    required this.timestamp,
  });

  VitalsModel build() {
    final resolvedStatus = status != 'NORMAL'
        ? status
        : VitalsService.computeStatus(
            sys: sys,
            dia: dia,
            glucose: glucose,
            hr: hr,
            spo2: spo2,
          );
    return VitalsModel(
      id: id,
      memberName: memberName,
      timestamp: timestamp,
      bloodPressureSys: sys,
      bloodPressureDia: dia,
      bloodGlucose: glucose,
      heartRate: hr,
      spo2: spo2,
      weight: weight,
      status: resolvedStatus,
    );
  }
}
