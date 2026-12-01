import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/attachment_model.dart';
import '../models/downloaded_attachment.dart';
import '../models/journal_model.dart';
import '../models/paginated_journals.dart';
import '../models/user_session.dart';
import 'api_client.dart';

/// هذا الملف يحتوي على أوامر اليوميات والمرفقات.
class JournalApiService {
  JournalApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// يجلب اليوميات مع الفلاتر والصفحات.
  Future<PaginatedJournals> fetchJournals({
    required UserSession session,
    String search = '',
    String fiscalYear = '',
    String month = '',
    String documentType = '',
    DateTime? dateFrom,
    DateTime? dateTo,
    String amountMin = '',
    String amountMax = '',
    bool? hasAttachments,
    String? classificationId,
    String? bankId,
    String sortBy = '',
    String sortDir = 'desc',
    int page = 1,
    int pageSize = 20,
  }) async {
    String formatDate(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    final queryParameters = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (fiscalYear.trim().isNotEmpty) 'fiscalYear': fiscalYear.trim(),
      if (month.trim().isNotEmpty) 'month': month.trim(),
      if (documentType.trim().isNotEmpty) 'documentType': documentType.trim(),
      if (dateFrom != null) 'dateFrom': formatDate(dateFrom),
      if (dateTo != null) 'dateTo': formatDate(dateTo),
      if (amountMin.trim().isNotEmpty) 'amountMin': amountMin.trim(),
      if (amountMax.trim().isNotEmpty) 'amountMax': amountMax.trim(),
      if (hasAttachments != null) 'hasAttachments': '$hasAttachments',
      if (classificationId != null) 'classificationId': classificationId,
      if (bankId != null) 'bankId': bankId,
      if (sortBy.isNotEmpty) 'sortBy': sortBy,
      if (sortBy.isNotEmpty) 'sortDir': sortDir,
    };

    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/journals',
      token: session.token,
      queryParameters: queryParameters,
    );

