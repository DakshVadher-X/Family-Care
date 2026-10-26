import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:familycare/core/constants/app_config.dart';
import 'package:familycare/core/network/api_client.dart';
import 'package:familycare/core/network/api_endpoints.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/services/mock_data.dart';
import 'package:familycare/services/sync_queue_service.dart';

class AppointmentService {
  static const String _keyAppointments = 'fc_appointments_v1';
  static const String _keySeeded = 'fc_seeded_v1';

  static final List<AppointmentModel> _appointments = [];
  static final ValueNotifier<List<AppointmentModel>> appointmentsNotifier =
      ValueNotifier<List<AppointmentModel>>(List.unmodifiable(_appointments));

  static List<AppointmentModel> get currentAppointments => List.unmodifiable(_appointments);

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final isSeeded = prefs.getBool(_keySeeded) ?? false;

    if (!isSeeded) {
      if (AppConfig.kSeedDemoData) {
        _appointments.clear();
        _appointments.addAll(MockDataStore.getInitialAppointments());
        await _persist();
      }
    } else {
      final jsonStr = prefs.getString(_keyAppointments);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is List) {
            _appointments.clear();
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                _appointments.add(AppointmentModel.fromJson(item));
              }
            }
          }
        } catch (_) {
          _appointments.clear();
          _appointments.addAll(MockDataStore.getInitialAppointments());
        }
      } else if (AppConfig.kSeedDemoData) {
        _appointments.clear();
        _appointments.addAll(MockDataStore.getInitialAppointments());
        await _persist();
      }
    }

    appointmentsNotifier.value = List.unmodifiable(_appointments);
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(_appointments.map((a) => a.toJson()).toList());
      await prefs.setString(_keyAppointments, jsonStr);
    } catch (_) {}
  }

  static Future<List<AppointmentModel>> fetchAppointments() async {
    final response = await ApiClient.request(ApiEndpoints.appointments);
    if (response != null && response is List) {
      _appointments.clear();
      for (final item in response) {
        if (item is Map<String, dynamic>) {
          _appointments.add(AppointmentModel.fromJson(item));
        }
      }
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();
    }
    return currentAppointments;
  }

  static List<AppointmentModel> getByStatus(String status) {
    return _appointments
        .where((a) => a.status.toUpperCase() == status.toUpperCase())
        .toList();
  }

  static Future<bool> addAppointment(AppointmentModel apt) async {
    _appointments.insert(0, apt);
    appointmentsNotifier.value = List.unmodifiable(_appointments);
    await _persist();

    // Backend sync; queue if offline
    final result = await ApiClient.requestDetailed(
      ApiEndpoints.addAppointment,
      method: 'POST',
      body: apt.toJson(),
    );
    if (result.isNetworkError || result.statusCode == 0) {
      await SyncQueueService.enqueue(
        endpoint: ApiEndpoints.addAppointment,
        method: 'POST',
        body: apt.toJson(),
      );
    }
    return true;
  }

  static Future<bool> cancelAppointment(String id) async {
    final index = _appointments.indexWhere((a) => a.id == id);
    if (index != -1) {
      _appointments[index].status = 'CANCELLED';
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();
      return true;
    }
    return false;
  }

  static Future<bool> rescheduleAppointment(String id, String newDateTime, {DateTime? newScheduledAt}) async {
    final index = _appointments.indexWhere((a) => a.id == id);
    if (index != -1) {
      final old = _appointments[index];
      _appointments[index] = old.copyWith(
        dateTime: newDateTime,
        scheduledAt: newScheduledAt ?? old.scheduledAt,
        status: 'UPCOMING',
      );
      appointmentsNotifier.value = List.unmodifiable(_appointments);
      await _persist();
      return true;
    }
    return false;
  }
}
