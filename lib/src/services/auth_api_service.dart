import '../models/app_user.dart';
import '../models/user_session.dart';
import 'api_client.dart';

/// هذا الملف يحتوي على أوامر المصادقة فقط.
class AuthApiService {
  AuthApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// يفحص أن الخادم يعمل ويستجيب على مسار health.
  Future<void> checkServer(String baseUrl) async {
    await _apiClient.get(baseUrl: _normalizeBaseUrl(baseUrl), path: '/health');
  }

  /// يرسل اسم المستخدم وكلمة المرور ويرجع الجلسة.
  Future<UserSession> login({
    required String baseUrl,
    required String username,
    required String password,
  }) async {
    final response = await _apiClient.post(
      baseUrl: _normalizeBaseUrl(baseUrl),
      path: '/auth/login',
      body: {'username': username, 'password': password},
    );

    return UserSession(
      baseUrl: _normalizeBaseUrl(baseUrl),
      token: response['token']?.toString() ?? '',
      user: AppUser.fromJson(response['user'] as Map<String, dynamic>),
    );
  }

  /// ينظف رابط الخادم من الشرطة الأخيرة.
  String _normalizeBaseUrl(String value) {
    final trimmed = value.trim();
    final withScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
        ? trimmed
        : 'http://$trimmed';
    return withScheme.replaceAll(RegExp(r'/+$'), '');
  }
}
