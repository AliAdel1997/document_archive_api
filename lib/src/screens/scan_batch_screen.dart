import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/document_scan_service.dart';
import '../services/journal_api_service.dart';

/// نتيجة شاشة الدفعة: الصفحات (حتى نگدر نرجع نعدلها) والـ PDF الجاهز للرفع.
class ScanBatchResult {
  const ScanBatchResult({required this.pages, required this.file});

  final List<Uint8List> pages;
  final SelectedUploadFile file;
}

/// دفعة مسح: تصور صفحات بأكثر من مرة، ترتبها أو تحذف منها، وبالنهاية
/// تنحفظ كلها بملف PDF واحد.
class ScanBatchScreen extends StatefulWidget {
  const ScanBatchScreen({
    super.key,
    required this.scanService,
    this.initialPages = const [],
  });

  final DocumentScanService scanService;

  /// صفحات دفعة سابقة (لما نرجع نعدل PDF مصور قبل).
  final List<Uint8List> initialPages;

  @override
  State<ScanBatchScreen> createState() => _ScanBatchScreenState();
}

class _ScanBatchScreenState extends State<ScanBatchScreen> {
  /// فوق هذا الحجم نحذر، لأن حد الخادم الافتراضي 25 ميگا للملف.
  static const _warnBytes = 20 * 1024 * 1024;

  late final List<Uint8List> _pages = List.of(widget.initialPages);
  bool _isScanning = false;
  bool _isSaving = false;
  bool _changed = false;

  int get _totalBytes => _pages.fold(0, (sum, page) => sum + page.length);

  @override
  void initState() {
    super.initState();
    // دفعة جديدة: نفتح الكامرة مباشرة.
    if (_pages.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scanMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_changed || _pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _pages.isEmpty ? 'تصوير مستند' : 'دفعة مسح (${_pages.length} صفحة)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: _buildBody(context),
        bottomNavigationBar: _buildBottomBar(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _isScanning
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('جاري تجهيز الصفحات...'),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.document_scanner_outlined,
                      size: 64,
                      color: Color(0xFF7A847F),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'ما كو صفحات بعد. صور المستندات وراح تتجمع كلها '
                      'بملف PDF واحد.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _scanMore,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('تصوير صفحات'),
                    ),
                  ],
                ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'تگدر تضيف صفحات من جديد بأي وقت، وكلها تنحفظ بنفس الـ PDF '
            'بالترتيب اللي هنا.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF5B645F)),
          ),
        ),
        if (_totalBytes > _warnBytes)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'حجم الدفعة صار كبير وممكن الخادم يرفضه. قسمها على أكثر من ملف.',
              style: TextStyle(color: Color(0xFF8A4B00)),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / 170).floor().clamp(2, 6);
              return GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.68,
                ),
                itemCount: _pages.length,
                itemBuilder: (context, index) => _PageTile(
                  key: ObjectKey(_pages[index]),
                  bytes: _pages[index],
                  number: index + 1,
                  canMoveBack: index > 0,
                  canMoveForward: index < _pages.length - 1,
                  onMoveBack: () => _move(index, index - 1),
                  onMoveForward: () => _move(index, index + 1),
                  onDelete: () => _delete(index),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget? _buildBottomBar(BuildContext context) {
    if (_pages.isEmpty) return null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isScanning || _isSaving ? null : _scanMore,
                icon: _isScanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_a_photo_outlined),
                label: const Text('إضافة صفحات'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _isScanning || _isSaving ? null : _save,
                icon: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: Text(
                  'حفظ PDF (${_formatSize(_totalBytes)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// يفتح الماسح ويضيف الصفحات الجديدة لآخر الدفعة.
  Future<void> _scanMore() async {
    if (_isScanning) return;
    setState(() => _isScanning = true);

    try {
      final pages = await widget.scanService.scanPages();
      if (!mounted) return;

      if (pages != null && pages.isNotEmpty) {
        setState(() {
          _pages.addAll(pages);
          _changed = true;
        });
      }
    } on DocumentScanException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  void _move(int from, int to) {
    setState(() {
      final page = _pages.removeAt(from);
      _pages.insert(to, page);
      _changed = true;
    });
  }

  void _delete(int index) {
    setState(() {
      _pages.removeAt(index);
      _changed = true;
    });
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final pages = List<Uint8List>.unmodifiable(_pages);
      final file = await DocumentScanService.buildUploadFile(pages);
      if (!mounted) return;
      _changed = false;
      Navigator.of(context).pop(ScanBatchResult(pages: pages, file: file));
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر إنشاء ملف الـ PDF')));
      }
    }
  }

  Future<bool> _confirmDiscard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تطلع بدون حفظ؟'),
        content: const Text('الصفحات المصورة بهاي الدفعة راح تنحذف.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('رجوع'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('تجاهل الصفحات'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).ceil()} ك.ب';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }
}

/// صورة مصغرة لصفحة وحدة مع أزرار الترتيب والحذف.
class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.bytes,
    required this.number,
    required this.canMoveBack,
    required this.canMoveForward,
    required this.onMoveBack,
    required this.onMoveForward,
    required this.onDelete,
  });

  final Uint8List bytes;
  final int number;
  final bool canMoveBack;
  final bool canMoveForward;
  final VoidCallback onMoveBack;
  final VoidCallback onMoveForward;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  color: const Color(0xFFEDEBE6),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    cacheWidth: 400,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
                PositionedDirectional(
                  top: 6,
                  start: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'صفحة $number',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'تقديم الصفحة',
                visualDensity: VisualDensity.compact,
                onPressed: canMoveBack ? onMoveBack : null,
                icon: const Icon(Icons.arrow_back),
              ),
              IconButton(
                tooltip: 'حذف الصفحة',
                visualDensity: VisualDensity.compact,
                color: Colors.red,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
              IconButton(
                tooltip: 'تأخير الصفحة',
                visualDensity: VisualDensity.compact,
                onPressed: canMoveForward ? onMoveForward : null,
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
