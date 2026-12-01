import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:postgres/postgres.dart';

import '../utils/app_environment.dart';

/// هذا الملف مسؤول عن فتح الاتصال مع PostgreSQL وتهيئة الجداول.
class Database {
  Database._();

  static final Database instance = Database._();

  late final Connection _connection;
  bool _isConnected = false;

  /// يرجع الاتصال الحالي حتى تستخدمه الخدمات في الاستعلامات.
  Connection get connection => _connection;

  /// يفتح الاتصال مرة واحدة فقط.
  Future<void> connect() async {
    if (_isConnected) {
      return;
    }

    final connectionConfig = _resolveConnectionConfig();

    _connection = await Connection.open(
      Endpoint(
        host: connectionConfig.host,
        port: connectionConfig.port,
        database: connectionConfig.databaseName,
        username: connectionConfig.username,
        password: connectionConfig.password,
      ),
      settings: ConnectionSettings(
        sslMode:
            connectionConfig.useSsl ? SslMode.require : SslMode.disable,
      ),
    );

    _isConnected = true;
  }

  /// يطبق ملف الـ schema حتى تكون الجداول جاهزة قبل التشغيل.
  Future<void> initialize() async {
    await connect();
    await _runSchema();
  }

  /// يغلق الاتصال عند إيقاف الخادم.
  Future<void> close() async {
    if (_isConnected) {
      await _connection.close();
      _isConnected = false;
    }
  }

  /// يقرأ ملف SQL ويشغل الأوامر بالتسلسل.
  Future<void> _runSchema() async {
    final schemaFile = File(
      AppEnvironment.resolvePath(p.join('database', 'schema.sql')),
    );

    if (!await schemaFile.exists()) {
      throw Exception('Schema file not found: ${schemaFile.path}');
    }

    final schemaSql = await schemaFile.readAsString();
    final statements = schemaSql
        .split(';')
        .map((statement) => statement.trim())
        .where((statement) => statement.isNotEmpty);

    for (final statement in statements) {
      await _connection.execute(Sql.named(statement));
    }
  }

  _DatabaseConnectionConfig _resolveConnectionConfig() {
    final databaseUrl = AppEnvironment.get('DATABASE_URL');
    if (databaseUrl != null && databaseUrl.isNotEmpty) {
      final uri = Uri.parse(databaseUrl);
      final userInfoParts = uri.userInfo.split(':');
      final username = userInfoParts.isNotEmpty
          ? Uri.decodeComponent(userInfoParts.first)
          : 'postgres';
      final password = userInfoParts.length > 1
          ? Uri.decodeComponent(userInfoParts.sublist(1).join(':'))
          : 'postgres';
      final databaseName = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.first
          : 'document_archiving';
      final sslMode = uri.queryParameters['sslmode']?.toLowerCase();

      return _DatabaseConnectionConfig(
        host: uri.host.isEmpty ? 'localhost' : uri.host,
        port: uri.hasPort ? uri.port : 5432,
        databaseName: databaseName,
        username: username,
        password: password,
        useSsl: sslMode == 'require' || sslMode == 'verify-full',
      );
    }

    return _DatabaseConnectionConfig(
      host: AppEnvironment.get('DB_HOST', fallback: 'localhost')!,
      port: int.tryParse(AppEnvironment.get('DB_PORT', fallback: '5432')!) ??
          5432,
      databaseName:
          AppEnvironment.get('DB_NAME', fallback: 'document_archiving')!,
      username: AppEnvironment.get('DB_USER', fallback: 'postgres')!,
      password: AppEnvironment.get('DB_PASSWORD', fallback: 'postgres')!,
      useSsl: AppEnvironment.getBool('DB_SSL'),
    );
  }
}

class _DatabaseConnectionConfig {
  const _DatabaseConnectionConfig({
    required this.host,
    required this.port,
    required this.databaseName,
    required this.username,
    required this.password,
    required this.useSsl,
  });

  final String host;
  final int port;
  final String databaseName;
  final String username;
  final String password;
  final bool useSsl;
}
