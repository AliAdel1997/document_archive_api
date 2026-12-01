import 'package:flutter/material.dart';

import '../models/lookup_item.dart';
import '../services/api_client.dart';
import '../services/lookup_api_service.dart';
import '../utils/arabic_search.dart';

/// نافذة إضافة/تعديل عنصر في قائمة مرجعية.
/// تُستخدم في شاشة الإدارة، وأيضاً للإضافة السريعة من داخل نموذج المستند.
/// ترجع العنصر بعد حفظه، أو null عند الإلغاء.
Future<LookupItem?> showLookupEditDialog(
  BuildContext context, {
  required LookupApiService service,
  LookupItem? initial,
}) {
  return showDialog<LookupItem>(
    context: context,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: _LookupEditDialog(service: service, initial: initial),
    ),
  );
}

class _LookupEditDialog extends StatefulWidget {
  const _LookupEditDialog({required this.service, this.initial});

  final LookupApiService service;
  final LookupItem? initial;

  @override
  State<_LookupEditDialog> createState() => _LookupEditDialogState();
}

class _LookupEditDialogState extends State<_LookupEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _codeController = TextEditingController(
    text: widget.initial?.code ?? '',
  );
  late final _nameController = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late bool _isActive = widget.initial?.isActive ?? true;
  bool _isSaving = false;
  String? _serverError;

  LookupKind get _kind => widget.service.kind;
  bool get _isEdit => widget.initial != null;

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
      _serverError = null;
    });

    try {
      final code = _codeController.text.trim();
      final name = _nameController.text.trim();
      final item = _isEdit
          ? await widget.service.update(
              widget.initial!.id,
              code: code,
              name: name,
              isActive: _isActive,
            )
          : await widget.service.create(code: code, name: name);

      if (mounted) {
        Navigator.of(context).pop(item);
      }
    } on ApiClientException catch (error) {
      // رسالة الخادم (مثل "الرمز مستخدم مسبقاً") تظهر داخل النافذة
      // حتى لا يفقد المستخدم ما كتبه.
      setState(() => _serverError = error.message);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _isEdit ? 'تعديل ${_kind.singular}' : 'إضافة ${_kind.singular}',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _codeController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: _kind.codeRequired
                      ? _kind.codeLabel
                      : '${_kind.codeLabel} (اختياري)',
                  prefixIcon: const Icon(Icons.tag),
                ),
                validator: (value) {
                  if (_kind.codeRequired && (value ?? '').trim().isEmpty) {
                    return '${_kind.codeLabel} مطلوب';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'اسم ${_kind.singular}',
                  prefixIcon: Icon(_kind.icon),
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'الاسم مطلوب' : null,
                onFieldSubmitted: (_) => _save(),
              ),
              if (_isEdit) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('فعّال'),
                  subtitle: const Text(
                    'المعطَّل لا يظهر عند إدخال مستند جديد، ويبقى في المستندات القديمة',
                  ),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ],
              if (_serverError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _serverError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'جاري الحفظ...' : 'حفظ'),
        ),
      ],
    );
  }
}

/// حقل اختيار من قائمة مرجعية، مع بحث عربي وزر إضافة سريعة.
class LookupSelectorField extends StatefulWidget {
  const LookupSelectorField({
    super.key,
    required this.service,
    required this.selectedId,
    required this.onChanged,
    this.currentLabel,
    this.canQuickAdd = false,
    this.includeInactive = false,
    this.width,
  });

  /// في الفلاتر نريد المعطَّل أيضاً (للبحث في المستندات القديمة)،
  /// وفي نموذج الإدخال لا.
  final bool includeInactive;

  final LookupApiService service;
  final String? selectedId;
  final ValueChanged<LookupItem?> onChanged;

  /// نص القيمة الحالية للمستند. نحتاجه إذا كانت القيمة معطَّلة:
  /// لن تأتي في قائمة العناصر الفعالة، لكن يجب أن تبقى ظاهرة ومختارة.
  final String? currentLabel;

