import 'package:flutter/material.dart';

import '../models/audit_log_model.dart';
import '../models/system_user.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/audit_log_api_service.dart';
import '../services/user_api_service.dart';
import '../widgets/audit_log_widgets.dart';

/// شاشة سجل العمليات للمدير.
class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({
    super.key,
    required this.session,
    required this.auditLogApiService,
    this.userApiService,
  });

  final UserSession session;
  final AuditLogApiService auditLogApiService;

  /// لتعبئة فلتر المستخدم. إذا ما انمرر ننشئ واحد افتراضي.
  final UserApiService? userApiService;

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  final _searchController = TextEditingController();
  String _action = '';
  String _userId = '';
  String _tableName = '';
  DateTimeRange? _dateRange;
  List<SystemUser> _users = const [];
  bool _isLoading = true;
  String? _errorMessage;
  PaginatedAuditLogs? _result;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _loadAuditLogs();
    _loadUsers();
  }

  /// قائمة المستخدمين لفلتر "المستخدم". إذا فشلت، الفلتر يختفي بس
  /// والشاشة تبقى تشتغل.
  Future<void> _loadUsers() async {
    try {
      final users = await (widget.userApiService ?? UserApiService())
          .fetchUsers(session: widget.session);
      if (!mounted) return;
      setState(() => _users = users);
    } catch (_) {
      // نتجاهل: الفلتر اختياري.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: const Text(
          'سجل العمليات',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: const Color(0xFFF4F7F6),
        surfaceTintColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        onRefresh: _loadAuditLogs,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _buildHeader(context),
                const SizedBox(height: 16),
                _buildFilters(),
                const SizedBox(height: 16),
                _buildBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final total = _result?.total ?? 0;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1D3B37), Color(0xFF0F766E), Color(0xFF29968C)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.manage_history_outlined,
              color: Colors.white,
              size: 30,
            ),
          ),
          SizedBox(
            width: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'متابعة نشاط النظام',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'يعرض آخر عمليات الدخول والإضافة والتعديل والحذف ورفع المرفقات.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          _HeaderCounter(value: '$total', label: 'عملية'),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle(
            icon: Icons.tune_outlined,
            title: 'البحث والفلاتر',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText:
                  'بحث بالوصف أو المستخدم أو نوع العملية أو عنوان الجهاز',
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
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<String>(
                  initialValue: _action,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.bolt_outlined),
                    labelText: 'نوع العملية',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('كل العمليات'),
                    ),
                    ...AuditLabels.actions.map(
                      (action) => DropdownMenuItem(
                        value: action,
                        child: Text(AuditLabels.actionLabel(action)),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() => _action = value ?? '');
                    _applyFilters();
                  },
                ),
              ),
              if (_users.isNotEmpty)
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String>(
                    initialValue: _userId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.person_outline),
                      labelText: 'المستخدم',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('كل المستخدمين'),
                      ),
                      ..._users.map(
                        (user) => DropdownMenuItem(
                          value: user.id,
                          child: Text(
                            user.fullName.isEmpty
                                ? user.username
                                : user.fullName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _userId = value ?? '');
                      _applyFilters();
                    },
                  ),
                ),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String>(
                  initialValue: _tableName,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.table_chart_outlined),
                    labelText: 'القسم',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('كل الأقسام'),
                    ),
                    ...AuditLabels.tables.map(
                      (table) => DropdownMenuItem(
                        value: table,
                        child: Text(AuditLabels.tableLabel(table)),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() => _tableName = value ?? '');
                    _applyFilters();
                  },
                ),
              ),
              _dateRange == null
                  ? OutlinedButton.icon(
                      onPressed: _pickDateRange,
                      icon: const Icon(Icons.date_range_outlined),
                      label: const Text('الفترة'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                      ),
                    )
                  : InputChip(
                      avatar: const Icon(Icons.date_range_outlined, size: 18),
                      label: Text(
                        '${_formatDate(_dateRange!.start)} ← ${_formatDate(_dateRange!.end)}',
                      ),
                      onPressed: _pickDateRange,
                      onDeleted: () {
                        setState(() => _dateRange = null);
                        _applyFilters();
                      },
                    ),
              FilledButton.icon(
                onPressed: _applyFilters,
                icon: const Icon(Icons.search),
                label: const Text('بحث'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const _Panel(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_errorMessage != null) {
      return _Panel(
        child: Column(
          children: [
            Text(_errorMessage!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loadAuditLogs,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }

    final result = _result;
    if (result == null || result.items.isEmpty) {
      return const _Panel(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: Text('لا توجد عمليات مطابقة')),
        ),
      );
    }

    return _Panel(
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: _SectionTitle(
                  icon: Icons.list_alt_outlined,
                  title: 'آخر العمليات',
                ),
              ),
              Text(
                'الصفحة ${result.page} من ${result.totalPages}',
                style: const TextStyle(
                  color: Color(0xFF64746F),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...result.items.map(_buildAuditLogCard),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: result.page > 1
                    ? () => _changePage(result.page - 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                label: const Text('السابق'),
              ),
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

  Widget _buildAuditLogCard(AuditLogModel log) {
    final color = AuditLabels.actionColor(log.action);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFDFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E7E4)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showAuditLogDetailsDialog(context, log),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: _buildAuditLogCardContent(log, color),
          ),
        ),
      ),
    );
  }

  Widget _buildAuditLogCardContent(AuditLogModel log, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(AuditLabels.actionIcon(log.action), color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                log.description.isEmpty
                    ? AuditLabels.actionLabel(log.action)
                    : log.description,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
            _Chip(label: AuditLabels.actionLabel(log.action), color: color),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _InfoBadge(
              icon: Icons.person_outline,
              label: 'المستخدم',
              value: log.displayUser,
            ),
            _InfoBadge(
              icon: Icons.table_chart_outlined,
              label: 'الجدول',
              value: AuditLabels.tableLabel(log.tableName),
            ),
            _InfoBadge(
              icon: Icons.schedule_outlined,
              label: 'الوقت',
              value: AuditLabels.formatDateTime(log.createdAt),
            ),
            if (log.ipAddress.isNotEmpty)
              _InfoBadge(
                icon: Icons.computer_outlined,
                label: 'الجهاز',
                value: log.ipAddress,
              ),
            if (log.hasChanges)
              _InfoBadge(
                icon: Icons.compare_arrows_outlined,
                label: 'الحقول',
                value: '${log.changedFields.length} — اضغط للتفاصيل',
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _loadAuditLogs() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.auditLogApiService.fetchAuditLogs(
        session: widget.session,
        search: _searchController.text,
        action: _action,
        userId: _userId,
        tableName: _tableName,
        fromDay: _dateRange?.start,
        toDay: _dateRange?.end,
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
        _errorMessage = 'تعذر تحميل سجل العمليات';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _applyFilters() async {
    setState(() {
      _currentPage = 1;
    });
    await _loadAuditLogs();
  }

  Future<void> _changePage(int page) async {
    setState(() {
      _currentPage = page;
    });
    await _loadAuditLogs();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _dateRange,
      helpText: 'اختر فترة العمليات',
      saveText: 'تطبيق',
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
    );

    if (picked == null) {
      return;
    }

    setState(() => _dateRange = picked);
    _applyFilters();
  }

  String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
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
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFF0F766E)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _HeaderCounter extends StatelessWidget {
  const _HeaderCounter({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 118,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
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
          Flexible(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
