import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';

import '../models/journal_model.dart';
import '../services/lookup_api_service.dart';
import '../widgets/lookup_widgets.dart';
import '../services/document_scan_service.dart';
import '../services/journal_api_service.dart';
import '../utils/arabic_months.dart';
import '../utils/responsive.dart';
import 'scan_batch_screen.dart';

/// هذه الشاشة تستخدم لإضافة أو تعديل اليومية.
class JournalFormScreen extends StatefulWidget {
  const JournalFormScreen({
    super.key,
    this.initialJournal,
    this.suggestDocumentNumber,
    this.classificationService,
    this.bankService,
    this.canManageLookups = false,
    this.documentScanService = const DocumentScanService(),
  });

  final JournalModel? initialJournal;

  /// يرجع رقم المستند التالي المقترح لسنة ونوع محددين.
  /// تمريره كدالة يبقي الشاشة غير مرتبطة بالـ session أو الـ API مباشرة.
  final Future<String> Function(int fiscalYear, String documentType)?
  suggestDocumentNumber;

  /// خدمات التبويبات والمصارف. إن لم تُمرَّر لا يظهر الحقلان.
  final LookupApiService? classificationService;
  final LookupApiService? bankService;

  /// يظهر زر "+" للإضافة السريعة (مدير/محاسب).
  final bool canManageLookups;

  /// تصوير المستندات بالكامرة (يظهر زره بالهاتف والتابلت بس).
  final DocumentScanService documentScanService;

  @override
  State<JournalFormScreen> createState() => _JournalFormScreenState();
}

