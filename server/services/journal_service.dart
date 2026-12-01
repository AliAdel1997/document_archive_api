import 'dart:io';

import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../models/attachment.dart';
import '../models/journal.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';
import '../utils/validators.dart';
import 'audit_logger.dart';
import 'lookup_service.dart';

/// هذا الملف يحتوي على منطق CRUD الخاصة باليوميات.
class JournalService {
  JournalService({
    Database? database,
    Uuid? uuid,
    LookupService? classificationService,
    LookupService? bankService,
    AuditLogger? auditLogger,
  }) : _database = database ?? Database.instance,
       _uuid = uuid ?? const Uuid(),
       _auditLogger = auditLogger ?? const AuditLogger(),
       _classifications =
           classificationService ??
           LookupService(LookupConfig.classifications, database: database),
       _banks = bankService ?? LookupService(LookupConfig.banks, database: database);

  final Database _database;
  final Uuid _uuid;
  final AuditLogger _auditLogger;
  final LookupService _classifications;
  final LookupService _banks;

  /// أعمدة التبويب والمصرف المضافة لكل استعلام يقرأ المستندات.
  /// LEFT JOIN وليس JOIN: المستند بدون تبويب أو مصرف يجب أن يظهر أيضاً.
  static const _lookupSelect = '''
          j.classification_id,
          j.bank_id,
          j.cheque_number,
          j.cheque_date,
          c.code AS classification_code,
          c.name AS classification_name,
          b.code AS bank_code,
          b.name AS bank_name''';
  static const _lookupJoins = '''
        LEFT JOIN classifications c ON c.id = j.classification_id
        LEFT JOIN banks b ON b.id = j.bank_id''';

  /// يرجع قائمة اليوميات مع الفلاتر والصفحات.
  Future<Map<String, dynamic>> getJournals(
    Map<String, String> queryParameters,
  ) {
    return _getJournals(queryParameters, deletedOnly: false);
  }

  /// يرجع المستندات الموجودة داخل سلة المحذوفات.
  Future<Map<String, dynamic>> getDeletedJournals(
    Map<String, String> queryParameters,
  ) {
    return _getJournals(queryParameters, deletedOnly: true);
  }

