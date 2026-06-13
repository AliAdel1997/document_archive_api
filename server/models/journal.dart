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
    this.attachments = const [],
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
  final List<Attachment> attachments;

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
      attachments: attachments,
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
      'attachments': attachments.map((item) => item.toJson()).toList(),
    };
  }

  /// يحول القيمة إلى DateTime بشكل آمن.
  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    return DateTime.parse(value.toString());
  }

  /// يحول القيم الرقمية القادمة من PostgreSQL إلى رقم صالح.
  static num _parseNum(dynamic value) {
    if (value is num) {
      return value;
    }

    return num.parse(value.toString());
  }
}
