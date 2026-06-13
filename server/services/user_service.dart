import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../models/user.dart';
import '../utils/response_helper.dart';
import 'auth_service.dart';

/// هذا الملف يحتوي على منطق إدارة المستخدمين داخل النظام.
class UserService {
  UserService({
    Database? database,
    Uuid? uuid,
    AuthService? authService,
  }) : _database = database ?? Database.instance,
       _uuid = uuid ?? const Uuid(),
       _authService = authService ?? AuthService(database: database);

  final Database _database;
  final Uuid _uuid;
  final AuthService _authService;

  /// يرجع جميع المستخدمين بدون كلمات المرور.
  Future<List<Map<String, dynamic>>> getUsers() async {
    final result = await _database.connection.execute(
      Sql.named('''
        SELECT
          id,
          full_name,
          username,
          password_hash,
          role,
          is_active,
          created_at
        FROM users
        ORDER BY created_at DESC, username ASC
        '''),
    );

    return result
        .map((row) => User.fromMap(row.toColumnMap()).toSafeJson())
        .toList();
  }

  /// ينشئ مستخدماً جديداً.
  Future<Map<String, dynamic>> createUser(
    Map<String, dynamic> body,
    String actorUserId,
  ) async {
    final payload = _normalizeCreateBody(body);
    final userId = _uuid.v4();

    await _database.connection.runTx((session) async {
      await _ensureUsernameIsAvailable(
        session,
        payload['username'].toString(),
      );

      await session.execute(
        Sql.named('''
          INSERT INTO users (
            id,
            full_name,
            username,
            password_hash,
            role,
            is_active
          ) VALUES (
            @id,
            @full_name,
            @username,
            @password_hash,
            @role,
            @is_active
          )
          '''),
        parameters: {'id': userId, ...payload},
      );

      await _insertAuditLog(
        session,
        userId: actorUserId,
        action: 'CREATE_USER',
        tableName: 'users',
        recordId: userId,
        description: 'إنشاء المستخدم ${payload['username']}',
      );
    });

    return _getUserById(userId);
  }

  /// يحدث بيانات مستخدم موجود، مع دعم تغيير كلمة المرور اختيارياً.
  Future<Map<String, dynamic>> updateUser(
    String userId,
    Map<String, dynamic> body,
    String actorUserId,
  ) async {
    final payload = _normalizeUpdateBody(body);

    await _database.connection.runTx((session) async {
      final existing = await _getUserRowForUpdate(session, userId);
      final currentUser = User.fromMap(existing.toColumnMap());

      await _ensureUsernameIsAvailable(
        session,
        payload['username'].toString(),
        excludedUserId: userId,
      );

      final targetRole = payload['role'].toString();
      final targetIsActive = payload['is_active'] as bool;

      if (currentUser.role == 'admin' &&
          (targetRole != 'admin' || !targetIsActive)) {
        await _ensureAnotherActiveAdminExists(session, excludedUserId: userId);
      }

      if (actorUserId == userId && (!targetIsActive || targetRole != 'admin')) {
        throw const ApiException(
          message: 'لا يمكنك تعطيل حسابك أو سحب صلاحية المدير من نفسك',
          statusCode: 400,
        );
      }

      await session.execute(
        Sql.named('''
          UPDATE users
          SET
            full_name = @full_name,
            username = @username,
            role = @role,
            is_active = @is_active,
            password_hash = COALESCE(@password_hash, password_hash)
          WHERE id = @id
          '''),
        parameters: {'id': userId, ...payload},
      );

      await _insertAuditLog(
        session,
        userId: actorUserId,
        action: 'UPDATE_USER',
        tableName: 'users',
        recordId: userId,
        description: 'تحديث المستخدم ${payload['username']}',
      );
    });

    return _getUserById(userId);
  }

  /// يحذف مستخدماً من النظام.
  Future<void> deleteUser(String userId, String actorUserId) async {
    await _database.connection.runTx((session) async {
      final existing = await _getUserRowForUpdate(session, userId);
      final currentUser = User.fromMap(existing.toColumnMap());

      if (actorUserId == userId) {
        throw const ApiException(
          message: 'لا يمكنك حذف حسابك الحالي',
          statusCode: 400,
        );
      }

      if (currentUser.role == 'admin' && currentUser.isActive) {
        await _ensureAnotherActiveAdminExists(session, excludedUserId: userId);
      }

      await _ensureUserHasNoLinkedRecords(session, userId);

      await session.execute(
        Sql.named('DELETE FROM users WHERE id = @id'),
        parameters: {'id': userId},
      );

      await _insertAuditLog(
        session,
        userId: actorUserId,
        action: 'DELETE_USER',
        tableName: 'users',
        recordId: userId,
        description: 'حذف المستخدم ${currentUser.username}',
      );
    });
  }

  /// يرجع مستخدماً واحداً بشكل آمن.
  Future<Map<String, dynamic>> _getUserById(String userId) async {
    final result = await _database.connection.execute(
      Sql.named('''
        SELECT
          id,
          full_name,
          username,
          password_hash,
          role,
          is_active,
          created_at
        FROM users
        WHERE id = @id
        LIMIT 1
        '''),
      parameters: {'id': userId},
    );

    if (result.isEmpty) {
      throw const ApiException(message: 'المستخدم غير موجود', statusCode: 404);
    }

    return User.fromMap(result.first.toColumnMap()).toSafeJson();
  }

