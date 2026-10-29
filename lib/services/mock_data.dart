import 'package:flutter/material.dart';
import 'package:familycare/models/family_member_model.dart';
import 'package:familycare/models/medicine_model.dart';
import 'package:familycare/models/appointment_model.dart';
import 'package:familycare/models/health_record_model.dart';
import 'package:familycare/models/vitals_model.dart';
import 'package:familycare/models/activity_log_model.dart';

class MockDataStore {
  static List<FamilyMemberModel> getInitialFamilyMembers() {
    return [
      FamilyMemberModel(
        id: 'mem-1',
        name: 'Grandma Rose',
        relation: 'Grandmother',
        age: 78,
        bloodType: 'O+',
        condition: 'Hypertension',
        allergies: ['Penicillin', 'Sulfa'],
        caregiver: 'Sarah Johnson (Admin)',
        status: 'Vitals Stable',
        metric: 'Heart: 72 bpm',
        color: const Color(0xFF1B3B6F),
        icon: Icons.elderly_rounded,
        emergencyPhone: '+1 (555) 911-2048',
        hasTrackerBand: false,
        trackerBandModel: null,
        stepsToday: 4820,
        stepGoal: 6000,
        sleepHours: '7h 20m',
        mood: 'Calm & Good',
        waterCups: 6,
        todaySymptoms: const [],
        mealsChecked: const {'Breakfast': true, 'Lunch': true, 'Dinner': false},
      ),
      FamilyMemberModel(
        id: 'mem-2',
        name: 'Arthur Johnson',
        relation: 'Spouse',
        age: 46,
        bloodType: 'A+',
        condition: 'None',
        allergies: [],
        caregiver: 'Self',
        status: 'Active & Normal',
        metric: 'BP: 120/80',
        color: const Color(0xFF0D9488),
        icon: Icons.person_rounded,
        emergencyPhone: '+1 (555) 345-6789',
        hasTrackerBand: false,
        mood: 'Energized',
        waterCups: 6,
        todaySymptoms: const [],
        mealsChecked: const {'Breakfast': true, 'Lunch': true, 'Dinner': false},
      ),
      FamilyMemberModel(
        id: 'mem-3',
        name: 'Leo Johnson',
        relation: 'Son',
        age: 12,
        bloodType: 'B+',
        condition: 'Asthma',
        allergies: ['Peanuts'],
        caregiver: 'Sarah Johnson (Admin)',
        status: 'Vitals Stable',
        metric: 'Peak Flow: 380 L/min',
        color: const Color(0xFFE28743),
        icon: Icons.child_care_rounded,
        emergencyPhone: '+1 (555) 911-2048',
        hasTrackerBand: false,
        mood: 'Calm & Good',
        waterCups: 4,
        todaySymptoms: const ['Mild Cough'],
        mealsChecked: const {'Breakfast': true, 'Lunch': true, 'Dinner': false},
      ),
      FamilyMemberModel(
        id: 'mem-4',
        name: 'Maya Johnson',
        relation: 'Daughter',
        age: 8,
        bloodType: 'O+',
        condition: 'None',
        allergies: [],
        caregiver: 'Sarah Johnson (Admin)',
        status: 'Active & Normal',
        metric: 'Temp: 98.6°F',
        color: const Color(0xFF2E8B9A),
        icon: Icons.face_rounded,
        emergencyPhone: '+1 (555) 911-2048',
        hasTrackerBand: false,
        mood: 'Energized',
        waterCups: 5,
        todaySymptoms: const [],
        mealsChecked: const {
          'Breakfast': true,
          'Lunch': false,
          'Dinner': false,
        },
      ),
    ];
  }

