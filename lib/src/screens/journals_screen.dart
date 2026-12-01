import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/journal_model.dart';
import '../models/lookup_item.dart';
import '../models/paginated_journals.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/audit_log_api_service.dart';
import '../services/auth_api_service.dart';
import '../services/connection_settings_service.dart';
import '../services/journal_api_service.dart';
import '../services/lookup_api_service.dart';
import '../services/user_api_service.dart';
import '../utils/arabic_months.dart';
import '../utils/arabic_search.dart';
import '../utils/responsive.dart';
import '../widgets/lookup_widgets.dart';
import 'audit_logs_screen.dart';
import 'change_password_screen.dart';
import 'connection_settings_screen.dart';
import 'journal_details_screen.dart';
import 'journal_form_screen.dart';
import 'lookups_screen.dart';
import 'trash_screen.dart';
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
  final _amountMinController = TextEditingController();
  final _amountMaxController = TextEditingController();
  final _searchFocusNode = FocusNode();

  String _documentType = '';
  String _month = '';
  DateTimeRange? _dateRange;
  bool? _hasAttachments;
  String _sortBy = '';
  String _sortDir = 'desc';
  bool _showAdvancedFilters = false;

  bool _isLoading = true;
  PaginatedJournals? _result;
  String? _errorMessage;
  int _currentPage = 1;

  /// مؤقت البحث الفوري: ننتظر توقف الكتابة 400ms قبل إرسال الطلب،
  /// فكتابة "رواتب" ترسل طلباً واحداً بدل خمسة.
  Timer? _debounce;
  static const _debounceDelay = Duration(milliseconds: 400);

  /// رقم تسلسلي للطلبات: إذا وصل رد طلب قديم بعد رد طلب أحدث نتجاهله،
  /// وإلا قد تظهر نتائج "روا" فوق نتائج "رواتب".
  int _loadRequestId = 0;

  /// كلمات البحث التي أنتجت النتائج المعروضة حالياً (لإبرازها).
  List<String> _highlightTerms = const [];

  static const _sortOptions = <String, String>{
    '': 'الأحدث تاريخاً',
    'date': 'تاريخ المستند',
    'amount': 'المبلغ',
    'documentNumber': 'رقم المستند',
    'journalNumber': 'رقم اليومية',
    'createdAt': 'تاريخ الإدخال',
  };

  bool get _canWrite =>
      widget.session.user.role == 'admin' ||
      widget.session.user.role == 'accountant';

  bool get _canDelete => widget.session.user.role == 'admin';

  late final _classificationService = LookupApiService(
    kind: LookupKind.classifications,
    session: widget.session,
  );
  late final _bankService = LookupApiService(
    kind: LookupKind.banks,
    session: widget.session,
  );

  /// فلتر التبويب والمصرف. نحفظ العنصر كاملاً (وليس المعرّف فقط)
  /// لنعرض اسمه في رقاقة الفلتر الفعال.
  LookupItem? _filterClassification;
  LookupItem? _filterBank;

  /// يتغير لإعادة بناء حقول فلتر القوائم بعد تعديلها من شاشة الإدارة.
  int _lookupsVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadJournals();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _fiscalYearController.dispose();
    _amountMinController.dispose();
    _amountMaxController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  /// يجدول تطبيق الفلاتر بعد توقف الكتابة.
  void _scheduleApplyFilters() {
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, _applyFilters);
    // لتحديث زر "مسح الفلاتر" فوراً أثناء الكتابة.
    setState(() {});
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _month.isNotEmpty ||
      _documentType.isNotEmpty ||
      _dateRange != null ||
      _amountMinController.text.trim().isNotEmpty ||
      _amountMaxController.text.trim().isNotEmpty ||
      _hasAttachments != null ||
      _filterClassification != null ||
      _filterBank != null ||
      _fiscalYearController.text.trim() != DateTime.now().year.toString();

  void _clearFilters() {
    _searchController.clear();
    _amountMinController.clear();
    _amountMaxController.clear();
    _fiscalYearController.text = DateTime.now().year.toString();
    setState(() {
      _month = '';
      _documentType = '';
      _dateRange = null;
      _hasAttachments = null;
      _filterClassification = null;
      _filterBank = null;
    });
    _applyFilters();
  }

  /// اختصارات لوحة المفاتيح: Ctrl+F للبحث، Esc لمسح البحث.
  Map<ShortcutActivator, VoidCallback> get _shortcuts => {
    const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
      _searchFocusNode.requestFocus();
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
    },
    const SingleActivator(LogicalKeyboardKey.escape): () {
      if (_searchController.text.isNotEmpty) {
        _searchController.clear();
        _applyFilters();
      }
    },
  };

  @override
  Widget build(BuildContext context) {
    // CallbackShortcuts يلتقط المفاتيح عندما يكون التركيز داخل الشاشة،
    // و Focus(autofocus) يضمن وجود تركيز حتى قبل النقر على أي حقل.
    return CallbackShortcuts(
      bindings: _shortcuts,
      child: Focus(autofocus: true, child: _buildScaffold(context)),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F7F6),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'نظام أرشفة المستندات',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: context.screenWidth < Breakpoints.appBarActions
            ? [_buildCompactMenu()]
            : [
                for (final action in _navActions)
                  IconButton(
                    onPressed: action.onPressed,
                    tooltip: action.label,
                    icon: Icon(action.icon),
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

  /// أزرار الشريط العلوي حسب صلاحية المستخدم. بالشاشة العريضة تطلع أيقونات،
  /// وبالهاتف تنجمع داخل قائمة.
  List<_NavAction> get _navActions {
    final isAdmin = widget.session.user.role == 'admin';
    return [
      _NavAction(
        Icons.settings_ethernet_outlined,
        'إعدادات الاتصال',
        _openConnectionSettings,
      ),
      _NavAction(
        Icons.lock_reset_outlined,
        'تغيير كلمة المرور',
        _openChangePassword,
      ),
      if (isAdmin)
        _NavAction(
          Icons.manage_accounts_outlined,
          'إدارة المستخدمين',
          _openUsersManagement,
        ),
      if (isAdmin)
        _NavAction(
          Icons.manage_history_outlined,
          'سجل العمليات',
          _openAuditLogs,
        ),
      if (_canWrite)
        _NavAction(
          Icons.account_tree_outlined,
          'التبويبات والمصارف',
          _openLookups,
        ),
      if (isAdmin)
        _NavAction(Icons.delete_sweep_outlined, 'سلة المحذوفات', _openTrash),
    ];
  }

  /// قائمة الشريط العلوي بالهاتف: اسم المستخدم فوق، ثم الصفحات، ثم الخروج.
  Widget _buildCompactMenu() {
    final user = widget.session.user;
    return PopupMenuButton<VoidCallback>(
      tooltip: 'القائمة',
      icon: const Icon(Icons.menu),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        PopupMenuItem<VoidCallback>(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(
              user.fullName.isEmpty ? user.username : user.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Color(0xFF1C2421),
              ),
            ),
            subtitle: Text(_roleLabel(user.role)),
          ),
        ),
        const PopupMenuDivider(),
        for (final action in _navActions)
          PopupMenuItem<VoidCallback>(
            value: action.onPressed,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(action.icon),
              title: Text(action.label),
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<VoidCallback>(
          value: widget.onLogout,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout, color: Color(0xFFB42318)),
            title: Text(
              'تسجيل الخروج',
              style: TextStyle(color: Color(0xFFB42318)),
            ),
          ),
        ),
      ],
    );
  }

  /// يعرض بطاقة ترحيب سريعة بالمستخدم الحالي.
  Widget _buildHeaderCard(BuildContext context) {
    final result = _result;
    final visibleItems = result?.items.length ?? 0;
    final totalItems = result?.total ?? 0;
    // المجموع يأتي من الخادم لكل النتائج المطابقة، وليس للصفحة فقط.
    final totalAmount = result?.totalAmount ?? 0.0;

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
                label: 'مجموع المبالغ',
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
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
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

  /// حقل فلتر بعرض ثابت بالشاشات العريضة، وبعرض الشاشة كامل بالهاتف
  /// (حتى ما يطلع كل حقل صغير بسطر لوحده).
  Widget _buildFieldShell({required double width, required Widget child}) {
    return SizedBox(
      width: context.isCompact ? double.infinity : width,
      child: child,
    );
  }

  Widget _buildClearFiltersButton() {
    // بالهاتف أيقونة بس حتى يبقى مكان لعنوان القسم.
    if (context.isCompact) {
      return IconButton(
        onPressed: _hasActiveFilters ? _clearFilters : null,
        tooltip: 'مسح الفلاتر',
        icon: const Icon(Icons.filter_alt_off_outlined),
      );
    }
    return TextButton.icon(
      onPressed: _hasActiveFilters ? _clearFilters : null,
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

  String _monthName(int month) => ArabicMonths.name(month);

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
            focusNode: _searchFocusNode,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText:
                  'ابحث في العنوان، الرقم، التفاصيل، المبلغ أو أسماء المرفقات',
              // اختصارات الكيبورد ما إلها معنى بالهاتف.
              hintText: ConnectionSettingsService.isMobileDevice
                  ? 'مثال: رواتب تشرين'
                  : 'مثال: رواتب تشرين  (Ctrl+F للتركيز، Esc للمسح)',
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () {
                        _searchController.clear();
                        _applyFilters();
                      },
                      icon: const Icon(Icons.clear),
                    ),
            ),
            // البحث الفوري: لا حاجة للضغط على زر.
            onChanged: (_) => _scheduleApplyFilters(),
            onSubmitted: (_) => _applyFilters(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildFieldShell(
                width: 150,
                child: TextField(
                  controller: _fiscalYearController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                    labelText: 'السنة المالية',
                    hintText: 'كل السنوات',
                  ),
                  // نطبق فقط عند اكتمال السنة أو مسحها، لا مع كل رقم.
                  onChanged: (value) {
                    if (value.isEmpty || value.length == 4) {
                      _scheduleApplyFilters();
                    }
                  },
                ),
              ),
              _buildFieldShell(
                width: 170,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('month-$_month'),
                  initialValue: _month,
                  // isExpanded: النص يأخذ عرض الحقل ويُقص بدل أن يفيض خارجه.
                  isExpanded: true,
                  // في الحقل نعرض اسم الشهر فقط، وفي القائمة "الرقم - الاسم".
                  selectedItemBuilder: (context) => [
                    const Text('الكل'),
                    for (var month = 1; month <= 12; month++)
                      Text(_monthName(month), overflow: TextOverflow.ellipsis),
                  ],
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.date_range_outlined),
                    labelText: 'الشهر',
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('الكل')),
                    for (var month = 1; month <= 12; month++)
                      DropdownMenuItem(
                        value: '$month',
                        child: Text(ArabicMonths.numberedName(month)),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _month = value ?? '');
                    _applyFilters();
                  },
                ),
              ),
              _buildFieldShell(
                width: 180,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('type-$_documentType'),
                  initialValue: _documentType,
                  isExpanded: true,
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
                    setState(() => _documentType = value ?? '');
                    _applyFilters();
                  },
                ),
              ),
              _buildSortControl(),
              TextButton.icon(
                onPressed: () => setState(
                  () => _showAdvancedFilters = !_showAdvancedFilters,
                ),
                icon: Icon(
                  _showAdvancedFilters
                      ? Icons.expand_less
                      : Icons.filter_list_outlined,
                ),
                label: Text(
                  _advancedFiltersCount == 0
                      ? 'فلاتر متقدمة'
                      : 'فلاتر متقدمة ($_advancedFiltersCount)',
                ),
              ),
            ],
          ),
          // AnimatedSize يجعل ظهور/اختفاء القسم سلساً بدل القفز المفاجئ.
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _showAdvancedFilters
                ? _buildAdvancedFilters()
                : const SizedBox(width: double.infinity),
          ),
          if (_activeFilterChips.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: _activeFilterChips),
          ],
        ],
      ),
    );
  }

  int get _advancedFiltersCount => [
    _dateRange != null,
    _amountMinController.text.trim().isNotEmpty ||
        _amountMaxController.text.trim().isNotEmpty,
    _hasAttachments != null,
    _filterClassification != null,
    _filterBank != null,
  ].where((active) => active).length;

  /// قائمة الترتيب + زر اتجاه الترتيب.
  Widget _buildSortControl() {
    final dropdown = DropdownButtonFormField<String>(
      initialValue: _sortBy,
      isExpanded: true,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.sort),
        labelText: 'الترتيب حسب',
      ),
      items: [
        for (final entry in _sortOptions.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (value) {
        setState(() => _sortBy = value ?? '');
        _applyFilters();
      },
    );

    // بالهاتف القائمة تاخذ العرض الباقي جنب زر الاتجاه.
    return Row(
      mainAxisSize: context.isCompact ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (context.isCompact)
          Expanded(child: dropdown)
        else
          SizedBox(width: 190, child: dropdown),
        if (_sortBy.isNotEmpty)
          IconButton(
            tooltip: _sortDir == 'desc' ? 'تنازلي' : 'تصاعدي',
            onPressed: () {
              setState(() => _sortDir = _sortDir == 'desc' ? 'asc' : 'desc');
              _applyFilters();
            },
            icon: Icon(
              _sortDir == 'desc' ? Icons.arrow_downward : Icons.arrow_upward,
            ),
          ),
      ],
    );
  }

  /// الفلاتر المتقدمة: مدى التاريخ، مدى المبلغ، وجود مرفقات.
  Widget _buildAdvancedFilters() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _pickDateRange,
            icon: const Icon(Icons.event_note_outlined),
            label: Text(
              _dateRange == null
                  ? 'من تاريخ — إلى تاريخ'
                  : '${_formatDate(_dateRange!.start)}  ←  ${_formatDate(_dateRange!.end)}',
            ),
          ),
          _buildFieldShell(
            width: 150,
            child: TextField(
              controller: _amountMinController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.trending_up),
                labelText: 'المبلغ من',
              ),
              onChanged: (_) => _scheduleApplyFilters(),
            ),
          ),
          _buildFieldShell(
            width: 150,
            child: TextField(
              controller: _amountMaxController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.trending_down),
                labelText: 'المبلغ إلى',
              ),
              onChanged: (_) => _scheduleApplyFilters(),
            ),
          ),
          SizedBox(
            width: 280,
            child: LookupSelectorField(
              key: ValueKey('filter-class-$_lookupsVersion'),
              service: _classificationService,
              selectedId: _filterClassification?.id,
              includeInactive: true,
              onChanged: (item) {
                setState(() => _filterClassification = item);
                _applyFilters();
              },
            ),
          ),
          SizedBox(
            width: 240,
            child: LookupSelectorField(
              key: ValueKey('filter-bank-$_lookupsVersion'),
              service: _bankService,
              selectedId: _filterBank?.id,
              includeInactive: true,
              onChanged: (item) {
                setState(() => _filterBank = item);
                _applyFilters();
              },
            ),
          ),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('الكل')),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.attach_file),
                label: Text('بمرفقات'),
              ),
              ButtonSegment(
                value: 2,
                icon: Icon(Icons.link_off),
                label: Text('بدون مرفقات'),
              ),
            ],
            selected: {
              _hasAttachments == null ? 0 : (_hasAttachments! ? 1 : 2),
            },
            onSelectionChanged: (selection) {
              final value = selection.first;
              setState(() {
                _hasAttachments = value == 0 ? null : value == 1;
              });
              _applyFilters();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _dateRange,
      helpText: 'اختر مدى تاريخ المستند',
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

  /// رقائق تُظهر الفلاتر الفعالة، وكل واحدة تُزال بنقرة.
  /// تجيب المستخدم عن سؤال "لماذا أرى هذه النتائج فقط؟".
  List<Widget> get _activeFilterChips {
    Widget chip(String label, VoidCallback onRemove) {
      return InputChip(
        label: Text(label),
        onDeleted: () {
          onRemove();
          _applyFilters();
        },
        deleteButtonTooltipMessage: 'إزالة',
        backgroundColor: const Color(0xFFE7F3F1),
        side: BorderSide.none,
      );
    }

    final search = _searchController.text.trim();
    final amountMin = _amountMinController.text.trim();
    final amountMax = _amountMaxController.text.trim();

    return [
      if (search.isNotEmpty)
        chip('بحث: "$search"', () => _searchController.clear()),
      if (_month.isNotEmpty)
        chip(
          'الشهر: ${_monthName(int.parse(_month))}',
          () => setState(() => _month = ''),
        ),
      if (_documentType.isNotEmpty)
        chip(_documentType, () => setState(() => _documentType = '')),
      if (_dateRange != null)
        chip(
          'من ${_formatDate(_dateRange!.start)} إلى ${_formatDate(_dateRange!.end)}',
          () => setState(() => _dateRange = null),
        ),
      if (amountMin.isNotEmpty || amountMax.isNotEmpty)
        chip(
          'المبلغ: ${amountMin.isEmpty ? '…' : amountMin} – ${amountMax.isEmpty ? '…' : amountMax}',
          () {
            _amountMinController.clear();
            _amountMaxController.clear();
          },
        ),
      if (_hasAttachments != null)
        chip(
          _hasAttachments! ? 'بمرفقات فقط' : 'بدون مرفقات فقط',
          () => setState(() => _hasAttachments = null),
        ),
      if (_filterClassification != null)
        chip(
          'التبويب: ${_filterClassification!.label}',
          () => setState(() => _filterClassification = null),
        ),
      if (_filterBank != null)
        chip(
          'المصرف: ${_filterBank!.label}',
          () => setState(() => _filterBank = null),
        ),
    ];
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
            Text(
              _searchController.text.trim().isEmpty
                  ? 'لا توجد مستندات مطابقة'
                  : 'لا توجد نتائج لـ "${_searchController.text.trim()}"',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              _hasActiveFilters
                  ? 'تأكد من الإملاء، أو جرّب كلمات أقل، أو وسّع الفلاتر (مثلاً اجعل السنة "كل السنوات").'
                  : 'لم يُضف أي مستند بعد.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF64746F)),
            ),
            if (_hasActiveFilters) ...[
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text('مسح كل الفلاتر'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// يعرض حالة النتائج والقائمة والصفحات.
  Widget _buildResultSection(BuildContext context) {
    final result = _result;

    // مؤشر التحميل الكامل فقط في أول تحميل. بعدها نُبقي النتائج القديمة
    // ظاهرة مع شريط رفيع، حتى لا "تقفز" الشاشة مع كل حرف في البحث الفوري.
    if (_isLoading && result == null) {
      return _buildLoadingState();
    }

    if (_errorMessage != null) {
      return _buildErrorState();
    }

    final Widget content;
    if (result == null || result.items.isEmpty) {
      content = _buildEmptyState();
    } else {
      content = _buildResultsPanel(result);
    }

    // passthrough: يمرر عرض القائمة الكامل للمحتوى. الافتراضي (loose)
    // يجعل بطاقة "لا توجد مستندات" تنكمش على قدر محتواها وتلتصق بالطرف.
    return Stack(
      fit: StackFit.passthrough,
      children: [
        AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: _isLoading ? 0.55 : 1,
          child: content,
        ),
        if (_isLoading)
          const Positioned(
            top: 0,
            left: 18,
            right: 18,
            child: LinearProgressIndicator(minHeight: 3),
          ),
      ],
    );
  }

  Widget _buildResultsPanel(PaginatedJournals result) {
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
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'عُثر على ${result.total} مستند  •  المجموع ${_formatAmount(result.totalAmount)}',
              style: const TextStyle(
                color: Color(0xFF0F766E),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 14),
          ...result.items.map(_buildJournalCard),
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

  /// يُبرز كلمات البحث داخل النص (مع مراعاة التوحيد العربي).
  TextSpan _highlight(String text, TextStyle style) {
    return ArabicSearch.highlight(
      text,
      _highlightTerms,
      style: style,
      highlightStyle: const TextStyle(
        backgroundColor: Color(0xFFFFE8A3),
        color: Color(0xFF5C3B00),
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
                    child: Text.rich(
                      _highlight(
                        journal.documentTitle,
                        const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF1C2421),
                        ),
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
                    valueSpan: _highlight(
                      journal.documentNumber,
                      _InfoBadge.valueStyle,
                    ),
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
                  if (journal.classificationLabel.isNotEmpty)
                    _InfoBadge(
                      icon: Icons.account_tree_outlined,
                      label: 'التبويب',
                      value: journal.classificationLabel,
                      valueSpan: _highlight(
                        journal.classificationLabel,
                        _InfoBadge.valueStyle,
                      ),
                    ),
                  if (journal.hasCheque)
                    _InfoBadge(
                      icon: Icons.confirmation_number_outlined,
                      label: 'الصك',
                      value: '${journal.chequeNumber}  (${journal.chequeDate})',
                      valueSpan: TextSpan(
                        children: [
                          _highlight(
                            journal.chequeNumber,
                            _InfoBadge.valueStyle,
                          ),
                          TextSpan(
                            text: '  ${journal.chequeDate}',
                            style: const TextStyle(color: Color(0xFF64746F)),
                          ),
                        ],
                      ),
                    ),
                  if (journal.bankLabel.isNotEmpty)
                    _InfoBadge(
                      icon: Icons.account_balance_outlined,
                      label: 'المصرف',
                      value: journal.bankLabel,
                      valueSpan: _highlight(
                        journal.bankLabel,
                        _InfoBadge.valueStyle,
                      ),
                    ),
                  if (journal.attachmentsCount > 0)
                    _InfoBadge(
                      icon: Icons.attach_file,
                      label: 'المرفقات',
                      value: '${journal.attachmentsCount}',
                    ),
                ],
              ),
              if (journal.details.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text.rich(
                  _highlight(
                    journal.details,
                    const TextStyle(color: Color(0xFF505A55)),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
                      tooltip: 'نقل إلى سلة المحذوفات',
                      icon: const Icon(Icons.delete_sweep_outlined),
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
    _debounce?.cancel();
    final requestId = ++_loadRequestId;
    final searchText = _searchController.text;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.journalApiService.fetchJournals(
        session: widget.session,
        search: searchText,
        fiscalYear: _fiscalYearController.text,
        month: _month,
        documentType: _documentType,
        dateFrom: _dateRange?.start,
        dateTo: _dateRange?.end,
        amountMin: _amountMinController.text,
        amountMax: _amountMaxController.text,
        hasAttachments: _hasAttachments,
        classificationId: _filterClassification?.id,
        bankId: _filterBank?.id,
        sortBy: _sortBy,
        sortDir: _sortDir,
        page: _currentPage,
      );

      // رد قديم وصل متأخراً: نتجاهله لأن هناك طلباً أحدث.
      if (!mounted || requestId != _loadRequestId) {
        return;
      }

      setState(() {
        _result = result;
        _highlightTerms = ArabicSearch.splitTerms(searchText);
      });
    } on ApiClientException catch (error) {
      if (!mounted || requestId != _loadRequestId) {
        return;
      }
      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted || requestId != _loadRequestId) {
        return;
      }
      setState(() {
        _errorMessage = 'تعذر تحميل اليوميات';
      });
    } finally {
      if (mounted && requestId == _loadRequestId) {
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
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: JournalFormScreen(
            suggestDocumentNumber: (fiscalYear, documentType) =>
                widget.journalApiService.suggestNextDocumentNumber(
                  session: widget.session,
                  fiscalYear: fiscalYear,
                  documentType: documentType,
                ),
            classificationService: _classificationService,
            bankService: _bankService,
            canManageLookups: _canWrite,
          ),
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
          child: JournalFormScreen(
            initialJournal: fullJournal,
            classificationService: _classificationService,
            bankService: _bankService,
            canManageLookups: _canWrite,
          ),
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

  /// يفتح شاشة سجل العمليات للمدير.
  Future<void> _openAuditLogs() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: AuditLogsScreen(
            session: widget.session,
            auditLogApiService: AuditLogApiService(),
          ),
        ),
      ),
    );
  }

  /// يفتح إدارة التبويبات والمصارف، ثم يحدّث الفلاتر والقائمة
  /// (ربما تغيّر اسم تبويب يظهر في بطاقات المستندات).
  Future<void> _openLookups() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LookupsScreen(session: widget.session)),
    );

    if (!mounted) return;
    setState(() => _lookupsVersion++);
    await _loadJournals();
  }

  /// يفتح سلة المحذوفات للمدير ويحدث القائمة بعد الرجوع.
  Future<void> _openTrash() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: TrashScreen(
            session: widget.session,
            journalApiService: widget.journalApiService,
          ),
        ),
      ),
    );

    await _loadJournals();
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

  /// ينقل اليومية إلى سلة المحذوفات بعد تأكيد المستخدم.
  Future<void> _deleteJournal(JournalModel journal) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('نقل إلى سلة المحذوفات'),
              content: Text(
                'هل تريد نقل المستند رقم ${journal.journalNumber} إلى سلة المحذوفات؟ يمكنك استعادته لاحقاً.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('نقل إلى السلة'),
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
      _showMessage('تم نقل المستند إلى سلة المحذوفات');
      await _loadJournals();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر نقل المستند إلى سلة المحذوفات');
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

/// زر واحد من أزرار الشريط العلوي.
class _NavAction {
  const _NavAction(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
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
          Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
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
    this.valueSpan,
  });

  static const valueStyle = TextStyle(
    fontWeight: FontWeight.w800,
    color: Color(0xFF1C2421),
  );

  final IconData icon;
  final String label;
  final String value;

  /// نسخة منسقة اختيارية من القيمة (مثلاً مع إبراز كلمة البحث).
  final TextSpan? valueSpan;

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
          // العنوان والقيمة بنص واحد مرن: القيمة الطويلة (مثل اسم مصرف)
          // تلتف لسطر ثاني بدل ما تطلع برا البطاقة بالهاتف.
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(
                      color: Color(0xFF64746F),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  valueSpan ?? TextSpan(text: value, style: valueStyle),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
