import 'dart:async';

import 'package:flutter/material.dart';

import '../models/lookup_item.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/lookup_api_service.dart';
import '../widgets/lookup_widgets.dart';

/// شاشة إدارة القوائم المرجعية: تبويب لكل قائمة (التبويبات، المصارف).
class LookupsScreen extends StatelessWidget {
  const LookupsScreen({super.key, required this.session});

  final UserSession session;

  static const _kinds = [LookupKind.classifications, LookupKind.banks];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: _kinds.length,
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F7F6),
          appBar: AppBar(
            backgroundColor: const Color(0xFFF4F7F6),
            surfaceTintColor: Colors.transparent,
            title: const Text(
              'التبويبات والمصارف',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            bottom: TabBar(
              tabs: [
                for (final kind in _kinds)
                  Tab(icon: Icon(kind.icon), text: kind.title),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              for (final kind in _kinds)
                _LookupListView(
                  service: LookupApiService(kind: kind, session: session),
                  canDelete: session.user.role == 'admin',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// قائمة عناصر نوع واحد. نفس الـ widget لكل الأنواع.
class _LookupListView extends StatefulWidget {
  const _LookupListView({required this.service, required this.canDelete});

  final LookupApiService service;
  final bool canDelete;

  @override
  State<_LookupListView> createState() => _LookupListViewState();
}

/// AutomaticKeepAliveClientMixin: يحفظ حالة التبويب (البحث والقائمة)
/// عند التنقل بين التبويبات بدلاً من إعادة التحميل كل مرة.
class _LookupListViewState extends State<_LookupListView>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<LookupItem> _items = const [];
  bool _showInactive = false;
  bool _isLoading = true;
  String? _error;
  int _requestId = 0;

  LookupKind get _kind => widget.service.kind;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await widget.service.list(
        includeInactive: _showInactive,
        search: _searchController.text,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() => _items = items);
    } on ApiClientException catch (error) {
      if (mounted && requestId == _requestId) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor([LookupItem? item]) async {
    final saved = await showLookupEditDialog(
      context,
      service: widget.service,
      initial: item,
    );
    if (saved == null) return;

    _showMessage(
      item == null
          ? 'تمت إضافة ${_kind.singular}: ${saved.label}'
          : 'تم حفظ التعديل',
    );
    await _load();
  }

  Future<void> _toggleActive(LookupItem item) async {
    try {
      await widget.service.update(
        item.id,
        code: item.code,
        name: item.name,
        isActive: !item.isActive,
      );
      _showMessage(item.isActive ? 'تم التعطيل' : 'تم التفعيل');
      await _load();
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _delete(LookupItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('حذف ${_kind.singular}'),
          content: Text('هل تريد حذف "${item.label}" نهائياً؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.service.delete(item.id);
      _showMessage('تم الحذف');
      await _load();
    } on ApiClientException catch (error) {
      // مثلاً: "لا يمكن الحذف لأنه مرتبط بـ 3 مستندات. يمكنك تعطيله".
      _showMessage(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: _kind.basePath,
        onPressed: () => _openEditor(),
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text('إضافة ${_kind.singular}'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          labelText: 'بحث في ${_kind.title}',
                        ),
                        onChanged: (_) {
                          _debounce?.cancel();
                          _debounce = Timer(
                            const Duration(milliseconds: 350),
                            _load,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilterChip(
                      label: const Text('إظهار المعطَّل'),
                      selected: _showInactive,
                      onSelected: (value) {
                        setState(() => _showInactive = value);
                        _load();
                      },
                    ),
                  ],
                ),
              ),
              if (_isLoading) const LinearProgressIndicator(minHeight: 2),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty && !_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_kind.icon, size: 48, color: const Color(0xFF0F766E)),
            const SizedBox(height: 12),
            Text(
              _searchController.text.trim().isEmpty
                  ? 'لا توجد ${_kind.title} بعد'
                  : 'لا توجد نتائج',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text('استخدم زر الإضافة في الأسفل.'),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _buildTile(_items[index]),
    );
  }

  Widget _buildTile(LookupItem item) {
    final muted = !item.isActive;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE1E7E4)),
      ),
      child: ListTile(
        onTap: () => _openEditor(item),
        leading: item.code.isEmpty
            ? Icon(_kind.icon, color: const Color(0xFF0F766E))
            : Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F3F1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item.code,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F766E),
                  ),
                ),
              ),
        title: Text(
          item.name,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: muted ? Colors.grey : null,
            decoration: muted ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(
          [
            item.usageCount == 0
                ? 'غير مستخدم'
                : 'مستخدم في ${item.usageCount} مستند',
            if (muted) 'معطَّل',
          ].join('  •  '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'تعديل',
              onPressed: () => _openEditor(item),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: item.isActive ? 'تعطيل' : 'تفعيل',
              onPressed: () => _toggleActive(item),
              icon: Icon(
                item.isActive
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
            // الحذف للمدير فقط، ولعنصر غير مستخدم فقط (الخادم يتحقق أيضاً).
            if (widget.canDelete)
              IconButton(
                tooltip: item.usageCount > 0
                    ? 'مستخدم في مستندات: عطّله بدلاً من حذفه'
                    : 'حذف',
                onPressed: item.usageCount > 0 ? null : () => _delete(item),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }
}
