import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../services/auth_service.dart';
import '../utils/response_helper.dart';
import '../utils/validators.dart';

/// هذا الملف يستقبل طلبات المصادقة ويوجهها إلى AuthService.
class AuthRoutes {
  AuthRoutes(this._authService);

  final AuthService _authService;

  /// ينشئ Router الخاص بمسارات المصادقة.
  Router get router {
    final router = Router();

    router.post('/auth/login', (Request request) async {
      try {
        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateLoginBody(body);

        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final result = await _authService.login(
          username: body['username'].toString().trim(),
          password: body['password'].toString(),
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