  static List<MedicineModel> getInitialMedicines() {
    return [
      MedicineModel(
        id: 'med-1',
        name: 'Lisinopril',
        dosage: '10mg Tablet',
        time: '8:00 AM',
        slot: 'Morning',
        forWhom: 'Grandma Rose',
        instructions: 'Take with full glass of water after breakfast',
        isTaken: true,
        remainingStock: 24,
        totalStock: 30,
        colorValue: 0xFFEF4444, // coral red
      ),
      MedicineModel(
        id: 'med-2',
        name: 'Vitamin D3',
        dosage: '1000 IU Capsule',
        time: '8:30 AM',
        slot: 'Morning',
        forWhom: 'Arthur Johnson',
        instructions: 'Take with morning meal',
        isTaken: true,
        remainingStock: 20,
        totalStock: 30,
        colorValue: 0xFFF59E0B, // golden amber
      ),
      MedicineModel(
        id: 'med-3',
        name: 'Metformin 500mg',
        dosage: '500mg Tablet',
        time: '1:00 PM',
        slot: 'Afternoon',
        forWhom: 'Grandma Rose',
        instructions: 'Take immediately with lunch',
        isTaken: true,
        remainingStock: 4, // LOW SUPPLY! <= 5 triggers alert banner
        totalStock: 30,
        colorValue: 0xFF2563EB, // royal sapphire blue
        pharmacyPhone: '+1 (555) 742-7629',
      ),
      MedicineModel(
        id: 'med-4',
        name: 'Inhaler Albuterol',
        dosage: '2 Puffs',
        time: '6:00 PM',
        slot: 'Evening',
        forWhom: 'Leo Johnson',
        instructions: 'Rinse mouth after each inhalation',
        isTaken: false,
        remainingStock: 45,
        totalStock: 60,
        colorValue: 0xFF0D9488, // medical teal
      ),
      MedicineModel(
        id: 'med-5',
        name: 'Atorvastatin',
        dosage: '20mg Tablet',
        time: '10:00 PM',
        slot: 'Night',
        forWhom: 'Grandma Rose',
        instructions: 'Take directly before bedtime',
        isTaken: false,
        remainingStock: 18,
        totalStock: 30,
        colorValue: 0xFF8B5CF6, // purple
      ),
    ];
  }

  static List<AppointmentModel> getInitialAppointments() {
    return [
      AppointmentModel(
        id: 'apt-1',
        doctorName: 'Dr. Emily Vance',
        specialty: 'Cardiology',
        dateTime: 'Tomorrow, 10:30 AM',
        clinicAddress: 'Mercy Health Center, Suite 402',
        status: 'UPCOMING',
        memberTarget: 'Grandma Rose',
        phone: '+1 (555) 234-5678',
        reminder: '1 day before',
        reminderChannel: 'Notification',
      ),
      AppointmentModel(
        id: 'apt-2',
        doctorName: 'Dr. Robert Chen',
        specialty: 'Pediatrics',
        dateTime: 'Friday, 3:15 PM',
        clinicAddress: 'Children\'s Wellness Pavilion',
        status: 'UPCOMING',
        memberTarget: 'Leo Johnson',
        phone: '+1 (555) 345-9876',
        reminder: '2 hours before',
        reminderChannel: 'Buzzer',
      ),
      AppointmentModel(
        id: 'apt-3',
        doctorName: 'Dr. Marcus Lee',
        specialty: 'General Medicine',
        dateTime: 'Aug 24, 2026',
        clinicAddress: 'HealthSphere Telehealth Clinic',
        status: 'PAST',
        memberTarget: 'Arthur Johnson',
        phone: '+1 (555) 678-1234',
        reminder: 'Morning of visit (8:00 AM)',
        reminderChannel: 'Message',
      ),
      AppointmentModel(
        id: 'apt-4',
        doctorName: 'Dr. Lisa Martinez',
        specialty: 'Dermatology',
        dateTime: 'Jul 15, 2026',
        clinicAddress: 'Skin & Allergy Institute',
        status: 'CANCELLED',
        memberTarget: 'Sarah Johnson',
        phone: '+1 (555) 890-4321',
        reminder: '1 day before',
        reminderChannel: 'Notification',
      ),
    ];
  }

  static List<HealthRecordModel> getInitialRecords() {
    return [
      const HealthRecordModel(
        id: 'rec-1',
        title: 'Complete Blood Count (CBC)',
        category: 'Lab Reports',
        date: 'Sep 02, 2026',
        fileSize: '2.4 MB',
        memberName: 'Grandma Rose',
        doctorNotes:
            'Hemoglobin: 13.8 g/dL, WBC: 6.2 k/uL, Platelets: 240 k/uL. Normal therapeutic range.',
        fileType: 'PDF',
      ),
      const HealthRecordModel(
        id: 'rec-2',
        title: 'Cardiology Echo Summary',
        category: 'Lab Reports',
        date: 'Aug 18, 2026',
        fileSize: '5.1 MB',
        memberName: 'Grandma Rose',
        doctorNotes:
            'Left ventricular ejection fraction (LVEF): 62%. Normal wall motion.',
        fileType: 'PDF',
      ),
      const HealthRecordModel(
        id: 'rec-3',
        title: 'Annual Wellness Prescription',
        category: 'Prescriptions',
        date: 'Aug 10, 2026',
        fileSize: '1.1 MB',
        memberName: 'Arthur Johnson',
        doctorNotes:
            'Lisinopril 10mg, Atorvastatin 20mg refills approved for 12 months.',
        fileType: 'PDF',
      ),
      const HealthRecordModel(
        id: 'rec-4',
        title: 'Pediatric Vaccine Record',
        category: 'Vaccine Cards',
        date: 'Jul 04, 2026',
        fileSize: '1.8 MB',
        memberName: 'Leo Johnson',
        doctorNotes:
            'MMR, DTaP booster, Influenza vaccine verified by Dr. Chen.',
        fileType: 'PDF',
      ),
      const HealthRecordModel(
        id: 'rec-5',
        title: 'Orthopedic Discharge Summary',
        category: 'Discharge Summaries',
        date: 'May 12, 2026',
        fileSize: '4.2 MB',
        memberName: 'Grandma Rose',
        doctorNotes:
            'Post-surgical rehabilitation completed. Full weight-bearing permitted.',
        fileType: 'PDF',
      ),
    ];
  }

