import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../middlewares/auth_middleware.dart';
import '../services/lookup_service.dart';
import '../utils/response_helper.dart';

/// مسارات عامة لقائمة مرجعية واحدة، تُركّب على مسار أساسي مثل /classifications.
///
/// ```text
///   GET    /base?includeInactive=true&search=...   (كل المستخدمين)
///   POST   /base                                   (مدير، محاسب)
///   PUT    /base/{id}                              (مدير، محاسب)
///   DELETE /base/{id}                              (مدير فقط)
/// ```
class LookupRoutes {
  LookupRoutes(this._service, {required this.basePath});

  final LookupService _service;
  final String basePath;

  static const _writers = {
    AuthMiddleware.adminRole,
    AuthMiddleware.accountantRole,
  };

  Router get router {
    final router = Router();

    router.get(basePath, (Request request) {
      return _handle(() async {
        final query = request.url.queryParameters;
        final items = await _service.list(
          includeInactive: query['includeInactive'] == 'true',
          search: query['search'],
        );
        return ResponseHelper.success({'items': items});
      });
    });

    router.post(basePath, (Request request) {
      return _handle(() async {
        AuthMiddleware.ensureUserHasAnyRole(request, _writers);
        final body = await ResponseHelper.parseJsonBody(request);
        final item = await _service.create(
          body,
          AuthMiddleware.getUserId(request),
        );
        return ResponseHelper.success({'item': item}, statusCode: 201);
      });
    });

    router.put('$basePath/<id>', (Request request, String id) {
      return _handle(() async {
        AuthMiddleware.ensureUserHasAnyRole(request, _writers);
        final body = await ResponseHelper.parseJsonBody(request);
        final item = await _service.update(
          id,
          body,
          AuthMiddleware.getUserId(request),
        );
        return ResponseHelper.success({'item': item});
      });
    });

    router.delete('$basePath/<id>', (Request request, String id) {
      return _handle(() async {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });
        await _service.delete(id, AuthMiddleware.getUserId(request));
        return ResponseHelper.success({
          'message': 'تم حذف ${_service.config.entityLabel}',
        });
      });
    });

    return router;
  }

  /// معالجة أخطاء موحدة: بدلاً من تكرار try/catch في كل مسار.
  Future<Response> _handle(Future<Response> Function() action) async {
    try {
      return await action();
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
  }
}
