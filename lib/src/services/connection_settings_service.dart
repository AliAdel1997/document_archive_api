import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// هذا الملف مسؤول عن حفظ وقراءة إعدادات الاتصال محلياً.
class ConnectionSettingsService {
  static const String defaultBaseUrl = 'http://localhost:8081';
  static const String _baseUrlKey = 'connection.base_url';

  /// مثال يظهر بحقل الرابط. بالهاتف localhost يعني الهاتف نفسه، فنعرض
  /// مثال بعنوان IP بدله.
  static String get exampleBaseUrl =>
      isMobileDevice ? 'http://192.168.1.10:8081' : defaultBaseUrl;

  /// التطبيق شغال على هاتف أو تابلت (أندرويد أو iOS).
  static bool get isMobileDevice =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// تحذير إذا الرابط يشير للجهاز نفسه وإحنا على هاتف: الخادم على الحاسبة،
  /// فلازم نكتب عنوان IP مالها بالشبكة.
  static String? mobileLocalhostWarning(String baseUrl) {
    if (!isMobileDevice) return null;
    final host = Uri.tryParse(baseUrl)?.host.toLowerCase() ?? '';
    if (host == 'localhost' || host.startsWith('127.')) {
      return 'على الهاتف أو التابلت ما ينفع localhost. اكتب عنوان IP للحاسبة '
          'اللي عليها الخادم، مثل http://192.168.1.10:8081 (لازم الجهازين على نفس الشبكة).';
    }
    return null;
  }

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
