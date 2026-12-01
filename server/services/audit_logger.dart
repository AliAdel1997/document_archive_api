import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../middlewares/request_context.dart';

/// نقطة واحدة لكتابة سجل الحركات من كل الخدمات.
class AuditLogger {
  const AuditLogger({Uuid uuid = const Uuid()}) : _uuid = uuid;

  final Uuid _uuid;

  /// [session] ممكن يكون معاملة (transaction) أو الاتصال العادي،
  /// حتى ينحفظ السجل ضمن نفس المعاملة وينلغي وياها إذا فشلت.
  Future<void> log(
    Session session, {
    required String? userId,
    required String action,
    required String tableName,
    String? recordId,
    required String description,
    Map<String, dynamic>? oldValues,
    Map<String, dynamic>? newValues,
    String? ipAddress,
  }) async {
    await session.execute(
      Sql.named('''
        INSERT INTO audit_logs (
          id, user_id, action, table_name, record_id, description,
          old_values, new_values, ip_address
        ) VALUES (
          @id, @user_id, @action, @table_name, @record_id, @description,
          CAST(@old_values AS JSONB), CAST(@new_values AS JSONB), @ip_address
        )
        '''),
      parameters: {
        'id': _uuid.v4(),
        'user_id': userId,
        'action': action,
        'table_name': tableName,
        'record_id': recordId,
        'description': description,
        'old_values': _toJson(oldValues),
        'new_values': _toJson(newValues),
        // إذا ما انمرر IP صريح، ناخذه من سياق الطلب الحالي تلقائياً.
        'ip_address': ipAddress ?? RequestContext.ipAddress,
      },
    );
  }

  /// يقارن الصف قبل التعديل [before] بالقيم الجديدة [after]،
  /// ويرجع الحقول اللي تغيّرت بس (القديم والجديد).
  ///
  /// المقارنة على [after] فقط: الحقل اللي ما موجود بالقيم الجديدة ما يتقارن.
  static ({Map<String, dynamic> oldValues, Map<String, dynamic> newValues})
  diff(Map<String, dynamic> before, Map<String, dynamic> after) {
    final oldValues = <String, dynamic>{};
    final newValues = <String, dynamic>{};

    for (final entry in after.entries) {
      final newValue = comparable(entry.value);
      var oldValue = comparable(before[entry.key]);
      // حتى ينحفظ المبلغ القديم رقم مثل الجديد، مو نص "500000.00".
      if (newValue is num && oldValue is String) {
        oldValue = comparable(num.tryParse(oldValue)) ?? oldValue;
      }

      if (!_sameValue(oldValue, newValue)) {
        oldValues[entry.key] = oldValue;
        newValues[entry.key] = newValue;
      }
    }

    return (oldValues: oldValues, newValues: newValues);
  }

  /// يوحّد شكل القيمة قبل المقارنة والتخزين:
  /// - التاريخ بدون وقت يصير "yyyy-MM-dd" (عمود DATE يرجع UTC والطلب محلي).
  /// - النص الفارغ يصير null.
  /// - الأنواع غير المعروفة (مثل UUID) تصير نص.
  static dynamic comparable(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) {
      final isDateOnly =
          value.hour == 0 &&
          value.minute == 0 &&
          value.second == 0 &&
          value.millisecond == 0;
      if (!isDateOnly) return value.toIso8601String();
      final month = value.month.toString().padLeft(2, '0');
      final day = value.day.toString().padLeft(2, '0');
      return '${value.year}-$month-$day';
    }
    // 500000.0 → 500000، حتى ما يطلع المبلغ بشكلين مختلفين بالسجل.
    if (value is double &&
        value.isFinite &&
        value == value.truncateToDouble()) {
      return value.toInt();
    }
    if (value is num || value is bool) return value;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// NUMERIC يرجع من postgres كنص ("500000.00")، فإذا طرف رقم والثاني نص
  /// نحول النص لرقم. ما نحول نص ↔ نص حتى ما يصير "0012" يساوي "12".
  static bool _sameValue(dynamic a, dynamic b) {
    if (a is num && b is String) return a == num.tryParse(b);
    if (a is String && b is num) return num.tryParse(a) == b;
    return a == b;
  }

  /// يحول الخريطة إلى نص JSON، ويحول التواريخ إلى نص لأن jsonEncode ما يعرفها.
  String? _toJson(Map<String, dynamic>? values) {
    if (values == null || values.isEmpty) return null;
    return jsonEncode(
      values,
      toEncodable: (value) =>
          value is DateTime ? value.toIso8601String() : value.toString(),
    );
  }
}