import 'app_user.dart';

/// هذا الموديل يجمع التوكن مع بيانات المستخدم الحالي.
class UserSession {
  UserSession({required this.baseUrl, required this.token, required this.user});

  final String baseUrl;
  final String token;
  final AppUser user;

  /// يبني الجلسة من JSON محفوظ محلياً.
  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      baseUrl: json['baseUrl']?.toString() ?? '',
      token: json['token']?.toString() ?? '',
      user: AppUser.fromJson(json['user'] as Map<String, dynamic>? ?? {}),
    );
  }

  /// يحول الجلسة إلى JSON حتى تبقى محفوظة بعد إغلاق التطبيق.
  Map<String, dynamic> toJson() {
    return {
      'baseUrl': baseUrl,
      'token': token,
      'user': user.toJson(),
    };
  }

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
