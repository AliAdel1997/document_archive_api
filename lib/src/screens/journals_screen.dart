import 'package:flutter/material.dart';

import '../models/journal_model.dart';
import '../models/paginated_journals.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/auth_api_service.dart';
import '../services/connection_settings_service.dart';
import '../services/journal_api_service.dart';
import '../services/user_api_service.dart';
import 'change_password_screen.dart';
import 'connection_settings_screen.dart';
import 'journal_details_screen.dart';
import 'journal_form_screen.dart';
import 'users_screen.dart';

/// هذه الشاشة تعرض الفلاتر وقائمة اليوميات والتنقل بين العمليات.
class JournalsScreen extends StatefulWidget {
  const JournalsScreen({
    super.key,
    required this.session,
    required this.journalApiService,
    required this.connectionSettingsService,
    required this.onBaseUrlChanged,
    required this.onLogout,
  });

  final UserSession session;
  final JournalApiService journalApiService;
  final ConnectionSettingsService connectionSettingsService;
  final ValueChanged<String> onBaseUrlChanged;
  final VoidCallback onLogout;

  @override
  State<JournalsScreen> createState() => _JournalsScreenState();
}

class _JournalsScreenState extends State<JournalsScreen> {
  final _searchController = TextEditingController();
  final _fiscalYearController = TextEditingController(
    text: DateTime.now().year.toString(),
  );
  final _monthController = TextEditingController();

