import 'attachment_model.dart';

/// هذا الموديل يمثل اليومية المالية كاملة.
class JournalModel {
  JournalModel({
    required this.id,
    required this.fiscalYear,
    required this.month,
    required this.documentTitle,
    required this.journalNumber,
    required this.documentType,
    required this.documentNumber,
    required this.documentDate,
    required this.amount,
    required this.details,
    required this.createdAt,
    required this.createdBy,
    required this.attachments,
  });

  final String id;
  final int fiscalYear;
  final int month;
  final String documentTitle;
  final int journalNumber;
  final String documentType;
  final String documentNumber;
  final String documentDate;
  final double amount;
  final String details;
  final String createdAt;
  final String createdBy;
  final List<AttachmentModel> attachments;

  /// يبني اليومية من JSON.
  factory JournalModel.fromJson(Map<String, dynamic> json) {
    final attachmentsJson = json['attachments'];

    return JournalModel(
      id: json['id']?.toString() ?? '',
      fiscalYear: int.tryParse(json['fiscalYear']?.toString() ?? '') ?? 0,
      month: int.tryParse(json['month']?.toString() ?? '') ?? 0,
      documentTitle: json['documentTitle']?.toString() ?? '',
      journalNumber: int.tryParse(json['journalNumber']?.toString() ?? '') ?? 0,
      documentType: json['documentType']?.toString() ?? '',
      documentNumber: json['documentNumber']?.toString() ?? '',
      documentDate: json['documentDate']?.toString() ?? '',
      amount: double.tryParse(json['amount']?.toString() ?? '') ?? 0,
      details: json['details']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      createdBy: json['createdBy']?.toString() ?? '',
      attachments: attachmentsJson is List
          ? attachmentsJson
                .map((item) => AttachmentModel.fromJson(item))
                .toList()
          : <AttachmentModel>[],
    );
  }

  /// يرجع body جاهز لإنشاء أو تحديث اليومية.
  Map<String, dynamic> toRequestBody() {
    return {
      'fiscalYear': fiscalYear,
      'month': month,
      'documentTitle': documentTitle,
      'journalNumber': journalNumber,
      'documentType': documentType,
      'documentNumber': documentNumber,
      'documentDate': documentDate,
      'amount': amount,
      'details': details,
    };
  }

  /// يبني نسخة جديدة من اليومية مع تغييرات محددة.
  JournalModel copyWith({
    String? id,
    int? fiscalYear,
    int? month,
    String? documentTitle,
    int? journalNumber,
    String? documentType,
    String? documentNumber,
    String? documentDate,
    double? amount,
    String? details,
    String? createdAt,
    String? createdBy,
    List<AttachmentModel>? attachments,
  }) {
    return JournalModel(
      id: id ?? this.id,
      fiscalYear: fiscalYear ?? this.fiscalYear,
      month: month ?? this.month,
      
      documentTitle: documentTitle ?? this.documentTitle,
      journalNumber: journalNumber ?? this.journalNumber,
      documentType: documentType ?? this.documentType,
      documentNumber: documentNumber ?? this.documentNumber,
      documentDate: documentDate ?? this.documentDate,
      amount: amount ?? this.amount,
      details: details ?? this.details,
      createdAt: createdAt ?? this.createdAt,
      createdBy: createdBy ?? this.createdBy,
      attachments: attachments ?? this.attachments,
    );
  }

  /// ترجع يومية فارغة كنقطة بداية لنموذج الإضافة.
  factory JournalModel.empty() {
    final now = DateTime.now();
    return JournalModel(
      id: '',
      fiscalYear: now.year,
      month: now.month,
      documentTitle: '',
      journalNumber: 0,
      documentType: 'مستند صرف',
      documentNumber: '',
      documentDate:
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      amount: 0,
      details: '',
      createdAt: '',
      createdBy: '',
      attachments: const [],
    );
  }
}
