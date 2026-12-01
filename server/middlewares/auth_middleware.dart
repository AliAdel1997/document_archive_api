import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';

import '../database/database.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';

/// هذا الملف يحتوي على middleware التحقق من JWT.
class AuthMiddleware {
  AuthMiddleware({Database? database})
    : _database = database ?? Database.instance;

  final Database _database;

  static const String adminRole = 'admin';
  static const String accountantRole = 'accountant';
  static const String viewerRole = 'viewer';

  /// يتحقق من وجود Bearer token ويضيف بيانات المستخدم إلى request.context.
  ///
  /// التحقق يتم على مرحلتين:
  /// 1. التوقيع: هل التوكن صادر من هذا الخادم ولم تنتهِ صلاحيته؟
  /// 2. قاعدة البيانات: هل المستخدم ما زال موجوداً وفعالاً؟ وما دوره *الآن*؟
  ///
  /// المرحلة الثانية مهمة لأن التوكن صالح 7 أيام، وبدونها يبقى المستخدم
  /// المعطَّل أو المخفَّضة صلاحياته يعمل بصلاحياته القديمة حتى تنتهي المدة.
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

        final Map<String, dynamic> payload;
        try {
          final verifiedToken = JWT.verify(
            token,
            SecretKey(AppEnvironment.jwtSecret),
          );
          payload = Map<String, dynamic>.from(verifiedToken.payload as Map);
        } on JWTException {
          return ResponseHelper.error(
            'التوكن غير صالح أو منتهي الصلاحية',
            statusCode: 401,
          );
        }

        final currentUser = await _loadCurrentUserState(payload['id']);
        if (currentUser == null || currentUser.isActive != true) {
          return ResponseHelper.error(
            'الحساب غير موجود أو تم تعطيله',
            statusCode: 401,
          );
        }

        // الدور من القاعدة يتغلب على الدور المكتوب داخل التوكن.
        final authenticatedUser = {...payload, 'role': currentUser.role};

        final authenticatedRequest = request.change(
          context: {...request.context, 'authenticatedUser': authenticatedUser},
        );

        return innerHandler(authenticatedRequest);
      };
    };
  }

  /// يقرأ حالة المستخدم ودوره الحاليين. استعلام بالمفتاح الأساسي فهو سريع جداً.
  Future<({String role, bool? isActive})?> _loadCurrentUserState(
    dynamic userId,
  ) async {
    if (userId == null) {
      return null;
    }

    final result = await _database.connection.execute(
      Sql.named('''
        SELECT role, is_active
        FROM users
        WHERE id = @id
        LIMIT 1
        '''),
      parameters: {'id': userId.toString()},
    );

    if (result.isEmpty) {
      return null;
    }

    final row = result.first.toColumnMap();
    return (role: row['role'].toString(), isActive: row['is_active'] as bool?);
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
}
