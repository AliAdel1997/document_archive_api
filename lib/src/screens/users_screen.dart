import 'package:flutter/material.dart';

import '../models/system_user.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/user_api_service.dart';
import 'user_form_screen.dart';

/// هذه الشاشة تعرض إدارة المستخدمين للمدير فقط.
class UsersScreen extends StatefulWidget {
  const UsersScreen({
    super.key,
    required this.session,
    required this.userApiService,
  });

  final UserSession session;
  final UserApiService userApiService;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _searchController = TextEditingController();
  List<SystemUser> _users = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة المستخدمين'),
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateForm,
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة مستخدم'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadUsers,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeaderCard(context),
            const SizedBox(height: 16),
            _buildSearchCard(),
            const SizedBox(height: 16),
            _buildBody(),
          ],
        ),
      ),
    );
  }

  /// يعرض ملخصاً سريعاً عن إدارة المستخدمين.
  Widget _buildHeaderCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1D3B37), Color(0xFF0F766E), Color(0xFF69B3AB)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'إدارة المستخدمين والصلاحيات',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'من هنا يمكنك إضافة المستخدمين وتعديل أدوارهم وتفعيلهم أو تعطيلهم.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }

  /// يعرض حقل بحث محلي داخل قائمة المستخدمين.
  Widget _buildSearchCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'بحث بالاسم أو اسم المستخدم أو الدور',
            suffixIcon: IconButton(
              onPressed: () {
                _searchController.clear();
                setState(() {});
              },
              icon: const Icon(Icons.clear),
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
    );
  }

  /// يعرض محتوى الشاشة حسب الحالة الحالية.
  Widget _buildBody() {
    if (_isLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_errorMessage != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(_errorMessage!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loadUsers,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    if (_users.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا يوجد مستخدمون حالياً'),
        ),
      );
    }

    final filteredUsers = _filteredUsers;
    if (filteredUsers.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا توجد نتائج مطابقة للبحث الحالي'),
        ),
      );
    }

    return Column(children: filteredUsers.map(_buildUserCard).toList());
  }

  /// يرسم بطاقة مستخدم واحدة.
  Widget _buildUserCard(SystemUser user) {
    final isCurrentUser = user.id == widget.session.user.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    user.fullName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _StatusChip(
                  label: user.isActive ? 'نشط' : 'معطل',
                  color: user.isActive
                      ? const Color(0xFFE7F6EC)
                      : const Color(0xFFFFEFEF),
                  textColor: user.isActive
                      ? const Color(0xFF067647)
                      : const Color(0xFFB42318),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoBadge(label: 'المستخدم', value: user.username),
                _InfoBadge(label: 'الدور', value: _roleLabel(user.role)),
                if (user.createdAt.isNotEmpty)
                  _InfoBadge(label: 'أنشئ في', value: user.createdAt),
                if (isCurrentUser)
                  const _CurrentUserBadge(),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _openEditForm(user),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _deleteUser(user),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// يجلب المستخدمين من الـ API.
  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final users = await widget.userApiService.fetchUsers(
        session: widget.session,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _users = users;
      });
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر تحميل المستخدمين';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// يفتح شاشة إنشاء مستخدم.
  Future<void> _openCreateForm() async {
    final result = await Navigator.of(context).push<UserUpsertPayload>(
      MaterialPageRoute(
        builder: (_) => const Directionality(
          textDirection: TextDirection.rtl,
          child: UserFormScreen(),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    try {
      await widget.userApiService.createUser(
        session: widget.session,
        payload: result,
      );
      _showMessage('تم إنشاء المستخدم بنجاح');
      await _loadUsers();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر إنشاء المستخدم');
    }
  }

  /// يفتح شاشة تعديل مستخدم موجود.
  Future<void> _openEditForm(SystemUser user) async {
    final result = await Navigator.of(context).push<UserUpsertPayload>(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: UserFormScreen(initialUser: user),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    try {
      await widget.userApiService.updateUser(
        session: widget.session,
        userId: user.id,
        payload: result,
      );
      _showMessage('تم تحديث المستخدم');
      await _loadUsers();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر تحديث المستخدم');
    }
  }

  /// يحذف مستخدماً بعد تأكيد المستخدم.
  Future<void> _deleteUser(SystemUser user) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('حذف المستخدم'),
              content: Text('هل تريد حذف المستخدم ${user.fullName}؟'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('حذف'),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirmed) {
      return;
    }

    try {
      await widget.userApiService.deleteUser(
        session: widget.session,
        userId: user.id,
      );
      _showMessage('تم حذف المستخدم');
      await _loadUsers();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر حذف المستخدم');
    }
  }

  /// يرجع قائمة المستخدمين بعد تطبيق البحث المحلي.
  List<SystemUser> get _filteredUsers {
    final search = _searchController.text.trim().toLowerCase();
    if (search.isEmpty) {
      return _users;
    }

    return _users.where((user) {
      final roleLabel = _roleLabel(user.role).toLowerCase();
      return user.fullName.toLowerCase().contains(search) ||
          user.username.toLowerCase().contains(search) ||
          user.role.toLowerCase().contains(search) ||
          roleLabel.contains(search);
    }).toList();
  }

  /// يرجع وصفاً عربياً للدور.
  String _roleLabel(String role) {
    switch (role) {
      case 'admin':
        return 'مدير النظام';
      case 'accountant':
        return 'محاسب';
      case 'viewer':
        return 'مشاهد';
      default:
        return role;
    }
  }

  /// يعرض رسالة سريعة أسفل الشاشة.
  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7F3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text('$label: $value'),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        label,
        style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _CurrentUserBadge extends StatelessWidget {
  const _CurrentUserBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F3F1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text('حسابك الحالي'),
    );
  }
}