  Future<Map<String, dynamic>> _getJournals(
    Map<String, String> queryParameters, {
    required bool deletedOnly,}
  ) async {
    final whereClauses = <String>[
      deletedOnly ? 'j.deleted_at IS NOT NULL' : 'j.deleted_at IS NULL',
    ];
    final parameters = <String, dynamic>{};

    final fiscalYear = int.tryParse(queryParameters['fiscalYear'] ?? '');
    final month = int.tryParse(queryParameters['month'] ?? '');
    final documentType = queryParameters['documentType']?.trim();
    final search = queryParameters['search']?.trim();
    final dateFrom = _parseDate(queryParameters['dateFrom']);
    final dateTo = _parseDate(queryParameters['dateTo']);
    final amountMin = num.tryParse(queryParameters['amountMin'] ?? '');
    final amountMax = num.tryParse(queryParameters['amountMax'] ?? '');
    final hasAttachments = queryParameters['hasAttachments'];
    final page = int.tryParse(queryParameters['page'] ?? '') ?? 1;
    final pageSize = int.tryParse(queryParameters['pageSize'] ?? '') ?? 20;
    final safePage = page < 1 ? 1 : page;
    final safePageSize = pageSize < 1 ? 20 : (pageSize > 100 ? 100 : pageSize);

    if (fiscalYear != null) {
      whereClauses.add('j.fiscal_year = @fiscal_year');
      parameters['fiscal_year'] = fiscalYear;
    }

    if (month != null) {
      whereClauses.add('j.month = @month');
      parameters['month'] = month;
    }

    if (documentType != null && documentType.isNotEmpty) {
      whereClauses.add('j.document_type = @document_type');
      parameters['document_type'] = documentType;
    }

    // كل كلمة يجب أن توجد في أي حقل (AND بين الكلمات، OR بين الحقول).
    // مثال: "رواتب 2026" تجد مستنداً فيه "رواتب" بالعنوان و"2026" برقمه.
    final searchTerms = _splitSearchTerms(search);
    for (var index = 0; index < searchTerms.length; index++) {
      final key = 'term$index';
      // normalize_ar على الطرفين: النص المخزن وكلمة البحث،
      // فتتطابق "احمد" مع "أَحمد" و"فاتوره" مع "فاتورة".
      final pattern = "'%' || normalize_ar(@$key) || '%'";
      whereClauses.add('''
        (
          normalize_ar(COALESCE(j.document_title, '')) LIKE $pattern
          OR normalize_ar(j.document_number) LIKE $pattern
          OR normalize_ar(COALESCE(j.details, '')) LIKE $pattern
          OR normalize_ar(j.document_type) LIKE $pattern
          OR CAST(j.journal_number AS TEXT) LIKE $pattern
          OR CAST(j.amount AS TEXT) LIKE $pattern
          OR normalize_ar(COALESCE(c.code, '')) LIKE $pattern
          OR normalize_ar(COALESCE(c.name, '')) LIKE $pattern
          OR normalize_ar(COALESCE(b.name, '')) LIKE $pattern
          OR normalize_ar(COALESCE(j.cheque_number, '')) LIKE $pattern
          OR EXISTS (
            SELECT 1 FROM attachments sa
            WHERE sa.journal_id = j.id
              AND normalize_ar(sa.file_name) LIKE $pattern
          )
        )
        ''');
      parameters[key] = _escapeLikePattern(searchTerms[index]);
    }

    if (dateFrom != null) {
      whereClauses.add('j.document_date >= @date_from');
      parameters['date_from'] = dateFrom;
    }

    if (dateTo != null) {
      whereClauses.add('j.document_date <= @date_to');
      parameters['date_to'] = dateTo;
    }

    if (amountMin != null) {
      whereClauses.add('j.amount >= @amount_min');
      parameters['amount_min'] = amountMin;
    }

    if (amountMax != null) {
      whereClauses.add('j.amount <= @amount_max');
      parameters['amount_max'] = amountMax;
    }

    final classificationId = _parseUuid(queryParameters['classificationId']);
    if (classificationId != null) {
      whereClauses.add('j.classification_id = @classification_id');
      parameters['classification_id'] = classificationId;
    }

    final bankId = _parseUuid(queryParameters['bankId']);
    if (bankId != null) {
      whereClauses.add('j.bank_id = @bank_id');
      parameters['bank_id'] = bankId;
    }

    if (hasAttachments == 'true' || hasAttachments == 'false') {
      final not = hasAttachments == 'true' ? '' : 'NOT';
      whereClauses.add(
        '$not EXISTS (SELECT 1 FROM attachments fa WHERE fa.journal_id = j.id)',
      );
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';

    // استعلام واحد يرجع العدد ومجموع المبالغ لكل النتائج المطابقة،
    // وليس للصفحة المعروضة فقط.
    final countResult = await _database.connection.execute(
      Sql.named('''
        SELECT COUNT(*) AS total, COALESCE(SUM(j.amount), 0) AS total_amount
        FROM journals j
        $_lookupJoins
        $whereSql
        '''),
      parameters: parameters,
    );

    final summaryRow = countResult.first.toColumnMap();
    final total = (summaryRow['total'] as num).toInt();
    final totalAmount = num.parse(summaryRow['total_amount'].toString());
    final orderBySql = _buildOrderBy(
      queryParameters['sortBy'],
      queryParameters['sortDir'],
      deletedOnly: deletedOnly,
    );

    final rows = await _database.connection.execute(
      Sql.named('''
        SELECT
          j.id,
          j.fiscal_year,
          j.month,
          j.document_title,
          j.journal_number,
          j.document_type,
          j.document_number,
          j.document_date,
          j.amount,
          j.details,
          j.created_at,
          j.created_by,
          j.deleted_at,
          j.deleted_by,
          (
            SELECT COUNT(*) FROM attachments ca WHERE ca.journal_id = j.id
          ) AS attachments_count,
$_lookupSelect
        FROM journals j
        $_lookupJoins
        $whereSql
        ORDER BY $orderBySql
        LIMIT @limit
        OFFSET @offset
        '''),
      parameters: {
        ...parameters,
        'limit': safePageSize,
        'offset': (safePage - 1) * safePageSize,
      },
    );

    final items = rows.map((row) {
      final map = row.toColumnMap();
      return {
        ...Journal.fromMap(map).toJson(),
        'attachmentsCount': (map['attachments_count'] as num).toInt(),
      };
    }).toList();

    return {
      'items': items,
      'summary': {'totalAmount': totalAmount},
      'pagination': {
        'page': safePage,
        'pageSize': safePageSize,
        'total': total,
        'totalPages': total == 0 ? 0 : (total / safePageSize).ceil(),
      },
    };
  }

  /// يرجع يومية واحدة مع جميع المرفقات المرتبطة بها.
  Future<Map<String, dynamic>> getJournalById(String journalId) async {
    final journalResult = await _database.connection.execute(
      Sql.named('''
        SELECT
          j.id,
          j.fiscal_year,
          j.month,
          j.document_title,
          j.journal_number,
          j.document_type,
          j.document_number,
          j.document_date,
          j.amount,
          j.details,
          j.created_at,
          j.created_by,
          j.deleted_at,
          j.deleted_by,
$_lookupSelect
        FROM journals j
        $_lookupJoins
        WHERE j.id = @id
          AND j.deleted_at IS NULL
        LIMIT 1
        '''),
      parameters: {'id': journalId},
    );

    if (journalResult.isEmpty) {
      throw const ApiException(message: 'اليومية غير موجودة', statusCode: 404);
    }

    final attachmentsResult = await _database.connection.execute(
      Sql.named('''
        SELECT
          id,
          journal_id,
          file_name,
          file_path,
          file_type,
          file_size,
          uploaded_at,
          uploaded_by
        FROM attachments
        WHERE journal_id = @journal_id
        ORDER BY uploaded_at DESC
        '''),
      parameters: {'journal_id': journalId},
    );

    final attachments = attachmentsResult
        .map((row) => Attachment.fromMap(row.toColumnMap()))
        .toList();

    final journal = Journal.fromMap(
      journalResult.first.toColumnMap(),
      attachments: attachments,
    );

    return journal.toJson();
  }

  /// ينشئ يومية جديدة ويرجع بياناتها.
  Future<Map<String, dynamic>> createJournal(
    Map<String, dynamic> body,
    String userId,
  ) async {
    final journalId = _uuid.v4();
    final payload = _normalizeBody(body);

    await _runTxGuardingDuplicates((session) async {
      await _ensureDocumentNumberIsAvailable(
        session,
        fiscalYear: payload['fiscal_year'] as int,
        documentType: payload['document_type'] as String,
        documentNumber: payload['document_number'] as String,
      );

      await _classifications.ensureSelectable(
        session,
        payload['classification_id'] as String?,
      );
      await _banks.ensureSelectable(session, payload['bank_id'] as String?);

      await session.execute(
        Sql.named('''
          INSERT INTO journals (
            id,
            fiscal_year,
            month,
            document_title,
            journal_number,
            document_type,
            document_number,
            document_date,
            amount,
            details,
            classification_id,
            bank_id,
            cheque_number,
            cheque_date,
            created_by
          ) VALUES (
            @id,
            @fiscal_year,
            @month,
            @document_title,
            @journal_number,
            @document_type,
            @document_number,
            @document_date,
            @amount,
            @details,
            @classification_id,
            @bank_id,
            @cheque_number,
            @cheque_date,
            @created_by
          )
          '''),
        parameters: {'id': journalId, ...payload, 'created_by': userId},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'CREATE',
        tableName: 'journals',
        recordId: journalId,
        description: 'إنشاء يومية رقم ${payload['journal_number']}',
        // عند الإنشاء ماكو "قبل"، فنحفظ القيم الأولى كاملة.
        newValues: AuditLogger.diff(const {}, payload).newValues,
      );
    });

    return getJournalById(journalId);
  }

  /// يحدث بيانات اليومية ويرجع النسخة الجديدة.
  Future<Map<String, dynamic>> updateJournal(
    String journalId,
    Map<String, dynamic> body,
    String userId,
  ) async {
    final payload = _normalizeBody(body);

    await _runTxGuardingDuplicates((session) async {
      // نقرأ كل الحقول القابلة للتعديل حتى نقارنها بعد الحفظ بسجل الحركات.
      // FOR UPDATE: يقفل الصف لحد نهاية المعاملة، فما يعدّله أحد ثاني بالنص
      // ويطلع السجل بقيم "قديمة" غلط.
      final existing = await session.execute(
        Sql.named('''
          SELECT
            id,
            fiscal_year,
            month,
            journal_number,
            document_type,
            document_title,
            document_number,
            document_date,
            amount,
            details,
            classification_id,
            bank_id,
            cheque_number,
            cheque_date
          FROM journals
          WHERE id = @id
            AND deleted_at IS NULL
          LIMIT 1
          FOR UPDATE
          '''),
        parameters: {'id': journalId},
      );

      if (existing.isEmpty) {
        throw const ApiException(
          message: 'اليومية غير موجودة',
          statusCode: 404,
        );
      }

      // القيمة الحالية مسموحة حتى لو عُطِّلت لاحقاً.
      final current = existing.first.toColumnMap();
      await _classifications.ensureSelectable(
        session,
        payload['classification_id'] as String?,
        currentId: current['classification_id']?.toString(),
      );
      await _banks.ensureSelectable(
        session,
        payload['bank_id'] as String?,
        currentId: current['bank_id']?.toString(),
      );

      // نستثني المستند نفسه، وإلا سيعتبر رقمه الحالي "مكرراً" عند الحفظ.
      await _ensureDocumentNumberIsAvailable(
        session,
        fiscalYear: payload['fiscal_year'] as int,
        documentType: payload['document_type'] as String,
        documentNumber: payload['document_number'] as String,
        excludeJournalId: journalId,
      );

      await session.execute(
        Sql.named('''
          UPDATE journals
          SET
            fiscal_year = @fiscal_year,
            month = @month,
            journal_number = @journal_number,
            document_type = @document_type,
            document_title = @document_title,
            document_number = @document_number,
            document_date = @document_date,
            amount = @amount,
            details = @details,
            classification_id = @classification_id,
            bank_id = @bank_id,
            cheque_number = @cheque_number,
            cheque_date = @cheque_date
          WHERE id = @id
          '''),
        parameters: {'id': journalId, ...payload},
      );

      final changes = AuditLogger.diff(current, payload);
      await _auditLogger.log(
        session,
        userId: userId,
        action: 'UPDATE',
        tableName: 'journals',
        recordId: journalId,
        description: changes.newValues.isEmpty
            ? 'حفظ اليومية رقم ${payload['journal_number']} بدون تغيير'
            : 'تحديث اليومية رقم ${payload['journal_number']} '
                  '(${changes.newValues.length} حقل)',
        oldValues: changes.oldValues,
        newValues: changes.newValues,
      );
    });

    return getJournalById(journalId);
  }

  /// ينقل اليومية إلى سلة المحذوفات مع إبقاء المرفقات محفوظة.
  Future<void> deleteJournal(String journalId, String userId) async {
    await _database.connection.runTx((session) async {
      final existing = await session.execute(
        Sql.named('''
          SELECT id, journal_number
          FROM journals
          WHERE id = @id
            AND deleted_at IS NULL
          LIMIT 1
          '''),
        parameters: {'id': journalId},
      );

      if (existing.isEmpty) {
        throw const ApiException(
          message: 'اليومية غير موجودة',
          statusCode: 404,
        );
      }

      await session.execute(
        Sql.named('''
          UPDATE journals
          SET
            deleted_at = NOW(),
            deleted_by = @deleted_by
          WHERE id = @id
          '''),
        parameters: {'id': journalId, 'deleted_by': userId},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'MOVE_TO_TRASH',
        tableName: 'journals',
        recordId: journalId,
        description:
            'نقل اليومية رقم ${existing.first.toColumnMap()['journal_number']} إلى سلة المحذوفات',
      );
    });
  }

  /// يستعيد اليومية من سلة المحذوفات.
  Future<void> restoreJournal(String journalId, String userId) async {
    await _runTxGuardingDuplicates((session) async {
      final existing = await session.execute(
        Sql.named('''
          SELECT id, journal_number, fiscal_year, document_type, document_number
          FROM journals
          WHERE id = @id
            AND deleted_at IS NOT NULL
          LIMIT 1
          '''),
        parameters: {'id': journalId},
      );

      if (existing.isEmpty) {
        throw const ApiException(
          message: 'المستند غير موجود في سلة المحذوفات',
          statusCode: 404,
        );
      }

      // أثناء وجود المستند في السلة ربما أُضيف مستند جديد بنفس الرقم.
      final deletedRow = existing.first.toColumnMap();
      await _ensureDocumentNumberIsAvailable(
        session,
        fiscalYear: deletedRow['fiscal_year'] as int,
        documentType: deletedRow['document_type'].toString(),
        documentNumber: deletedRow['document_number'].toString(),
        excludeJournalId: journalId,
        conflictHint: 'لا يمكن الاستعادة: ',
      );

      await session.execute(
        Sql.named('''
          UPDATE journals
          SET
            deleted_at = NULL,
            deleted_by = NULL
          WHERE id = @id
          '''),
        parameters: {'id': journalId},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'RESTORE_FROM_TRASH',
        tableName: 'journals',
        recordId: journalId,
        description:
            'استعادة اليومية رقم ${existing.first.toColumnMap()['journal_number']} من سلة المحذوفات',
      );
    });
  }

  /// يحذف اليومية نهائياً مع ملفات مرفقاتها من القرص.
  Future<void> permanentlyDeleteJournal(
    String journalId,
    String userId,
  ) async {
    final filePaths = <String>[];

    await _database.connection.runTx((session) async {
      final existing = await session.execute(
        Sql.named('''
          SELECT id, journal_number
          FROM journals
          WHERE id = @id
            AND deleted_at IS NOT NULL
          LIMIT 1
          '''),
        parameters: {'id': journalId},
      );

      if (existing.isEmpty) {
        throw const ApiException(
          message: 'المستند غير موجود في سلة المحذوفات',
          statusCode: 404,
        );
      }

      final attachments = await session.execute(
        Sql.named('''
          SELECT file_path
          FROM attachments
          WHERE journal_id = @journal_id
          '''),
        parameters: {'journal_id': journalId},
      );

      for (final row in attachments) {
        final pathValue = row.toColumnMap()['file_path']?.toString();
        if (pathValue != null && pathValue.isNotEmpty) {
          filePaths.add(pathValue);
        }
      }

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'PERMANENT_DELETE',
        tableName: 'journals',
        recordId: journalId,
        description:
            'حذف اليومية رقم ${existing.first.toColumnMap()['journal_number']} نهائياً',
      );

      await session.execute(
        Sql.named('DELETE FROM journals WHERE id = @id'),
        parameters: {'id': journalId},
      );
    });

    for (final relativePath in filePaths) {
      final file = File(AppEnvironment.resolvePath(relativePath));
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// أعمدة الترتيب المسموحة.
  ///
  /// اسم العمود لا يمكن تمريره كـ parameter في SQL، لذلك يغري لصقه مباشرة
  /// من الطلب، وهذا يفتح SQL Injection (مثلاً sortBy=amount;DROP TABLE users).
  /// الحل: المستخدم يرسل "مفتاحاً"، ونحن نختار العمود من هذه القائمة الثابتة.
  static const Map<String, String> _sortColumns = {
    'date': 'j.document_date',
    'amount': 'j.amount',
    // ترتيب رقمي لأرقام المستندات النصية: "9" قبل "10" وليس بعدها.
    'documentNumber':
        "NULLIF(regexp_replace(j.document_number, '[^0-9]', '', 'g'), '')::NUMERIC",
    'journalNumber': 'j.journal_number',
    'createdAt': 'j.created_at',
  };

  String _buildOrderBy(
    String? sortBy,
    String? sortDir, {
    required bool deletedOnly,
  }) {
    final column = _sortColumns[sortBy];
    final direction = sortDir == 'asc' ? 'ASC' : 'DESC';

    if (column == null) {
      // الترتيب الافتراضي القديم: الأحدث أولاً.
      return [
        if (deletedOnly) 'j.deleted_at DESC',
        'j.document_date DESC',
        'j.created_at DESC',
      ].join(', ');
    }

    // created_at و id كمفتاح ثانوي ثابت: بدونهما قد يظهر نفس المستند
    // في صفحتين عند تساوي القيم، لأن PostgreSQL لا يضمن ترتيب المتساويات.
    return '$column $direction NULLS LAST, j.created_at DESC, j.id';
  }

  /// يقسم نص البحث إلى كلمات (حد أقصى 8 لحماية الأداء من نص طويل جداً).
  List<String> _splitSearchTerms(String? search) {
    if (search == null || search.trim().isEmpty) {
      return const [];
    }

    return search
        .trim()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .take(8)
        .toList();
  }

  /// يهرب محارف LIKE الخاصة: بدون هذا، كتابة % تطابق كل شيء
  /// وكتابة _ تطابق أي حرف.
  String _escapeLikePattern(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  /// يقبل UUID صالحاً فقط، وإلا يرجع null.
  /// بدون هذا الفحص، قيمة مثل "abc" تصل إلى PostgreSQL فيرفضها بخطأ 500.
  String? _parseUuid(String? value) {
    final text = value?.trim();
    if (text == null ||
        !RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(text)) {
      return null;
    }
    return text.toLowerCase();
  }

  /// يقبل تاريخاً بصيغة YYYY-MM-DD فقط ويتجاهل غير ذلك.
  DateTime? _parseDate(String? value) {
    if (value == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  /// يقترح رقم المستند التالي لسنة ونوع محددين: أعلى رقم + 1.
  ///
  /// - نأخذ الأرقام الرقمية فقط (regex ^[0-9]+$) لأن رقم المستند نصي
  ///   وقد يحتوي قيماً مثل "45/ب" لا يمكن تحويلها لرقم.
  /// - نشمل المحذوفات حتى لا نقترح رقماً يتعارض عند استعادتها لاحقاً.
  /// - CAST إلى NUMERIC ضروري: الترتيب النصي يجعل "9" أكبر من "10".
  Future<Map<String, dynamic>> suggestNextDocumentNumber({
    required int fiscalYear,
    required String documentType,
  }) async {
    final result = await _database.connection.execute(
      Sql.named(r'''
        SELECT MAX(CAST(document_number AS NUMERIC)) AS max_number
        FROM journals
        WHERE fiscal_year = @fiscal_year
          AND document_type = @document_type
          AND document_number ~ '^[0-9]+$'
        '''),
      parameters: {'fiscal_year': fiscalYear, 'document_type': documentType},
    );

    final maxValue = result.first.toColumnMap()['max_number'];
    final maxNumber = maxValue == null
        ? BigInt.zero
        : BigInt.parse(maxValue.toString().split('.').first);

    return {
      'fiscalYear': fiscalYear,
      'documentType': documentType,
      'nextDocumentNumber': (maxNumber + BigInt.one).toString(),
    };
  }

  /// يرمي 409 إذا كان رقم المستند مستخدماً في نفس السنة والنوع.
  Future<void> _ensureDocumentNumberIsAvailable(
    Session session, {
    required int fiscalYear,
    required String documentType,
    required String documentNumber,
    String? excludeJournalId,
    String conflictHint = '',
  }) async {
    final result = await session.execute(
      Sql.named('''
        SELECT journal_number
        FROM journals
        WHERE fiscal_year = @fiscal_year
          AND document_type = @document_type
          AND document_number = @document_number
          AND deleted_at IS NULL
          ${excludeJournalId == null ? '' : 'AND id <> @exclude_id'}
        LIMIT 1
        '''),
      parameters: {
        'fiscal_year': fiscalYear,
        'document_type': documentType,
        'document_number': documentNumber,
        if (excludeJournalId != null) 'exclude_id': excludeJournalId,
      },
    );

    if (result.isNotEmpty) {
      final journalNumber = result.first.toColumnMap()['journal_number'];
      throw ApiException(
        message:
            '$conflictHint$documentType رقم $documentNumber موجود مسبقاً '
            'في السنة المالية $fiscalYear (اليومية رقم $journalNumber)',
        statusCode: 409,
        errors: {
          'documentNumber': 'رقم المستند مستخدم مسبقاً',
        },
      );
    }
  }

  /// يشغل transaction ويحوّل خطأ الفهرس الفريد (23505) إلى 409 مفهوم.
  ///
  /// الفحص في _ensureDocumentNumberIsAvailable يغطي الحالات العادية،
  /// لكن إذا ضغط مستخدمان "حفظ" في نفس اللحظة قد يمر الاثنان من الفحص،
  /// فيرفض PostgreSQL الثاني بالفهرس الفريد ونلتقط ذلك هنا.
  Future<void> _runTxGuardingDuplicates(
    Future<void> Function(TxSession session) action,
  ) async {
    try {
      await _database.connection.runTx(action);
    } on ServerException catch (error) {
      if (error.code == '23505') {
        throw const ApiException(
          message: 'رقم المستند مستخدم مسبقاً لنفس النوع في هذه السنة المالية',
          statusCode: 409,
          errors: {'documentNumber': 'رقم المستند مستخدم مسبقاً'},
        );
      }
      rethrow;
    }
  }

  /// يحول الـ body القادم من الـ route إلى قيم جاهزة للقاعدة.
  Map<String, dynamic> _normalizeBody(Map<String, dynamic> body) {
    final isPayment =
        body['documentType']?.toString().trim() ==
        Validators.paymentDocumentType;

    return {
      'fiscal_year': int.parse(body['fiscalYear'].toString()),
      'month': int.parse(body['month'].toString()),
      'journal_number': int.parse(body['journalNumber'].toString()),
      'document_title': _normalizeNullableText(body['documentTitle']),
      'document_type': body['documentType'].toString().trim(),
      'document_number': body['documentNumber'].toString().trim(),
      'document_date': DateTime.parse(body['documentDate'].toString()),
      'amount': num.parse(body['amount'].toString()),
      'details': _normalizeNullableText(body['details']),
      'classification_id': _parseUuid(body['classificationId']?.toString()),
      'bank_id': _parseUuid(body['bankId']?.toString()),
      // بيانات الصك تُحفظ لمستند الصرف فقط، وتُمسح لغيره حتى لو أُرسلت.
      ...(isPayment
          ? {
              'cheque_number': _normalizeNullableText(body['chequeNumber']),
              'cheque_date': _parseDate(body['chequeDate']?.toString()),
            }
          : {'cheque_number': null, 'cheque_date': null}),
    };
  }

  /// يحول النص الفارغ إلى null.
  String? _normalizeNullableText(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) {
      return null;
    }
    return text;
  }
}
