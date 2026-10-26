class AppointmentModel {
  final String id;
  final String doctorName;
  final String specialty;
  final String dateTime;
  final String clinicAddress;
  String status; // 'UPCOMING', 'PAST', 'CANCELLED'
  final String memberTarget;
  final String phone;
  final String reminder;
  final String reminderChannel; // 'Notification', 'Buzzer', 'Message'
  final DateTime? scheduledAt;

  AppointmentModel({
    required this.id,
    required this.doctorName,
    required this.specialty,
    required this.dateTime,
    required this.clinicAddress,
    this.status = 'UPCOMING',
    required this.memberTarget,
    this.phone = '+1 (555) 234-5678',
    this.reminder = '1 day before',
    this.reminderChannel = 'Notification',
    this.scheduledAt,
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    return AppointmentModel(
      id: json['id']?.toString() ?? '',
      doctorName: json['doctorName']?.toString() ?? 'Dr. Specialist',
      specialty: json['specialty']?.toString() ?? 'General Medicine',
      dateTime: json['dateTime']?.toString() ?? 'TBD',
      clinicAddress: json['clinicAddress']?.toString() ?? 'HealthSphere Clinic',
      status: json['status']?.toString() ?? 'UPCOMING',
      memberTarget: json['memberTarget']?.toString() ?? 'Family Member',
      phone: json['phone']?.toString() ?? '+1 (555) 234-5678',
      reminder: json['reminder']?.toString() ?? '1 day before',
      reminderChannel: json['reminderChannel']?.toString() ?? 'Notification',
      scheduledAt: json['scheduledAt'] != null
          ? DateTime.tryParse(json['scheduledAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'doctorName': doctorName,
      'specialty': specialty,
      'dateTime': dateTime,
      'clinicAddress': clinicAddress,
      'status': status,
      'memberTarget': memberTarget,
      'phone': phone,
      'reminder': reminder,
      'reminderChannel': reminderChannel,
      'scheduledAt': scheduledAt?.toIso8601String(),
    };
  }

  AppointmentModel copyWith({
    String? id,
    String? doctorName,
    String? specialty,
    String? dateTime,
    String? clinicAddress,
    String? status,
    String? memberTarget,
    String? phone,
    String? reminder,
    String? reminderChannel,
    DateTime? scheduledAt,
  }) {
    return AppointmentModel(
      id: id ?? this.id,
      doctorName: doctorName ?? this.doctorName,
      specialty: specialty ?? this.specialty,
      dateTime: dateTime ?? this.dateTime,
      clinicAddress: clinicAddress ?? this.clinicAddress,
      status: status ?? this.status,
      memberTarget: memberTarget ?? this.memberTarget,
      phone: phone ?? this.phone,
      reminder: reminder ?? this.reminder,
      reminderChannel: reminderChannel ?? this.reminderChannel,
      scheduledAt: scheduledAt ?? this.scheduledAt,
    );
  }
}

