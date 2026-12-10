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

  bool get isLowStock => totalStock > 0 && remainingStock <= 5;

  static String slotForHour(int hour) {
    if (hour >= 5 && hour < 12) return 'Morning';
    if (hour >= 12 && hour < 17) return 'Afternoon';
    if (hour >= 17 && hour < 21) return 'Evening';
    return 'Night';
  }

  static int? _parseHour(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return null;
    final trimmed = timeStr.trim();

    // 12-hour format: e.g. "8:00 AM", "01:00 PM", "10:30 PM", "1:00pm"
    final m12 = RegExp(
      r'0?([1-9]|1[0-2]):([0-5]\d)\s*(AM|PM)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (m12 != null) {
      int hour = int.parse(m12.group(1)!);
      final period = m12.group(3)!.toUpperCase();
      if (period == 'PM' && hour < 12) hour += 12;
      if (period == 'AM' && hour == 12) hour = 0;
      return hour;
    }

    // 24-hour format: e.g. "13:00", "08:30", "21:00"
    final m24 = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b').firstMatch(trimmed);
    if (m24 != null) {
      return int.parse(m24.group(1)!);
    }

    return null;
  }

  /// Extracts the time inside parentheses, e.g. "Afternoon (01:00 PM)" -> "1:00 PM"
  static String? parseTimeFromLabel(String label) {
    if (label.isEmpty) return null;
    final match = RegExp(r'\((.*?)\)').firstMatch(label);
    if (match != null) {
      final inside = match.group(1)?.trim() ?? '';
      if (inside.isNotEmpty) {
        final timeMatch = RegExp(
          r'^0?([1-9]|1[0-2]):([0-5]\d)\s*(AM|PM)?$',
          caseSensitive: false,
        ).firstMatch(inside);
        if (timeMatch != null) {
          final h = timeMatch.group(1);
          final m = timeMatch.group(2);
          final period = timeMatch.group(3)?.toUpperCase();
          return period != null ? '$h:$m $period' : '$h:$m';
        }
        return inside;
      }
    }
    return null;
  }

  /// Normalizes any slot variant (e.g. 'Morning (08:00 AM)', 'morning', 'before bed', 'lunch')
  /// into canonical slot key: 'Morning', 'Afternoon', 'Evening', or 'Night'.
  static String normalizeSlot(String? raw, {String? time}) {
    if (raw != null && raw.trim().isNotEmpty) {
      final s = raw.trim().toLowerCase();
      if (s.contains('before bed') ||
          s.contains('bedtime') ||
          s.contains('bed')) {
        return 'Night';
      }
      if (s.contains('noon') || s.contains('lunch')) {
        return 'Afternoon';
      }
      if (s.contains('dinner')) {
        return 'Evening';
      }
      if (s.contains('morning')) return 'Morning';
      if (s.contains('afternoon')) return 'Afternoon';
      if (s.contains('evening')) return 'Evening';
      if (s.contains('night')) return 'Night';
    }

    final hourFromTime = _parseHour(time) ?? _parseHour(raw);
    if (hourFromTime != null) {
      return slotForHour(hourFromTime);
    }

    return 'Morning';
  }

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
    this.remainingStock = 0,
    this.totalStock = 0,
    this.colorValue = 0xFF2563EB,
    this.pharmacyPhone = '',
  });

  factory MedicineModel.fromJson(Map<String, dynamic> json) {
    final rawSlot = json['slot']?.toString();
    final rawTime = json['time']?.toString() ?? '8:00 AM';
    final parsedTime = parseTimeFromLabel(rawSlot ?? '');
    final resolvedTime = (rawTime == '8:00 AM' || rawTime == '08:00 AM')
        ? (parsedTime ?? rawTime)
        : rawTime;
    final resolvedSlot = normalizeSlot(rawSlot, time: resolvedTime);

    return MedicineModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Medication',
      dosage: json['dosage']?.toString() ?? '1 dose',
      time: resolvedTime,
      slot: resolvedSlot,
      forWhom: json['forWhom']?.toString() ?? 'All',
      memberId: json['memberId']?.toString(),
      instructions: json['instructions']?.toString() ?? 'Take with water',
      isTaken: json['isTaken'] == true || json['status'] == 'TAKEN',
      takenOn: json['takenOn']?.toString(),
      remainingStock: json['remainingStock'] is num
          ? (json['remainingStock'] as num).toInt()
          : int.tryParse(json['remainingStock']?.toString() ?? '0') ?? 0,
      totalStock: json['totalStock'] is num
          ? (json['totalStock'] as num).toInt()
          : int.tryParse(json['totalStock']?.toString() ?? '0') ?? 0,
      colorValue: json['colorValue'] is num
          ? (json['colorValue'] as num).toInt()
          : int.tryParse(json['colorValue']?.toString() ?? '0xFF2563EB') ??
                0xFF2563EB,
      pharmacyPhone: json['pharmacyPhone']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'time': time,
      'slot': normalizeSlot(slot, time: time),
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
    );
  }
}
