import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:familycare/models/activity_log_model.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/models/family_chat_message.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/models/support_ticket_model.dart';
import 'package:familycare/models/vitals_model.dart';

class IdUtils {
  static const _uuid = Uuid();

  /// Generates a standard RFC-4122 UUID v4
  static String newUuid() => _uuid.v4();

  /// Validates standard UUID structure
  static bool isValidUuid(String? id) {
    if (id == null) return false;
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(id);
  }

  /// Returns existing ID if valid, otherwise generates a fresh UUID
  static String ensureId(String? existingId) {
    if (existingId != null && existingId.trim().isNotEmpty) {
      return existingId.trim();
    }
    return newUuid();
  }
}

class SupabaseTables {
  static const String profiles = 'profiles';
  static const String households = 'households';
  static const String householdMembers = 'household_members';
  static const String familyMembers = 'family_members';
  static const String medicines = 'medicines';
  static const String appointments = 'appointments';
  static const String healthRecords = 'health_records';
  static const String vitals = 'vitals';
  static const String activityLogs = 'activity_logs';
  static const String supportTickets = 'support_tickets';
  static const String familyChat = 'family_chat';
  static const String emergencyEvents = 'emergency_events';

  static const String storageBucketHealthVault = 'health_vault';

  // ==========================================
  // Family Member Mapping
  // ==========================================
  static Map<String, dynamic> familyMemberToRow(
    FamilyMemberModel model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'name': model.name,
      'relation': model.relation,
      'age': model.age,
      'blood_type': model.bloodType,
      'condition': model.condition,
      'allergies': model.allergies,
      'caregiver': model.caregiver,
      'status': model.status,
      'metric': model.metric,
      'color_value': model.color.toARGB32(),
      'icon_key': FamilyMemberModel.iconToKey(model.icon),
      'emergency_phone': model.emergencyPhone,
      'has_tracker_band': model.hasTrackerBand,
      'tracker_band_model': model.trackerBandModel,
      'battery_level': model.batteryLevel,
      'last_sync_time': model.lastSyncTime,
      'steps_today': model.stepsToday,
      'step_goal': model.stepGoal,
      'sleep_hours': model.sleepHours,
      'mood': model.mood,
      'water_cups': model.waterCups,
      'today_symptoms': model.todaySymptoms,
      'meals_checked': model.mealsChecked,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static FamilyMemberModel familyMemberFromRow(Map<String, dynamic> row) {
    List<String> parsedAllergies = [];
    if (row['allergies'] is List) {
      parsedAllergies = (row['allergies'] as List)
          .map((e) => e.toString())
          .toList();
    }

    List<String> parsedSymptoms = [];
    if (row['today_symptoms'] is List) {
      parsedSymptoms = (row['today_symptoms'] as List)
          .map((e) => e.toString())
          .toList();
    }

    Map<String, bool> parsedMeals = {
      'Breakfast': true,
      'Lunch': true,
      'Dinner': false,
    };
    if (row['meals_checked'] is Map) {
      parsedMeals = (row['meals_checked'] as Map).map(
        (key, value) => MapEntry(key.toString(), value == true),
      );
    }

    final colorVal = (row['color_value'] is num)
        ? (row['color_value'] as num).toInt()
        : int.tryParse(row['color_value']?.toString() ?? '') ?? 0xFF2563EB;

    final iconKey = row['icon_key']?.toString() ?? 'person';

    return FamilyMemberModel(
      id: row['id']?.toString() ?? '',
      name: row['name']?.toString() ?? '',
      relation: row['relation']?.toString() ?? '',
      age: (row['age'] as num?)?.toInt() ?? 0,
      bloodType: row['blood_type']?.toString() ?? 'O+',
      condition: row['condition']?.toString() ?? 'General Wellness',
      allergies: parsedAllergies,
      caregiver: row['caregiver']?.toString() ?? 'Family Caregiver',
      status: row['status']?.toString() ?? 'STABLE',
      metric: row['metric']?.toString() ?? 'Normal',
      color: Color(colorVal),
      icon: FamilyMemberModel.keyToIcon(iconKey),
      emergencyPhone: row['emergency_phone']?.toString() ?? '+1 (555) 911-2048',
      hasTrackerBand: row['has_tracker_band'] == true,
      trackerBandModel: row['tracker_band_model']?.toString(),
      batteryLevel: (row['battery_level'] as num?)?.toInt() ?? 88,
      lastSyncTime: row['last_sync_time']?.toString() ?? 'Just now',
      stepsToday: (row['steps_today'] as num?)?.toInt() ?? 0,
      stepGoal: (row['step_goal'] as num?)?.toInt() ?? 6000,
      sleepHours: row['sleep_hours']?.toString() ?? '7h',
      mood: row['mood']?.toString() ?? 'Good',
      waterCups: (row['water_cups'] as num?)?.toInt() ?? 0,
      todaySymptoms: parsedSymptoms,
      mealsChecked: parsedMeals,
    );
  }

  // ==========================================
  // Medicine Mapping
  // ==========================================
  static Map<String, dynamic> medicineToRow(
    MedicineModel model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'name': model.name,
      'dosage': model.dosage,
      'time': model.time,
      'slot': model.slot,
      'for_whom': model.forWhom,
      'member_id': model.memberId,
      'instructions': model.instructions,
      'is_taken': model.isTaken,
      'taken_on': model.takenOn,
      'remaining_stock': model.remainingStock,
      'total_stock': model.totalStock,
      'color_value': model.colorValue,
      'pharmacy_phone': model.pharmacyPhone,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static MedicineModel medicineFromRow(Map<String, dynamic> row) {
    return MedicineModel(
      id: row['id']?.toString() ?? '',
      name: row['name']?.toString() ?? 'Medication',
      dosage: row['dosage']?.toString() ?? '1 dose',
      time: row['time']?.toString() ?? '8:00 AM',
      slot: row['slot']?.toString() ?? 'Morning',
      forWhom: row['for_whom']?.toString() ?? 'All',
      memberId: row['member_id']?.toString(),
      instructions: row['instructions']?.toString() ?? 'Take with water',
      isTaken: row['is_taken'] == true,
      takenOn: row['taken_on']?.toString(),
      remainingStock: (row['remaining_stock'] as num?)?.toInt() ?? 28,
      totalStock: (row['total_stock'] as num?)?.toInt() ?? 30,
      colorValue: (row['color_value'] as num?)?.toInt() ?? 0xFF2563EB,
      pharmacyPhone: row['pharmacy_phone']?.toString() ?? '+1 (555) 742-7629',
    );
  }

  // ==========================================
  // Appointment Mapping
  // ==========================================
  static Map<String, dynamic> appointmentToRow(
    AppointmentModel model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'doctor_name': model.doctorName,
      'specialty': model.specialty,
      'date_time': model.dateTime,
      'clinic_address': model.clinicAddress,
      'status': model.status,
      'member_target': model.memberTarget,
      'phone': model.phone,
      'reminder': model.reminder,
      'reminder_channel': model.reminderChannel,
      'scheduled_at': model.scheduledAt?.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static AppointmentModel appointmentFromRow(Map<String, dynamic> row) {
    return AppointmentModel(
      id: row['id']?.toString() ?? '',
      doctorName: row['doctor_name']?.toString() ?? 'Dr. Specialist',
      specialty: row['specialty']?.toString() ?? 'General Medicine',
      dateTime: row['date_time']?.toString() ?? 'TBD',
      clinicAddress: row['clinic_address']?.toString() ?? 'HealthSphere Clinic',
      status: row['status']?.toString() ?? 'UPCOMING',
      memberTarget: row['member_target']?.toString() ?? 'Family Member',
      phone: row['phone']?.toString() ?? '+1 (555) 234-5678',
      reminder: row['reminder']?.toString() ?? '1 day before',
      reminderChannel: row['reminder_channel']?.toString() ?? 'Notification',
      scheduledAt: row['scheduled_at'] != null
          ? DateTime.tryParse(row['scheduled_at'].toString())
          : null,
    );
  }

  // ==========================================
  // Health Record Mapping
  // ==========================================
  static Map<String, dynamic> healthRecordToRow(
    HealthRecordModel model,
    String userId, {
    String? storagePath,
  }) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'title': model.title,
      'category': model.category,
      'date': model.date,
      'file_size': model.fileSize,
      'member_name': model.memberName,
      'doctor_notes': model.doctorNotes,
      'file_type': model.fileType,
      'storage_path': storagePath ?? model.storagePath,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static HealthRecordModel healthRecordFromRow(
    Map<String, dynamic> row, {
    String? cachedLocalPath,
  }) {
    return HealthRecordModel(
      id: row['id']?.toString() ?? '',
      title: row['title']?.toString() ?? 'Medical Document',
      category: row['category']?.toString() ?? 'Lab Reports',
      date: row['date']?.toString() ?? 'Today',
      fileSize: row['file_size']?.toString() ?? '1.2 MB',
      memberName: row['member_name']?.toString() ?? 'Family Member',
      doctorNotes: row['doctor_notes']?.toString() ?? 'Verified document.',
      fileType: row['file_type']?.toString() ?? 'PDF',
      localPath: cachedLocalPath,
      storagePath: row['storage_path']?.toString(),
    );
  }

  // ==========================================
  // Vitals Mapping
  // ==========================================
  static Map<String, dynamic> vitalsToRow(VitalsModel model, String userId) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'member_name': model.memberName,
      'blood_pressure_sys': model.bloodPressureSys,
      'blood_pressure_dia': model.bloodPressureDia,
      'blood_glucose': model.bloodGlucose,
      'glucose_context': model.glucoseContext,
      'heart_rate': model.heartRate,
      'spo2': model.spo2,
      'weight': model.weight,
      'status': model.status,
      'notes': model.notes,
      'timestamp': model.timestamp.toIso8601String(),
    };
  }

  static VitalsModel vitalsFromRow(Map<String, dynamic> row) {
    return VitalsModel(
      id: row['id']?.toString() ?? '',
      memberName: row['member_name']?.toString() ?? 'Grandma Rose',
      bloodPressureSys: (row['blood_pressure_sys'] as num?)?.toInt() ?? 120,
      bloodPressureDia: (row['blood_pressure_dia'] as num?)?.toInt() ?? 80,
      bloodGlucose: (row['blood_glucose'] as num?)?.toInt() ?? 95,
      glucoseContext: row['glucose_context']?.toString() ?? 'Fasting',
      heartRate: (row['heart_rate'] as num?)?.toInt() ?? 72,
      spo2: (row['spo2'] as num?)?.toInt() ?? 98,
      weight: (row['weight'] as num?)?.toDouble() ?? 65.0,
      status: row['status']?.toString() ?? 'NORMAL',
      notes: row['notes']?.toString() ?? '',
      timestamp: row['timestamp'] != null
          ? DateTime.tryParse(row['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  // ==========================================
  // Activity Log Mapping
  // ==========================================
  static Map<String, dynamic> activityLogToRow(
    ActivityLogModel model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'title': model.title,
      'description': model.description,
      'actor_name': model.actorName,
      'target_member': model.targetMember,
      'type': model.type,
      'timestamp': model.timestamp.toIso8601String(),
    };
  }

  static ActivityLogModel activityLogFromRow(Map<String, dynamic> row) {
    return ActivityLogModel(
      id: row['id']?.toString() ?? '',
      title: row['title']?.toString() ?? 'Activity',
      description: row['description']?.toString() ?? '',
      actorName: row['actor_name']?.toString() ?? 'FamilyCare Vault',
      targetMember: row['target_member']?.toString() ?? 'All',
      type: row['type']?.toString() ?? 'MEDICINE',
      timestamp: row['timestamp'] != null
          ? DateTime.tryParse(row['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  // ==========================================
  // Support Ticket Mapping
  // ==========================================
  static Map<String, dynamic> supportTicketToRow(
    SupportTicketModel model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'user_name': model.userName,
      'user_email': model.userEmail,
      'category': model.category,
      'priority': model.priority,
      'subject': model.subject,
      'description': model.description,
      'status': model.status,
      'created_at': model.createdAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }

  static SupportTicketModel supportTicketFromRow(Map<String, dynamic> row) {
    return SupportTicketModel(
      id: row['id']?.toString() ?? '',
      userName: row['user_name']?.toString() ?? 'Family User',
      userEmail: row['user_email']?.toString() ?? '',
      category: row['category']?.toString() ?? 'General Help',
      priority: row['priority']?.toString() ?? 'Medium',
      subject: row['subject']?.toString() ?? 'Support Request',
      description: row['description']?.toString() ?? '',
      status: row['status']?.toString() ?? 'OPEN',
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  // ==========================================
  // Family Chat Mapping
  // ==========================================
  static Map<String, dynamic> familyChatToRow(
    FamilyChatMessage model,
    String userId,
  ) {
    return {
      'id': IdUtils.ensureId(model.id),
      'user_id': userId,
      'sender_name': model.senderName,
      'sender_role': model.senderRole,
      'text': model.text,
      'timestamp': model.timestamp.toIso8601String(),
      'quick_tag': model.quickTag,
    };
  }

  static FamilyChatMessage familyChatFromRow(
    Map<String, dynamic> row,
    String currentUserId,
  ) {
    final senderUserId = row['user_id']?.toString() ?? '';
    return FamilyChatMessage(
      id: row['id']?.toString() ?? '',
      senderName: row['sender_name']?.toString() ?? 'Member',
      senderRole: row['sender_role']?.toString() ?? 'Member',
      text: row['text']?.toString() ?? '',
      timestamp: row['timestamp'] != null
          ? DateTime.tryParse(row['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      isMe: currentUserId.isNotEmpty && senderUserId == currentUserId,
      quickTag: row['quick_tag']?.toString(),
    );
  }

  // ==========================================
  // Emergency Events Mapping
  // ==========================================
  static Map<String, dynamic> emergencyEventToRow({
    required String id,
    required String userId,
    required String memberName,
    required String triggerType,
    required String contactName,
    required String contactPhone,
    double? latitude,
    double? longitude,
    String? locationStatus,
    bool smsComposerOpened = false,
  }) {
    return {
      'id': IdUtils.ensureId(id),
      'user_id': userId,
      'member_name': memberName,
      'trigger_type': triggerType,
      'contact_name': contactName,
      'contact_phone': contactPhone,
      'latitude': latitude,
      'longitude': longitude,
      'location_status': locationStatus,
      'sms_composer_opened': smsComposerOpened,
      'timestamp': DateTime.now().toIso8601String(),
    };
  }
}
