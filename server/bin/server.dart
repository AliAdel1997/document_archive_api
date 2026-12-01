import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../database/database.dart';
import '../middlewares/auth_middleware.dart';
import '../middlewares/request_context.dart';
import '../routes/audit_log_routes.dart';
import '../routes/attachment_routes.dart';
import '../routes/auth_routes.dart';
import '../routes/journal_routes.dart';
import '../routes/lookup_routes.dart';
import '../routes/user_routes.dart';
import '../services/audit_log_service.dart';
import '../services/attachment_service.dart';
import '../services/auth_service.dart';
import '../services/journal_service.dart';
import '../services/lookup_service.dart';
import '../services/user_service.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';

/// هذا الملف هو نقطة تشغيل الخادم وتجميع كل المسارات والـ middleware.
Future<void> main() async {
  await AppEnvironment.load();
  _ensureJwtSecretIsStrong();
  stdout.writeln('Base directory: ${AppEnvironment.baseDirectory}');

  final database = Database.instance;
  await database.initialize();

  final authService = AuthService(database: database);
  await authService.ensureAdminUserExists();

  final classificationService = LookupService(
    LookupConfig.classifications,
    database: database,
  );
  final bankService = LookupService(LookupConfig.banks, database: database);
  final journalService = JournalService(
    database: database,
    classificationService: classificationService,
    bankService: bankService,
  );
  final attachmentService = AttachmentService(database: database);
  final auditLogService = AuditLogService(database: database);
  final userService = UserService(
    database: database,
    authService: authService,
  );
  final authMiddleware = AuthMiddleware(database: database);

  final authRoutes = AuthRoutes(authService);
  final journalRoutes = JournalRoutes(journalService);
  final attachmentRoutes = AttachmentRoutes(attachmentService);
  final auditLogRoutes = AuditLogRoutes(auditLogService);
  final userRoutes = UserRoutes(userService, authService);
  final classificationRoutes = LookupRoutes(
    classificationService,
    basePath: '/classifications',
  );
  final bankRoutes = LookupRoutes(bankService, basePath: '/banks');

  final publicRouter = Router()
    ..get('/health', (Request request) {
      return ResponseHelper.success({'message': 'الخادم يعمل بشكل طبيعي'});
    })
    ..mount('/', authRoutes.router.call);

  final protectedRouter = Router()
    ..mount('/', journalRoutes.router.call)
    ..mount('/', attachmentRoutes.router.call)
    ..mount('/', auditLogRoutes.router.call)
    ..mount('/', userRoutes.router.call)
    ..mount('/', classificationRoutes.router.call)
    ..mount('/', bankRoutes.router.call);

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsMiddleware())
      .addMiddleware(RequestContext.middleware())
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

/// يوقف التشغيل إذا كان JWT_SECRET مفقوداً أو ضعيفاً.
/// سابقاً كان الخادم يحذّر فقط ثم يعمل بسر معروف للجميع، وهذا يسمح لأي شخص
/// بتزوير توكن مدير. الفشل المبكر هنا أفضل من العمل بشكل غير آمن.
void _ensureJwtSecretIsStrong() {
  try {
    AppEnvironment.jwtSecret;
  } on StateError catch (error) {
    stderr.writeln('خطأ أمني: ${error.message}');
    stderr.writeln(
      'ملف .env المتوقع: ${AppEnvironment.resolvePath('.env')}\n'
      'شغّل deploy/scripts/create-api-env.ps1 لتوليد سر عشوائي قوي.',
    );
    exit(1);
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
