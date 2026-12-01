import 'dart:io';

import 'package:path/path.dart' as p;

/// هذا الكلاس يحمّل ملف .env المحلي ويعطي أولوية لمتغيرات النظام الفعلية.
class AppEnvironment {
  AppEnvironment._();

  static final Map<String, String> _fileValues = <String, String>{};
  static bool _loaded = false;
  static String? _baseDirectory;

  /// أقل طول مقبول لسر JWT (32 حرفاً ≈ 128 بت عشوائية عند توليده بـ GUID).
  static const int minJwtSecretLength = 32;

  /// قيم افتراضية معروفة يجب ألا تُستخدم أبداً كسر حقيقي.
  static const Set<String> _knownWeakSecrets = {
    'super-secret-key',
    'replace-with-a-long-random-secret',
    'change-me',
  };

  /// المجلد الأساسي للخادم: كل المسارات النسبية (.env, database/, uploads/)
  /// تُحسب منه بدلاً من مجلد التشغيل الحالي.
  ///
  /// - إذا ضُبط APP_BASE_DIR في متغيرات النظام يُستخدم كما هو.
  /// - عند التشغيل بـ `dart run` يكون الملف التنفيذي هو dart.exe نفسه،
  ///   فنستخدم مجلد التشغيل الحالي (بيئة التطوير).
  /// - عند التشغيل كـ exe مُجمّع نستخدم مجلد الـ exe، فلا يهم من أين شُغّل.
  static String get baseDirectory {
    return _baseDirectory ??= _resolveBaseDirectory();
  }

  static String _resolveBaseDirectory() {
    final override = Platform.environment['APP_BASE_DIR']?.trim();
    if (override != null && override.isNotEmpty) {
      return p.normalize(p.absolute(override));
    }

    final executable = Platform.resolvedExecutable;
    final executableName = p.basenameWithoutExtension(executable).toLowerCase();
    if (executableName == 'dart' || executableName == 'dartaotruntime') {
      return Directory.current.path;
    }

    return p.dirname(executable);
  }

  /// يحول مساراً نسبياً (مثل uploads/x.pdf) إلى مسار مطلق داخل المجلد الأساسي.
  static String resolvePath(String relativePath) {
    return p.join(baseDirectory, relativePath);
  }

  /// يرجع سر JWT بعد التحقق من قوته، أو يرمي StateError.
  /// يُستدعى عند الإقلاع حتى يفشل الخادم مبكراً بدلاً من العمل بسر ضعيف.
  static String get jwtSecret {
    final secret = get('JWT_SECRET');

    if (secret == null) {
      throw StateError('JWT_SECRET غير مضبوط في ملف .env');
    }

    if (_knownWeakSecrets.contains(secret.toLowerCase())) {
      throw StateError('JWT_SECRET ما زال على القيمة الافتراضية من المثال');
    }

    if (secret.length < minJwtSecretLength) {
      throw StateError(
        'JWT_SECRET قصير جداً (${secret.length} حرفاً). '
        'الحد الأدنى $minJwtSecretLength حرفاً',
      );
    }

    return secret;
  }

  /// يقرأ ملف .env مرة واحدة فقط من المجلد الأساسي للخادم.
  static Future<void> load({String fileName = '.env'}) async {
    if (_loaded) {
      return;
    }

    _loaded = true;

    final envFile = File(resolvePath(fileName));
    if (!await envFile.exists()) {
      return;
    }

    final lines = await envFile.readAsLines();
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }

      final separatorIndex = line.indexOf('=');
      if (separatorIndex <= 0) {
        continue;
      }

      final key = line.substring(0, separatorIndex).trim();
      var value = line.substring(separatorIndex + 1).trim();

      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }

      if (key.isNotEmpty) {
        _fileValues[key] = value;
      }
    }
  }

  /// يرجع قيمة المتغير مع أولوية لمتغيرات البيئة الفعلية ثم ملف .env.
  static String? get(String key, {String? fallback}) {
    final systemValue = Platform.environment[key]?.trim();
    if (systemValue != null && systemValue.isNotEmpty) {
      return systemValue;
    }

    final fileValue = _fileValues[key]?.trim();
    if (fileValue != null && fileValue.isNotEmpty) {
      return fileValue;
    }

    return fallback;
  }

  /// يقرأ رقماً صحيحاً موجباً من البيئة مع قيمة افتراضية.
  static int getPositiveInt(String key, {required int fallback}) {
    final value = int.tryParse(get(key) ?? '');
    if (value == null || value <= 0) {
      return fallback;
    }
    return value;
  }

  /// يحول المتغير إلى bool عند الحاجة.
  static bool getBool(String key, {bool fallback = false}) {
    final value = get(key);
    if (value == null) {
      return fallback;
    }

    return value.toLowerCase() == 'true' || value == '1';
  }
}
