import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../middlewares/auth_middleware.dart';
import '../services/attachment_service.dart';
import '../utils/response_helper.dart';

/// هذا الملف يستقبل طلبات المرفقات ويوجهها إلى AttachmentService.
class AttachmentRoutes {
  AttachmentRoutes(this._attachmentService);

  final AttachmentService _attachmentService;

  /// ينشئ Router الخاص بمسارات المرفقات.
  Router get router {
    final router = Router();

    router.post('/journals/<id>/attachments', (
      Request request,
      String id,
    ) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
          AuthMiddleware.accountantRole,
        });

        final userId = AuthMiddleware.getUserId(request);
        final attachments = await _attachmentService.uploadAttachments(
          id,
          request,
          userId,
        );

        return ResponseHelper.success({
          'message': 'تم رفع المرفقات بنجاح',
          'attachments': attachments,
        }, statusCode: 201);
      } on ApiException catch (error) {
        return ResponseHelper.error(
          error.message,
          statusCode: error.statusCode,
          errors: error.errors,
        );
      } catch (error, stackTrace) {
        stderr.writeln(error);
        stderr.writeln(stackTrace);
        return ResponseHelper.serverError();
      }
    });

    router.get('/journals/<id>/attachments', (
      Request request,
      String id,
    ) async {
      try {
        final attachments = await _attachmentService.getJournalAttachments(id);
        return ResponseHelper.success({'attachments': attachments});
      } on ApiException catch (error) {
        return ResponseHelper.error(
          error.message,
          statusCode: error.statusCode,
          errors: error.errors,
        );
      } catch (error, stackTrace) {
        stderr.writeln(error);
        stderr.writeln(stackTrace);
        return ResponseHelper.serverError();
      }
    });

    router.get('/attachments/<id>/download', (
      Request request,
      String id,
    ) async {
      try {
        final fileData = await _attachmentService.getAttachmentForDownload(id);
        final fileLength = await fileData.file.length();

        // openRead يرسل الملف قطعة قطعة من القرص بدلاً من تحميله كاملاً
        // في الذاكرة، فتنزيل ملف 100MB لا يستهلك 100MB من RAM.
        return Response.ok(
          fileData.file.openRead(),
          headers: {
            'content-type': fileData.fileType,
            'content-length': fileLength.toString(),
            'content-disposition': _buildContentDisposition(fileData.fileName),
          },
        );
      } on ApiException catch (error) {
        return ResponseHelper.error(
          error.message,
          statusCode: error.statusCode,
          errors: error.errors,
        );
      } catch (error, stackTrace) {
        stderr.writeln(error);
        stderr.writeln(stackTrace);
        return ResponseHelper.serverError();
      }
    });

    router.delete('/attachments/<id>', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final userId = AuthMiddleware.getUserId(request);
        await _attachmentService.deleteAttachment(id, userId);

        return ResponseHelper.success({'message': 'تم حذف المرفق بنجاح'});
      } on ApiException catch (error) {
        return ResponseHelper.error(
          error.message,
          statusCode: error.statusCode,
          errors: error.errors,
        );
      } catch (error, stackTrace) {
        stderr.writeln(error);
        stderr.writeln(stackTrace);
        return ResponseHelper.serverError();
      }
    });

    return router;
  }
}

/// يبني Content-Disposition آمن حتى لو كان اسم الملف عربياً.
String _buildContentDisposition(String fileName) {
  final safeAscii = _toSafeAsciiFileName(fileName);
  final encodedUtf8 = Uri.encodeComponent(fileName);
  return 'inline; filename="$safeAscii"; filename*=UTF-8\'\'$encodedUtf8';
}

/// يحول اسم الملف إلى نسخة ASCII آمنة للهيدر.
String _toSafeAsciiFileName(String fileName) {
  final cleaned = fileName
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
      .replaceAll(RegExp(r'_+'), '_');

  if (cleaned.isEmpty || cleaned == '_') {
    return 'attachment';
  }

  return cleaned;
}
