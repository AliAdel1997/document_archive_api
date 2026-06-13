import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';

import '../utils/app_environment.dart';
import '../utils/response_helper.dart';

/// هذا الملف يحتوي على middleware التحقق من JWT.
class AuthMiddleware {
  static const String adminRole = 'admin';
  static const String accountantRole = 'accountant';
  static const String viewerRole = 'viewer';

  /// يتحقق من وجود Bearer token ويضيف بيانات المستخدم إلى request.context.
  Middleware requireAuth() {
    return (Handler innerHandler) {
      return (Request request) async {
        final authorizationHeader = request.headers['authorization'];

        if (authorizationHeader == null ||
            !authorizationHeader.startsWith('Bearer ')) {
          return ResponseHelper.error(
            'الرجاء إرسال Bearer token صالح',
            statusCode: 401,
          );
        }

        final token = authorizationHeader.substring(7).trim();

        try {
          final verifiedToken = JWT.verify(token, SecretKey(_jwtSecret));
          final payload = Map<String, dynamic>.from(
            verifiedToken.payload as Map,
          );

          final authenticatedRequest = request.change(
            context: {...request.context, 'authenticatedUser': payload},
          );

          return innerHandler(authenticatedRequest);
        } catch (_) {
          return ResponseHelper.error(
            'التوكن غير صالح أو منتهي الصلاحية',
            statusCode: 401,
          );
        }
      };
    };
  }

  /// يستخرج معرف المستخدم من الـ context بعد نجاح المصادقة.
  static String getUserId(Request request) {
    final user = request.context['authenticatedUser'];

    if (user is Map<String, dynamic> && user['id'] != null) {
      return user['id'].toString();
    }

    throw const ApiException(
      message: 'بيانات المستخدم غير موجودة داخل الطلب',
      statusCode: 401,
    );
  }

  /// يستخرج دور المستخدم الحالي من الـ context.
  static String getUserRole(Request request) {
    final user = request.context['authenticatedUser'];

    if (user is Map<String, dynamic> && user['role'] != null) {
      return user['role'].toString();
    }

    throw const ApiException(
      message: 'دور المستخدم غير موجود داخل الطلب',
      statusCode: 401,
    );
  }

  /// يفحص أن دور المستخدم الحالي مسموح له بالعملية المطلوبة.
  static void ensureUserHasAnyRole(
    Request request,
    Set<String> allowedRoles,
  ) {
    final role = getUserRole(request);

    if (!allowedRoles.contains(role)) {
      throw const ApiException(
        message: 'ليس لديك صلاحية لتنفيذ هذه العملية',
        statusCode: 403,
      );
    }
  }

  String get _jwtSecret {
    final secret = AppEnvironment.get('JWT_SECRET')?.trim();
    if (secret != null && secret.isNotEmpty) {
      return secret;
    }
    return 'super-secret-key';
  }
}
