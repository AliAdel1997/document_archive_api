import 'package:shared_preferences/shared_preferences.dart';

/// هذا الملف مسؤول عن حفظ وقراءة إعدادات الاتصال محلياً.
class ConnectionSettingsService {
  static const String defaultBaseUrl = 'http://localhost:8081';
  static const String _baseUrlKey = 'connection.base_url';

  /// يرجع رابط الخادم المحفوظ أو القيمة الافتراضية.
  Future<String> loadBaseUrl() async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(_baseUrlKey)?.trim();

    if (value == null || value.isEmpty) {
      return defaultBaseUrl;
    }

    return normalizeBaseUrl(value);
  }

  /// يحفظ رابط الخادم بعد تنظيفه.
  Future<String> saveBaseUrl(String value) async {
    final normalized = normalizeBaseUrl(value);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_baseUrlKey, normalized);
    return normalized;
  }

  /// يعيد الإعدادات إلى الرابط الافتراضي.
  Future<String> resetBaseUrl() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_baseUrlKey, defaultBaseUrl);
    return defaultBaseUrl;
  }

  /// ينظف الرابط ويضيف البروتوكول إذا لزم الأمر.
  String normalizeBaseUrl(String value) {
    final trimmed = value.trim();
    final withScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
        ? trimmed
        : 'http://$trimmed';

    return withScheme.replaceAll(RegExp(r'/+$'), '');
  }
}
