import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:familycare/core/constants/sync_tables.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/core/utils/id_utils.dart';
import 'package:familycare/features/appointments/data/models/appointment_model.dart';
import 'package:familycare/features/auth/data/services/auth_service.dart';
import 'package:familycare/features/family/data/services/family_service.dart';
import 'package:familycare/features/notifications/data/services/notification_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class AppointmentService {
  static String get _keyAppointments {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_appointments_$uid' : 'fc_appointments_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_appts_seeded_$uid' : 'fc_appts_seeded_v1';
  }

  static final List<AppointmentModel> _appointments = [];
  static final ValueNotifier<List<AppointmentModel>> appointmentsNotifier =
      ValueNotifier<List<AppointmentModel>>([]);

  static List<AppointmentModel> get currentAppointments => List.unmodifiable(_appointments);
  static String? lastError;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_keyAppointments);

      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        _appointments
          ..clear()
          ..addAll(decoded.map((e) => AppointmentModel.fromJson(Map<String, dynamic>.from(e as Map))));
      } else {
        _appointments.clear();
        await prefs.setBool(_keySeeded, true);
      }

      appointmentsNotifier.value = List.from(_appointments);

      if (ApiClient.hasActiveEndpoint && AuthService.currentUser.id.isNotEmpty) {
        unawaited(fetchAppointments());
      }
    } catch (e) {
      debugPrint('AppointmentService init error: $e');
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyAppointments,
        jsonEncode(_appointments.map((a) => a.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('AppointmentService persist error: $e');
    }
  }

  static void resetMemory() {
    _appointments.clear();
    appointmentsNotifier.value = [];
  }

  static Future<void> clearData({bool deleteStorage = true}) async {
    final prefs = await SharedPreferences.getInstance();
    if (deleteStorage) {
      await prefs.remove(_keyAppointments);
      await prefs.remove(_keySeeded);
    }
    resetMemory();
  }

  static String _mapStatusFromApi(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'CANCELLED':
        return 'Cancelled';
      case 'COMPLETED':
        return 'Past';
      case 'SCHEDULED':
      default:
        return 'Upcoming';
    }
  }

  static String _mapStatusToApi(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'cancelled':
        return 'CANCELLED';
      case 'past':
      case 'completed':
        return 'COMPLETED';
      default:
        return 'SCHEDULED';
    }
  }

  static DateTime _resolveScheduledAt(AppointmentModel apt) {
    if (apt.scheduledAt != null) return apt.scheduledAt!;
    final parsed = DateTime.tryParse(apt.dateTime);
    if (parsed != null) return parsed;
    try {
      return DateFormat('MMM d, y • h:mm a').parse(apt.dateTime);
    } catch (_) {}
    try {
      return DateFormat('EEE, MMM d • h:mm a').parse(apt.dateTime);
    } catch (_) {}
    return DateTime.now().add(const Duration(days: 1));
  }

  static AppointmentModel _fromApiDto(Map<String, dynamic> dto, {AppointmentModel? existing}) {
    final dt = DateTime.tryParse(dto['dateTime']?.toString() ?? '');
    final displayDt = dt != null
        ? DateFormat('MMM d, y • h:mm a').format(dt)
        : '${dto['dateFormatted'] ?? ''} • ${dto['timeFormatted'] ?? ''}'.trim();

    return AppointmentModel(
      id: dto['id']?.toString() ?? '',
      doctorName: dto['doctorName']?.toString() ?? '',
      specialty: dto['specialty']?.toString() ?? 'General',
      dateTime: displayDt,
      clinicAddress: dto['notes']?.toString() ?? existing?.clinicAddress ?? 'Clinic',
      status: _mapStatusFromApi(dto['status']?.toString()),
      memberTarget: dto['memberName']?.toString() ?? 'Self / Family',
      reminder: existing?.reminder ?? '1 Hour Before',
      reminderChannel: existing?.reminderChannel ?? 'Notification',
      scheduledAt: dt,
    );
  }

  static Map<String, dynamic> _toApiPayload(AppointmentModel apt) {
    final dt = _resolveScheduledAt(apt);
    final isoDt = DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(dt);
    final member = FamilyService.getMemberByName(apt.memberTarget);
    return {
      if (member != null && IdUtils.isServerId(member.id)) 'familyMemberId': member.id,
      'doctorName': apt.doctorName.trim(),
      'specialty': apt.specialty.trim(),
      'dateTime': isoDt,
      'notes': apt.clinicAddress.trim(),
      'status': _mapStatusToApi(apt.status),
    };
  }

  static Future<List<AppointmentModel>> fetchAppointments() async {
    try {
      final userId = AuthService.currentUser.id;
      if (ApiClient.hasActiveEndpoint && userId.isNotEmpty) {
        final token = await AuthService.getSessionToken();
        if (token != null && token.isNotEmpty) {
          final res = await ApiClient.requestDetailed(ApiEndpoints.appointments, token: token);
          if (res.isSuccess && res.data is Map && res.data['items'] is List) {
            final existingById = {for (final a in _appointments) a.id: a};
            final serverItems = <AppointmentModel>[];
            for (final raw in (res.data['items'] as List)) {
              final map = Map<String, dynamic>.from(raw as Map);
              final id = map['id']?.toString() ?? '';
              serverItems.add(_fromApiDto(map, existing: existingById[id]));
            }

            final serverIds = serverItems.map((a) => a.id).toSet();
            final pendingLocalIds = SyncQueueService.pendingRecordIdsForTable(SyncTables.appointments);
            for (final local in _appointments) {
              if (!serverIds.contains(local.id) && pendingLocalIds.contains(local.id)) {
                serverItems.add(local);
              }
            }

            _appointments
              ..clear()
              ..addAll(serverItems);
            await _persist();
            appointmentsNotifier.value = List.from(_appointments);
          }
        }
      }
    } catch (e) {
      debugPrint('AppointmentService: fetchAppointments error (keeping local cache): $e');
    }
    return List.from(_appointments);
  }

  static List<AppointmentModel> getByStatus(
    String status, {
    String? memberTarget,
    String? memberName,
  }) {
    final filterMember = memberTarget ?? memberName;
    return _appointments.where((a) {
      final statusMatch = a.status.toLowerCase() == status.toLowerCase();
      if (!statusMatch) return false;
      if (filterMember == null || filterMember == 'All' || filterMember == 'All Family') {
        return true;
      }
      return a.memberTarget.trim().toLowerCase() == filterMember.trim().toLowerCase();
    }).toList();
  }

  static Future<bool> addAppointment(AppointmentModel apt) async {
    final normalizedId = IdUtils.ensureId(apt.id);
    final scheduledAt = _resolveScheduledAt(apt);
    final aptWithId = apt.copyWith(id: normalizedId, scheduledAt: scheduledAt);
    final payload = _toApiPayload(aptWithId);

    _appointments.insert(0, aptWithId);
    appointmentsNotifier.value = List.from(_appointments);
    await _persist();
    unawaited(NotificationService.scheduleAppointment(aptWithId));

    if (ApiClient.hasActiveEndpoint) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.appointments,
          method: 'POST',
          body: payload,
          token: token,
        );
        if (res.isSuccess && res.data is Map) {
          final serverApt = _fromApiDto(
            Map<String, dynamic>.from(res.data as Map),
            existing: aptWithId,
          );
          final idx = _appointments.indexWhere((a) => a.id == normalizedId);
          if (idx != -1) _appointments[idx] = serverApt;
          appointmentsNotifier.value = List.from(_appointments);
          await _persist();
          SyncQueueService.lastOperationQueuedOffline = false;
          lastError = null;
          return true;
        }
        if (!res.isNetworkError) {
          _appointments.removeWhere((a) => a.id == normalizedId);
          appointmentsNotifier.value = List.from(_appointments);
          await _persist();
          lastError = res.errorMessage;
          return false;
        }
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.appointments,
      action: 'upsert',
      recordId: normalizedId,
      payload: payload,
    );
    return true;
  }

  static Future<bool> cancelAppointment(String id) async {
    final idx = _appointments.indexWhere((a) => a.id == id);
    if (idx == -1) return false;

    final updated = _appointments[idx].copyWith(status: 'Cancelled');
    _appointments[idx] = updated;
    appointmentsNotifier.value = List.from(_appointments);
    await _persist();
    unawaited(NotificationService.cancelAppointment(id));

    if (ApiClient.hasActiveEndpoint && IdUtils.isServerId(id)) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.appointmentCancel(id),
          method: 'POST',
          token: token,
        );
        if (res.isSuccess) {
          SyncQueueService.lastOperationQueuedOffline = false;
          return true;
        }
        if (!res.isNetworkError) return false;
      }
    }

    await SyncQueueService.enqueue(
      table: SyncTables.appointments,
      action: 'upsert',
      recordId: id,
      payload: {'_action': 'cancel'},
    );
    return true;
  }

  static Future<bool> rescheduleAppointment(
    String id,
    String newDateTimeStr, {
    DateTime? newScheduledAt,
  }) async {
    final idx = _appointments.indexWhere((a) => a.id == id);
    if (idx == -1) return false;

    final updated = _appointments[idx].copyWith(
      dateTime: newDateTimeStr,
      status: 'Upcoming',
      scheduledAt: newScheduledAt ?? DateTime.tryParse(newDateTimeStr),
    );
    final payload = _toApiPayload(updated);

    if (ApiClient.hasActiveEndpoint && IdUtils.isServerId(id)) {
      final token = await AuthService.getSessionToken();
      if (token != null && token.isNotEmpty) {
        final res = await ApiClient.requestDetailed(
          ApiEndpoints.appointmentById(id),
          method: 'PUT',
          body: payload,
          token: token,
        );
        if (res.isSuccess && res.data is Map) {
          _appointments[idx] = _fromApiDto(
            Map<String, dynamic>.from(res.data as Map),
            existing: updated,
          );
          appointmentsNotifier.value = List.from(_appointments);
          await _persist();
          unawaited(NotificationService.scheduleAppointment(_appointments[idx]));
          SyncQueueService.lastOperationQueuedOffline = false;
          return true;
        }
        if (!res.isNetworkError) {
          lastError = res.errorMessage;
          return false;
        }
      }
    }

    _appointments[idx] = updated;
    appointmentsNotifier.value = List.from(_appointments);
    await _persist();
    unawaited(NotificationService.scheduleAppointment(updated));
    await SyncQueueService.enqueue(
      table: SyncTables.appointments,
      action: 'upsert',
      recordId: id,
      payload: payload,
    );
    return true;
  }
}
