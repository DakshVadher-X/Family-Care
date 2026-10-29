class SupportTicketModel {
  final String id;
  final String userName;
  final String userEmail;
  final String category;
  final String priority;
  final String subject;
  final String description;
  final String status;
  final DateTime createdAt;

  const SupportTicketModel({
    required this.id,
    required this.userName,
    required this.userEmail,
    required this.category,
    required this.priority,
    required this.subject,
    required this.description,
    this.status = 'OPEN',
    required this.createdAt,
  });

  factory SupportTicketModel.fromJson(Map<String, dynamic> json) {
    return SupportTicketModel(
      id:
          json['id']?.toString() ??
          'ticket-${DateTime.now().millisecondsSinceEpoch}',
      userName: json['userName']?.toString() ?? 'Family User',
      userEmail: json['userEmail']?.toString() ?? '',
      category: json['category']?.toString() ?? 'General Help',
      priority: json['priority']?.toString() ?? 'Medium',
      subject: json['subject']?.toString() ?? 'Support Request',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? 'OPEN',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userName': userName,
      'userEmail': userEmail,
      'category': category,
      'priority': priority,
      'subject': subject,
      'description': description,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
