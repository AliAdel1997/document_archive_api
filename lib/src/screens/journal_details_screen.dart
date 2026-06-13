import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';

import '../models/attachment_model.dart';
import '../models/journal_model.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/journal_api_service.dart';
import 'attachment_preview_screen.dart';

/// هذه الشاشة تعرض تفاصيل اليومية مع المرفقات.
class JournalDetailsScreen extends StatefulWidget {
  const JournalDetailsScreen({
    super.key,
    required this.session,
    required this.journalId,
    required this.journalApiService,
  });

  final UserSession session;
  final String journalId;
  final JournalApiService journalApiService;

  @override
  State<JournalDetailsScreen> createState() => _JournalDetailsScreenState();
}

class _JournalDetailsScreenState extends State<JournalDetailsScreen> {
  JournalModel? _journal;
  bool _isLoading = true;
  bool _isUploading = false;
  String? _previewingAttachmentId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadJournal();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل اليومية'),
        backgroundColor: Colors.transparent,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? _ErrorView(message: _errorMessage!, onRetry: _loadJournal)
          : _journal == null
          ? _ErrorView(message: 'لا توجد بيانات لعرضها', onRetry: _loadJournal)
          : RefreshIndicator(
              onRefresh: _loadJournal,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _SectionCard(
                    title: 'بيانات اليومية',
                    child: Wrap(
                      runSpacing: 12,
                      spacing: 12,
                      children: [
                        _DetailChip(
                          label: 'السنة المالية',
                          value: '${_journal!.fiscalYear}',
                        ),
                        _DetailChip(
                          label: 'الشهر',
                          value: '${_journal!.month}',
                        ),
                        _DetailChip(
                          label: 'رقم اليومية',
                          value: '${_journal!.journalNumber}',
                        ),
                        _DetailChip(
                          label: 'نوع المستند',
                          value: _journal!.documentType,
                        ),
                        _DetailChip(
                          label: 'رقم المستند',
                          value: _journal!.documentNumber,
                        ),
                        _DetailChip(
  label: 'عنوان المستند',
  value: _journal!.documentTitle,
),
                        _DetailChip(
                          label: 'تاريخ المستند',
                          value: _journal!.documentDate,
                        ),
                        _DetailChip(
                          label: 'المبلغ',
                          value: _journal!.amount.toStringAsFixed(2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'التفاصيل',
                    child: Text(
                      _journal!.details.isEmpty
                          ? 'لا توجد تفاصيل إضافية'
                          : _journal!.details,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'المرفقات',
                    action: FilledButton.tonalIcon(
                      onPressed: _isUploading ? null : _pickAndUploadFiles,
                      icon: _isUploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_outlined),
                      label: Text(_isUploading ? 'جاري الرفع...' : 'رفع مرفق'),
                    ),
                    child: _journal!.attachments.isEmpty
                        ? const Text('لا توجد مرفقات لهذه اليومية')
                        : Column(
                            children: _journal!.attachments
                                .map(
                                  (attachment) => _AttachmentTile(
                                    attachment: attachment,
                                    isOpening:
                                        _previewingAttachmentId ==
                                        attachment.id,
                                    onOpen: () => _openAttachment(attachment),
                                    onDelete: () =>
                                        _deleteAttachment(attachment),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  /// يجلب تفاصيل اليومية من الخادم.
  Future<void> _loadJournal() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final journal = await widget.journalApiService.fetchJournalDetails(
        session: widget.session,
        journalId: widget.journalId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _journal = journal;
      });
    } on ApiClientException catch (error) {
      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'تعذر تحميل التفاصيل';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// يفتح اختيار ملفات ثم يرسلها للـ API.
  Future<void> _pickAndUploadFiles() async {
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
      _showMessage('تعذر قراءة الملفات المختارة');
      return;
    }

    setState(() {
      _isUploading = true;
    });

    try {
      await widget.journalApiService.uploadAttachments(
        session: widget.session,
        journalId: widget.journalId,
        files: files,
      );

      await _loadJournal();
      _showMessage('تم رفع المرفقات بنجاح');
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('فشل رفع المرفقات');
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  /// ينزل المرفق ويفتح شاشة المعاينة.
  Future<void> _openAttachment(AttachmentModel attachment) async {
    setState(() {
      _previewingAttachmentId = attachment.id;
    });

    try {
      final file = await widget.journalApiService.downloadAttachment(
        session: widget.session,
        attachment: attachment,
      );

      if (!mounted) {
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: AttachmentPreviewScreen(attachment: file),
          ),
        ),
      );
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذرت معاينة المرفق');
    } finally {
      if (mounted) {
        setState(() {
          _previewingAttachmentId = null;
        });
      }
    }
  }

  /// يحذف المرفق ثم يعيد تحميل البيانات.
  Future<void> _deleteAttachment(AttachmentModel attachment) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('حذف المرفق'),
              content: Text('هل تريد حذف المرفق ${attachment.fileName}؟'),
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
      await widget.journalApiService.deleteAttachment(
        session: widget.session,
        attachmentId: attachment.id,
      );
      await _loadJournal();
      _showMessage('تم حذف المرفق');
    } on ApiClientException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('تعذر حذف المرفق');
    }
  }

  /// يعرض رسالة قصيرة للمستخدم.
  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// يحدد نوع الملف المتوقع اعتماداً على الامتداد.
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  const _DetailChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8F7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5B645F)),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    required this.attachment,
    required this.onOpen,
    required this.onDelete,
    required this.isOpening,
  });

  final AttachmentModel attachment;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final bool isOpening;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F7F2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.attach_file_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.fileName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  attachment.fileType.isEmpty
                      ? 'نوع غير محدد'
                      : attachment.fileType,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'الحجم: ${attachment.fileSize} بايت',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: isOpening ? null : onOpen,
            icon: isOpening
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.visibility_outlined),
            tooltip: 'معاينة',
          ),
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
            tooltip: 'حذف',
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(message),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
