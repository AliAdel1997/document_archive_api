import 'attachment.dart';

/// هذا الملف يمثل اليومية المالية مع إمكانية إرفاق المرفقات.
class Journal {
  Journal({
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
    required this.deletedAt,
    required this.deletedBy,
    this.attachments = const [],
    this.classificationId,
    this.classificationCode,
    this.classificationName,
    this.bankId,
    this.bankCode,
    this.bankName,
    this.chequeNumber,
    this.chequeDate,
  });

  final String id;
  final int fiscalYear;
  final int month;
  final String documentTitle;
  final int journalNumber;
  final String documentType;
  final String documentNumber;
  final DateTime documentDate;
  final num amount;
  final String? details;
  final DateTime createdAt;
  final String? createdBy;
  final DateTime? deletedAt;
  final String? deletedBy;
  final List<Attachment> attachments;

  // التبويب والمصرف (اختياريان). الرمز والاسم يأتيان من LEFT JOIN
  // حتى تعرضهما الواجهة دون طلب إضافي لكل مستند.
  final String? classificationId;
  final String? classificationCode;
  final String? classificationName;
  final String? bankId;
  final String? bankCode;
  final String? bankName;

  // بيانات الصك (لمستند الصرف فقط).
  final String? chequeNumber;
  final DateTime? chequeDate;

  /// يبني كائن Journal من بيانات قاعدة البيانات.
  factory Journal.fromMap(
    Map<String, dynamic> map, {
    List<Attachment> attachments = const [],
  }) {
    return Journal(
      id: map['id'].toString(),
      fiscalYear: (map['fiscal_year'] as num).toInt(),
      month: (map['month'] as num).toInt(),
      documentTitle: map['document_title']?.toString() ?? '',
      journalNumber: (map['journal_number'] as num).toInt(),
      documentType: map['document_type'].toString(),
      documentNumber: map['document_number'].toString(),
      documentDate: _parseDateTime(map['document_date']),
      amount: _parseNum(map['amount']),
      details: map['details']?.toString(),
      createdAt: _parseDateTime(map['created_at']),
      createdBy: map['created_by']?.toString(),
      deletedAt: _parseNullableDateTime(map['deleted_at']),
      deletedBy: map['deleted_by']?.toString(),
      attachments: attachments,
      classificationId: map['classification_id']?.toString(),
      classificationCode: map['classification_code']?.toString(),
      classificationName: map['classification_name']?.toString(),
      bankId: map['bank_id']?.toString(),
      bankCode: map['bank_code']?.toString(),
      bankName: map['bank_name']?.toString(),
      chequeNumber: map['cheque_number']?.toString(),
      chequeDate: _parseNullableDateTime(map['cheque_date']),
    );
  }

  /// يحول الكائن إلى JSON جاهز للإرجاع.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fiscalYear': fiscalYear,
      'month': month,
      'journalNumber': journalNumber,
      'documentTitle': documentTitle,
      'documentType': documentType,
      'documentNumber': documentNumber,
      'documentDate': documentDate.toIso8601String().split('T').first,
      'amount': amount,
      'details': details,
      'createdAt': createdAt.toIso8601String(),
      'createdBy': createdBy,
      'deletedAt': deletedAt?.toIso8601String(),
      'deletedBy': deletedBy,
      'attachments': attachments.map((item) => item.toJson()).toList(),
      'classificationId': classificationId,
      'classificationCode': classificationCode,
      'classificationName': classificationName,
      'bankId': bankId,
      'bankCode': bankCode,
      'bankName': bankName,
      'chequeNumber': chequeNumber,
      'chequeDate': chequeDate?.toIso8601String().split('T').first,
    };
  }

  /// يحول القيمة إلى DateTime بشكل آمن.
  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    return DateTime.parse(value.toString());
  }

  static DateTime? _parseNullableDateTime(dynamic value) {
    if (value == null) {
      return null;
    }
    return _parseDateTime(value);
  }

  /// يحول القيم الرقمية القادمة من PostgreSQL إلى رقم صالح.
  static num _parseNum(dynamic value) {
    if (value is num) {
      return value;
    }

    return num.parse(value.toString());
  }
}
