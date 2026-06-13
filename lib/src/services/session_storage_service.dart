import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_session.dart';

/// يحفظ جلسة المستخدم محلياً حتى لا يحتاج تسجيل الدخول في كل تشغيل.
class SessionStorageService {
  static const String _sessionKey = 'auth.session';

  Future<UserSession?> loadSession() async {
    final preferences = await SharedPreferences.getInstance();
    final rawSession = preferences.getString(_sessionKey);

    if (rawSession == null || rawSession.trim().isEmpty) {
      return null;
    }

    try {
      final json = jsonDecode(rawSession) as Map<String, dynamic>;
      final session = UserSession.fromJson(json);

      if (session.baseUrl.isEmpty || session.token.isEmpty) {
        await clearSession();
        return null;
      }

      return session;
    } catch (_) {
      await clearSession();
      return null;
    }
  }

  Future<void> saveSession(UserSession session) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  Future<void> clearSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionKey);
  }
}
