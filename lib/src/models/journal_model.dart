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
    required this.deletedAt,
    required this.deletedBy,
    required this.attachments,
    int? attachmentsCount,
    this.classificationId,
    this.classificationCode = '',
    this.classificationName = '',
    this.bankId,
    this.bankCode = '',
    this.bankName = '',
    this.chequeNumber = '',
    this.chequeDate = '',
  }) : attachmentsCount = attachmentsCount ?? attachments.length;

  /// التبويب والمصرف (اختياريان). null = بدون.
  final String? classificationId;
  final String classificationCode;
  final String classificationName;
  final String? bankId;
  final String bankCode;
  final String bankName;

  String get classificationLabel => classificationName.isEmpty
      ? ''
      : (classificationCode.isEmpty
            ? classificationName
            : '$classificationCode - $classificationName');

  String get bankLabel => bankName;

  /// نوع المستند الذي يحمل بيانات صك (يطابق الثابت في الخادم).
  static const String paymentType = 'مستند صرف';

  bool get isPayment => documentType == paymentType;

  /// بيانات الصك (لمستند الصرف فقط). نص فارغ = لا يوجد صك.
  final String chequeNumber;
  final String chequeDate;

  bool get hasCheque => chequeNumber.isNotEmpty;

  /// قيمة حارسة لـ copyWith: تفرّق بين "لم يُمرَّر" و"مُرِّر null".
  static const Object _unset = Object();

  /// عدد المرفقات. في القائمة يأتي من الخادم كرقم بدون تحميل المرفقات نفسها.
  final int attachmentsCount;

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
  final String deletedAt;
  final String deletedBy;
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
      deletedAt: json['deletedAt']?.toString() ?? '',
      deletedBy: json['deletedBy']?.toString() ?? '',
      attachments: attachmentsJson is List
          ? attachmentsJson
                .map((item) => AttachmentModel.fromJson(item))
                .toList()
          : <AttachmentModel>[],
      attachmentsCount: int.tryParse(
        json['attachmentsCount']?.toString() ?? '',
      ),
      classificationId: _nullIfEmpty(json['classificationId']),
      classificationCode: json['classificationCode']?.toString() ?? '',
      classificationName: json['classificationName']?.toString() ?? '',
      bankId: _nullIfEmpty(json['bankId']),
      bankCode: json['bankCode']?.toString() ?? '',
      bankName: json['bankName']?.toString() ?? '',
      chequeNumber: json['chequeNumber']?.toString() ?? '',
      chequeDate: json['chequeDate']?.toString() ?? '',
    );
  }

  static String? _nullIfEmpty(dynamic value) {
    final text = value?.toString() ?? '';
    return text.isEmpty ? null : text;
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
      'classificationId': classificationId,
      'bankId': bankId,
      // لغير الصرف نرسل فارغاً؛ والخادم يمسحها على أي حال.
      'chequeNumber': isPayment ? chequeNumber : '',
      'chequeDate': isPayment ? chequeDate : '',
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
    String? deletedAt,
    String? deletedBy,
    List<AttachmentModel>? attachments,
    // Object? بدل String? مع قيمة افتراضية حارسة: بنمط "?? this.x" المعتاد
    // لا يمكن مسح القيمة، لأن copyWith(bankId: null) سيُبقي القيمة القديمة.
    Object? classificationId = _unset,
    Object? bankId = _unset,
    String? chequeNumber,
    String? chequeDate,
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
      deletedAt: deletedAt ?? this.deletedAt,
      deletedBy: deletedBy ?? this.deletedBy,
      attachments: attachments ?? this.attachments,
      attachmentsCount: attachmentsCount,
      classificationId: identical(classificationId, _unset)
          ? this.classificationId
          : classificationId as String?,
      classificationCode: classificationCode,
      classificationName: classificationName,
      bankId: identical(bankId, _unset) ? this.bankId : bankId as String?,
      bankCode: bankCode,
      bankName: bankName,
      chequeNumber: chequeNumber ?? this.chequeNumber,
      chequeDate: chequeDate ?? this.chequeDate,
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
      deletedAt: '',
      deletedBy: '',
      attachments: const [],
    );
  }
}
