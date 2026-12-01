/// يمثل عملية مسجلة في سجل التدقيق.
class AuditLogModel {
  AuditLogModel({
    required this.id,
    required this.userId,
    required this.username,
    required this.fullName,
    required this.action,
    required this.tableName,
    required this.recordId,
    required this.description,
    required this.createdAt,
    this.oldValues = const {},
    this.newValues = const {},
    this.ipAddress = '',
  });

  final String id;
  final String userId;
  final String username;
  final String fullName;
  final String action;
  final String tableName;
  final String recordId;
  final String description;
  final String createdAt;

  /// الحقول قبل التغيير (فارغة إذا العملية ما بيها تفاصيل).
  final Map<String, dynamic> oldValues;

  /// الحقول بعد التغيير (للإنشاء: كل القيم الأولى).
  final Map<String, dynamic> newValues;

  /// عنوان الجهاز اللي نفذ العملية (فارغ للسجلات القديمة).
  final String ipAddress;

  /// هل العملية بيها تفاصيل حقول نقدر نعرضها؟
  bool get hasChanges => oldValues.isNotEmpty || newValues.isNotEmpty;

  /// أسماء كل الحقول المذكورة بالتغيير، بدون تكرار وبترتيب ثابت.
  List<String> get changedFields =>
      {...newValues.keys, ...oldValues.keys}.toList();

  /// اسم المستخدم للعرض: الاسم الكامل إذا موجود، وإلا اسم الدخول.
  String get displayUser {
    if (fullName.isNotEmpty) return fullName;
    if (username.isNotEmpty) return username;
    return 'غير معروف';
  }

  factory AuditLogModel.fromJson(Map<String, dynamic> json) {
    return AuditLogModel(
      id: json['id']?.toString() ?? '',
      userId: json['userId']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      action: json['action']?.toString() ?? '',
      tableName: json['tableName']?.toString() ?? '',
      recordId: json['recordId']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      oldValues: _asMap(json['oldValues']),
      newValues: _asMap(json['newValues']),
      ipAddress: json['ipAddress']?.toString() ?? '',
    );
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }
}

/// نتيجة صفحة واحدة من سجل العمليات.
class PaginatedAuditLogs {
  PaginatedAuditLogs({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<AuditLogModel> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory PaginatedAuditLogs.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'];
    final pagination = json['pagination'] as Map<String, dynamic>?;

    return PaginatedAuditLogs(
      items: itemsJson is List
          ? itemsJson.map((item) => AuditLogModel.fromJson(item)).toList()
          : <AuditLogModel>[],
      page: int.tryParse(pagination?['page']?.toString() ?? '') ?? 1,
      pageSize: int.tryParse(pagination?['pageSize']?.toString() ?? '') ?? 30,
      total: int.tryParse(pagination?['total']?.toString() ?? '') ?? 0,
      totalPages:
          int.tryParse(pagination?['totalPages']?.toString() ?? '') ?? 0,
    );
  }
}
