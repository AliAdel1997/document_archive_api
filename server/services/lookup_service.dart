import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../utils/response_helper.dart';
import 'audit_logger.dart';

/// يصف قائمة مرجعية واحدة (تبويبات، مصارف، ...).
///
/// الفكرة: القائمتان متطابقتان تقريباً في الشكل (رمز + اسم + فعال)،
/// فبدلاً من كتابة الخدمة والمسارات مرتين نكتبها مرة واحدة وتُضبط بهذا الكائن.
/// إضافة قائمة ثالثة مستقبلاً = إنشاء LookupConfig جديد فقط.
class LookupConfig {
  const LookupConfig({
    required this.table,
    required this.journalColumn,
    required this.entityLabel,
    required this.codeLabel,
    required this.codeRequired,
    required this.uniqueByCode,
    required this.maxCodeLength,
  });

  /// اسم الجدول. يُدرج في SQL كنص، وهذا آمن فقط لأنه ثابت في الكود
  /// وليس قادماً من المستخدم أبداً.
  final String table;

  /// العمود المرتبط في جدول journals.
  final String journalColumn;

  /// اسم العنصر للرسائل: "التبويب"، "المصرف".
  final String entityLabel;

  /// تسمية حقل الرمز: "رمز التبويب"، "رقم الحساب".
  final String codeLabel;

  final bool codeRequired;

  /// true: الرمز فريد (التبويب). false: الاسم فريد (المصرف).
  final bool uniqueByCode;

  final int maxCodeLength;

  static const classifications = LookupConfig(
    table: 'classifications',
    journalColumn: 'classification_id',
    entityLabel: 'التبويب',
    codeLabel: 'رمز التبويب',
    codeRequired: true,
    uniqueByCode: true,
    maxCodeLength: 50,
  );

  static const banks = LookupConfig(
    table: 'banks',
    journalColumn: 'bank_id',
    entityLabel: 'المصرف',
    codeLabel: 'رقم الحساب',
    codeRequired: false,
    uniqueByCode: false,
    maxCodeLength: 100,
  );
}

/// خدمة عامة لإدارة قائمة مرجعية واحدة.
class LookupService {
  LookupService(
    this.config, {
    Database? database,
    Uuid? uuid,
    AuditLogger? auditLogger,
  }) : _database = database ?? Database.instance,
       _uuid = uuid ?? const Uuid(),
       _auditLogger = auditLogger ?? const AuditLogger();

  final LookupConfig config;
  final Database _database;
  final Uuid _uuid;
  final AuditLogger _auditLogger;

  static const int _maxNameLength = 200;

  /// يرجع عناصر القائمة مع عدد المستندات المرتبطة بكل عنصر.
  Future<List<Map<String, dynamic>>> list({
    bool includeInactive = false,
    String? search,
  }) async {
    final where = <String>[if (!includeInactive) 'l.is_active = TRUE'];
    final parameters = <String, dynamic>{};

    final term = search?.trim();
    if (term != null && term.isNotEmpty) {
      where.add('''
        (
          normalize_ar(l.name) LIKE '%' || normalize_ar(@search) || '%'
          OR normalize_ar(COALESCE(l.code, '')) LIKE '%' || normalize_ar(@search) || '%'
        )
        ''');
      parameters['search'] = term
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';

    final result = await _database.connection.execute(
      Sql.named('''
        SELECT
          l.id,
          l.code,
          l.name,
          l.is_active,
          l.created_at,
          (
            SELECT COUNT(*) FROM journals j
            WHERE j.${config.journalColumn} = l.id
          ) AS usage_count
        FROM ${config.table} l
        $whereSql
        ORDER BY l.is_active DESC, l.code NULLS LAST, l.name
        '''),
      parameters: parameters,
    );

    return result.map((row) => _toJson(row.toColumnMap())).toList();
  }

  /// ينشئ عنصراً جديداً.
  Future<Map<String, dynamic>> create(
    Map<String, dynamic> body,
    String userId,
  ) async {
    final payload = _validate(body);
    final id = _uuid.v4();

    await _runTxGuardingDuplicates((session) async {
      await _ensureUnique(session, payload);

      await session.execute(
        Sql.named('''
          INSERT INTO ${config.table} (id, code, name, is_active, created_by)
          VALUES (@id, @code, @name, @is_active, @created_by)
          '''),
        parameters: {'id': id, ...payload, 'created_by': userId},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'CREATE',
        tableName: config.table,
        recordId: id,
        description: 'إضافة ${config.entityLabel}: ${_describe(payload)}',
      );
    });

    return getById(id);
  }

  /// يحدث عنصراً موجوداً.
  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> body,
    String userId,
  ) async {
    final payload = _validate(body);

    await _runTxGuardingDuplicates((session) async {
      await _ensureExists(session, id);
      await _ensureUnique(session, payload, excludeId: id);

      await session.execute(
        Sql.named('''
          UPDATE ${config.table}
          SET code = @code, name = @name, is_active = @is_active
          WHERE id = @id
          '''),
        parameters: {'id': id, ...payload},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'UPDATE',
        tableName: config.table,
        recordId: id,
        description: 'تعديل ${config.entityLabel}: ${_describe(payload)}'
            '${payload['is_active'] == true ? '' : ' (معطَّل)'}',
      );
    });

    return getById(id);
  }