    return PaginatedJournals.fromJson(response);
  }

  /// يطلب من الخادم رقم المستند التالي المقترح لسنة ونوع محددين.
  Future<String> suggestNextDocumentNumber({
    required UserSession session,
    required int fiscalYear,
    required String documentType,
  }) async {
    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/journals/next-number',
      token: session.token,
      queryParameters: {
        'fiscalYear': '$fiscalYear',
        'documentType': documentType,
      },
    );

    return response['nextDocumentNumber']?.toString() ?? '';
  }

  /// يجلب يومية واحدة مع مرفقاتها.
  Future<JournalModel> fetchJournalDetails({
    required UserSession session,
    required String journalId,
  }) async {
    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/journals/$journalId',
      token: session.token,
    );

    return JournalModel.fromJson(response['journal'] as Map<String, dynamic>);
  }

  /// ينشئ يومية جديدة.
  Future<JournalModel> createJournal({
    required UserSession session,
    required JournalModel journal,
  }) async {
    final response = await _apiClient.post(
      baseUrl: session.baseUrl,
      path: '/journals',
      token: session.token,
      body: journal.toRequestBody(),
    );

    return JournalModel.fromJson(response['journal'] as Map<String, dynamic>);
  }

  /// يحدث يومية موجودة.
  Future<JournalModel> updateJournal({
    required UserSession session,
    required JournalModel journal,
  }) async {
    final response = await _apiClient.put(
      baseUrl: session.baseUrl,
      path: '/journals/${journal.id}',
      token: session.token,
      body: journal.toRequestBody(),
    );

    return JournalModel.fromJson(response['journal'] as Map<String, dynamic>);
  }

  /// يحذف اليومية المطلوبة.
  Future<void> deleteJournal({
    required UserSession session,
    required String journalId,
  }) async {
    await _apiClient.delete(
      baseUrl: session.baseUrl,
      path: '/journals/$journalId',
      token: session.token,
    );
  }

  /// يجلب المستندات الموجودة في سلة المحذوفات.
  Future<PaginatedJournals> fetchDeletedJournals({
    required UserSession session,
    String search = '',
    int page = 1,
    int pageSize = 20,
  }) async {
    final queryParameters = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (search.trim().isNotEmpty) 'search': search.trim(),
    };

    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/journals/trash',
      token: session.token,
      queryParameters: queryParameters,
    );

    return PaginatedJournals.fromJson(response);
  }

  /// يستعيد مستنداً من سلة المحذوفات.
  Future<void> restoreJournal({
    required UserSession session,
    required String journalId,
  }) async {
    await _apiClient.post(
      baseUrl: session.baseUrl,
      path: '/journals/$journalId/restore',
      token: session.token,
    );
  }

  /// يحذف مستنداً نهائياً من السلة مع مرفقاته.
  Future<void> permanentlyDeleteJournal({
    required UserSession session,
    required String journalId,
  }) async {
    await _apiClient.delete(
      baseUrl: session.baseUrl,
      path: '/journals/$journalId/permanent',
      token: session.token,
    );
  }

  /// يرفع ملفات المرفقات لليومية.
  Future<List<AttachmentModel>> uploadAttachments({
    required UserSession session,
    required String journalId,
    required List<SelectedUploadFile> files,
  }) async {
    final uri = Uri.parse(
      session.baseUrl,
    ).replace(path: '/journals/$journalId/attachments');

    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer ${session.token}';

    for (final file in files) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'files',
          file.bytes,
          filename: file.fileName,
          contentType: file.mediaType,
        ),
      );
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    final json = _apiClient.decodeResponse(response);
    final attachments = json['attachments'];

    if (attachments is! List) {
      return <AttachmentModel>[];
    }

    return attachments.map((item) => AttachmentModel.fromJson(item)).toList();
  }

  /// يحذف مرفقاً واحداً.
  Future<void> deleteAttachment({
    required UserSession session,
    required String attachmentId,
  }) async {
    await _apiClient.delete(
      baseUrl: session.baseUrl,
      path: '/attachments/$attachmentId',
      token: session.token,
    );
  }

  /// ينزل ملف المرفق مع التوكن حتى يمكن عرضه أو حفظه داخل التطبيق.
  Future<DownloadedAttachment> downloadAttachment({
    required UserSession session,
    required AttachmentModel attachment,
  }) async {
    final uri = Uri.parse(
      session.baseUrl,
    ).replace(path: '/attachments/${attachment.id}/download');

    final response = await http.get(
      uri,
      headers: {'Accept': '*/*', 'Authorization': 'Bearer ${session.token}'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      ApiClient.notifyIfUnauthorized(response);
      final message = _extractErrorMessage(response.body);
      throw ApiClientException(message);
    }

    final mimeType = _resolveMimeType(
      response.headers['content-type']?.split(';').first.trim(),
      attachment.fileType,
      attachment.fileName,
    );

    return DownloadedAttachment(
      fileName: attachment.fileName,
      mimeType: mimeType,
      bytes: Uint8List.fromList(response.bodyBytes),
    );
  }

  /// يحاول استخراج رسالة الخطأ من JSON أو يرجع رسالة عامة.
  String _extractErrorMessage(String body) {
    try {
      final decoded = _apiClient.decodeResponse(
        http.Response(body, 400, headers: {'content-type': 'application/json'}),
      );
      return decoded['message']?.toString() ?? 'تعذر تنزيل المرفق';
    } on ApiClientException catch (error) {
      return error.message;
    } catch (_) {
      return 'تعذر تنزيل المرفق';
    }
  }

  /// يحدد أفضل mimeType بالاعتماد على الهيدر ثم قاعدة البيانات ثم الامتداد.
  String _resolveMimeType(
    String? headerMimeType,
    String? storedMimeType,
    String fileName,
  ) {
    final candidates = [
      headerMimeType?.trim(),
      storedMimeType?.trim(),
      _guessMimeTypeFromFileName(fileName),
    ];

    for (final candidate in candidates) {
      if (candidate == null || candidate.isEmpty) {
        continue;
      }

      final lower = candidate.toLowerCase();
      if (lower != 'application/octet-stream') {
        return candidate;
      }
    }

    return _guessMimeTypeFromFileName(fileName);
  }

  /// يخمن نوع الملف من الامتداد عندما تكون قيمة الخادم عامة أو فارغة.
  String _guessMimeTypeFromFileName(String fileName) {
    final lower = fileName.toLowerCase();

    if (lower.endsWith('.pdf')) {
      return 'application/pdf';
    }
    if (lower.endsWith('.png')) {
      return 'image/png';
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.gif')) {
      return 'image/gif';
    }
    if (lower.endsWith('.bmp')) {
      return 'image/bmp';
    }
    if (lower.endsWith('.webp')) {
      return 'image/webp';
    }
    if (lower.endsWith('.doc')) {
      return 'application/msword';
    }
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.xls')) {
      return 'application/vnd.ms-excel';
    }
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (lower.endsWith('.csv')) {
      return 'text/csv';
    }
    if (lower.endsWith('.txt')) {
      return 'text/plain';
    }
    if (lower.endsWith('.rtf')) {
      return 'application/rtf';
    }

    return 'application/octet-stream';
  }
}

/// هذا الكلاس يمثل الملف المختار من الجهاز قبل الرفع.
class SelectedUploadFile {
  SelectedUploadFile({
    required this.fileName,
    required this.bytes,
    required this.mediaType,
  });

  final String fileName;
  final Uint8List bytes;
  final MediaType? mediaType;
}
