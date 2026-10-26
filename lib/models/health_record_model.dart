class HealthRecordModel {
  final String id;
  final String title;
  final String category; // 'Prescriptions', 'Lab Reports', 'Discharge Summaries', 'Vaccine Cards'
  final String date;
  final String fileSize;
  final String memberName;
  final String doctorNotes;
  final String fileType; // 'PDF', 'JPG', 'PNG'
  final String? localPath;

  const HealthRecordModel({
    required this.id,
    required this.title,
    required this.category,
    required this.date,
    required this.fileSize,
    required this.memberName,
    this.doctorNotes = 'Verified by clinical physician.',
    this.fileType = 'PDF',
    this.localPath,
  });

  factory HealthRecordModel.fromJson(Map<String, dynamic> json) {
    return HealthRecordModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Medical Document',
      category: json['category']?.toString() ?? 'Lab Reports',
      date: json['date']?.toString() ?? 'Today',
      fileSize: json['fileSize']?.toString() ?? '1.2 MB',
      memberName: json['memberName']?.toString() ?? 'Family Member',
      doctorNotes: json['doctorNotes']?.toString() ?? 'Verified document.',
      fileType: json['fileType']?.toString() ?? 'PDF',
      localPath: json['localPath']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'date': date,
      'fileSize': fileSize,
      'memberName': memberName,
      'doctorNotes': doctorNotes,
      'fileType': fileType,
      'localPath': localPath,
    };
  }

  HealthRecordModel copyWith({
    String? id,
    String? title,
    String? category,
    String? date,
    String? fileSize,
    String? memberName,
    String? doctorNotes,
    String? fileType,
    String? localPath,
  }) {
    return HealthRecordModel(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      date: date ?? this.date,
      fileSize: fileSize ?? this.fileSize,
      memberName: memberName ?? this.memberName,
      doctorNotes: doctorNotes ?? this.doctorNotes,
      fileType: fileType ?? this.fileType,
      localPath: localPath ?? this.localPath,
    );
  }
}
