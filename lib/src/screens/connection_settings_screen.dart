import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/auth_api_service.dart';
import '../services/connection_settings_service.dart';

/// هذه الشاشة تعرض إعدادات الاتصال بالخادم مع الحفظ المحلي.
class ConnectionSettingsScreen extends StatefulWidget {
  const ConnectionSettingsScreen({
    super.key,
    required this.initialBaseUrl,
    required this.authApiService,
    required this.connectionSettingsService,
  });

  final String initialBaseUrl;
  final AuthApiService authApiService;
  final ConnectionSettingsService connectionSettingsService;

  @override
  State<ConnectionSettingsScreen> createState() =>
      _ConnectionSettingsScreenState();
}

class _ConnectionSettingsScreenState extends State<ConnectionSettingsScreen> {
  static const _mobileNote =
      '\n\nمن الهاتف أو التابلت: اكتب عنوان IP للحاسبة اللي عليها الخادم، '
      'وخلي الجهازين على نفس شبكة الواي فاي.';

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _baseUrlController;

  bool _isSaving = false;
  bool _isChecking = false;
  String? _message;
  bool _isSuccessMessage = false;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(text: widget.initialBaseUrl);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات الاتصال'),
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'يمكنك من هنا تعديل رابط الخادم وحفظه محلياً داخل التطبيق.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _baseUrlController,
                        decoration: InputDecoration(
                          labelText: 'رابط الخادم',
                          hintText: ConnectionSettingsService.exampleBaseUrl,
                          errorMaxLines: 3,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'رابط الخادم مطلوب';
                          }

                          final text = value.trim();
                          if (!text.contains('.') &&
                              !text.contains('localhost') &&
                              !text.startsWith('http')) {
                            return 'اكتب الرابط بصيغة مثل ${ConnectionSettingsService.exampleBaseUrl}';
                          }

                          return ConnectionSettingsService.mobileLocalhostWarning(
                            widget.connectionSettingsService.normalizeBaseUrl(
                              text,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F8F7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'يفضل استخدام المنفذ 8081 لهذا المشروع. إذا غيرت الخادم أثناء تسجيل الدخول الحالي، قد تحتاج تسجيل خروج ثم دخول من جديد.'
                          '${ConnectionSettingsService.isMobileDevice ? _mobileNote : ''}',
                          style: const TextStyle(
                            color: Color(0xFF30524C),
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isChecking ? null : _checkConnection,
                              icon: _isChecking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.wifi_tethering_outlined),
                              label: Text(
                                _isChecking ? 'جاري الفحص...' : 'فحص الاتصال',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isSaving ? null : _resetToDefault,
                              icon: const Icon(Icons.restart_alt_outlined),
                              label: const Text('إرجاع الافتراضي'),
                            ),
                          ),
                        ],
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _isSuccessMessage
                                ? const Color(0xFFEFFAF6)
                                : const Color(0xFFFFEFEF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _message!,
                            style: TextStyle(
                              color: _isSuccessMessage
                                  ? const Color(0xFF027A48)
                                  : const Color(0xFFB42318),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('إلغاء'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: _isSaving ? null : _saveSettings,
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('حفظ الإعدادات'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// يفحص مسار health للرابط الحالي.
  Future<void> _checkConnection() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isChecking = true;
      _message = null;
    });

    try {
      await widget.authApiService.checkServer(_baseUrlController.text);

      setState(() {
        _isSuccessMessage = true;
        _message = 'تم الاتصال بالخادم بنجاح.';
      });
    } on ApiClientException catch (error) {
      setState(() {
        _isSuccessMessage = false;
        _message = error.message;
      });
    } catch (_) {
      setState(() {
        _isSuccessMessage = false;
        _message = 'تعذر الاتصال بالخادم.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isChecking = false;
        });
      }
    }
  }

  /// يحفظ رابط الخادم محلياً ويرجعه للشاشة السابقة.
  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
      _message = null;
    });

    try {
      final savedValue = await widget.connectionSettingsService.saveBaseUrl(
        _baseUrlController.text,
      );

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop(savedValue);
    } catch (_) {
      setState(() {
        _isSuccessMessage = false;
        _message = 'تعذر حفظ إعدادات الاتصال.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  /// يعيد رابط الخادم إلى القيمة الافتراضية.
  Future<void> _resetToDefault() async {
    final defaultValue = await widget.connectionSettingsService.resetBaseUrl();
    _baseUrlController.text = defaultValue;

    setState(() {
      _isSuccessMessage = true;
      _message = 'تمت إعادة الإعدادات إلى القيمة الافتراضية.';
    });
  }
}
