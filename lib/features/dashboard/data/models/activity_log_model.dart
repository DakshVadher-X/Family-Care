class ActivityLogModel {
  final String id;
  final String title;
  final String description;
  final String actorName; // 'Caregiver Maria', 'Grandma Rose', 'System'
  final String targetMember; // 'Grandma Rose', 'David Miller', etc.
  final String
  type; // 'MEDICINE', 'VITALS', 'APPOINTMENT', 'CHECKIN', 'EMERGENCY'
  final DateTime timestamp;

  const ActivityLogModel({
    required this.id,
    required this.title,
    required this.description,
    required this.actorName,
    required this.targetMember,
    required this.type,
    required this.timestamp,
  });

  factory ActivityLogModel.fromJson(Map<String, dynamic> json) {
    return ActivityLogModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Activity',
      description: json['description']?.toString() ?? '',
      actorName: json['actorName']?.toString() ?? 'FamilyCare Vault',
      targetMember: json['targetMember']?.toString() ?? 'All',
      type: json['type']?.toString() ?? 'MEDICINE',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'actorName': actorName,
      'targetMember': targetMember,
      'type': type,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
