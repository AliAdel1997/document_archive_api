import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../middlewares/auth_middleware.dart';
import '../services/audit_log_service.dart';
import '../utils/response_helper.dart';

/// يستقبل طلبات سجل العمليات ويوجهها إلى الخدمة.
class AuditLogRoutes {
  AuditLogRoutes(this._auditLogService);

  final AuditLogService _auditLogService;

  Router get router {
    final router = Router();

    router.get('/audit-logs', (Request request) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final result = await _auditLogService.getAuditLogs(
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

    return router;
  }
}
