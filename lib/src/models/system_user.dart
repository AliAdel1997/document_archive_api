/// هذا الموديل يمثل مستخدم النظام داخل شاشة الإدارة.
class SystemUser {
  SystemUser({
    required this.id,
    required this.fullName,
    required this.username,
    required this.role,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String username;
  final String role;
  final bool isActive;
  final String createdAt;

  /// يبني المستخدم من JSON الراجع من الـ API.
  factory SystemUser.fromJson(Map<String, dynamic> json) {
    return SystemUser(
      id: json['id']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      isActive: json['isActive'] as bool? ?? true,
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

/// هذا الكلاس يحمل بيانات إنشاء/تعديل المستخدم قبل إرسالها للسيرفر.
class UserUpsertPayload {
  UserUpsertPayload({
    required this.fullName,
    required this.username,
    required this.role,
    required this.isActive,
    this.password = '',
  });

  final String fullName;
  final String username;
  final String role;
  final bool isActive;
  final String password;

  /// يحول البيانات إلى body مناسب للـ API.
  Map<String, dynamic> toRequestBody() {
    return {
      'fullName': fullName,
      'username': username,
      'role': role,
      'isActive': isActive,
      'password': password,
    };
  }
}
