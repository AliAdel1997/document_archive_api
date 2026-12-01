import 'dart:io';
import 'dart:typed_data';

import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../models/attachment.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';
import 'audit_logger.dart';

/// هذا الملف يحتوي على منطق رفع المرفقات وقراءتها وحذفها.
class AttachmentService {
  AttachmentService({Database? database, Uuid? uuid, AuditLogger? auditLogger})
    : _database = database ?? Database.instance,
      _uuid = uuid ?? const Uuid(),
      _auditLogger = auditLogger ?? const AuditLogger();

  final Database _database;
  final Uuid _uuid;
  final AuditLogger _auditLogger;

  static const int _bytesPerMb = 1024 * 1024;

  /// الحد الأقصى لحجم الملف الواحد (MAX_UPLOAD_MB في .env، الافتراضي 25).
  static int get _maxFileBytes =>
      AppEnvironment.getPositiveInt('MAX_UPLOAD_MB', fallback: 25) *
      _bytesPerMb;

  /// الحد الأقصى لمجموع الملفات في طلب واحد (MAX_UPLOAD_TOTAL_MB، الافتراضي 100).
  static int get _maxRequestBytes =>
      AppEnvironment.getPositiveInt('MAX_UPLOAD_TOTAL_MB', fallback: 100) *
      _bytesPerMb;

  /// يرفع ملف واحد أو أكثر ويرجع تفاصيل الملفات المخزنة.
  Future<List<Map<String, dynamic>>> uploadAttachments(
    String journalId,
    Request request,
    String userId,
  ) async {
    await _ensureJournalExists(journalId);

    final contentTypeHeader = request.headers['content-type'];
    if (contentTypeHeader == null || contentTypeHeader.isEmpty) {
      throw const ApiException(message: 'content-type مطلوب', statusCode: 400);
    }

    final mediaType = MediaType.parse(contentTypeHeader);
    if (mediaType.mimeType != 'multipart/form-data') {
      throw const ApiException(
        message: 'نوع الطلب يجب أن يكون multipart/form-data',
        statusCode: 400,
      );
    }

    final boundary = mediaType.parameters['boundary'];
    if (boundary == null || boundary.isEmpty) {
      throw const ApiException(
        message: 'boundary غير موجود في الطلب',
        statusCode: 400,
      );
    }

    final pendingUploads = <_PendingUpload>[];
    var totalBytes = 0;

    final parts = MimeMultipartTransformer(boundary).bind(request.read());
    await for (final part in parts) {
      final contentDisposition = part.headers['content-disposition'];
      if (contentDisposition == null) {
        continue;
      }

      final disposition = HeaderValue.parse(contentDisposition);
      final originalFileName = disposition.parameters['filename'];

      if (originalFileName == null || originalFileName.trim().isEmpty) {
        continue;
      }

      final contentType = part.headers['content-type']?.trim();
      if (!_isAllowedFileType(originalFileName, contentType)) {
        throw const ApiException(
          message: 'يسمح برفع PDF والصور وملفات Word وExcel والملفات النصية',
          statusCode: 400,
        );
      }

      // نعدّ البايتات أثناء وصولها ونتوقف فور تجاوز الحد،
      // بدلاً من قراءة الملف كاملاً ثم فحص حجمه (قد يكون 2GB ويملأ الذاكرة).
      final bytesBuilder = BytesBuilder(copy: false);
      await for (final chunk in part) {
        bytesBuilder.add(chunk);
        totalBytes += chunk.length;

        if (bytesBuilder.length > _maxFileBytes) {
          throw ApiException(
            message:
                'حجم الملف "${originalFileName.trim()}" يتجاوز الحد المسموح '
                '(${_maxFileBytes ~/ _bytesPerMb} ميغابايت)',
            statusCode: 413,
          );
        }

        if (totalBytes > _maxRequestBytes) {
          throw ApiException(
            message:
                'مجموع حجم الملفات يتجاوز الحد المسموح '
                '(${_maxRequestBytes ~/ _bytesPerMb} ميغابايت في الطلب الواحد)',
            statusCode: 413,
          );
        }
      }

      pendingUploads.add(
        _PendingUpload(
          originalFileName: originalFileName.trim(),
          contentType: contentType,
          bytes: bytesBuilder.takeBytes(),
        ),
      );
    }

    if (pendingUploads.isEmpty) {
      throw const ApiException(
        message: 'لم يتم العثور على ملفات داخل الطلب',
        statusCode: 400,
      );
    }

    final uploadsDirectory = Directory(
      AppEnvironment.resolvePath(p.join('uploads', journalId)),
    );
    await uploadsDirectory.create(recursive: true);

    final preparedUploads = pendingUploads.map((upload) {
      final attachmentId = _uuid.v4();
      final extension = p.extension(upload.originalFileName);
      final storedFileName =
          '${DateTime.now().millisecondsSinceEpoch}_'
          '${_uuid.v4()}$extension';
      final relativePath = p.posix.join('uploads', journalId, storedFileName);
      final absolutePath = AppEnvironment.resolvePath(relativePath);

      return _PreparedUpload(
        id: attachmentId,
        journalId: journalId,
        originalFileName: upload.originalFileName,
        relativePath: relativePath,
        absolutePath: absolutePath,
        contentType: upload.contentType,
        fileSize: upload.bytes.length,
        bytes: upload.bytes,
        uploadedBy: userId,
      );
    }).toList();

    final writtenFiles = <String>[];

    try {
      for (final item in preparedUploads) {
        final file = File(item.absolutePath);
        await file.writeAsBytes(item.bytes, flush: true);
        writtenFiles.add(item.absolutePath);
      }

      await _database.connection.runTx((session) async {
        for (final item in preparedUploads) {
          await session.execute(
            Sql.named('''
              INSERT INTO attachments (
                id,
                journal_id,
                file_name,
                file_path,
                file_type,
                file_size,
                uploaded_by
              ) VALUES (
                @id,
                @journal_id,
                @file_name,
                @file_path,
                @file_type,
                @file_size,
                @uploaded_by
              )
              '''),
            parameters: {
              'id': item.id,
              'journal_id': item.journalId,
              'file_name': item.originalFileName,
              'file_path': item.relativePath,
              'file_type': item.contentType,
              'file_size': item.fileSize,
              'uploaded_by': item.uploadedBy,
            },
          );

          await _auditLogger.log(
            session,
            userId: userId,
            action: 'UPLOAD_ATTACHMENT',
            tableName: 'attachments',
            recordId: item.id,
            description:
                'رفع المرفق ${item.originalFileName} لليومية $journalId',
          );
        }
      });
    } catch (_) {
      for (final filePath in writtenFiles) {
        final file = File(filePath);
        if (await file.exists()) {
          await file.delete();
        }
      }
      rethrow;
    }

    return preparedUploads
        .map(
          (item) => Attachment(
            id: item.id,
            journalId: item.journalId,
            fileName: item.originalFileName,
            filePath: item.relativePath,
            fileType: item.contentType,
            fileSize: item.fileSize,
            uploadedAt: DateTime.now(),
            uploadedBy: item.uploadedBy,
          ).toJson(),
        )
        .toList();
  }

