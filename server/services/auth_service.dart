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

/// هذا الملف يحتوي على منطق تسجيل الدخول وإنشاء التوكن.
class AuthService {
  AuthService({Database? database, Uuid? uuid})
    : _database = database ?? Database.instance,
      _uuid = uuid ?? const Uuid();

  final Database _database;
  final Uuid _uuid;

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

    if (result.isEmpty) {
      throw const ApiException(
        message: 'اسم المستخدم أو كلمة المرور غير صحيحة',
        statusCode: 401,
      );
    }

    final user = User.fromMap(result.first.toColumnMap());

    if (!user.isActive) {
      throw const ApiException(message: 'هذا الحساب غير فعال', statusCode: 403);
    }

    if (!verifyPassword(password, user.passwordHash)) {
      throw const ApiException(
        message: 'اسم المستخدم أو كلمة المرور غير صحيحة',
        statusCode: 401,
      );
    }

    final token = _generateToken(user);

    await _database.connection.execute(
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
        'user_id': user.id,
        'action': 'LOGIN',
        'table_name': 'users',
        'record_id': user.id,
        'description': 'تسجيل دخول المستخدم ${user.username}',
      },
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
        statusCode: 401,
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

    await _database.connection.execute(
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
        'user_id': user.id,
        'action': 'CHANGE_PASSWORD',
        'table_name': 'users',
        'record_id': user.id,
        'description': 'تغيير كلمة مرور المستخدم ${user.username}',
      },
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

    return jwt.sign(SecretKey(_jwtSecret), expiresIn: const Duration(days: 7));
  }

  /// يرجع السر المستخدم في التوقيع.
  String get _jwtSecret {
    final secret = AppEnvironment.get('JWT_SECRET')?.trim();
    if (secret != null && secret.isNotEmpty) {
      return secret;
    }
    return 'super-secret-key';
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
