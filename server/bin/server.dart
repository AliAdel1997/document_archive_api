import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../database/database.dart';
import '../middlewares/auth_middleware.dart';
import '../routes/attachment_routes.dart';
import '../routes/auth_routes.dart';
import '../routes/journal_routes.dart';
import '../routes/user_routes.dart';
import '../services/attachment_service.dart';
import '../services/auth_service.dart';
import '../services/journal_service.dart';
import '../services/user_service.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';

/// هذا الملف هو نقطة تشغيل الخادم وتجميع كل المسارات والـ middleware.
Future<void> main() async {
  await AppEnvironment.load();
  _warnIfJwtSecretIsDefault();

  final database = Database.instance;
  await database.initialize();

  final authService = AuthService(database: database);
  await authService.ensureAdminUserExists();

  final journalService = JournalService(database: database);
  final attachmentService = AttachmentService(database: database);
  final userService = UserService(
    database: database,
    authService: authService,
  );
  final authMiddleware = AuthMiddleware();

  final authRoutes = AuthRoutes(authService);
  final journalRoutes = JournalRoutes(journalService);
  final attachmentRoutes = AttachmentRoutes(attachmentService);
  final userRoutes = UserRoutes(userService, authService);

  final publicRouter = Router()
    ..get('/health', (Request request) {
      return ResponseHelper.success({'message': 'الخادم يعمل بشكل طبيعي'});
    })
    ..mount('/', authRoutes.router.call);

  final protectedRouter = Router()
    ..mount('/', journalRoutes.router.call)
    ..mount('/', attachmentRoutes.router.call)
    ..mount('/', userRoutes.router.call);

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsMiddleware())
      .addHandler(
        Cascade()
            .add(publicRouter.call)
            .add(authMiddleware.requireAuth()(protectedRouter.call))
            .handler,
      );

  final host = AppEnvironment.get('API_HOST', fallback: '0.0.0.0')!;
  final port =
      int.tryParse(AppEnvironment.get('API_PORT') ?? AppEnvironment.get('PORT') ?? '8081') ??
          8081;
  final address = _resolveBindAddress(host);
  final server = await io.serve(handler, address, port);

  stdout.writeln(
    'Server running on http://${server.address.address}:${server.port}',
  );
}

/// يحذر إذا كان JWT_SECRET ما زال على القيمة الافتراضية.
void _warnIfJwtSecretIsDefault() {
  final secret = AppEnvironment.get('JWT_SECRET')?.trim();
  if (secret == null || secret.isEmpty) {
    stderr.writeln(
      'تحذير أمني: JWT_SECRET غير مضبوط. استخدم قيمة قوية قبل تسليم النظام.',
    );
  }
}

/// هذا الـ middleware يضيف CORS ويدعم preflight لطلبات Flutter Desktop.
Middleware _corsMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      const corsHeaders = {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
        'Access-Control-Allow-Headers': 'Origin, Content-Type, Authorization',
      };

      if (request.method == 'OPTIONS') {
        return Response(200, headers: corsHeaders);
      }

      final response = await innerHandler(request);
      return response.change(headers: {...response.headers, ...corsHeaders});
    };
  };
}

InternetAddress _resolveBindAddress(String host) {
  final normalizedHost = host.trim();
  if (normalizedHost.isEmpty ||
      normalizedHost == '0.0.0.0' ||
      normalizedHost == 'any' ||
      normalizedHost == '*') {
    return InternetAddress.anyIPv4;
  }

  if (normalizedHost == 'localhost') {
    return InternetAddress.loopbackIPv4;
  }

  return InternetAddress.tryParse(normalizedHost) ?? InternetAddress.anyIPv4;
}