  /// يرجع مرفقات يومية محددة.
  Future<List<Map<String, dynamic>>> getJournalAttachments(
    String journalId,
  ) async {
    await _ensureJournalExists(journalId);

    final result = await _database.connection.execute(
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

    return result
        .map((row) => Attachment.fromMap(row.toColumnMap()).toJson())
        .toList();
  }

  /// يرجع بيانات الملف المطلوبة للتنزيل أو العرض.
  Future<AttachmentDownloadData> getAttachmentForDownload(
    String attachmentId,
  ) async {
    final result = await _database.connection.execute(
      Sql.named('''
        SELECT
          a.id,
          a.journal_id,
          a.file_name,
          a.file_path,
          a.file_type,
          a.file_size,
          a.uploaded_at,
          a.uploaded_by
        FROM attachments a
        INNER JOIN journals j ON j.id = a.journal_id
        WHERE a.id = @id
          AND j.deleted_at IS NULL
        LIMIT 1
        '''),
      parameters: {'id': attachmentId},
    );

    if (result.isEmpty) {
      throw const ApiException(message: 'المرفق غير موجود', statusCode: 404);
    }

    final attachment = Attachment.fromMap(result.first.toColumnMap());
    final file = File(AppEnvironment.resolvePath(attachment.filePath));

    if (!await file.exists()) {
      throw const ApiException(
        message: 'الملف غير موجود على القرص',
        statusCode: 404,
      );
    }

    return AttachmentDownloadData(
      file: file,
      fileName: attachment.fileName,
      fileType: attachment.fileType ?? _guessContentType(attachment.fileName),
    );
  }

  /// يحذف المرفق من قاعدة البيانات ومن مجلد uploads.
  Future<void> deleteAttachment(String attachmentId, String userId) async {
    late final String filePath;

    await _database.connection.runTx((session) async {
      final result = await session.execute(
        Sql.named('''
          SELECT
            a.id,
            a.file_name,
            a.file_path
          FROM attachments a
          INNER JOIN journals j ON j.id = a.journal_id
          WHERE a.id = @id
            AND j.deleted_at IS NULL
          LIMIT 1
          '''),
        parameters: {'id': attachmentId},
      );

      if (result.isEmpty) {
        throw const ApiException(message: 'المرفق غير موجود', statusCode: 404);
      }

      final data = result.first.toColumnMap();
      filePath = data['file_path'].toString();

      await session.execute(
        Sql.named('DELETE FROM attachments WHERE id = @id'),
        parameters: {'id': attachmentId},
      );

      await _auditLogger.log(
        session,
        userId: userId,
        action: 'DELETE_ATTACHMENT',
        tableName: 'attachments',
        recordId: attachmentId,
        description: 'حذف المرفق ${data['file_name']}',
      );
    });

    final file = File(AppEnvironment.resolvePath(filePath));
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// يتأكد أن اليومية موجودة قبل التعامل مع مرفقاتها.
  Future<void> _ensureJournalExists(String journalId) async {
    final result = await _database.connection.execute(
      Sql.named('''
        SELECT id
        FROM journals
        WHERE id = @id
          AND deleted_at IS NULL
        LIMIT 1
        '''),
      parameters: {'id': journalId},
    );

    if (result.isEmpty) {
      throw const ApiException(message: 'اليومية غير موجودة', statusCode: 404);
    }
  }

  /// يفحص أن نوع الملف المرفوع مقبول.
  bool _isAllowedFileType(String fileName, String? contentType) {
    final extension = p.extension(fileName).toLowerCase();
    final allowedExtensions = {
      '.pdf',
      '.png',
      '.jpg',
      '.jpeg',
      '.gif',
      '.bmp',
      '.webp',
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.csv',
      '.txt',
      '.rtf',
    };
    final allowedContentTypes = {
      'application/pdf',
      'image/png',
      'image/jpeg',
      'image/gif',
      'image/bmp',
      'image/webp',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'text/csv',
      'text/plain',
      'application/rtf',
      'text/rtf',
    };

    return allowedExtensions.contains(extension) ||
        (contentType != null &&
            allowedContentTypes.contains(contentType.toLowerCase()));
  }

  /// يخمن نوع الملف إذا لم يكن مخزوناً.
  String _guessContentType(String fileName) {
    switch (p.extension(fileName).toLowerCase()) {
      case '.pdf':
        return 'application/pdf';
      case '.png':
        return 'image/png';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.gif':
        return 'image/gif';
      case '.bmp':
        return 'image/bmp';
      case '.webp':
        return 'image/webp';
      case '.doc':
        return 'application/msword';
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.xls':
        return 'application/vnd.ms-excel';
      case '.xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case '.csv':
        return 'text/csv';
      case '.txt':
        return 'text/plain';
      case '.rtf':
        return 'application/rtf';
      default:
        return 'application/octet-stream';
    }
  }
}

/// هذا الكلاس يحمل معلومات الملف المطلوبة للتحميل.
class AttachmentDownloadData {
  AttachmentDownloadData({
    required this.file,
    required this.fileName,
    required this.fileType,
  });

  final File file;
  final String fileName;
  final String fileType;
}

/// هذا الكلاس يمثل الملف قبل حفظه على القرص.
class _PendingUpload {
  _PendingUpload({
    required this.originalFileName,
    required this.contentType,
    required this.bytes,
  });

  final String originalFileName;
  final String? contentType;
  final List<int> bytes;
}

/// هذا الكلاس يمثل الملف بعد تجهيز المسار والمعرف.
class _PreparedUpload {
  _PreparedUpload({
    required this.id,
    required this.journalId,
    required this.originalFileName,
    required this.relativePath,
    required this.absolutePath,
    required this.contentType,
    required this.fileSize,
    required this.bytes,
    required this.uploadedBy,
  });

  final String id;
  final String journalId;
  final String originalFileName;
  final String relativePath;
  final String absolutePath;
  final String? contentType;
  final int fileSize;
  final List<int> bytes;
  final String uploadedBy;
}
