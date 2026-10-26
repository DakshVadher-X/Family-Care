class VitalsModel {
  final String id;
  final String memberName;
  final int bloodPressureSys;
  final int bloodPressureDia;
  final int bloodGlucose;
  final String glucoseContext; // 'Fasting' or 'Post-meal'
  final int heartRate;
  final int spo2;
  final double weight;
  final DateTime timestamp;
  final String status; // 'NORMAL', 'PRE_RISK', 'CRITICAL'
  final String notes;

  const VitalsModel({
    required this.id,
    required this.memberName,
    required this.bloodPressureSys,
    required this.bloodPressureDia,
    required this.bloodGlucose,
    this.glucoseContext = 'Fasting',
    required this.heartRate,
    required this.spo2,
    required this.weight,
    required this.timestamp,
    required this.status,
    this.notes = '',
  });

  String get bpString => '$bloodPressureSys/$bloodPressureDia mmHg';
  String get glucoseString => '$bloodGlucose mg/dL';
  String get hrString => '$heartRate bpm';
  String get spo2String => '$spo2%';
  String get weightString => '$weight kg';

  factory VitalsModel.fromJson(Map<String, dynamic> json) {
    return VitalsModel(
      id: json['id']?.toString() ?? '',
      memberName: json['memberName']?.toString() ?? 'Grandma Rose',
      bloodPressureSys: (json['bloodPressureSys'] as num?)?.toInt() ?? 120,
      bloodPressureDia: (json['bloodPressureDia'] as num?)?.toInt() ?? 80,
      bloodGlucose: (json['bloodGlucose'] as num?)?.toInt() ?? 95,
      glucoseContext: json['glucoseContext']?.toString() ?? 'Fasting',
      heartRate: (json['heartRate'] as num?)?.toInt() ?? 72,
      spo2: (json['spo2'] as num?)?.toInt() ?? 98,
      weight: (json['weight'] as num?)?.toDouble() ?? 65.0,
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: json['status']?.toString() ?? 'NORMAL',
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'memberName': memberName,
      'bloodPressureSys': bloodPressureSys,
      'bloodPressureDia': bloodPressureDia,
      'bloodGlucose': bloodGlucose,
      'glucoseContext': glucoseContext,
      'heartRate': heartRate,
      'spo2': spo2,
      'weight': weight,
      'timestamp': timestamp.toIso8601String(),
      'status': status,
      'notes': notes,
    };
  }
}
