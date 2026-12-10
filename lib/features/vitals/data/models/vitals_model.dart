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
  final String source; // 'manual' or 'band'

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
    this.source = 'manual',
  });

  String get bpString => '$bloodPressureSys/$bloodPressureDia mmHg';
  String get glucoseString => '$bloodGlucose mg/dL';
  String get hrString => '$heartRate bpm';
  String get spo2String => '$spo2%';
  String get weightString => '$weight kg';

  factory VitalsModel.fromJson(Map<String, dynamic> json) {
    return VitalsModel(
      id: json['id']?.toString() ?? '',
      memberName: json['memberName']?.toString() ?? '',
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
      source: json['source']?.toString() ?? 'manual',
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
      'source': source,
    };
  }

  VitalsModel copyWith({
    String? id,
    String? memberName,
    int? bloodPressureSys,
    int? bloodPressureDia,
    int? bloodGlucose,
    String? glucoseContext,
    int? heartRate,
    int? spo2,
    double? weight,
    DateTime? timestamp,
    String? status,
    String? notes,
    String? source,
  }) {
    return VitalsModel(
      id: id ?? this.id,
      memberName: memberName ?? this.memberName,
      bloodPressureSys: bloodPressureSys ?? this.bloodPressureSys,
      bloodPressureDia: bloodPressureDia ?? this.bloodPressureDia,
      bloodGlucose: bloodGlucose ?? this.bloodGlucose,
      glucoseContext: glucoseContext ?? this.glucoseContext,
      heartRate: heartRate ?? this.heartRate,
      spo2: spo2 ?? this.spo2,
      weight: weight ?? this.weight,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      source: source ?? this.source,
    );
  }
}