class _JournalFormScreenState extends State<JournalFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fiscalYearController;
  int? _month;
  late final TextEditingController _documentTitleController;
  late final TextEditingController _journalNumberController;
  late final TextEditingController _documentNumberController;
  late final TextEditingController _documentDateController;
  late final TextEditingController _chequeNumberController;
  late final TextEditingController _chequeDateController;
  late final TextEditingController _amountController;
  late final TextEditingController _detailsController;

  late String _documentType;
  String? _classificationId;
  String? _bankId;
  final List<SelectedUploadFile> _selectedFiles = [];

  /// صفحات كل PDF مصور، حتى نگدر نرجع نضيف عليه صفحات.
  final Map<SelectedUploadFile, List<Uint8List>> _scanBatches = {};

  bool get _isEditMode => widget.initialJournal != null;

  /// آخر رقم اقترحناه. نستخدمه لنعرف هل الحقل ما زال يحمل اقتراحنا
  /// أم أن المستخدم كتب رقماً بنفسه (وعندها لا نلمسه).
  String? _lastSuggestedNumber;
  bool _isSuggesting = false;

  /// رقم تسلسلي للطلبات: إذا غيّر المستخدم النوع بسرعة مرتين،
  /// نتجاهل رد الطلب الأقدم حتى لا يكتب فوق الأحدث.
  int _suggestionRequestId = 0;

  bool get _canSuggest => !_isEditMode && widget.suggestDocumentNumber != null;

  /// يجلب الرقم التالي ويضعه في الحقل.
  /// [force] = true عند الضغط على زر الاقتراح يدوياً (يكتب فوق أي قيمة).
  Future<void> _suggestDocumentNumber({bool force = false}) async {
    if (!_canSuggest) {
      return;
    }

    final fiscalYear = int.tryParse(_fiscalYearController.text.trim());
    if (fiscalYear == null || fiscalYear < 1900) {
      return;
    }

    final currentValue = _documentNumberController.text.trim();
    final fieldHoldsOurSuggestion =
        currentValue.isEmpty || currentValue == _lastSuggestedNumber;
    if (!force && !fieldHoldsOurSuggestion) {
      return;
    }

    final requestId = ++_suggestionRequestId;
    setState(() => _isSuggesting = true);

    try {
      final suggestion = await widget.suggestDocumentNumber!(
        fiscalYear,
        _documentType,
      );

      if (!mounted || requestId != _suggestionRequestId) {
        return;
      }

      // نعيد الفحص: ربما كتب المستخدم شيئاً أثناء انتظار الرد.
      final valueNow = _documentNumberController.text.trim();
      final stillOurs = valueNow.isEmpty || valueNow == _lastSuggestedNumber;
      if (suggestion.isNotEmpty && (force || stillOurs)) {
        _documentNumberController.text = suggestion;
        _lastSuggestedNumber = suggestion;
      }
    } catch (_) {
      // الاقتراح ميزة مساعدة: فشلها لا يجب أن يمنع إدخال المستند يدوياً.
    } finally {
      if (mounted && requestId == _suggestionRequestId) {
        setState(() => _isSuggesting = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final journal = widget.initialJournal ?? JournalModel.empty();

    _fiscalYearController = TextEditingController(
      text: journal.fiscalYear.toString(),
    );
    // شهر غير صالح (مثلاً 0 ببيانات قديمة) يخلي القائمة فارغة حتى يختار المستخدم.
    _month = journal.month >= 1 && journal.month <= 12 ? journal.month : null;
    _documentTitleController = TextEditingController(
      text: journal.documentTitle,
    );
    _journalNumberController = TextEditingController(
      text: journal.journalNumber == 0 ? '' : journal.journalNumber.toString(),
    );
    _documentNumberController = TextEditingController(
      text: journal.documentNumber,
    );
    _documentDateController = TextEditingController(text: journal.documentDate);
    _chequeNumberController = TextEditingController(text: journal.chequeNumber);
    _chequeDateController = TextEditingController(text: journal.chequeDate);
    _amountController = TextEditingController(
      text: journal.amount == 0 ? '' : journal.amount.toStringAsFixed(0),
    );
    _detailsController = TextEditingController(text: journal.details);
    _documentType = journal.documentType;
    _classificationId = journal.classificationId;
    _bankId = journal.bankId;

    // في وضع الإضافة نقترح الرقم مباشرة بعد بناء الشاشة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suggestDocumentNumber();
    });
  }

  @override
  void dispose() {
    _fiscalYearController.dispose();
    _documentTitleController.dispose();
    _journalNumberController.dispose();
    _documentNumberController.dispose();
    _documentDateController.dispose();
    _chequeNumberController.dispose();
    _chequeDateController.dispose();
    _amountController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditMode ? 'تعديل اليومية' : 'إضافة مستند'),
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(context.isCompact ? 10 : 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(context.isCompact ? 14 : 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      ResponsiveFieldRow(
                        children: [
                          TextFormField(
                            controller: _fiscalYearController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'السنة المالية',
                            ),
                            // نطلب الاقتراح فقط عند اكتمال السنة (4 أرقام)
                            // حتى لا نرسل طلباً مع كل حرف.
                            onChanged: (value) {
                              if (value.trim().length == 4) {
                                _suggestDocumentNumber();
                              }
                            },
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'السنة المالية مطلوبة';
                              }
                              return null;
                            },
                          ),
                          DropdownButtonFormField<int>(
                            initialValue: _month,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'الشهر',
                            ),
                            // بالحقل نعرض الاسم بس، وبالقائمة "الرقم - الاسم".
                            selectedItemBuilder: (context) => [
                              for (var month = 1; month <= 12; month++)
                                Text(
                                  ArabicMonths.name(month),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                            items: [
                              for (var month = 1; month <= 12; month++)
                                DropdownMenuItem(
                                  value: month,
                                  child: Text(ArabicMonths.numberedName(month)),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _month = value),
                            validator: (value) =>
                                value == null ? 'الشهر مطلوب' : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ResponsiveFieldRow(
                        children: [
                          TextFormField(
                            controller: _journalNumberController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'رقم اليومية',
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'رقم اليومية مطلوب';
                              }
                              return null;
                            },
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: _documentType,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'نوع المستند',
                            ),
                            items: const [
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
                              if (value == null) {
                                return;
                              }
                              setState(() {
                                _documentType = value;
                              });
                              // لكل نوع تسلسل أرقام مستقل.
                              _suggestDocumentNumber();
                            },
                          ),
                        ],
                      ),
                      // AnimatedSize يجعل ظهور القسم واختفاءه سلساً بدل القفز.
                      // نُبقي القيم في الـ controllers عند الإخفاء: إن عاد
                      // المستخدم إلى "مستند صرف" يجد ما كتبه.
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        alignment: Alignment.topCenter,
                        child: _isPayment
                            ? _buildChequeSection()
                            : const SizedBox(width: double.infinity),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _documentNumberController,
                        decoration: InputDecoration(
                          labelText: 'رقم المستند',
                          helperText: _canSuggest
                              ? 'يُقترح تلقائياً الرقم التالي، ويمكنك تعديله'
                              : null,
                          suffixIcon: !_canSuggest
                              ? null
                              : _isSuggesting
                              ? const Padding(
                                  padding: EdgeInsets.all(14),
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : IconButton(
                                  tooltip: 'اقتراح الرقم التالي',
                                  icon: const Icon(Icons.auto_fix_high),
                                  onPressed: () =>
                                      _suggestDocumentNumber(force: true),
                                ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'رقم المستند مطلوب';
                          }
                          return null;
                        },
                      ),
                      if (widget.classificationService != null &&
                          widget.bankService != null) ...[
                        const SizedBox(height: 16),
                        ResponsiveFieldRow(
                          children: [
                            LookupSelectorField(
                              service: widget.classificationService!,
                              selectedId: _classificationId,
                              currentLabel:
                                  widget.initialJournal?.classificationLabel,
                              canQuickAdd: widget.canManageLookups,
                              onChanged: (item) =>
                                  setState(() => _classificationId = item?.id),
                            ),
                            LookupSelectorField(
                              service: widget.bankService!,
                              selectedId: _bankId,
                              currentLabel: widget.initialJournal?.bankLabel,
                              canQuickAdd: widget.canManageLookups,
                              onChanged: (item) =>
                                  setState(() => _bankId = item?.id),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _documentTitleController,
                        decoration: const InputDecoration(
                          labelText: 'عنوان المستند',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'عنوان المستند مطلوب';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _documentDateController,
                        readOnly: true,
                        decoration: InputDecoration(
                          labelText: 'تاريخ المستند',
                          suffixIcon: IconButton(
                            onPressed: _pickDate,
                            icon: const Icon(Icons.date_range_outlined),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'تاريخ المستند مطلوب';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'المبلغ'),
                        validator: (value) {
                          final amount = double.tryParse(value ?? '');
                          if (amount == null) {
                            return 'المبلغ مطلوب';
                          }
                          if (amount <= 0) {
                            return 'المبلغ يجب أن يكون أكبر من صفر';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _detailsController,
                        minLines: 4,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          labelText: 'التفاصيل',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildAttachmentsSection(context),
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

  /// يعرض قسم اختيار المرفقات داخل نفس الفورم.
  Widget _buildAttachmentsSection(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7F3),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD8D2C6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'المرفقات',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.documentScanService.isSupported)
                    FilledButton.icon(
                      onPressed: () => _openScanBatch(),
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('تصوير مستند'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: _pickFiles,
                    icon: const Icon(Icons.attach_file_outlined),
                    label: const Text('اختيار ملفات'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _isEditMode
                ? 'يمكنك إضافة ملفات جديدة مع حفظ التعديل.'
                : 'يمكنك اختيار PDF أو صور أو Word أو Excel أو CSV/TXT وسيتم رفعها مباشرة بعد إنشاء اليومية.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5B645F)),
          ),
          const SizedBox(height: 12),
          if (_selectedFiles.isEmpty)
            const Text('لا توجد مرفقات مختارة حالياً')
          else
            Column(
              children: _selectedFiles.asMap().entries.map((entry) {
                final index = entry.key;
                final file = entry.value;
                final scannedPages = _scanBatches[file];

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        scannedPages != null
                            ? Icons.document_scanner_outlined
                            : Icons.insert_drive_file_outlined,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              scannedPages != null
                                  ? '${scannedPages.length} صفحة · ${_formatSize(file.bytes.length)}'
                                  : 'الحجم: ${_formatSize(file.bytes.length)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (scannedPages != null)
                        IconButton(
                          onPressed: () => _openScanBatch(replaceIndex: index),
                          icon: const Icon(Icons.add_a_photo_outlined),
                          tooltip: 'إضافة أو ترتيب صفحات',
                        ),
                      IconButton(
                        onPressed: () => _removeFile(index),
                        icon: const Icon(Icons.close),
                        tooltip: 'إزالة',
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  /// يفتح أداة اختيار التاريخ ويضع القيمة داخل الحقل.
  bool get _isPayment => _documentType == JournalModel.paymentType;

  /// قسم بيانات الصك: يظهر لمستند الصرف فقط.
  Widget _buildChequeSection() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8F6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCFE6E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrap: بالهاتف الملاحظة تنزل لسطر ثاني بدل ما تطلع برا الإطار.
          const Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.payments_outlined, color: Color(0xFF0F766E), size: 20),
              Text(
                'بيانات الصك',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                '(اتركهما فارغين إن كان الصرف نقداً)',
                style: TextStyle(color: Color(0xFF64746F), fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ResponsiveFieldRow(
            children: [
              TextFormField(
                controller: _chequeNumberController,
                decoration: const InputDecoration(
                  labelText: 'رقم الصك',
                  prefixIcon: Icon(Icons.confirmation_number_outlined),
                ),
                // نعيد فحص حقل التاريخ عند تغيّر الرقم (قاعدة "معاً أو لا شيء").
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  final number = (value ?? '').trim();
                  if (number.length > 100) {
                    return 'رقم الصك طويل جداً';
                  }
                  if (number.isEmpty &&
                      _chequeDateController.text.trim().isNotEmpty) {
                    return 'أدخل رقم الصك أو امسح التاريخ';
                  }
                  return null;
                },
              ),
              TextFormField(
                controller: _chequeDateController,
                readOnly: true,
                onTap: _pickChequeDate,
                decoration: InputDecoration(
                  labelText: 'تاريخ الصك',
                  prefixIcon: const Icon(Icons.event_outlined),
                  // أيقونة التقويم موجودة في prefixIcon، والنقر على الحقل
                  // يفتح المنتقي، فلا داعي لأيقونة ثانية. نعرض فقط زر المسح.
                  suffixIcon: _chequeDateController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح التاريخ',
                          onPressed: () =>
                              setState(() => _chequeDateController.clear()),
                          icon: const Icon(Icons.clear),
                        ),
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty &&
                      _chequeNumberController.text.trim().isNotEmpty) {
                    return 'تاريخ الصك مطلوب مع رقم الصك';
                  }
                  return null;
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickChequeDate() async {
    // الافتراضي: تاريخ المستند، لأن الصك غالباً يُحرَّر في نفس اليوم.
    final current =
        DateTime.tryParse(_chequeDateController.text) ??
        DateTime.tryParse(_documentDateController.text) ??
        DateTime.now();

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'تاريخ الصك',
    );

    if (selectedDate == null) {
      return;
    }

    setState(() => _chequeDateController.text = _formatDate(selectedDate));
  }

  Future<void> _pickDate() async {
    final current =
        DateTime.tryParse(_documentDateController.text) ?? DateTime.now();

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (selectedDate == null) {
      return;
    }

    _documentDateController.text = _formatDate(selectedDate);
  }

  /// يفتح منتقي الملفات ويحفظ الملفات المختارة داخل الشاشة.
  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'png',
        'jpg',
        'jpeg',
        'gif',
        'bmp',
        'webp',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'csv',
        'txt',
        'rtf',
      ],
    );

    if (result == null || result.files.isEmpty) {
      return;
    }

    final files = result.files
        .where((file) => file.bytes != null)
        .map(
          (file) => SelectedUploadFile(
            fileName: file.name,
            bytes: file.bytes!,
            mediaType: _resolveMediaType(file.name),
          ),
        )
        .toList();

    if (files.isEmpty) {
      return;
    }

    setState(() {
      _selectedFiles.addAll(files);
    });
  }

  /// يفتح دفعة مسح: صفحات من أكثر من تصوير تنحفظ بنفس الـ PDF.
  /// مع [replaceIndex] يرجع يفتح دفعة سابقة حتى نضيف عليها صفحات.
  Future<void> _openScanBatch({int? replaceIndex}) async {
    final previous = replaceIndex == null ? null : _selectedFiles[replaceIndex];

    final result = await Navigator.of(context).push<ScanBatchResult>(
      MaterialPageRoute(
        builder: (_) => ScanBatchScreen(
          scanService: widget.documentScanService,
          initialPages: previous == null
              ? const []
              : _scanBatches[previous] ?? const [],
        ),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      if (previous != null && replaceIndex! < _selectedFiles.length) {
        _scanBatches.remove(previous);
        _selectedFiles[replaceIndex] = result.file;
      } else {
        _selectedFiles.add(result.file);
      }
      _scanBatches[result.file] = result.pages;
    });
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes بايت';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).ceil()} ك.ب';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  /// يحذف ملفاً مختاراً قبل إرسال الفورم.
  void _removeFile(int index) {
    setState(() {
      _scanBatches.remove(_selectedFiles.removeAt(index));
    });
  }

  /// يجمع البيانات ويرجع اليومية للشاشة السابقة.
  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final journal = (widget.initialJournal ?? JournalModel.empty()).copyWith(
      fiscalYear: int.parse(_fiscalYearController.text.trim()),
      documentTitle: _documentTitleController.text.trim(),
      month: _month!,
      journalNumber: int.parse(_journalNumberController.text.trim()),
      documentType: _documentType,
      documentNumber: _documentNumberController.text.trim(),
      documentDate: _documentDateController.text.trim(),
      amount: double.parse(_amountController.text.trim()),
      details: _detailsController.text.trim(),
      classificationId: _classificationId,
      bankId: _bankId,
      chequeNumber: _isPayment ? _chequeNumberController.text.trim() : '',
      chequeDate: _isPayment ? _chequeDateController.text.trim() : '',
    );

    Navigator.of(
      context,
    ).pop(JournalFormResult(journal: journal, files: List.of(_selectedFiles)));
  }

  /// ينسق التاريخ بشكل يناسب الـ API.
  String _formatDate(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// يحدد نوع الملف بناءً على امتداده.
  MediaType _resolveMediaType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return MediaType('application', 'pdf');
    }
    if (lower.endsWith('.png')) {
      return MediaType('image', 'png');
    }
    if (lower.endsWith('.doc')) {
      return MediaType('application', 'msword');
    }
    if (lower.endsWith('.docx')) {
      return MediaType(
        'application',
        'vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
    }
    if (lower.endsWith('.xls')) {
      return MediaType('application', 'vnd.ms-excel');
    }
    if (lower.endsWith('.xlsx')) {
      return MediaType(
        'application',
        'vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
    }
    if (lower.endsWith('.csv')) {
      return MediaType('text', 'csv');
    }
    if (lower.endsWith('.txt')) {
      return MediaType('text', 'plain');
    }
    if (lower.endsWith('.rtf')) {
      return MediaType('application', 'rtf');
    }
    if (lower.endsWith('.gif')) {
      return MediaType('image', 'gif');
    }
    if (lower.endsWith('.bmp')) {
      return MediaType('image', 'bmp');
    }
    if (lower.endsWith('.webp')) {
      return MediaType('image', 'webp');
    }
    return MediaType('image', 'jpeg');
  }
}

/// هذا الكلاس يرجع بيانات الفورم مع الملفات المختارة.
class JournalFormResult {
  JournalFormResult({required this.journal, required this.files});

  final JournalModel journal;
  final List<SelectedUploadFile> files;
}
