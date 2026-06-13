/// هذا الملف يمثل المستخدم داخل النظام.
class User {
  User({
    required this.id,
    required this.fullName,
    required this.username,
    required this.passwordHash,
    required this.role,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String username;
  final String passwordHash;
  final String role;
  final bool isActive;
  final DateTime createdAt;

  /// يحول بيانات قاعدة البيانات إلى كائن User.
  factory User.fromMap(Map<String, dynamic> map) {
    return User(
      id: map['id'].toString(),
      fullName: map['full_name'].toString(),
      username: map['username'].toString(),
      passwordHash: map['password_hash'].toString(),
      role: map['role'].toString(),
      isActive: map['is_active'] as bool? ?? true,
      createdAt: _parseDateTime(map['created_at']),
    );
  }

  /// يرجع JSON كامل عند الحاجة.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fullName': fullName,
      'username': username,
      'passwordHash': passwordHash,
      'role': role,
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// يرجع JSON آمن بدون كلمة المرور.
  Map<String, dynamic> toSafeJson() {
    return {
      'id': id,
      'fullName': fullName,
      'username': username,
      'role': role,
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// يحول القيمة إلى DateTime بشكل آمن.
  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) {
      return value;
    }

    return DateTime.parse(value.toString());
  }
}
