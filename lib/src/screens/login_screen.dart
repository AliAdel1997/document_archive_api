import 'package:flutter/material.dart';

import '../models/user_session.dart';
import '../services/connection_settings_service.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';
import 'connection_settings_screen.dart';

/// هذه الشاشة مسؤولة عن تسجيل الدخول وتحديد رابط الخادم.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authApiService,
    required this.connectionSettingsService,
    required this.initialBaseUrl,
    required this.onBaseUrlChanged,
    required this.onLoginSuccess,
  });

  final AuthApiService authApiService;
  final ConnectionSettingsService connectionSettingsService;
  final String initialBaseUrl;
  final ValueChanged<String> onBaseUrlChanged;
  final ValueChanged<UserSession> onLoginSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _baseUrlController;
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isCheckingConnection = false;
  String? _errorMessage;
  String? _connectionMessage;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(text: widget.initialBaseUrl);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFEEE7DA), Color(0xFFF6F4EE), Color(0xFFD9EEE8)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            onPressed: _openConnectionSettings,
                            tooltip: 'إعدادات الاتصال',
                            icon: const Icon(Icons.settings_ethernet_outlined),
                          ),
                        ),
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: const Icon(
                            Icons.folder_copy_outlined,
                            size: 36,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'أرشفة يومية الحسابات',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1D3B37),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'واجهة بسيطة للدخول وإدارة السجلات اليومية والمرفقات.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF5F655F),
                          ),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _baseUrlController,
                          decoration: const InputDecoration(
                            labelText: 'رابط الخادم',
                            hintText: 'http://localhost:8081',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'رابط الخادم مطلوب';
                            }
                            final text = value.trim();
                            if (!text.contains('localhost') &&
                                !text.contains('127.0.0.1') &&
                                !text.startsWith('http')) {
                              return 'اكتب الرابط بصيغة مثل http://localhost:8080';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F8F7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'ملاحظة: خادم الـ API في هذا المشروع يشتغل افتراضياً على المنفذ 8081 لأن المنفذ 8080 محجوز عندك من خدمة أخرى.',
                            style: TextStyle(
                              color: Color(0xFF30524C),
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _isCheckingConnection
                              ? null
                              : _checkConnection,
                          icon: _isCheckingConnection
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.wifi_tethering_outlined),
                          label: Text(
                            _isCheckingConnection
                                ? 'جاري الفحص...'
                                : 'فحص الاتصال بالخادم',
                          ),
                        ),
                        if (_connectionMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFFAF6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _connectionMessage!,
                              style: const TextStyle(color: Color(0xFF027A48)),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _usernameController,
                          decoration: const InputDecoration(
                            labelText: 'اسم المستخدم',
                            hintText: 'مثال: admin',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'اسم المستخدم مطلوب';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'كلمة المرور',
                            hintText: 'أدخل كلمة المرور الخاصة بك',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'كلمة المرور مطلوبة';
                            }
                            return null;
                          },
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFEFEF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Color(0xFFB42318)),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _isLoading ? null : _submit,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: const Color(0xFF0F766E),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('تسجيل الدخول'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// يرسل طلب الدخول ويرفع النتيجة إلى ArchiveApp.
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _connectionMessage = null;
    });

    try {
      final session = await widget.authApiService.login(
        baseUrl: _baseUrlController.text,
        username: _usernameController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) {
        return;
      }

      widget.onLoginSuccess(session);
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = _friendlyLoginMessage(error.message);
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر الاتصال بالخادم';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// يفحص مسار health حتى يعرف المستخدم أن الخادم جاهز قبل الدخول.
  Future<void> _checkConnection() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isCheckingConnection = true;
      _errorMessage = null;
      _connectionMessage = null;
    });

    try {
      await widget.authApiService.checkServer(_baseUrlController.text);

      setState(() {
        _connectionMessage =
            'تم الاتصال بالخادم بنجاح. يمكنك الآن تسجيل الدخول.';
      });
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = _friendlyLoginMessage(error.message);
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر الاتصال بالخادم.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingConnection = false;
        });
      }
    }
  }

  /// يحسن رسالة الخطأ حسب الرابط الحالي حتى تكون أوضح للمستخدم.
  String _friendlyLoginMessage(String message) {
    final baseUrl = _baseUrlController.text.trim();

    if (baseUrl.contains(':3000')) {
      return 'أنت تستخدم المنفذ 3000، بينما خادم هذا المشروع يعمل على 8081.';
    }

    if (baseUrl.contains(':8080')) {
      return 'المنفذ 8080 عندك تابع لخدمة أخرى، استخدم http://localhost:8081 لهذا المشروع.';
    }

    return message;
  }

  /// يفتح شاشة إعدادات الاتصال ويحدث الرابط بعد الحفظ.
  Future<void> _openConnectionSettings() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: ConnectionSettingsScreen(
            initialBaseUrl: _baseUrlController.text,
            authApiService: widget.authApiService,
            connectionSettingsService: widget.connectionSettingsService,
          ),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    _baseUrlController.text = result;
    widget.onBaseUrlChanged(result);

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات الاتصال')));
  }
}
