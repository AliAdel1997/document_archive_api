import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../models/attachment.dart';
import '../models/journal.dart';
import '../utils/response_helper.dart';

/// هذا الملف يحتوي على منطق CRUD الخاصة باليوميات.
class JournalService {
  JournalService({Database? database, Uuid? uuid})
    : _database = database ?? Database.instance,
      _uuid = uuid ?? const Uuid();

  final Database _database;
  final Uuid _uuid;

  /// يرجع قائمة اليوميات مع الفلاتر والصفحات.
  Future<Map<String, dynamic>> getJournals(
    Map<String, String> queryParameters,
  ) async {
    final whereClauses = <String>[];
    final parameters = <String, dynamic>{};

    final fiscalYear = int.tryParse(queryParameters['fiscalYear'] ?? '');
    final month = int.tryParse(queryParameters['month'] ?? '');
    final documentType = queryParameters['documentType']?.trim();
    final search = queryParameters['search']?.trim();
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

    if (search != null && search.isNotEmpty) {
      whereClauses.add('''
        (
          CAST(j.journal_number AS TEXT) ILIKE @search
          OR COALESCE(j.document_title, '') ILIKE @search
          OR j.document_number ILIKE @search
          OR COALESCE(j.details, '') ILIKE @search
        )
        ''');
      parameters['search'] = '%$search%';
    }

    final whereSql = whereClauses.isEmpty
        ? ''
        : 'WHERE ${whereClauses.join(' AND ')}';

    final countResult = await _database.connection.execute(
      Sql.named('''
        SELECT COUNT(*) AS total
        FROM journals j
        $whereSql
        '''),
      parameters: parameters,
    );

    final total = (countResult.first.toColumnMap()['total'] as num).toInt();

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
          j.created_by
        FROM journals j
        $whereSql
        ORDER BY j.document_date DESC, j.created_at DESC
        LIMIT @limit
        OFFSET @offset
        '''),
      parameters: {
        ...parameters,
        'limit': safePageSize,
        'offset': (safePage - 1) * safePageSize,
      },
    );

    final items = rows
        .map((row) => Journal.fromMap(row.toColumnMap()).toJson())
        .toList();

    return {
      'items': items,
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
          created_at,
          created_by
        FROM journals
        WHERE id = @id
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

    await _database.connection.runTx((session) async {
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
            @created_by
          )
          '''),
        parameters: {'id': journalId, ...payload, 'created_by': userId},
      );

      await _insertAuditLog(
        session,
        userId: userId,
        action: 'CREATE',
        tableName: 'journals',
        recordId: journalId,
        description: 'إنشاء يومية رقم ${payload['journal_number']}',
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

    await _database.connection.runTx((session) async {
      final existing = await session.execute(
        Sql.named('SELECT id FROM journals WHERE id = @id LIMIT 1'),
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
            fiscal_year = @fiscal_year,
            month = @month,
            journal_number = @journal_number,
            document_type = @document_type,
            document_title = @document_title,
            document_number = @document_number,
            document_date = @document_date,
            amount = @amount,
            details = @details
          WHERE id = @id
          '''),
        parameters: {'id': journalId, ...payload},
      );

      await _insertAuditLog(
        session,
        userId: userId,
        action: 'UPDATE',
        tableName: 'journals',
        recordId: journalId,
        description: 'تحديث اليومية رقم ${payload['journal_number']}',
      );
    });

    return getJournalById(journalId);
  }

  /// يحذف اليومية ويحذف ملفات المرفقات من القرص أيضاً.
  Future<void> deleteJournal(String journalId, String userId) async {
    final filePaths = <String>[];

    await _database.connection.runTx((session) async {
      final existing = await session.execute(
        Sql.named('SELECT id FROM journals WHERE id = @id LIMIT 1'),
        parameters: {'id': journalId},
      );

      if (existing.isEmpty) {
        throw const ApiException(
          message: 'اليومية غير موجودة',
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

      await session.execute(
        Sql.named('DELETE FROM journals WHERE id = @id'),
        parameters: {'id': journalId},
      );

      await _insertAuditLog(
        session,
        userId: userId,
        action: 'DELETE',
        tableName: 'journals',
        recordId: journalId,
        description: 'حذف اليومية مع مرفقاتها',
      );
    });

    for (final relativePath in filePaths) {
      final file = File(p.join(Directory.current.path, relativePath));
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// يحول الـ body القادم من الـ route إلى قيم جاهزة للقاعدة.
  Map<String, dynamic> _normalizeBody(Map<String, dynamic> body) {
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

  /// يسجل العمليات داخل audit_logs.
  Future<void> _insertAuditLog(
    Session session, {
    required String userId,
    required String action,
    required String tableName,
    required String recordId,
    required String description,
  }) async {
    await session.execute(
      Sql.named('''
        INSERT INTO audit_logs (
          id,
          user_id,
          action,
          table_name,
          record_id,
          description
        ) VALUES (
          @id,
          @user_id,
          @action,
          @table_name,
          @record_id,
          @description
        )
        '''),
      parameters: {
        'id': _uuid.v4(),
        'user_id': userId,
        'action': action,
        'table_name': tableName,
        'record_id': recordId,
        'description': description,
      },
    );
  }
}
