import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:postgres/postgres.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../models/user.dart';
import '../utils/app_environment.dart';
import '../utils/response_helper.dart';
import 'audit_logger.dart';

/// هذا الملف يحتوي على منطق تسجيل الدخول وإنشاء التوكن.
class AuthService {
  AuthService({Database? database, Uuid? uuid, AuditLogger? auditLogger})
    : _database = database ?? Database.instance,
      _uuid = uuid ?? const Uuid(),
      _auditLogger = auditLogger ?? const AuditLogger();

  final Database _database;
  final Uuid _uuid;
  final AuditLogger _auditLogger;

  /// عدد المحاولات الفاشلة المسموحة قبل القفل المؤقت.
  static const int maxFailedAttempts = 5;

  /// مدة القفل بعد تجاوز المحاولات.
  static const Duration lockoutDuration = Duration(minutes: 15);

  /// عداد المحاولات الفاشلة لكل اسم مستخدم (في الذاكرة).
  /// المفتاح هو اسم المستخدم بأحرف صغيرة، فـ Admin و admin عداد واحد.
  final Map<String, _FailedLoginState> _failedLogins = {};

  /// يرمي 429 إذا كان الحساب مقفلاً مؤقتاً.
  void _ensureNotLockedOut(String key) {
    final state = _failedLogins[key];
    final lockedUntil = state?.lockedUntil;
    if (lockedUntil == null) {
      return;
    }

    final remaining = lockedUntil.difference(DateTime.now());
    if (remaining.isNegative) {
      // انتهى القفل: نبدأ من الصفر.
      _failedLogins.remove(key);
      return;
    }

    final minutes = remaining.inMinutes + 1;
    throw ApiException(
      message:
          'تم قفل الحساب مؤقتاً بسبب كثرة المحاولات الفاشلة. '
          'حاول بعد $minutes دقيقة',
      statusCode: 429,
    );
  }

  /// يسجل محاولة فاشلة ويقفل الحساب عند الوصول للحد.
  /// يرجع true إذا هاي المحاولة هي اللي سببت القفل.
  bool _registerFailedAttempt(String key) {
    final state = _failedLogins.putIfAbsent(key, _FailedLoginState.new);
    state.count++;

    if (state.count >= maxFailedAttempts) {
      state.lockedUntil = DateTime.now().add(lockoutDuration);
      stderr.writeln(
        'تحذير: تم قفل اسم المستخدم "$key" مؤقتاً بعد $maxFailedAttempts محاولات فاشلة',
      );
      return true;
    }
    return false;
  }

  /// يكتب محاولة الدخول الفاشلة بسجل الحركات حتى يشوفها المدير.
  ///
  /// [userId] يكون null إذا اسم المستخدم غير موجود أصلاً.
  /// فشل الكتابة بالسجل ما لازم يغيّر رد الدخول (401 يبقى 401)،
  /// فنطبع الخطأ بس وما نرميه.
  Future<void> _logFailedLogin({
    required String attemptedUsername,
    required String? userId,
    required String reason,
    required bool lockedNow,
  }) async {
    // نقص الاسم حتى ما يقدر أحد يملي السجل بنصوص طويلة جداً.
    final name = attemptedUsername.trim();
    final safeName = name.length > 100 ? '${name.substring(0, 100)}…' : name;

    try {
      await _auditLogger.log(
        _database.connection,
        userId: userId,
        action: 'LOGIN_FAILED',
        tableName: 'users',
        recordId: userId,
        description: 'محاولة دخول فاشلة باسم "$safeName": $reason',
      );

      if (lockedNow) {
        await _auditLogger.log(
          _database.connection,
          userId: userId,
          action: 'ACCOUNT_LOCKED',
          tableName: 'users',
          recordId: userId,
          description:
              'قفل اسم المستخدم "$safeName" لمدة ${lockoutDuration.inMinutes} '
              'دقيقة بعد $maxFailedAttempts محاولات فاشلة',
        );
      }
    } catch (error) {
      stderr.writeln('تعذر تسجيل محاولة الدخول الفاشلة: $error');
    }
  }

  /// ينشئ المستخدم الإداري الافتراضي إذا كانت قاعدة البيانات فارغة.
  Future<void> ensureAdminUserExists() async {
    final result = await _database.connection.execute(
      Sql.named('SELECT COUNT(*) AS total FROM users'),
    );

    final total = (result.first.toColumnMap()['total'] as num).toInt();

    if (total > 0) {
      return;
    }

    final adminId = _uuid.v4();
    final adminUsername = _readEnvironmentValue(
      'ADMIN_USERNAME',
      fallback: 'admin',
    );
    final adminPassword =
        _readEnvironmentValue('ADMIN_PASSWORD') ?? _generateStrongPassword();
    final adminFullName = _readEnvironmentValue(
      'ADMIN_FULL_NAME',
      fallback: 'مدير النظام',
    );
    final passwordHash = hashPassword(adminPassword);

    await _database.connection.execute(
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
      parameters: {
        'id': adminId,
        'full_name': adminFullName,
        'username': adminUsername,
        'password_hash': passwordHash,
        'role': 'admin',
        'is_active': true,
      },
    );

    stdout.writeln('''
تم إنشاء مستخدم إداري أولي للنظام:
username: $adminUsername
password: $adminPassword
role: admin
احفظ هذه البيانات في مكان آمن وغيّر كلمة المرور لاحقاً عند إضافة شاشة إدارة مستخدمين.
''');
  }