  /// يحذف عنصراً غير مستخدم. المستخدم يُعطَّل بدلاً من حذفه.
  Future<void> delete(String id, String userId) async {
    await _database.connection.runTx((session) async {
      final row = await _ensureExists(session, id);

      final usage = await session.execute(
        Sql.named('''
          SELECT COUNT(*) AS total FROM journals
          WHERE ${config.journalColumn} = @id
          '''),
        parameters: {'id': id},
      );
      final usageCount = (usage.first.toColumnMap()['total'] as num).toInt();

      if (usageCount > 0) {
        throw ApiException(
          message:
              'لا يمكن حذف ${config.entityLabel} لأنه مرتبط بـ $usageCount مستند '
              '(بما فيها سلة المحذوفات). يمكنك تعطيله بدلاً من ذلك.',
          statusCode: 409,
        );
      }

      await session.execute(
        Sql.named('DELETE FROM ${config.table} WHERE id = @id'),
        parameters: {'id': id},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'DELETE',
        tableName: config.table,
        recordId: id,
        description: 'حذف ${config.entityLabel}: ${_describe(row)}',
      );
    });
  }

  Future<Map<String, dynamic>> getById(String id) async {
    final result = await _database.connection.execute(
      Sql.named('''
        SELECT l.id, l.code, l.name, l.is_active, l.created_at,
          (SELECT COUNT(*) FROM journals j WHERE j.${config.journalColumn} = l.id)
            AS usage_count
        FROM ${config.table} l
        WHERE l.id = @id
        '''),
      parameters: {'id': id},
    );

    if (result.isEmpty) {
      throw ApiException(
        message: '${config.entityLabel} غير موجود',
        statusCode: 404,
      );
    }

    return _toJson(result.first.toColumnMap());
  }

  /// تستخدمها خدمة اليوميات قبل ربط مستند بعنصر.
  ///
  /// - العنصر يجب أن يكون موجوداً.
  /// - ويجب أن يكون فعالاً، إلا إذا كان هو نفس القيمة الحالية للمستند:
  ///   تعديل مستند قديم مرتبط بمصرف معطَّل يجب ألا يُجبر المستخدم على تغييره.
  Future<void> ensureSelectable(
    Session session,
    String? id, {
    String? currentId,
  }) async {
    if (id == null) {
      return;
    }

    final result = await session.execute(
      Sql.named('SELECT is_active FROM ${config.table} WHERE id = @id'),
      parameters: {'id': id},
    );

    if (result.isEmpty) {
      throw ApiException(
        message: '${config.entityLabel} المختار غير موجود',
        statusCode: 422,
      );
    }

    final isActive = result.first.toColumnMap()['is_active'] as bool;
    if (!isActive && id != currentId) {
      throw ApiException(
        message: '${config.entityLabel} المختار معطَّل ولا يمكن اختياره',
        statusCode: 422,
      );
    }
  }

