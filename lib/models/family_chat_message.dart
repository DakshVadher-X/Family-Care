class FamilyChatMessage {
  final String id;
  final String senderName;
  final String senderRole;
  final String text;
  final DateTime timestamp;
  final bool isMe;
  final String? quickTag;

  const FamilyChatMessage({
    required this.id,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.timestamp,
    required this.isMe,
    this.quickTag,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'senderName': senderName,
    'senderRole': senderRole,
    'text': text,
    'timestamp': timestamp.toIso8601String(),
    'isMe': isMe,
    'quickTag': quickTag,
  };

  factory FamilyChatMessage.fromJson(Map<String, dynamic> json) =>
      FamilyChatMessage(
        id: json['id'] as String,
        senderName: json['senderName'] as String,
        senderRole: json['senderRole'] as String? ?? 'Member',
        text: json['text'] as String,
        timestamp: DateTime.parse(json['timestamp'] as String),
        isMe: json['isMe'] as bool? ?? false,
        quickTag: json['quickTag'] as String?,
      );

  FamilyChatMessage copyWith({
    String? id,
    String? senderName,
    String? senderRole,
    String? text,
    DateTime? timestamp,
    bool? isMe,
    String? quickTag,
  }) {
    return FamilyChatMessage(
      id: id ?? this.id,
      senderName: senderName ?? this.senderName,
      senderRole: senderRole ?? this.senderRole,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      isMe: isMe ?? this.isMe,
      quickTag: quickTag ?? this.quickTag,
    );
  }
}
