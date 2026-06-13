import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../middlewares/auth_middleware.dart';
import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../utils/response_helper.dart';
import '../utils/validators.dart';

/// هذا الملف يستقبل طلبات إدارة المستخدمين.
class UserRoutes {
  UserRoutes(this._userService, this._authService);

  final UserService _userService;
  final AuthService _authService;

  /// ينشئ Router الخاص بالمستخدمين.
  Router get router {
    final router = Router();

    router.get('/users', (Request request) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final users = await _userService.getUsers();
        return ResponseHelper.success({'users': users});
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

    router.post('/users', (Request request) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateCreateUserBody(body);
        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final actorUserId = AuthMiddleware.getUserId(request);
        final user = await _userService.createUser(body, actorUserId);
        return ResponseHelper.success({
          'message': 'تم إنشاء المستخدم بنجاح',
          'user': user,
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

    router.put('/users/<id>', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateUpdateUserBody(body);
        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final actorUserId = AuthMiddleware.getUserId(request);
        final user = await _userService.updateUser(id, body, actorUserId);
        return ResponseHelper.success({
          'message': 'تم تحديث المستخدم بنجاح',
          'user': user,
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

    router.delete('/users/<id>', (Request request, String id) async {
      try {
        AuthMiddleware.ensureUserHasAnyRole(request, {
          AuthMiddleware.adminRole,
        });

        final actorUserId = AuthMiddleware.getUserId(request);
        await _userService.deleteUser(id, actorUserId);
        return ResponseHelper.success({'message': 'تم حذف المستخدم بنجاح'});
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

    router.post('/users/me/change-password', (Request request) async {
      try {
        final body = await ResponseHelper.parseJsonBody(request);
        final errors = Validators.validateChangePasswordBody(body);
        if (errors.isNotEmpty) {
          return ResponseHelper.error(
            'فشل التحقق من البيانات',
            statusCode: 422,
            errors: errors,
          );
        }

        final userId = AuthMiddleware.getUserId(request);
        await _authService.changePassword(
          userId: userId,
          currentPassword: body['currentPassword'].toString(),
          newPassword: body['newPassword'].toString(),
        );

        return ResponseHelper.success({
          'message': 'تم تغيير كلمة المرور بنجاح',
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
