/// هذا الموديل يمثل مرفق اليومية.
class AttachmentModel {
  AttachmentModel({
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
  final String fileType;
  final int fileSize;
  final String uploadedAt;
  final String uploadedBy;

  /// يبني المرفق من JSON.
  factory AttachmentModel.fromJson(Map<String, dynamic> json) {
    return AttachmentModel(
      id: json['id']?.toString() ?? '',
      journalId: json['journalId']?.toString() ?? '',
      fileName: json['fileName']?.toString() ?? '',
      filePath: json['filePath']?.toString() ?? '',
      fileType: json['fileType']?.toString() ?? '',
      fileSize: int.tryParse(json['fileSize']?.toString() ?? '') ?? 0,
      uploadedAt: json['uploadedAt']?.toString() ?? '',
      uploadedBy: json['uploadedBy']?.toString() ?? '',
    );
  }
}
