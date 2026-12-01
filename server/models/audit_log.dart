import 'dart:convert';

/// يمثل سجل عملية واحدة داخل النظام.
class AuditLog {
  AuditLog({
    required this.id,
    required this.userId,
    required this.username,
    required this.fullName,
    required this.action,
    required this.tableName,
    required this.recordId,
    required this.description,
    required this.createdAt,
    this.oldValues,
    this.newValues,
    this.ipAddress,
  });

  final String id;
  final String userId;
  final String username;
  final String fullName;
  final String action;
  final String tableName;
  final String recordId;
  final String description;
  final DateTime createdAt;

  /// الحقول قبل التغيير (للتعديل)، أو null إذا ماكو.
  final Map<String, dynamic>? oldValues;

  /// الحقول بعد التغيير (للإنشاء والتعديل)، أو null إذا ماكو.
  final Map<String, dynamic>? newValues;

  /// عنوان الجهاز اللي نفذ العملية، أو null للسجلات القديمة.
  final String? ipAddress;

  factory AuditLog.fromMap(Map<String, dynamic> map) {
    return AuditLog(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      username: map['username']?.toString() ?? '',
      fullName: map['full_name']?.toString() ?? '',
      action: map['action']?.toString() ?? '',
      tableName: map['table_name']?.toString() ?? '',
      recordId: map['record_id']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      createdAt: _parseDateTime(map['created_at']),
      oldValues: _parseJsonMap(map['old_values']),
      newValues: _parseJsonMap(map['new_values']),
      ipAddress: map['ip_address']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'username': username,
      'fullName': fullName,
      'action': action,
      'tableName': tableName,
      'recordId': recordId,
      'description': description,
      'createdAt': createdAt.toIso8601String(),
      'oldValues': oldValues,
      'newValues': newValues,
      'ipAddress': ipAddress,
    };
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    return DateTime.parse(value.toString());
  }

  /// مكتبة postgres ترجع JSONB كـ Map عادةً، بس نقبل النص احتياطاً.
  static Map<String, dynamic>? _parseJsonMap(dynamic value) {
    if (value == null) return null;
    if (value is Map) return Map<String, dynamic>.from(value);
    final decoded = jsonDecode(value.toString());
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }
}
