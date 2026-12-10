class EmergencyContactModel {
  final String id;
  final String name;
  final String phoneNumber;
  final String relation;
  final bool isPrimary;

  const EmergencyContactModel({
    required this.id,
    required this.name,
    required this.phoneNumber,
    this.relation = 'Emergency Contact',
    this.isPrimary = false,
  });

  factory EmergencyContactModel.fromJson(Map<String, dynamic> json) {
    return EmergencyContactModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Emergency Contact',
      phoneNumber: json['phoneNumber']?.toString() ?? '',
      relation: json['relation']?.toString() ?? 'Emergency Contact',
      isPrimary: json['isPrimary'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phoneNumber': phoneNumber,
    'relation': relation,
    'isPrimary': isPrimary,
  };

  EmergencyContactModel copyWith({
    String? id,
    String? name,
    String? phoneNumber,
    String? relation,
    bool? isPrimary,
  }) {
    return EmergencyContactModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      relation: relation ?? this.relation,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}
