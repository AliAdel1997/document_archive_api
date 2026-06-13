import 'dart:io';

/// هذا الكلاس يحمّل ملف .env المحلي ويعطي أولوية لمتغيرات النظام الفعلية.
class AppEnvironment {
  AppEnvironment._();

  static final Map<String, String> _fileValues = <String, String>{};
  static bool _loaded = false;

  /// يقرأ ملف .env مرة واحدة فقط إذا كان موجوداً في مجلد التشغيل الحالي.
  static Future<void> load({String fileName = '.env'}) async {
    if (_loaded) {
      return;
    }

    _loaded = true;

    final envFile = File(fileName);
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

  /// يحول المتغير إلى bool عند الحاجة.
  static bool getBool(String key, {bool fallback = false}) {
    final value = get(key);
    if (value == null) {
      return fallback;
    }

    return value.toLowerCase() == 'true' || value == '1';
  }
}
