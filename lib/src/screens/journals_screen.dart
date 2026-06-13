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
  final Future<void> Function(String) onBaseUrlChanged;
  final Future<void> Function() onLogout;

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

  bool get _canWrite =>
      widget.session.user.role == 'admin' ||
      widget.session.user.role == 'accountant';

  bool get _canDelete => widget.session.user.role == 'admin';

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
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F7F6),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'نظام أرشفة المستندات',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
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
              child: _UserChip(
                name: widget.session.user.fullName,
                role: _roleLabel(widget.session.user.role),
              ),
            ),
          ),
          IconButton(
            onPressed: widget.onLogout,
            tooltip: 'تسجيل الخروج',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: _openCreateForm,
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('إضافة مستند'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _loadJournals,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                _buildHeaderCard(context),
                const SizedBox(height: 16),
                _buildFiltersCard(),
                const SizedBox(height: 18),
                _buildResultSection(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// يعرض بطاقة ترحيب سريعة بالمستخدم الحالي.
  Widget _buildHeaderCard(BuildContext context) {
    final result = _result;
    final visibleItems = result?.items.length ?? 0;
    final totalItems = result?.total ?? 0;
    final totalAmount = result == null
        ? 0.0
        : result.items.fold<double>(0, (sum, item) => sum + item.amount);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0B5F59), Color(0xFF0F766E), Color(0xFF29968C)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.22),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 18,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مرحباً ${widget.session.user.fullName}',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'تابع المستندات المالية وابحث عنها وارفع مرفقاتها من مكان واحد.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _HeaderMetric(
                label: 'إجمالي السجلات',
                value: '$totalItems',
                icon: Icons.folder_copy_outlined,
              ),
              _HeaderMetric(
                label: 'المعروض الآن',
                value: '$visibleItems',
                icon: Icons.view_list_outlined,
              ),
              _HeaderMetric(
                label: 'مبالغ الصفحة',
                value: _formatAmount(totalAmount),
                icon: Icons.payments_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// يعرض عنوان قسم مع إجراء اختياري.
  Widget _buildSectionTitle({
    required String title,
    required IconData icon,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFE7F3F1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF0F766E), size: 20),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const Spacer(),
        if (trailing != null) trailing,
      ],
    );
  }

  /// يغلف الأقسام الرئيسية بشكل موحد.
  Widget _buildPanel({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E7E4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildFieldShell({required double width, required Widget child}) {
    return SizedBox(
      width: width,
      child: child,
    );
  }

  Widget _buildSearchButton() {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        onPressed: _applyFilters,
        icon: const Icon(Icons.search),
        label: const Text('بحث'),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF0F766E),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _buildClearFiltersButton() {
    final hasFilters =
        _searchController.text.trim().isNotEmpty ||
        _monthController.text.trim().isNotEmpty ||
        _documentType.isNotEmpty ||
        _fiscalYearController.text.trim() != DateTime.now().year.toString();

    return TextButton.icon(
      onPressed: hasFilters
          ? () {
              _searchController.clear();
              _monthController.clear();
              _fiscalYearController.text = DateTime.now().year.toString();
              setState(() {
                _documentType = '';
              });
              _applyFilters();
            }
          : null,
      icon: const Icon(Icons.filter_alt_off_outlined),
      label: const Text('مسح الفلاتر'),
    );
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'admin':
        return 'مدير';
      case 'accountant':
        return 'محاسب';
      case 'viewer':
        return 'مشاهد';
      default:
        return role;
    }
  }

  String _formatAmount(num value) {
    final fixed = value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final buffer = StringBuffer();
    final whole = parts.first;

    for (var index = 0; index < whole.length; index++) {
      final remaining = whole.length - index;
      buffer.write(whole[index]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(',');
      }
    }

    return '${buffer.toString()}.${parts.last}';
  }

  Color _documentTypeColor(String type) {
    if (type == 'مستند قيد') {
      return const Color(0xFF5B5BD6);
    }
    return const Color(0xFF0F766E);
  }

  IconData _documentTypeIcon(String type) {
    if (type == 'مستند قيد') {
      return Icons.receipt_long_outlined;
    }
    return Icons.request_quote_outlined;
  }

  String _monthName(int month) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];

    if (month < 1 || month > 12) {
      return '$month';
    }

    return months[month - 1];
  }

  /// يعرض الفلاتر بشكل مباشر وواضح.
  Widget _buildFiltersCard() {
    return _buildPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            title: 'البحث والفلاتر',
            icon: Icons.tune_outlined,
            trailing: _buildClearFiltersButton(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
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
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildFieldShell(
                width: 180,
                child: TextField(
                  controller: _fiscalYearController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                    labelText: 'السنة المالية',
                  ),
                  onSubmitted: (_) => _applyFilters(),
                ),
              ),
              _buildFieldShell(
                width: 160,
                child: TextField(
                  controller: _monthController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.date_range_outlined),
                    labelText: 'الشهر',
                  ),
                  onSubmitted: (_) => _applyFilters(),
                ),
              ),
              _buildFieldShell(
                width: 220,
                child: DropdownButtonFormField<String>(
                  initialValue: _documentType,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.description_outlined),
                    labelText: 'نوع المستند',
                  ),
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
              _buildSearchButton(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return _buildPanel(
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 34),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _buildErrorState() {
    return _buildPanel(
      child: Column(
        children: [
          const Icon(
            Icons.wifi_off_outlined,
            color: Color(0xFFB45309),
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _loadJournals,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return _buildPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F3F1),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: Color(0xFF0F766E),
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'لا توجد مستندات مطابقة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'جرّب تعديل الفلاتر أو إضافة مستند جديد.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64746F)),
            ),
          ],
        ),
      ),
    );
  }

  /// يعرض حالة النتائج والقائمة والصفحات.
  Widget _buildResultSection(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingState();
    }

    if (_errorMessage != null) {
      return _buildErrorState();
    }

    final result = _result;
    if (result == null || result.items.isEmpty) {
      return _buildEmptyState();
    }

    return _buildPanel(
      child: Column(
        children: [
          _buildSectionTitle(
            title: 'المستندات',
            icon: Icons.folder_open_outlined,
            trailing: Text(
              'الصفحة ${result.page} من ${result.totalPages}',
              style: const TextStyle(
                color: Color(0xFF64746F),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          ...result.items.map(_buildJournalCard),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: result.page > 1
                    ? () => _changePage(result.page - 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                label: const Text('السابق'),
              ),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                onPressed: result.page < result.totalPages
                    ? () => _changePage(result.page + 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                label: const Text('التالي'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// يرسم بطاقة يومية واحدة مع العمليات الأساسية.
  Widget _buildJournalCard(JournalModel journal) {
    final typeColor = _documentTypeColor(journal.documentType);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE1E7E4)),
        borderRadius: BorderRadius.circular(16),
        color: const Color(0xFFFCFDFC),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openDetails(journal.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _documentTypeIcon(journal.documentType),
                      color: typeColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      journal.documentTitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      journal.documentType,
                      style: TextStyle(
                        color: typeColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _InfoBadge(
                    icon: Icons.tag_outlined,
                    label: 'رقم المستند',
                    value: journal.documentNumber,
                  ),
                  _InfoBadge(
                    icon: Icons.event_outlined,
                    label: 'التاريخ',
                    value: journal.documentDate,
                  ),
                  _InfoBadge(
                    icon: Icons.payments_outlined,
                    label: 'المبلغ',
                    value: _formatAmount(journal.amount),
                  ),
                  _InfoBadge(
                    icon: Icons.calendar_month_outlined,
                    label: 'الشهر',
                    value: _monthName(journal.month),
                  ),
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
                  if (_canWrite)
                    OutlinedButton.icon(
                      onPressed: () => _openEditForm(journal),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تعديل'),
                    ),
                  if (_canDelete)
                    IconButton.filledTonal(
                      onPressed: () => _deleteJournal(journal),
                      tooltip: 'حذف',
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
            ],
          ),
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

    await widget.onBaseUrlChanged(result);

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

class _UserChip extends StatelessWidget {
  const _UserChip({required this.name, required this.role});

  final String name;
  final String role;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE1E7E4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.account_circle_outlined, size: 18),
          const SizedBox(width: 6),
          Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFE7F3F1),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              role,
              style: const TextStyle(
                color: Color(0xFF0F766E),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7F3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE7ECE9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF0F766E)),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(
              color: Color(0xFF64746F),
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
