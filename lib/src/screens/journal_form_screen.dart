import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';

import '../models/journal_model.dart';
import '../services/journal_api_service.dart';

/// هذه الشاشة تستخدم لإضافة أو تعديل اليومية.
class JournalFormScreen extends StatefulWidget {
  const JournalFormScreen({super.key, this.initialJournal});

  final JournalModel? initialJournal;

  @override
  State<JournalFormScreen> createState() => _JournalFormScreenState();
}

class _JournalFormScreenState extends State<JournalFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fiscalYearController;
  late final TextEditingController _monthController;
  late final TextEditingController _documentTitleController;
  late final TextEditingController _journalNumberController;
  late final TextEditingController _documentNumberController;
  late final TextEditingController _documentDateController;
  late final TextEditingController _amountController;
  late final TextEditingController _detailsController;

  late String _documentType;
  final List<SelectedUploadFile> _selectedFiles = [];

  bool get _isEditMode => widget.initialJournal != null;

  @override
  void initState() {
    super.initState();
    final journal = widget.initialJournal ?? JournalModel.empty();

    _fiscalYearController = TextEditingController(
      text: journal.fiscalYear.toString(),
    );
    _monthController = TextEditingController(text: journal.month.toString());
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
    _amountController = TextEditingController(
      text: journal.amount == 0 ? '' : journal.amount.toStringAsFixed(0),
    );
    _detailsController = TextEditingController(text: journal.details);
    _documentType = journal.documentType;
  }

  @override
  void dispose() {
    _fiscalYearController.dispose();
    _monthController.dispose();
    _documentTitleController.dispose();
    _journalNumberController.dispose();
    _documentNumberController.dispose();
    _documentDateController.dispose();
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
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _fiscalYearController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'السنة المالية',
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'السنة المالية مطلوبة';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _monthController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'الشهر',
                              ),
                              validator: (value) {
                                final month = int.tryParse(value ?? '');
                                if (month == null) {
                                  return 'الشهر مطلوب';
                                }
                                if (month < 1 || month > 12) {
                                  return 'الشهر من 1 إلى 12';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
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
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _documentType,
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
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _documentNumberController,
                        decoration: const InputDecoration(
                          labelText: 'رقم المستند',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'رقم المستند مطلوب';
                          }
                          return null;
                        },
                      ),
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'المرفقات',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _pickFiles,
                icon: const Icon(Icons.attach_file_outlined),
                label: const Text('اختيار ملفات'),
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
                      const Icon(Icons.insert_drive_file_outlined),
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
                              'الحجم: ${file.bytes.length} بايت',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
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

  /// يحذف ملفاً مختاراً قبل إرسال الفورم.
  void _removeFile(int index) {
    setState(() {
      _selectedFiles.removeAt(index);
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
      month: int.parse(_monthController.text.trim()),
      journalNumber: int.parse(_journalNumberController.text.trim()),
      documentType: _documentType,
      documentNumber: _documentNumberController.text.trim(),
      documentDate: _documentDateController.text.trim(),
      amount: double.parse(_amountController.text.trim()),
      details: _detailsController.text.trim(),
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