  /// يتحقق من بيانات الدخول ويرجع التوكن وبيانات المستخدم.
  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    final lockoutKey = username.trim().toLowerCase();
    _ensureNotLockedOut(lockoutKey);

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
        WHERE username = @username
        LIMIT 1
        '''),
      parameters: {'username': username},
    );

    // نحسب المحاولة فاشلة سواء كان المستخدم غير موجود أو كلمة المرور خاطئة،
    // ونرجع نفس الرسالة في الحالتين حتى لا يعرف المهاجم أي الأسماء موجودة.
    if (result.isEmpty) {
      await _logFailedLogin(
        attemptedUsername: username,
        userId: null,
        reason: 'اسم مستخدم غير موجود',
        lockedNow: _registerFailedAttempt(lockoutKey),
      );
      throw const ApiException(
        message: 'اسم المستخدم أو كلمة المرور غير صحيحة',
        statusCode: 401,
      );
    }

    final user = User.fromMap(result.first.toColumnMap());

    if (!verifyPassword(password, user.passwordHash)) {
      await _logFailedLogin(
        attemptedUsername: username,
        userId: user.id,
        reason: 'كلمة مرور خاطئة',
        lockedNow: _registerFailedAttempt(lockoutKey),
      );
      throw const ApiException(
        message: 'اسم المستخدم أو كلمة المرور غير صحيحة',
        statusCode: 401,
      );
    }

    // نفحص التفعيل بعد كلمة المرور حتى لا نكشف حالة الحساب لمن لا يعرفها.
    if (!user.isActive) {
      await _logFailedLogin(
        attemptedUsername: username,
        userId: user.id,
        reason: 'الحساب غير فعال',
        lockedNow: false,
      );
      throw const ApiException(message: 'هذا الحساب غير فعال', statusCode: 403);
    }

    _failedLogins.remove(lockoutKey);
    final token = _generateToken(user);

    await _auditLogger.log(
      _database.connection,
      userId: user.id,
      action: 'LOGIN',
      tableName: 'users',
      recordId: user.id,
      description: 'تسجيل دخول المستخدم ${user.username}',
    );

    return {'token': token, 'user': user.toSafeJson()};
  }

  /// يغير كلمة مرور المستخدم الحالي بعد التحقق من الكلمة القديمة.
  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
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

    final user = User.fromMap(result.first.toColumnMap());

    if (!verifyPassword(currentPassword, user.passwordHash)) {
      throw const ApiException(
        message: 'كلمة المرور الحالية غير صحيحة',
        statusCode: 400,
      );
    }

    final newPasswordHash = hashPassword(newPassword);

    await _database.connection.execute(
      Sql.named('''
        UPDATE users
        SET password_hash = @password_hash
        WHERE id = @id
        '''),
      parameters: {'id': userId, 'password_hash': newPasswordHash},
    );

    await _auditLogger.log(
      _database.connection,
      userId: user.id,
      action: 'CHANGE_PASSWORD',
      tableName: 'users',
      recordId: user.id,
      description: 'تغيير كلمة مرور المستخدم ${user.username}',
    );
  }

  /// يولد hash مع salt بسيط لتخزين كلمات المرور.
  String hashPassword(String password) {
    final salt = _uuid.v4();
    final digest = sha256.convert(utf8.encode('$salt$password'));
    return '$salt:${digest.toString()}';
  }

  /// يقارن كلمة المرور مع القيمة المخزنة.
  bool verifyPassword(String password, String storedHash) {
    final parts = storedHash.split(':');

    if (parts.length != 2) {
      return false;
    }

    final salt = parts[0];
    final expectedHash = parts[1];
    final actualHash = sha256.convert(utf8.encode('$salt$password')).toString();

    return actualHash == expectedHash;
  }

  /// ينشئ JWT يحوي بيانات المستخدم الأساسية.
  String _generateToken(User user) {
    final jwt = JWT({
      'id': user.id,
      'username': user.username,
      'fullName': user.fullName,
      'role': user.role,
    });

    return jwt.sign(
      SecretKey(AppEnvironment.jwtSecret),
      expiresIn: const Duration(days: 7),
    );
  }

  /// يقرأ متغير بيئة ويعيد fallback إذا لزم الأمر.
  String? _readEnvironmentValue(String key, {String? fallback}) {
    final value = AppEnvironment.get(key)?.trim();
    if (value != null && value.isNotEmpty) {
      return value;
    }
    return fallback;
  }

  /// يولد كلمة مرور قوية للحساب الإداري الأولي.
  String _generateStrongPassword() {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const numbers = '23456789';
    const symbols = '@#\$%&*-_!';
    const all = upper + lower + numbers + symbols;
    final random = Random.secure();

    final chars = <String>[
      upper[random.nextInt(upper.length)],
      lower[random.nextInt(lower.length)],
      numbers[random.nextInt(numbers.length)],
      symbols[random.nextInt(symbols.length)],
    ];

    while (chars.length < 14) {
      chars.add(all[random.nextInt(all.length)]);
    }

    chars.shuffle(random);
    return chars.join();
  }
}

/// حالة المحاولات الفاشلة لاسم مستخدم واحد.
class _FailedLoginState {
  int count = 0;
  DateTime? lockedUntil;
}
