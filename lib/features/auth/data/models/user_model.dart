class UserModel {
  final String id;
  final String name;
  final String email;
  final String role; // 'FAMILY_ADMIN', 'FAMILY_MEMBER', 'CAREGIVER'
  final String? sessionToken;
  final String? avatarUrl;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.sessionToken,
    this.avatarUrl,
  });

  /// Whether this user has administrative authority to manage the family group.
  bool get canManageFamily =>
      role.trim().toUpperCase() == 'FAMILY_ADMIN' ||
      role.trim().toUpperCase() == 'ADMIN';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Family User',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'FAMILY_ADMIN',
      sessionToken:
          json['sessionToken']?.toString() ?? json['token']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'sessionToken': sessionToken,
      'avatarUrl': avatarUrl,
    };
  }

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? role,
    String? sessionToken,
    String? avatarUrl,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      sessionToken: sessionToken ?? this.sessionToken,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}
