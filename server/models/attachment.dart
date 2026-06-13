/// هذا الملف يمثل المرفق المرتبط باليومية.
class Attachment {
  Attachment({
    required this.id,
    required this.journalId,
    required this.fileName,
    required this.filePath,
    required this.fileType,
    required this.fileSize,
    required this.uploadedAt,
    required this.uploadedBy,
  });

  final String id;
  final String journalId;
  final String fileName;
  final String filePath;
  final String? fileType;
  final int? fileSize;
  final DateTime uploadedAt;
  final String? uploadedBy;

  /// يبني كائن Attachment من بيانات قاعدة البيانات.
  factory Attachment.fromMap(Map<String, dynamic> map) {
    return Attachment(
      id: map['id'].toString(),
      journalId: map['journal_id'].toString(),
      fileName: map['file_name'].toString(),
      filePath: map['file_path'].toString(),
      fileType: map['file_type']?.toString(),
      fileSize: (map['file_size'] as num?)?.toInt(),
      uploadedAt: _parseDateTime(map['uploaded_at']),
      uploadedBy: map['uploaded_by']?.toString(),
    );
  }

  /// يحول الكائن إلى JSON جاهز للإرجاع.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'journalId': journalId,
      'fileName': fileName,
      'filePath': filePath,
      'fileType': fileType,
      'fileSize': fileSize,
      'uploadedAt': uploadedAt.toIso8601String(),
      'uploadedBy': uploadedBy,
    };
  }

  /// يحول القيمة إلى DateTime بشكل آمن.
  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    return DateTime.parse(value.toString());
  }
}
