import 'package:postgres/postgres.dart';

import '../database/database.dart';
import '../models/audit_log.dart';
import '../utils/response_helper.dart';
import '../utils/validators.dart';

/// يحتوي على منطق قراءة سجل العمليات للمدير.
class AuditLogService {
  AuditLogService({Database? database}) : _database = database ?? Database.instance;

  final Database _database;

  Future<Map<String, dynamic>> getAuditLogs(
    Map<String, String> queryParameters,
  ) async {
    final search = queryParameters['search']?.trim();
    final action = queryParameters['action']?.trim();
    final page = int.tryParse(queryParameters['page'] ?? '') ?? 1;
    final pageSize = int.tryParse(queryParameters['pageSize'] ?? '') ?? 30;
    final safePage = page < 1 ? 1 : page;
    final safePageSize = pageSize < 1 ? 30 : (pageSize > 100 ? 100 : pageSize);
    final whereClauses = <String>[];
    final parameters = <String, dynamic>{};

    if (search != null && search.isNotEmpty) {
      whereClauses.add('''
        (
          COALESCE(a.description, '') ILIKE @search
          OR COALESCE(a.action, '') ILIKE @search
          OR COALESCE(a.table_name, '') ILIKE @search
          OR COALESCE(u.username, '') ILIKE @search
          OR COALESCE(u.full_name, '') ILIKE @search
          OR COALESCE(a.ip_address, '') ILIKE @search
        )
        ''');
      parameters['search'] = '%$search%';
    }

    if (action != null && action.isNotEmpty) {
      whereClauses.add('a.action = @action');
      parameters['action'] = action;
    }

    // التواريخ تنرسل كلحظة كاملة بصيغة ISO 8601 (الأفضل بتوقيت UTC)،
    // لأن السيرفر ما يعرف توقيت جهاز المستخدم. الواجهة تحسب بداية ونهاية
    // اليوم حسب توقيتها وترسلهم.
    // from شامل، to غير شامل: [from, to)
    final from = _parseDateParam(queryParameters, 'from');
    if (from != null) {
      whereClauses.add('a.created_at >= @from');
      parameters['from'] = from;
    }

    final to = _parseDateParam(queryParameters, 'to');
    if (to != null) {
      whereClauses.add('a.created_at < @to');
      parameters['to'] = to;
    }

    if (from != null && to != null && !from.isBefore(to)) {
      throw const ApiException(
        message: 'تاريخ البداية لازم يكون قبل تاريخ النهاية',
      );
    }

    final userId = _parseUuidParam(queryParameters, 'userId');
    if (userId != null) {
      whereClauses.add('a.user_id = @user_id');
      parameters['user_id'] = userId;
    }

    // سجل عنصر واحد (مثلاً كل تاريخ يومية معينة).
    final recordId = _parseUuidParam(queryParameters, 'recordId');
    if (recordId != null) {
      whereClauses.add('a.record_id = @record_id');
      parameters['record_id'] = recordId;
    }

    final tableName = queryParameters['tableName']?.trim();
    if (tableName != null && tableName.isNotEmpty) {
      whereClauses.add('a.table_name = @table_name');
      parameters['table_name'] = tableName;
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';

    final countResult = await _database.connection.execute(
      Sql.named('''
        SELECT COUNT(*) AS total
        FROM audit_logs a
        LEFT JOIN users u ON u.id = a.user_id
        $whereSql
        '''),
      parameters: parameters,
    );

    final total = (countResult.first.toColumnMap()['total'] as num).toInt();

    final rows = await _database.connection.execute(
      Sql.named('''
        SELECT
          a.id,
          a.user_id,
          COALESCE(u.username, '') AS username,
          COALESCE(u.full_name, '') AS full_name,
          a.action,
          COALESCE(a.table_name, '') AS table_name,
          a.record_id,
          COALESCE(a.description, '') AS description,
          a.created_at,
          a.old_values,
          a.new_values,
          a.ip_address
        FROM audit_logs a
        LEFT JOIN users u ON u.id = a.user_id
        $whereSql
        ORDER BY a.created_at DESC
        LIMIT @limit
        OFFSET @offset
        '''),
      parameters: {
        ...parameters,
        'limit': safePageSize,
        'offset': (safePage - 1) * safePageSize,
      },
    );

    return {
      'items': rows
          .map((row) => AuditLog.fromMap(row.toColumnMap()).toJson())
          .toList(),
      'pagination': {
        'page': safePage,
        'pageSize': safePageSize,
        'total': total,
        'totalPages': total == 0 ? 0 : (total / safePageSize).ceil(),
      },
    };
  }

  /// يقرأ تاريخ من الطلب، ويرمي 400 إذا كان مكتوب بس غلط
  /// (أحسن من ما نتجاهله ونرجع نتائج غير المطلوبة بدون ما يدري المستخدم).
  DateTime? _parseDateParam(Map<String, String> query, String key) {
    final raw = query[key]?.trim();
    if (raw == null || raw.isEmpty) return null;

    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw ApiException(message: 'قيمة $key ليست تاريخاً صالحاً');
    }
    // created_at مخزون بتوقيت UTC، فنوحّد المقارنة عليه.
    return parsed.toUtc();
  }

  /// يقرأ معرّف UUID من الطلب، ويرمي 400 إذا كان غير صالح
  /// (بدل ما يوصل لـ postgres ويطلع خطأ 500).
  String? _parseUuidParam(Map<String, String> query, String key) {
    final raw = query[key]?.trim();
    if (raw == null || raw.isEmpty) return null;

    if (!Validators.isUuid(raw)) {
      throw ApiException(message: 'قيمة $key غير صالحة');
    }
    return raw;
  }
}