  /// يتحقق من الحقول ويرجعها بأسماء أعمدة القاعدة.
  Map<String, dynamic> _validate(Map<String, dynamic> body) {
    final code = body['code']?.toString().trim() ?? '';
    final name = body['name']?.toString().trim() ?? '';
    final errors = <String>[];

    if (config.codeRequired && code.isEmpty) {
      errors.add('${config.codeLabel} مطلوب');
    }
    if (code.length > config.maxCodeLength) {
      errors.add(
        '${config.codeLabel} يجب ألا يتجاوز ${config.maxCodeLength} حرفاً',
      );
    }
    if (name.isEmpty) {
      errors.add('الاسم مطلوب');
    } else if (name.length > _maxNameLength) {
      errors.add('الاسم يجب ألا يتجاوز $_maxNameLength حرفاً');
    }

    if (errors.isNotEmpty) {
      throw ApiException(
        message: errors.join('، '),
        statusCode: 422,
        errors: errors,
      );
    }

    return {
      'code': code.isEmpty ? null : code,
      'name': name,
      'is_active': body['isActive'] is bool ? body['isActive'] as bool : true,
    };
  }

  /// يرمي 409 برسالة واضحة إذا كان الرمز/الاسم مستخدماً.
  Future<void> _ensureUnique(
    Session session,
    Map<String, dynamic> payload, {
    String? excludeId,
  }) async {
    final column = config.uniqueByCode ? 'code' : 'name';
    final value = payload[column] as String?;
    if (value == null) {
      return;
    }

    final result = await session.execute(
      Sql.named('''
        SELECT code, name FROM ${config.table}
        WHERE LOWER(TRIM($column)) = LOWER(TRIM(@value))
          ${excludeId == null ? '' : 'AND id <> @exclude_id'}
        LIMIT 1
        '''),
      parameters: {
        'value': value,
        if (excludeId != null) 'exclude_id': excludeId,
      },
    );

    if (result.isNotEmpty) {
      final existing = result.first.toColumnMap();
      throw ApiException(
        message: config.uniqueByCode
            ? '${config.codeLabel} "$value" مستخدم مسبقاً لـ "${existing['name']}"'
            : '${config.entityLabel} "$value" موجود مسبقاً',
        statusCode: 409,
      );
    }
  }

  Future<Map<String, dynamic>> _ensureExists(Session session, String id) async {
    final result = await session.execute(
      Sql.named('SELECT code, name FROM ${config.table} WHERE id = @id'),
      parameters: {'id': id},
    );

    if (result.isEmpty) {
      throw ApiException(
        message: '${config.entityLabel} غير موجود',
        statusCode: 404,
      );
    }

    return result.first.toColumnMap();
  }

  /// يحول خطأ الفهرس الفريد (23505) إلى 409 في حال سباق بين مستخدمَين.
  Future<void> _runTxGuardingDuplicates(
    Future<void> Function(TxSession session) action,
  ) async {
    try {
      await _database.connection.runTx(action);
    } on ServerException catch (error) {
      if (error.code == '23505') {
        throw ApiException(
          message: '${config.entityLabel} موجود مسبقاً',
          statusCode: 409,
        );
      }
      rethrow;
    }
  }

  String _describe(Map<String, dynamic> row) {
    final code = row['code']?.toString();
    return code == null || code.isEmpty
        ? '${row['name']}'
        : '$code - ${row['name']}';
  }

  Map<String, dynamic> _toJson(Map<String, dynamic> row) {
    return {
      'id': row['id'].toString(),
      'code': row['code']?.toString(),
      'name': row['name'].toString(),
      'isActive': row['is_active'] as bool,
      'usageCount': (row['usage_count'] as num?)?.toInt() ?? 0,
      'createdAt': (row['created_at'] as DateTime?)?.toIso8601String(),
    };
  }
}
