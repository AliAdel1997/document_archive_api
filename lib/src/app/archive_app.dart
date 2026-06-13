import 'package:flutter/material.dart';

import '../models/user_session.dart';
import '../screens/journals_screen.dart';
import '../screens/login_screen.dart';
import '../services/auth_api_service.dart';
import '../services/connection_settings_service.dart';
import '../services/journal_api_service.dart';

/// هذا الملف يجمع حالة الجلسة وينقل المستخدم بين الدخول والصفحة الرئيسية.
class ArchiveApp extends StatefulWidget {
  const ArchiveApp({super.key});

  @override
  State<ArchiveApp> createState() => _ArchiveAppState();
}

class _ArchiveAppState extends State<ArchiveApp> {
  final _connectionSettingsService = ConnectionSettingsService();
  UserSession? _session;
  String _baseUrl = ConnectionSettingsService.defaultBaseUrl;
  bool _isInitializing = true;

  @override
  void initState() {
    super.initState();
    _loadConnectionSettings();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'نظام أرشفة الحسابات',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF6F4EE),
        cardTheme: const CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFD7D0C3)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF0F766E), width: 1.5),
          ),
        ),
      ),
      builder: (context, child) {
        if (_isInitializing) {
          return const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return child!;
      },
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: _session == null
            ? LoginScreen(
                authApiService: AuthApiService(),
                initialBaseUrl: _baseUrl,
                onBaseUrlChanged: _handleBaseUrlChanged,
                connectionSettingsService: _connectionSettingsService,
                onLoginSuccess: _handleLoginSuccess,
              )
            : JournalsScreen(
                session: _session!,
                journalApiService: JournalApiService(),
                onBaseUrlChanged: _handleBaseUrlChanged,
                connectionSettingsService: _connectionSettingsService,
                onLogout: _handleLogout,
              ),
      ),
    );
  }

  /// يقرأ إعدادات الاتصال المحلية عند بدء التطبيق.
  Future<void> _loadConnectionSettings() async {
    final baseUrl = await _connectionSettingsService.loadBaseUrl();

    if (!mounted) {
      return;
    }

    setState(() {
      _baseUrl = baseUrl;
      _isInitializing = false;
    });
  }

  /// تحفظ الجلسة داخل الذاكرة بعد نجاح تسجيل الدخول.
  void _handleLoginSuccess(UserSession session) {
    setState(() {
      _session = session;
    });
  }

  /// تمسح الجلسة الحالية وتعيد المستخدم لصفحة الدخول.
  void _handleLogout() {
    setState(() {
      _session = null;
    });
  }

  /// يحدث رابط الخادم داخل التطبيق بعد تغييره من الإعدادات.
  void _handleBaseUrlChanged(String baseUrl) {
    setState(() {
      _baseUrl = baseUrl;
      if (_session != null) {
        _session = _session!.copyWith(baseUrl: baseUrl);
      }
    });
  }
}