  static List<VitalsModel> get initialVitals {
    final now = DateTime.now();
    return [
      VitalsModel(
        id: 'vit-1',
        memberName: 'Grandma Rose',
        bloodPressureSys: 122,
        bloodPressureDia: 78,
        bloodGlucose: 94,
        glucoseContext: 'Fasting',
        heartRate: 72,
        spo2: 98,
        weight: 64.2,
        timestamp: now.subtract(const Duration(hours: 2)),
        status: 'NORMAL',
        notes: 'Morning routine verified. Rested 8 hours.',
      ),
      VitalsModel(
        id: 'vit-2',
        memberName: 'Grandma Rose',
        bloodPressureSys: 126,
        bloodPressureDia: 82,
        bloodGlucose: 108,
        glucoseContext: 'Post-meal',
        heartRate: 75,
        spo2: 98,
        weight: 64.3,
        timestamp: now.subtract(const Duration(days: 1, hours: 3)),
        status: 'NORMAL',
        notes: 'Post-lunch telemetry reading.',
      ),
      VitalsModel(
        id: 'vit-3',
        memberName: 'Grandma Rose',
        bloodPressureSys: 134,
        bloodPressureDia: 86,
        bloodGlucose: 115,
        glucoseContext: 'Post-meal',
        heartRate: 80,
        spo2: 97,
        weight: 64.5,
        timestamp: now.subtract(const Duration(days: 2)),
        status: 'PRE_RISK',
        notes: 'Slight elevation after physical garden activity.',
      ),
      VitalsModel(
        id: 'vit-4',
        memberName: 'Arthur Johnson',
        bloodPressureSys: 118,
        bloodPressureDia: 76,
        bloodGlucose: 88,
        glucoseContext: 'Fasting',
        heartRate: 68,
        spo2: 99,
        weight: 78.0,
        timestamp: now.subtract(const Duration(hours: 5)),
        status: 'NORMAL',
        notes: 'Pre-workout baseline.',
      ),
      VitalsModel(
        id: 'vit-5',
        memberName: 'Leo Johnson',
        bloodPressureSys: 110,
        bloodPressureDia: 70,
        bloodGlucose: 90,
        glucoseContext: 'Fasting',
        heartRate: 82,
        spo2: 99,
        weight: 38.5,
        timestamp: now.subtract(const Duration(days: 1)),
        status: 'NORMAL',
        notes: 'Pediatric check-in.',
      ),
    ];
  }

  static List<ActivityLogModel> get initialActivities {
    final now = DateTime.now();
    return [
      ActivityLogModel(
        id: 'act-1',
        title: 'Morning Medication Taken',
        description: 'Lisinopril 10mg & Vitamin D3 marked as TAKEN',
        actorName: 'Caregiver Sarah',
        targetMember: 'Grandma Rose',
        type: 'MEDICINE',
        timestamp: now.subtract(const Duration(minutes: 42)),
      ),
      ActivityLogModel(
        id: 'act-2',
        title: 'Senior Morning Check-In',
        description:
            'Grandma Rose confirmed: "I am doing well and feeling great today!"',
        actorName: 'Grandma Rose',
        targetMember: 'Grandma Rose',
        type: 'CHECKIN',
        timestamp: now.subtract(const Duration(hours: 1, minutes: 15)),
      ),
      ActivityLogModel(
        id: 'act-3',
        title: 'Vitals Reading Logged',
        description: 'Blood Pressure: 122/78 mmHg • Heart: 72 bpm (Normal)',
        actorName: 'Caregiver Sarah',
        targetMember: 'Grandma Rose',
        type: 'VITALS',
        timestamp: now.subtract(const Duration(hours: 2)),
      ),
      ActivityLogModel(
        id: 'act-4',
        title: 'Appointment Scheduled',
        description:
            'Dr. Emily Vance (Cardiology) confirmed for tomorrow 10:30 AM',
        actorName: 'Mercy Clinic Hub',
        targetMember: 'Grandma Rose',
        type: 'APPOINTMENT',
        timestamp: now.subtract(const Duration(hours: 5)),
      ),
    ];
  }
}

// Global alias for compatibility across modules
typedef MockData = MockDataStore;
