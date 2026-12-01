import 'package:flutter/material.dart';

import '../models/user_session.dart';
import '../screens/journals_screen.dart';
import '../screens/login_screen.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';
import '../services/connection_settings_service.dart';
import '../services/journal_api_service.dart';
import '../services/session_storage_service.dart';

/// هذا الملف يجمع حالة الجلسة وينقل المستخدم بين الدخول والصفحة الرئيسية.
class ArchiveApp extends StatefulWidget {
  const ArchiveApp({super.key});

  @override
  State<ArchiveApp> createState() => _ArchiveAppState();
}

class _ArchiveAppState extends State<ArchiveApp> {
  final _connectionSettingsService = ConnectionSettingsService();
  final _sessionStorageService = SessionStorageService();
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  UserSession? _session;
  String _baseUrl = ConnectionSettingsService.defaultBaseUrl;
  bool _isInitializing = true;

  @override
  void initState() {
    super.initState();
    ApiClient.onSessionExpired = _handleSessionExpired;
    _loadStartupState();
  }

  @override
  void dispose() {
    if (ApiClient.onSessionExpired == _handleSessionExpired) {
      ApiClient.onSessionExpired = null;
    }
    super.dispose();
  }

  /// يعيد المستخدم لشاشة الدخول عندما يرفض الخادم التوكن المحفوظ.
  void _handleSessionExpired() {
    if (_session == null) {
      return;
    }

    _handleLogout();
    _scaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text('انتهت صلاحية الجلسة، الرجاء تسجيل الدخول مرة أخرى'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: _scaffoldMessengerKey,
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
            child: Scaffold(body: Center(child: CircularProgressIndicator())),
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

  /// يقرأ إعدادات الاتصال والجلسة المحفوظة عند بدء التطبيق.
  Future<void> _loadStartupState() async {
    final baseUrl = await _connectionSettingsService.loadBaseUrl();
    final savedSession = await _sessionStorageService.loadSession();

    if (!mounted) {
      return;
    }

    setState(() {
      _session = savedSession;
      _baseUrl = savedSession?.baseUrl ?? baseUrl;
      _isInitializing = false;
    });
  }

  /// تحفظ الجلسة بعد نجاح تسجيل الدخول.
  Future<void> _handleLoginSuccess(UserSession session) async {
    await _sessionStorageService.saveSession(session);

    if (!mounted) {
      return;
    }

    setState(() {
      _session = session;
      _baseUrl = session.baseUrl;
    });
  }

  /// تمسح الجلسة الحالية وتعيد المستخدم لصفحة الدخول.
  Future<void> _handleLogout() async {
    await _sessionStorageService.clearSession();

    if (!mounted) {
      return;
    }

    setState(() {
      _session = null;
    });
  }

  /// يحدث رابط الخادم داخل التطبيق بعد تغييره من الإعدادات.
  Future<void> _handleBaseUrlChanged(String baseUrl) async {
    final updatedSession = _session?.copyWith(baseUrl: baseUrl);

    if (updatedSession != null) {
      await _sessionStorageService.saveSession(updatedSession);
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _baseUrl = baseUrl;
      _session = updatedSession;
    });
  }
}
