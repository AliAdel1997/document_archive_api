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
  final Future<void> Function(String) onBaseUrlChanged;
  final Future<void> Function(UserSession) onLoginSuccess;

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
  bool _obscurePassword = true;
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
      backgroundColor: const Color(0xFFF4F7F6),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFEAF3F0), Color(0xFFF6F8F7), Color(0xFFDCEFEB)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFFE1E7E4)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                      blurRadius: 28,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 760;
                    final brandPanel = _LoginBrandPanel(theme: theme);
                    final formPanel = _buildLoginForm(theme);

                    if (!isWide) {
                      return Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            brandPanel,
                            const SizedBox(height: 20),
                            formPanel,
                          ],
                        ),
                      );
                    }

                    return IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(child: brandPanel),
                          Container(width: 1, color: const Color(0xFFE1E7E4)),
                          Expanded(child: formPanel),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginForm(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F3F1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.lock_person_outlined,
                    color: Color(0xFF0F766E),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تسجيل الدخول',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF173D38),
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'ستبقى الجلسة محفوظة حتى تضغط تسجيل الخروج.',
                        style: TextStyle(color: Color(0xFF64746F)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _buildServerTile(),
            const SizedBox(height: 18),
            TextFormField(
              controller: _usernameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.person_outline),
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
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.key_outlined),
                labelText: 'كلمة المرور',
                hintText: 'أدخل كلمة المرور الخاصة بك',
                suffixIcon: IconButton(
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                  tooltip: _obscurePassword
                      ? 'إظهار كلمة المرور'
                      : 'إخفاء كلمة المرور',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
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
              _StatusMessage(
                message: _errorMessage!,
                icon: Icons.error_outline,
                color: const Color(0xFFB42318),
                background: const Color(0xFFFFEFEF),
              ),
            ],
            if (_connectionMessage != null) ...[
              const SizedBox(height: 16),
              _StatusMessage(
                message: _connectionMessage!,
                icon: Icons.check_circle_outline,
                color: const Color(0xFF0F766E),
                background: const Color(0xFFE7F3F1),
              ),
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _isLoading ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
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
                  : const Text(
                      'دخول إلى النظام',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServerTile() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAF9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E7E4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.dns_outlined, color: Color(0xFF0F766E)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الخادم الحالي',
                  style: TextStyle(
                    color: Color(0xFF64746F),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _baseUrlController.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isCheckingConnection ? null : _checkConnection,
            tooltip: 'فحص الاتصال',
            icon: _isCheckingConnection
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.wifi_tethering_outlined),
          ),
          IconButton(
            onPressed: _openConnectionSettings,
            tooltip: 'إعدادات الاتصال',
            icon: const Icon(Icons.settings_ethernet_outlined),
          ),
        ],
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

      await widget.onLoginSuccess(session);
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
    if (_baseUrlController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'رابط الخادم مطلوب';
      });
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

    final mobileWarning = ConnectionSettingsService.mobileLocalhostWarning(
      widget.connectionSettingsService.normalizeBaseUrl(baseUrl),
    );
    if (mobileWarning != null) {
      return mobileWarning;
    }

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
    await widget.onBaseUrlChanged(result);
    setState(() {
      _connectionMessage = null;
      _errorMessage = null;
    });

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات الاتصال')));
  }
}

class _LoginBrandPanel extends StatelessWidget {
  const _LoginBrandPanel({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0B5F59), Color(0xFF0F766E), Color(0xFF2BA093)],
        ),
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Center(
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.85),
                  width: 6,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 22,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/login_icon.jpg',
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'أرشفة مستندات الحسابات',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: const Text(
              'تم التنفيذ بواسطة علي عادل (DuraTec)',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.message,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String message;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
