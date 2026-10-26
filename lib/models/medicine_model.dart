class MedicineModel {
  final String id;
  final String name;
  final String dosage;
  final String time;
  final String slot; // 'Morning', 'Afternoon', 'Evening', 'Night'
  final String forWhom;
  final String? memberId;
  final String instructions;
  bool isTaken;
  final String? takenOn; // yyyy-MM-dd
  final int remainingStock;
  final int totalStock;
  final int colorValue;
  final String pharmacyPhone;

  final String? form;
  final String? mealTiming;
  final DateTime? startDate;
  final DateTime? endDate;
  final List<int>? daysOfWeek;
  final int? lowStockThreshold;
  final String? groupId;
  final String? notes;

  bool get isLowStock => remainingStock <= (lowStockThreshold ?? 5);

  MedicineModel({
    required this.id,
    required this.name,
    required this.dosage,
    required this.time,
    required this.slot,
    required this.forWhom,
    this.memberId,
    required this.instructions,
    this.isTaken = false,
    this.takenOn,
    this.remainingStock = 28,
    this.totalStock = 30,
    this.colorValue = 0xFF2563EB,
    this.pharmacyPhone = '+1 (555) 742-7629',
    this.form,
    this.mealTiming,
    this.startDate,
    this.endDate,
    this.daysOfWeek,
    this.lowStockThreshold = 5,
    this.groupId,
    this.notes,
  });

  factory MedicineModel.fromJson(Map<String, dynamic> json) {
    return MedicineModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Medication',
      dosage: json['dosage']?.toString() ?? '1 dose',
      time: json['time']?.toString() ?? '8:00 AM',
      slot: json['slot']?.toString() ?? 'Morning',
      forWhom: json['forWhom']?.toString() ?? 'All',
      memberId: json['memberId']?.toString(),
      instructions: json['instructions']?.toString() ?? 'Take with water',
      isTaken: json['isTaken'] == true || json['status'] == 'TAKEN',
      takenOn: json['takenOn']?.toString(),
      remainingStock: json['remainingStock'] is num
          ? (json['remainingStock'] as num).toInt()
          : int.tryParse(json['remainingStock']?.toString() ?? '28') ?? 28,
      totalStock: json['totalStock'] is num
          ? (json['totalStock'] as num).toInt()
          : int.tryParse(json['totalStock']?.toString() ?? '30') ?? 30,
      colorValue: json['colorValue'] is num
          ? (json['colorValue'] as num).toInt()
          : int.tryParse(json['colorValue']?.toString() ?? '0xFF2563EB') ?? 0xFF2563EB,
      pharmacyPhone: json['pharmacyPhone']?.toString() ?? '+1 (555) 742-7629',
      form: json['form']?.toString(),
      mealTiming: json['mealTiming']?.toString(),
      startDate: json['startDate'] != null ? DateTime.tryParse(json['startDate'].toString()) : null,
      endDate: json['endDate'] != null ? DateTime.tryParse(json['endDate'].toString()) : null,
      daysOfWeek: json['daysOfWeek'] is List
          ? (json['daysOfWeek'] as List).map((e) => int.tryParse(e.toString()) ?? 1).toList()
          : null,
      lowStockThreshold: json['lowStockThreshold'] is num
          ? (json['lowStockThreshold'] as num).toInt()
          : int.tryParse(json['lowStockThreshold']?.toString() ?? '5') ?? 5,
      groupId: json['groupId']?.toString(),
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'time': time,
      'slot': slot,
      'forWhom': forWhom,
      'memberId': memberId,
      'instructions': instructions,
      'isTaken': isTaken,
      'takenOn': takenOn,
      'status': isTaken ? 'TAKEN' : 'PENDING',
      'remainingStock': remainingStock,
      'totalStock': totalStock,
      'colorValue': colorValue,
      'pharmacyPhone': pharmacyPhone,
      'form': form,
      'mealTiming': mealTiming,
      'startDate': startDate?.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
      'daysOfWeek': daysOfWeek,
      'lowStockThreshold': lowStockThreshold ?? 5,
      'groupId': groupId,
      'notes': notes,
    };
  }

  MedicineModel copyWith({
    String? id,
    String? name,
    String? dosage,
    String? time,
    String? slot,
    String? forWhom,
    String? memberId,
    String? instructions,
    bool? isTaken,
    String? takenOn,
    int? remainingStock,
    int? totalStock,
    int? colorValue,
    String? pharmacyPhone,
    String? form,
    String? mealTiming,
    DateTime? startDate,
    DateTime? endDate,
    List<int>? daysOfWeek,
    int? lowStockThreshold,
    String? groupId,
    String? notes,
  }) {
    return MedicineModel(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      time: time ?? this.time,
      slot: slot ?? this.slot,
      forWhom: forWhom ?? this.forWhom,
      memberId: memberId ?? this.memberId,
      instructions: instructions ?? this.instructions,
      isTaken: isTaken ?? this.isTaken,
      takenOn: takenOn ?? this.takenOn,
      remainingStock: remainingStock ?? this.remainingStock,
      totalStock: totalStock ?? this.totalStock,
      colorValue: colorValue ?? this.colorValue,
      pharmacyPhone: pharmacyPhone ?? this.pharmacyPhone,
      form: form ?? this.form,
      mealTiming: mealTiming ?? this.mealTiming,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      groupId: groupId ?? this.groupId,
      notes: notes ?? this.notes,
    );
  }
}