  /// يحول body الإنشاء إلى بيانات جاهزة للحفظ.
  Map<String, dynamic> _normalizeCreateBody(Map<String, dynamic> body) {
    return {
      'full_name': body['fullName'].toString().trim(),
      'username': body['username'].toString().trim(),
      'password_hash': _authService.hashPassword(body['password'].toString()),
      'role': body['role'].toString().trim(),
      'is_active': body['isActive'] is bool ? body['isActive'] as bool : true,
    };
  }

  /// يحول body التحديث إلى بيانات جاهزة للحفظ.
  Map<String, dynamic> _normalizeUpdateBody(Map<String, dynamic> body) {
    final password = body['password']?.toString() ?? '';

    return {
      'full_name': body['fullName'].toString().trim(),
      'username': body['username'].toString().trim(),
      'password_hash': password.trim().isEmpty
          ? null
          : _authService.hashPassword(password),
      'role': body['role'].toString().trim(),
      'is_active': body['isActive'] is bool ? body['isActive'] as bool : true,
    };
  }

  /// يفحص أن اسم المستخدم غير مستخدم من حساب آخر.
  Future<void> _ensureUsernameIsAvailable(
    Session session,
    String username, {
    String? excludedUserId,
  }) async {
    final result = await session.execute(
      Sql.named('''
        SELECT id
        FROM users
        WHERE username = @username
        ${excludedUserId == null ? '' : 'AND id <> @excluded_id'}
        LIMIT 1
        '''),
      parameters: {
        'username': username,
        if (excludedUserId != null) 'excluded_id': excludedUserId,
      },
    );

    if (result.isNotEmpty) {
      throw const ApiException(
        message: 'اسم المستخدم مستخدم مسبقاً',
        statusCode: 409,
      );
    }
  }

  /// يجلب صف مستخدم مع قفل تحديث داخل المعاملة.
  Future<ResultRow> _getUserRowForUpdate(Session session, String userId) async {
    final result = await session.execute(
      Sql.named('''
        SELECT
          id,
          full_name,
          username,
          password_hash,
          role,
          is_active,
          created_at
        FROM users
        WHERE id = @id
        LIMIT 1
        FOR UPDATE
        '''),
      parameters: {'id': userId},
    );

    if (result.isEmpty) {
      throw const ApiException(message: 'المستخدم غير موجود', statusCode: 404);
    }

    return result.first;
  }

  /// يضمن عدم كسر آخر مدير نشط في النظام.
  Future<void> _ensureAnotherActiveAdminExists(
    Session session, {
    required String excludedUserId,
  }) async {
    final result = await session.execute(
      Sql.named('''
        SELECT COUNT(*) AS total
        FROM users
        WHERE role = 'admin'
          AND is_active = TRUE
          AND id <> @excluded_id
        '''),
      parameters: {'excluded_id': excludedUserId},
    );

    final total = (result.first.toColumnMap()['total'] as num).toInt();
    if (total == 0) {
      throw const ApiException(
        message: 'يجب أن يبقى في النظام مدير واحد نشط على الأقل',
        statusCode: 400,
      );
    }
  }

  /// يمنع حذف مستخدم مرتبط بسجلات نظامية حتى لا تنهار الـ foreign keys.
  Future<void> _ensureUserHasNoLinkedRecords(Session session, String userId) async {
    final checks = [
      (
        sql: '''
          SELECT COUNT(*) AS total
          FROM journals
          WHERE created_by = @user_id
          ''',
        label: 'يوميات'
      ),
      (
        sql: '''
          SELECT COUNT(*) AS total
          FROM attachments
          WHERE uploaded_by = @user_id
          ''',
        label: 'مرفقات'
      ),
      (
        sql: '''
          SELECT COUNT(*) AS total
          FROM audit_logs
          WHERE user_id = @user_id
          ''',
        label: 'سجلات تدقيق'
      ),
    ];

    for (final check in checks) {
      final result = await session.execute(
        Sql.named(check.sql),
        parameters: {'user_id': userId},
      );

      final total = (result.first.toColumnMap()['total'] as num).toInt();
      if (total > 0) {
        throw ApiException(
          message:
              'لا يمكن حذف هذا المستخدم لأنه مرتبط بـ ${check.label}. يمكنك تعطيل الحساب بدلاً من ذلك.',
          statusCode: 400,
        );
      }
    }
  }

  /// يسجل عمليات المستخدمين داخل audit_logs.
  Future<void> _insertAuditLog(
    Session session, {
    required String userId,
    required String action,
    required String tableName,
    required String recordId,
    required String description,
  }) async {
    await session.execute(
      Sql.named('''
        INSERT INTO audit_logs (
          id,
          user_id,
          action,
          table_name,
          record_id,
          description
        ) VALUES (
          @id,
          @user_id,
          @action,
          @table_name,
          @record_id,
          @description
        )
        '''),
      parameters: {
        'id': _uuid.v4(),
        'user_id': userId,
        'action': action,
        'table_name': tableName,
        'record_id': recordId,
        'description': description,
      },
    );
  }
}
