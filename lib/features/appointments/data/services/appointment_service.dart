import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/config/supabase_config.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/database/supabase_tables.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/services/auth_service.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/notification_service.dart';
import 'package:familycare/services/sync_queue_service.dart';

class AppointmentService {
  static String get _keyAppointments {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_appointments_v1_$uid' : 'fc_appointments_v1';
  }

  static String get _keySeeded {
    final uid = AuthService.currentUser.id;
    return uid.isNotEmpty ? 'fc_apt_seeded_v1_$uid' : 'fc_apt_seeded_v1';
  }

  static final List<AppointmentModel> _appointments = [];
  static final ValueNotifier<List<AppointmentModel>> appointmentsNotifier =
      ValueNotifier<List<AppointmentModel>>(List.unmodifiable(_appointments));

  static List<AppointmentModel> get currentAppointments =>
      List.unmodifiable(_appointments);

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      _appointments.clear();
      if (AppConfig.kSeedDemoData) {
        _appointments.addAll(MockDataStore.getInitialAppointments());
        await _persist();
      }
      await prefs.setBool(_keySeeded, true);
    } else {
      final jsonStr = prefs.getString(_keyAppointments);
      _appointments.clear();
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                _appointments.add(AppointmentModel.fromJson(item));
              }
            }
          }
        } catch (e) {
          debugPrint(
            'AppointmentService: parse error in stored appointments: $e',
          );
          if (AppConfig.kSeedDemoData) {
            _appointments.addAll(MockDataStore.getInitialAppointments());
          }
        }
      } else if (AppConfig.kSeedDemoData) {
        _appointments.addAll(MockDataStore.getInitialAppointments());
        await _persist();
      }
    }

    appointmentsNotifier.value = List.unmodifiable(_appointments);

    // Pull from Supabase if online
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      fetchAppointments();
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_appointments.map((a) => a.toJson()).toList());
      await prefs.setString(_keyAppointments, jsonStr);
    } catch (e) {
      debugPrint('AppointmentService: persist error: $e');
    }
  }

  /// Wipe all local appointments data
  static Future<void> clearData() async {
    _appointments.clear();
    appointmentsNotifier.value = List.unmodifiable(_appointments);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyAppointments);
      await prefs.remove(_keySeeded);
    } catch (e) {
      debugPrint('AppointmentService: clearData error: $e');
    }
  }

  static Future<List<AppointmentModel>> fetchAppointments() async {
    if (SupabaseConfig.isConfigured && AuthService.currentUser.id.isNotEmpty) {
      try {
        final List<dynamic> rows = await SupabaseConfig.client
            .from(SupabaseTables.appointments)
            .select();

        if (rows.isNotEmpty) {
          _appointments.clear();
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              _appointments.add(SupabaseTables.appointmentFromRow(row));
            }
          }
          appointmentsNotifier.value = List.unmodifiable(_appointments);
          await _persist();
          return currentAppointments;
        }
      } catch (e) {
        debugPrint(
          'AppointmentService: fetchAppointments error from Supabase: $e',
        );
      }
    }
    return currentAppointments;
  }

  static List<AppointmentModel> getByStatus(
    String status, {
    String? memberTarget,
  }) {
    return _appointments.where((a) {
      if (a.status.toUpperCase() != status.toUpperCase()) return false;
      if (memberTarget == null ||
          memberTarget.trim().isEmpty ||
          memberTarget == 'All' ||
          memberTarget == 'All Family') {
        return true;
      }
      return a.memberTarget.trim().toLowerCase() ==
          memberTarget.trim().toLowerCase();
    }).toList();
  }

  static Future<bool> addAppointment(AppointmentModel apt) async {
    try {
      final aptWithId = apt.id.isEmpty
          ? apt.copyWith(id: IdUtils.newUuid())
          : apt;

      _appointments.insert(0, aptWithId);
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();

      // Schedule local notification if scheduled date is set
      if (aptWithId.scheduledAt != null) {
        await NotificationService.scheduleAppointment(aptWithId);
      }

      final userId = AuthService.currentUser.id;
      if (userId.isNotEmpty) {
        final row = SupabaseTables.appointmentToRow(aptWithId, userId);

        if (SupabaseConfig.isConfigured) {
          try {
            await SupabaseConfig.client
                .from(SupabaseTables.appointments)
                .upsert(row, onConflict: 'id');
            return true;
          } catch (e) {
            debugPrint(
              'AppointmentService: addAppointment remote sync failed: $e',
            );
          }
        }

        await SyncQueueService.enqueue(
          table: SupabaseTables.appointments,
          action: 'upsert',
          payload: row,
          recordId: aptWithId.id,
        );
      }
      return true;
    } catch (e) {
      debugPrint('AppointmentService: addAppointment error: $e');
      return false;
    }
  }

  static Future<bool> cancelAppointment(String id) async {
    final index = _appointments.indexWhere((a) => a.id == id);
    if (index != -1) {
      _appointments[index].status = 'CANCELLED';
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();
      await NotificationService.cancelAppointment(id);

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.appointments)
            .update({
              'status': 'CANCELLED',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', id)
            .catchError((e) {
              debugPrint(
                'AppointmentService: cancelAppointment remote error: $e',
              );
            });
      }
      return true;
    }
    return false;
  }

  static Future<bool> rescheduleAppointment(
    String id,
    String newDateTime, {
    DateTime? newScheduledAt,
  }) async {
    final index = _appointments.indexWhere((a) => a.id == id);
    if (index != -1) {
      final old = _appointments[index];
      final updated = old.copyWith(
        dateTime: newDateTime,
        scheduledAt: newScheduledAt ?? old.scheduledAt,
        status: 'UPCOMING',
      );
      _appointments[index] = updated;
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();

      if (updated.scheduledAt != null) {
        await NotificationService.scheduleAppointment(updated);
      }

      if (SupabaseConfig.isConfigured &&
          AuthService.currentUser.id.isNotEmpty) {
        SupabaseConfig.client
            .from(SupabaseTables.appointments)
            .update({
              'date_time': newDateTime,
              'scheduled_at': updated.scheduledAt?.toIso8601String(),
              'status': 'UPCOMING',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', id)
            .catchError((e) {
              debugPrint(
                'AppointmentService: rescheduleAppointment remote error: $e',
              );
            });
      }
      return true;
    }
    return false;
  }
}