  final bool canQuickAdd;
  final double? width;

  @override
  State<LookupSelectorField> createState() => _LookupSelectorFieldState();
}

class _LookupSelectorFieldState extends State<LookupSelectorField> {
  List<LookupItem> _items = const [];
  bool _isLoading = true;
  String? _loadError;

  /// يتغير عند إعادة التحميل، فيُعاد بناء DropdownMenu بالقيمة الصحيحة.
  int _version = 0;

  static const _noneValue = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final items = await widget.service.list(
        includeInactive: widget.includeInactive,
      );
      if (!mounted) return;
      setState(() {
        _items = items;
        _version++;
      });
    } on ApiClientException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } catch (error) {
      if (mounted) setState(() => _loadError = 'تعذر تحميل القائمة: $error');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _quickAdd() async {
    final created = await showLookupEditDialog(
      context,
      service: widget.service,
    );
    if (created == null) {
      return;
    }
    await _load();
    widget.onChanged(created);
  }

  List<DropdownMenuEntry<String>> get _entries {
    final entries = <DropdownMenuEntry<String>>[
      const DropdownMenuEntry(value: _noneValue, label: 'بدون'),
      for (final item in _items)
        DropdownMenuEntry(value: item.id, label: item.label),
    ];

    // القيمة الحالية معطَّلة؟ نضيفها حتى لا تختفي من المستند عند التعديل.
    final selected = widget.selectedId;
    if (selected != null &&
        selected.isNotEmpty &&
        !_items.any((item) => item.id == selected)) {
      entries.add(
        DropdownMenuEntry(
          value: selected,
          label: '${widget.currentLabel ?? 'قيمة سابقة'} (معطَّل)',
          enabled: false,
        ),
      );
    }

    return entries;
  }

  /// فلترة بنفس توحيد البحث العربي: "رواتب" تجد "رَواتِب"، و"٢-١" تجد "2-1".
  List<DropdownMenuEntry<String>> _filter(
    List<DropdownMenuEntry<String>> entries,
    String filter,
  ) {
    final selectedLabel = entries
        .where((entry) => entry.value == (widget.selectedId ?? _noneValue))
        .map((entry) => entry.label)
        .firstOrNull;

    // عند فتح القائمة يكون النص هو القيمة المختارة: نعرض كل العناصر.
    if (filter.isEmpty || filter == selectedLabel) {
      return entries;
    }

    final needle = ArabicSearch.normalize(filter.trim());
    return entries
        .where((entry) => ArabicSearch.normalize(entry.label).contains(needle))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.service.kind;

    if (_loadError != null) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: kind.singular,
          errorText: _loadError,
          errorMaxLines: 3,
          prefixIcon: Icon(kind.icon),
          suffixIcon: IconButton(
            tooltip: 'إعادة المحاولة',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ),
        child: const Text(''),
      );
    }

    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => DropdownMenu<String>(
              key: ValueKey('${kind.basePath}-$_version-${widget.selectedId}'),
              width: widget.width ?? constraints.maxWidth,
              initialSelection: widget.selectedId ?? _noneValue,
              label: Text(kind.singular),
              leadingIcon: Icon(kind.icon),
              enabled: !_isLoading,
              enableFilter: true,
              requestFocusOnTap: true,
              menuHeight: 320,
              filterCallback: _filter,
              dropdownMenuEntries: _entries,
              onSelected: (value) {
                if (value == null || value == _noneValue) {
                  widget.onChanged(null);
                  return;
                }
                widget.onChanged(
                  _items.where((item) => item.id == value).firstOrNull,
                );
              },
            ),
          ),
        ),
        if (widget.canQuickAdd) ...[
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: 'إضافة ${kind.singular} جديد',
            onPressed: _isLoading ? null : _quickAdd,
            icon: const Icon(Icons.add),
          ),
        ],
      ],
    );
  }
}
