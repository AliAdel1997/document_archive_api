import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../middlewares/auth_middleware.dart';
import '../services/journal_service.dart';
import '../utils/response_helper.dart';
import '../utils/validators.dart';

/// هذا الملف يستقبل طلبات اليوميات ويوجهها إلى JournalService.
class JournalRoutes {
  JournalRoutes(this._journalService);

  final JournalService _journalService;

  /// ينشئ Router الخاص بمسارات اليوميات.
  Router get router {
    final router = Router();

    router.get('/journals', (Request request) async {
      try {
        final result = await _journalService.getJournals(
          request.url.queryParameters,
        );

        return ResponseHelper.success(result);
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

    router.get('/journals/trash', (Request request) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final result = await _journalService.getDeletedJournals(
          request.url.queryParameters,
        );

        return ResponseHelper.success(result);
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

    router.post('/journals/<id>/restore', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final userId = AuthMiddleware.getUserId(request);
        await _journalService.restoreJournal(id, userId);

        return ResponseHelper.success({
          'message': 'تمت استعادة المستند بنجاح',
        });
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

    router.delete('/journals/<id>/permanent', (
      Request request,
      String id,
    ) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final userId = AuthMiddleware.getUserId(request);
        await _journalService.permanentlyDeleteJournal(id, userId);

        return ResponseHelper.success({
          'message': 'تم حذف المستند نهائياً',
        });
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

    // يجب أن يُسجّل قبل '/journals/<id>' وإلا اعتبر الـ router كلمة
    // next-number معرّف مستند.
    router.get('/journals/next-number', (Request request) async {
      try {
        final query = request.url.queryParameters;
        final fiscalYear = int.tryParse(query['fiscalYear'] ?? '');
        final documentType = query['documentType']?.trim();

        if (fiscalYear == null ||
            documentType == null ||
            documentType.isEmpty) {
          return ResponseHelper.error(
            'fiscalYear و documentType مطلوبان',
            statusCode: 400,
          );
        }

        final result = await _journalService.suggestNextDocumentNumber(
          fiscalYear: fiscalYear,
          documentType: documentType,
        );

        return ResponseHelper.success(result);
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

    router.get('/journals/<id>', (Request request, String id) async {
      try {
        final result = await _journalService.getJournalById(id);
        return ResponseHelper.success({'journal': result});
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

    router.post('/journals', (Request request) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
          AuthMiddleware.accountantRole,
        });

        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateJournalBody(body);

        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final userId = AuthMiddleware.getUserId(request);
        final result = await _journalService.createJournal(body, userId);

        return ResponseHelper.success({
          'message': 'تم إنشاء اليومية بنجاح',
          'journal': result,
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

    router.put('/journals/<id>', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
          AuthMiddleware.accountantRole,
        });

        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateJournalBody(body);

        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final userId = AuthMiddleware.getUserId(request);
        final result = await _journalService.updateJournal(id, body, userId);

        return ResponseHelper.success({
          'message': 'تم تحديث اليومية بنجاح',
          'journal': result,
        });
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

    router.delete('/journals/<id>', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final userId = AuthMiddleware.getUserId(request);
        await _journalService.deleteJournal(id, userId);

        return ResponseHelper.success({
          'message': 'تم نقل المستند إلى سلة المحذوفات',
        });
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
