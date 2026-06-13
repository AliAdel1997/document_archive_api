import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdf/pdf.dart' as pdf_lib;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfx/pdfx.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

import '../models/downloaded_attachment.dart';

/// هذه الشاشة تعرض معاينة المرفق مع الطباعة وحفظ نسخة.
class AttachmentPreviewScreen extends StatefulWidget {
  const AttachmentPreviewScreen({super.key, required this.attachment});

  final DownloadedAttachment attachment;

  @override
  State<AttachmentPreviewScreen> createState() =>
      _AttachmentPreviewScreenState();
}

class _AttachmentPreviewScreenState extends State<AttachmentPreviewScreen> {
  bool _isPrinting = false;
  bool _isSaving = false;
  bool _isOpeningExternally = false;
  PdfController? _pdfController;
  String? _previewErrorMessage;

  @override
  void initState() {
    super.initState();
    _preparePreview();
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.attachment.fileName),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            onPressed: _isOpeningExternally ? null : _openExternally,
            tooltip: 'فتح بالتطبيق الافتراضي',
            icon: _isOpeningExternally
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.open_in_new_outlined),
          ),
          IconButton(
            onPressed: _isPrinting ? null : _printAttachment,
            tooltip: 'طباعة',
            icon: _isPrinting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print_outlined),
          ),
          IconButton(
            onPressed: _isSaving ? null : _saveCopy,
            tooltip: 'حفظ نسخة',
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: Container(
        color: const Color(0xFFF4F4F0),
        child: _buildPreviewBody(),
      ),
    );
  }

  /// يجهز معاينة ملف PDF داخل التطبيق.
  Future<void> _preparePreview() async {
    if (!widget.attachment.isPdf) {
      return;
    }

    try {
      final controller = PdfController(
        document: PdfDocument.openData(widget.attachment.bytes),
      );

      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _pdfController = controller;
        _previewErrorMessage = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _previewErrorMessage = 'تعذرت معاينة ملف PDF داخل التطبيق';
      });
    }
  }

  /// يحدد محتوى المعاينة بحسب نوع الملف وحالة التحميل.
  Widget _buildPreviewBody() {
    if (widget.attachment.isPdf) {
      if (_pdfController == null && _previewErrorMessage == null) {
        return const Center(child: CircularProgressIndicator());
      }

      if (_previewErrorMessage != null) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.picture_as_pdf_outlined, size: 54),
                const SizedBox(height: 12),
                Text(_previewErrorMessage!),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: _isOpeningExternally ? null : _openExternally,
                  icon: const Icon(Icons.open_in_new_outlined),
                  label: const Text('فتح بالتطبيق الافتراضي'),
                ),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: _preparePreview,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        );
      }

      return PdfView(
        controller: _pdfController!,
        scrollDirection: Axis.vertical,
        builders: PdfViewBuilders<DefaultBuilderOptions>(
          options: const DefaultBuilderOptions(),
          documentLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          pageLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(error.toString()),
            ),
          ),
        ),
      );
    }

    if (widget.attachment.isTextPreviewable) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: SelectableText(
            _decodeText(widget.attachment.bytes),
            style: const TextStyle(height: 1.6),
          ),
        ),
      );
    }

    if (widget.attachment.isOfficeDocument) {
      return _buildExternalPreviewCard(
        icon: Icons.description_outlined,
        title: 'هذا الملف يُفتح بالتطبيق الافتراضي على الجهاز',
        description:
            'النوع الحالي: ${_readableFileType()}. يمكنك فتحه في Word أو Excel أو البرنامج المناسب، ثم طباعته أو حفظ نسخة منه.',
      );
    }

    if (widget.attachment.isImage) {
      return Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4,
          child: Image.memory(
            widget.attachment.bytes,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const Text('تعذر عرض معاينة الصورة');
            },
          ),
        ),
      );
    }

    return _buildExternalPreviewCard(
      icon: Icons.insert_drive_file_outlined,
      title: 'لا توجد معاينة مباشرة لهذا النوع داخل التطبيق',
      description:
          'يمكنك حفظ نسخة من الملف أو فتحه بالتطبيق الافتراضي على الجهاز.',
    );
  }

  /// يطبع الملف، وإذا كان صورة يتم تحويلها إلى PDF قبل الطباعة.
  Future<void> _printAttachment() async {
    setState(() {
      _isPrinting = true;
    });

    try {
      late final Uint8List bytes;

      if (widget.attachment.isPdf) {
        bytes = widget.attachment.bytes;
      } else if (widget.attachment.isImage) {
        bytes = await _buildPdfFromImage(
          widget.attachment.bytes,
          widget.attachment.fileName,
        );
      } else if (widget.attachment.isTextPreviewable) {
        bytes = await _buildPdfFromText(
          _decodeText(widget.attachment.bytes),
          widget.attachment.fileName,
        );
      } else {
        _showMessage(
          'الطباعة المباشرة متاحة للصور وPDF والنصوص. افتح الملف بتطبيقه الافتراضي ثم اطبعه من هناك.',
        );
        return;
      }

      await Printing.layoutPdf(
        onLayout: (pdf_lib.PdfPageFormat format) async => bytes,
        name: widget.attachment.fileName,
      );
    } on MissingPluginException {
      _showMessage(
        'ميزة الطباعة تحتاج إغلاق التطبيق وتشغيله من جديد بعد إضافة الإضافات، وليس Hot Restart فقط.',
      );
    } catch (_) {
      _showMessage('تعذرت طباعة المرفق');
    } finally {
      if (mounted) {
        setState(() {
          _isPrinting = false;
        });
      }
    }
  }

  /// يفتح الملف بالتطبيق الافتراضي على الجهاز بعد حفظه مؤقتاً.
  Future<void> _openExternally() async {
    if (kIsWeb) {
      _showMessage('الفتح الخارجي غير مدعوم في الويب حالياً');
      return;
    }

    setState(() {
      _isOpeningExternally = true;
    });

    try {
      final tempDirectory = await getTemporaryDirectory();
      final filePath = '${tempDirectory.path}/${widget.attachment.fileName}';
      final file = XFile.fromData(
        widget.attachment.bytes,
        mimeType: widget.attachment.mimeType,
        name: widget.attachment.fileName,
      );
      await file.saveTo(filePath);

      final result = await OpenFilex.open(filePath);
      if (result.type != ResultType.done) {
        _showMessage('تعذر فتح الملف بالتطبيق الافتراضي');
      }
    } on MissingPluginException {
      _showMessage(
        'ميزة فتح الملف خارجياً تحتاج إغلاق التطبيق وتشغيله من جديد، وليس Hot Restart فقط.',
      );
    } catch (_) {
      _showMessage('تعذر فتح الملف بالتطبيق الافتراضي');
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningExternally = false;
        });
      }
    }
  }

  /// يحفظ نسخة من الملف الأصلي في مكان يختاره المستخدم.
  Future<void> _saveCopy() async {
    if (kIsWeb) {
      _showMessage('حفظ نسخة مباشر غير مدعوم في الويب حالياً');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final location = await getSaveLocation(
        suggestedName: widget.attachment.fileName,
      );

      if (location == null) {
        return;
      }

      final file = XFile.fromData(
        widget.attachment.bytes,
        mimeType: widget.attachment.mimeType,
        name: widget.attachment.fileName,
      );

      await file.saveTo(location.path);
      _showMessage('تم حفظ نسخة من المرفق');
    } catch (_) {
      _showMessage('تعذر حفظ نسخة من المرفق');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  /// يحول الصورة إلى PDF حتى تكون قابلة للطباعة.
  Future<Uint8List> _buildPdfFromImage(
    Uint8List imageBytes,
    String title,
  ) async {
    final document = pw.Document();
    final image = pw.MemoryImage(imageBytes);

    document.addPage(
      pw.Page(
        pageFormat: pdf_lib.PdfPageFormat.a4,
        build: (context) {
          return pw.Center(
            child: pw.Image(image, fit: pw.BoxFit.contain),
          );
        },
      ),
    );

    return document.save();
  }

  /// يحول النص إلى PDF حتى يكون قابلاً للطباعة.
  Future<Uint8List> _buildPdfFromText(String content, String title) async {
    final document = pw.Document();

    document.addPage(
      pw.MultiPage(
        pageFormat: pdf_lib.PdfPageFormat.a4,
        build: (context) {
          return [pw.Text(title), pw.SizedBox(height: 12), pw.Text(content)];
        },
      ),
    );

    return document.save();
  }

  /// يحول bytes النصوص إلى String بطريقة مرنة.
  String _decodeText(Uint8List bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      try {
        return String.fromCharCodes(bytes);
      } catch (_) {
        return 'تعذر قراءة محتوى الملف النصي';
      }
    }
  }

  /// يبني بطاقة موحدة للملفات التي تُفتح خارج التطبيق.
  Widget _buildExternalPreviewCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isOpeningExternally ? null : _openExternally,
              icon: const Icon(Icons.open_in_new_outlined),
              label: const Text('فتح بالتطبيق الافتراضي'),
            ),
          ],
        ),
      ),
    );
  }

  /// يرجع وصفاً مختصراً لنوع الملف.
  String _readableFileType() {
    if (widget.attachment.extension == '.doc' ||
        widget.attachment.extension == '.docx' ||
        widget.attachment.extension == '.rtf') {
      return 'مستند Word';
    }

    if (widget.attachment.extension == '.xls' ||
        widget.attachment.extension == '.xlsx') {
      return 'ملف Excel';
    }

    return widget.attachment.mimeType;
  }

  /// يعرض رسالة سريعة للمستخدم.
  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
