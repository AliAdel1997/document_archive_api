import '../models/system_user.dart';
import '../models/user_session.dart';
import 'api_client.dart';

/// هذا الملف يحتوي أوامر إدارة المستخدمين.
class UserApiService {
  UserApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// يجلب قائمة المستخدمين.
  Future<List<SystemUser>> fetchUsers({required UserSession session}) async {
    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/users',
      token: session.token,
    );

    final usersJson = response['users'];
    if (usersJson is! List) {
      return <SystemUser>[];
    }

    return usersJson.map((item) => SystemUser.fromJson(item)).toList();
  }

  /// ينشئ مستخدماً جديداً.
  Future<SystemUser> createUser({
    required UserSession session,
    required UserUpsertPayload payload,
  }) async {
    final response = await _apiClient.post(
      baseUrl: session.baseUrl,
      path: '/users',
      token: session.token,
      body: payload.toRequestBody(),
    );

    return SystemUser.fromJson(response['user'] as Map<String, dynamic>);
  }

  /// يحدث مستخدماً موجوداً.
  Future<SystemUser> updateUser({
    required UserSession session,
    required String userId,
    required UserUpsertPayload payload,
  }) async {
    final response = await _apiClient.put(
      baseUrl: session.baseUrl,
      path: '/users/$userId',
      token: session.token,
      body: payload.toRequestBody(),
    );

    return SystemUser.fromJson(response['user'] as Map<String, dynamic>);
  }

  /// يحذف مستخدماً.
  Future<void> deleteUser({
    required UserSession session,
    required String userId,
  }) async {
    await _apiClient.delete(
      baseUrl: session.baseUrl,
      path: '/users/$userId',
      token: session.token,
    );
  }

  /// يغير كلمة مرور المستخدم الحالي.
  Future<void> changeMyPassword({
    required UserSession session,
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _apiClient.post(
      baseUrl: session.baseUrl,
      path: '/users/me/change-password',
      token: session.token,
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'confirmPassword': confirmPassword,
      },
    );
  }
}
