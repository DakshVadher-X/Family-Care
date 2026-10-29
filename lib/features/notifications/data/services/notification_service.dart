import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/services/medicine_service.dart';
import 'package:familycare/services/settings_service.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String channelMedicineId = 'medicine_reminders';
  static const String channelMedicineName = 'Medicine Reminders';
  static const String channelMedicineDesc =
      'Daily reminders to take scheduled medications';

  static const String channelAppointmentId = 'appointment_reminders';
  static const String channelAppointmentName = 'Appointment Reminders';
  static const String channelAppointmentDesc =
      'Reminders for upcoming doctor appointments';

  static bool _initialized = false;

  /// Initialize timezone database, notification channels, and platform settings
  static Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final String timeZoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('UTC'));
      } catch (_) {}
    }

    const AndroidInitializationSettings androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    try {
      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint('Notification clicked with payload: ${response.payload}');
        },
      );

      // Request permissions for Android 13+ and iOS
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        await androidPlugin.requestNotificationsPermission();
      }

      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosPlugin != null) {
        await iosPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
    } catch (e) {
      debugPrint('NotificationService: plugin initialization skipped or failed: $e');
    }

    _initialized = true;
  }

  /// Helper to parse time strings like "8:00 AM", "1:00 PM", "18:00"
  static TimeOfDay? parseTimeString(String timeStr) {
    try {
      final clean = timeStr.trim().toUpperCase();
      final isPm = clean.contains('PM');
      final isAm = clean.contains('AM');
      final digitsOnly = clean.replaceAll(RegExp(r'[^\d:]'), '');
      final timeParts = digitsOnly.split(':');
      if (timeParts.isEmpty) return null;
      int hour = int.tryParse(timeParts[0]) ?? 8;
      int minute = timeParts.length > 1 ? (int.tryParse(timeParts[1]) ?? 0) : 0;
      if (isPm && hour < 12) hour += 12;
      if (isAm && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    } catch (_) {
      return null;
    }
  }

  static tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  /// Schedule a daily repeating reminder for a medicine
  static Future<void> scheduleMedicine(MedicineModel medicine) async {
    if (!_initialized) await init();

    if (!SettingsService.medicineAlarmsEnabled) {
      await cancelMedicine(medicine.id);
      return;
    }

    final parsedTime = parseTimeString(medicine.time);
    if (parsedTime == null) return;

    final id = medicine.id.hashCode.abs() % 100000;
    final scheduledDate = _nextInstanceOfTime(
      parsedTime.hour,
      parsedTime.minute,
    );

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          channelMedicineId,
          channelMedicineName,
          channelDescription: channelMedicineDesc,
          importance: Importance.max,
          priority: Priority.high,
        );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(sound: 'default'),
    );

    try {
      await _plugin.zonedSchedule(
        id,
        'Medication Reminder',
        'Time for ${medicine.name} (${medicine.dosage}) - ${medicine.forWhom}',
        scheduledDate,
        platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: medicine.id,
      );
    } catch (e) {
      debugPrint('Error scheduling medicine notification: $e');
    }
  }

  /// Cancel a medicine reminder
  static Future<void> cancelMedicine(String medicineId) async {
    if (!_initialized) return;
    final id = medicineId.hashCode.abs() % 100000;
    try {
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('NotificationService: cancelMedicine error: $e');
    }
  }

  /// Reschedule all medicine notifications based on current settings and active medicines
  static Future<void> rescheduleAll() async {
    if (!_initialized) await init();

    if (!SettingsService.medicineAlarmsEnabled) {
      for (final med in MedicineService.currentMedicines) {
        await cancelMedicine(med.id);
      }
      return;
    }

    for (final med in MedicineService.currentMedicines) {
      await scheduleMedicine(med);
    }
  }

  /// Schedule an appointment reminder
  static Future<void> scheduleAppointment(AppointmentModel appointment) async {
    if (!_initialized) await init();

    final scheduled = appointment.scheduledAt;
    if (scheduled == null) return;

    DateTime reminderDate;
    final option = appointment.reminder;
    if (option == '15 minutes before') {
      reminderDate = scheduled.subtract(const Duration(minutes: 15));
    } else if (option == '1 hour before') {
      reminderDate = scheduled.subtract(const Duration(hours: 1));
    } else if (option == '2 hours before') {
      reminderDate = scheduled.subtract(const Duration(hours: 2));
    } else if (option == 'Morning of visit (8:00 AM)') {
      reminderDate = DateTime(
        scheduled.year,
        scheduled.month,
        scheduled.day,
        8,
        0,
      );
    } else {
      // Default: '1 day before'
      reminderDate = scheduled.subtract(const Duration(days: 1));
    }

    if (reminderDate.isBefore(DateTime.now())) {
      // Reminder is already in the past
      return;
    }

    final id = (appointment.id.hashCode.abs() % 100000) + 100000;
    final tzReminder = tz.TZDateTime.from(reminderDate, tz.local);

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          channelAppointmentId,
          channelAppointmentName,
          channelDescription: channelAppointmentDesc,
          importance: Importance.max,
          priority: Priority.high,
        );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(sound: 'default'),
    );

    try {
      await _plugin.zonedSchedule(
        id,
        'Doctor Appointment: ${appointment.doctorName}',
        'Appointment for ${appointment.memberTarget} with ${appointment.doctorName} (${appointment.specialty}) at ${appointment.dateTime}',
        tzReminder,
        platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: appointment.id,
      );
    } catch (e) {
      debugPrint('Error scheduling appointment notification: $e');
    }
  }

  /// Cancel an appointment reminder
  static Future<void> cancelAppointment(String appointmentId) async {
    if (!_initialized) return;
    final id = (appointmentId.hashCode.abs() % 100000) + 100000;
    try {
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('NotificationService: cancelAppointment error: $e');
    }
  }

  /// Cancel all scheduled notifications across medicines and appointments
  static Future<void> cancelAll() async {
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('NotificationService: cancelAll error: $e');
    }
  }
}