  String _documentType = '';
  bool _isLoading = true;
  PaginatedJournals? _result;
  String? _errorMessage;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _loadJournals();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _fiscalYearController.dispose();
    _monthController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('سجل اليوميات'),
        actions: [
          IconButton(
            onPressed: _openConnectionSettings,
            tooltip: 'إعدادات الاتصال',
            icon: const Icon(Icons.settings_ethernet_outlined),
          ),
          IconButton(
            onPressed: _openChangePassword,
            tooltip: 'تغيير كلمة المرور',
            icon: const Icon(Icons.lock_reset_outlined),
          ),
          if (widget.session.user.role == 'admin')
            IconButton(
              onPressed: _openUsersManagement,
              tooltip: 'إدارة المستخدمين',
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(widget.session.user.fullName),
            ),
          ),
          IconButton(
            onPressed: widget.onLogout,
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateForm,
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('إضافة يومية'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadJournals,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeaderCard(context),
            const SizedBox(height: 16),
            _buildFiltersCard(),
            const SizedBox(height: 16),
            _buildResultSection(context),
          ],
        ),
      ),
    );
  }

  /// يعرض بطاقة ترحيب سريعة بالمستخدم الحالي.
  Widget _buildHeaderCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0F766E), Color(0xFF1D8B83), Color(0xFF65AFA8)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'مرحباً ${widget.session.user.fullName}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'يمكنك من هنا البحث في اليوميات، إضافة سجل جديد، أو متابعة المرفقات.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }

  /// يعرض الفلاتر بشكل مباشر وواضح.
  Widget _buildFiltersCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'البحث والفلاتر',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'بحث في عنوان المستند أو رقم المستند أو التفاصيل',
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchController.clear();
                    _applyFilters();
                  },
                  icon: const Icon(Icons.clear),
                ),
              ),
              onSubmitted: (_) => _applyFilters(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _fiscalYearController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'السنة المالية',
                    ),
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _monthController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الشهر'),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _documentType,
                    decoration: const InputDecoration(labelText: 'نوع المستند'),
                    items: const [
                      DropdownMenuItem(value: '', child: Text('الكل')),
                      DropdownMenuItem(
                        value: 'مستند صرف',
                        child: Text('مستند صرف'),
                      ),
                      DropdownMenuItem(
                        value: 'مستند قيد',
                        child: Text('مستند قيد'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _documentType = value ?? '';
                      });
                    },
                  ),
                ),
                FilledButton.icon(
                  onPressed: _applyFilters,
                  icon: const Icon(Icons.search),
                  label: const Text('بحث'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// يعرض حالة النتائج والقائمة والصفحات.
  Widget _buildResultSection(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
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
                onPressed: _loadJournals,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    final result = _result;
    if (result == null || result.items.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('لا توجد يوميات مطابقة للفلاتر الحالية'),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Text(
              'عدد السجلات: ${result.total}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Spacer(),
            Text('الصفحة ${result.page} من ${result.totalPages}'),
          ],
        ),
        const SizedBox(height: 12),
        ...result.items.map(_buildJournalCard),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton(
              onPressed: result.page > 1
                  ? () => _changePage(result.page - 1)
                  : null,
              child: const Text('السابق'),
            ),
            const SizedBox(width: 12),
            FilledButton.tonal(
              onPressed: result.page < result.totalPages
                  ? () => _changePage(result.page + 1)
                  : null,
              child: const Text('التالي'),
            ),
          ],
        ),
      ],
    );
  }

  /// يرسم بطاقة يومية واحدة مع العمليات الأساسية.
  Widget _buildJournalCard(JournalModel journal) {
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
                    'عنوان المستند: ${journal.documentTitle}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F3F1),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(journal.documentType),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _InfoBadge(label: 'المستند', value: journal.documentNumber),
                _InfoBadge(label: 'التاريخ', value: journal.documentDate),
                _InfoBadge(
                  label: 'المبلغ',
                  value: journal.amount.toStringAsFixed(2),
                ),
                _InfoBadge(label: 'الشهر', value: '${journal.month}'),
              ],
            ),
            if (journal.details.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                journal.details,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF505A55)),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _openDetails(journal.id),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('التفاصيل'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openEditForm(journal),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _deleteJournal(journal),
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

  /// يجلب اليوميات من الـ API.
  Future<void> _loadJournals() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.journalApiService.fetchJournals(
        session: widget.session,
        search: _searchController.text,
        fiscalYear: _fiscalYearController.text,
        month: _monthController.text,
        documentType: _documentType,
        page: _currentPage,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _result = result;
      });
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر تحميل اليوميات';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// ينتقل لصفحة معينة.
  Future<void> _changePage(int page) async {
    setState(() {
      _currentPage = page;
    });
    await _loadJournals();
  }

  /// يطبق الفلاتر الحالية ويعيد النتائج إلى الصفحة الأولى.
  Future<void> _applyFilters() async {
    setState(() {
      _currentPage = 1;
    });
    await _loadJournals();
  }

  /// يفتح شاشة الإضافة ثم ينشئ اليومية.
  Future<void> _openCreateForm() async {
    final result = await Navigator.of(context).push<JournalFormResult>(
      MaterialPageRoute(
        builder: (_) => const Directionality(
          textDirection: TextDirection.rtl,
          child: JournalFormScreen(),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    try {
      final createdJournal = await widget.journalApiService.createJournal(
        session: widget.session,
        journal: result.journal,
      );

      if (result.files.isNotEmpty) {
        await widget.journalApiService.uploadAttachments(
          session: widget.session,
          journalId: createdJournal.id,
          files: result.files,
        );
      }

      _showMessage('تم إنشاء اليومية بنجاح');
      await _loadJournals();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر إنشاء اليومية');
    }
  }

  /// يفتح شاشة التعديل ثم يرسل التحديث للخادم.
  Future<void> _openEditForm(JournalModel journal) async {
    final fullJournal = await widget.journalApiService.fetchJournalDetails(
      session: widget.session,
      journalId: journal.id,
    );

    if (!mounted) {
      return;
    }

    final result = await Navigator.of(context).push<JournalFormResult>(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: JournalFormScreen(initialJournal: fullJournal),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    try {
      final updatedJournal = await widget.journalApiService.updateJournal(
        session: widget.session,
        journal: result.journal.copyWith(id: journal.id),
      );

      if (result.files.isNotEmpty) {
        await widget.journalApiService.uploadAttachments(
          session: widget.session,
          journalId: updatedJournal.id,
          files: result.files,
        );
      }

      _showMessage('تم تحديث اليومية');
      await _loadJournals();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر تحديث اليومية');
    }
  }

  /// يفتح شاشة التفاصيل ويعيد التحديث بعد الرجوع.
  Future<void> _openDetails(String journalId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: JournalDetailsScreen(
            session: widget.session,
            journalId: journalId,
            journalApiService: widget.journalApiService,
          ),
        ),
      ),
    );

    await _loadJournals();
  }

  /// يفتح شاشة إدارة المستخدمين للمدير فقط.
  Future<void> _openUsersManagement() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: UsersScreen(
            session: widget.session,
            userApiService: UserApiService(),
          ),
        ),
      ),
    );
  }

  /// يفتح شاشة تغيير كلمة المرور للمستخدم الحالي.
  Future<void> _openChangePassword() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: ChangePasswordScreen(
            session: widget.session,
            userApiService: UserApiService(),
          ),
        ),
      ),
    );
  }

  /// يفتح إعدادات الاتصال ويحدث الرابط الحالي بعد الحفظ.
  Future<void> _openConnectionSettings() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: ConnectionSettingsScreen(
            initialBaseUrl: widget.session.baseUrl,
            authApiService: AuthApiService(),
            connectionSettingsService: widget.connectionSettingsService,
          ),
        ),
      ),
    );

    if (result == null) {
      return;
    }

    widget.onBaseUrlChanged(result);

    if (!mounted) {
      return;
    }

    _showMessage(
      'تم حفظ إعدادات الاتصال. إذا غيرت الخادم الفعلي فقد تحتاج تسجيل الدخول من جديد.',
    );
  }

  /// يحذف اليومية بعد تأكيد المستخدم.
  Future<void> _deleteJournal(JournalModel journal) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('حذف اليومية'),
              content: Text(
                'هل تريد حذف اليومية رقم ${journal.journalNumber}؟',
              ),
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
      await widget.journalApiService.deleteJournal(
        session: widget.session,
        journalId: journal.id,
      );
      _showMessage('تم حذف اليومية');
      await _loadJournals();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر حذف اليومية');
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
