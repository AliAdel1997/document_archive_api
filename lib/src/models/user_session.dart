import 'app_user.dart';

/// هذا الموديل يجمع التوكن مع بيانات المستخدم الحالي.
class UserSession {
  UserSession({required this.baseUrl, required this.token, required this.user});

  final String baseUrl;
  final String token;
  final AppUser user;

  /// يبني نسخة جديدة من الجلسة مع تغييرات محددة.
  UserSession copyWith({
    String? baseUrl,
    String? token,
    AppUser? user,
  }) {
    return UserSession(
      baseUrl: baseUrl ?? this.baseUrl,
      token: token ?? this.token,
      user: user ?? this.user,
    );
  }
}
