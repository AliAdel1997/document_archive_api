import 'package:flutter/material.dart';

import '../models/system_user.dart';

/// هذه الشاشة تُستخدم لإضافة مستخدم أو تعديل بياناته.
class UserFormScreen extends StatefulWidget {
  const UserFormScreen({super.key, this.initialUser});

  final SystemUser? initialUser;

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullNameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late String _role;
  late bool _isActive;

  bool get _isEditMode => widget.initialUser != null;

  @override
  void initState() {
    super.initState();
    final user = widget.initialUser;

    _fullNameController = TextEditingController(text: user?.fullName ?? '');
    _usernameController = TextEditingController(text: user?.username ?? '');
    _passwordController = TextEditingController();
    _role = user?.role ?? 'accountant';
    _isActive = user?.isActive ?? true;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditMode ? 'تعديل مستخدم' : 'إضافة مستخدم'),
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
                    children: [
                      TextFormField(
                        controller: _fullNameController,
                        decoration: const InputDecoration(
                          labelText: 'الاسم الكامل',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'الاسم الكامل مطلوب';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _usernameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'اسم المستخدم مطلوب';
                          }
                          if (value.trim().length < 3) {
                            return 'اسم المستخدم 3 أحرف على الأقل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _role,
                        decoration: const InputDecoration(labelText: 'الدور'),
                        items: const [
                          DropdownMenuItem(
                            value: 'admin',
                            child: Text('مدير النظام'),
                          ),
                          DropdownMenuItem(
                            value: 'accountant',
                            child: Text('محاسب'),
                          ),
                          DropdownMenuItem(
                            value: 'viewer',
                            child: Text('مشاهد'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() {
                            _role = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: _isEditMode
                              ? 'كلمة مرور جديدة اختيارية'
                              : 'كلمة المرور',
                        ),
                        validator: (value) {
                          if (!_isEditMode &&
                              (value == null || value.trim().isEmpty)) {
                            return 'كلمة المرور مطلوبة';
                          }
                          if (value != null &&
                              value.trim().isNotEmpty &&
                              value.trim().length < 8) {
                            return 'كلمة المرور 8 أحرف على الأقل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        value: _isActive,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('الحساب نشط'),
                        subtitle: const Text(
                          'يمكن للمستخدم النشط فقط تسجيل الدخول',
                        ),
                        onChanged: (value) {
                          setState(() {
                            _isActive = value;
                          });
                        },
                      ),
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
                              onPressed: _submit,
                              child: Text(
                                _isEditMode ? 'حفظ التعديل' : 'إنشاء',
                              ),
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

  /// يجمع البيانات ويرجعها إلى شاشة الإدارة.
  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    Navigator.of(context).pop(
      UserUpsertPayload(
        fullName: _fullNameController.text.trim(),
        username: _usernameController.text.trim(),
        role: _role,
        isActive: _isActive,
        password: _passwordController.text,
      ),
    );
  }
}
