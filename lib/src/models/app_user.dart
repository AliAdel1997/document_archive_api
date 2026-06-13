/// هذا الموديل يمثل المستخدم الراجع من الـ API بعد تسجيل الدخول.
class AppUser {
  AppUser({
    required this.id,
    required this.fullName,
    required this.username,
    required this.role,
  });

  final String id;
  final String fullName;
  final String username;
  final String role;

  /// يبني المستخدم من JSON.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
    );
  }

  /// يحول بيانات المستخدم إلى JSON حتى يمكن حفظ الجلسة محلياً.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName,
      'username': username,
      'role': role,
    };
  }
}
