import 'dart:convert';

import 'package:document_archive_api/src/models/app_user.dart';
import 'package:document_archive_api/src/models/attachment_model.dart';
import 'package:document_archive_api/src/models/journal_model.dart';
import 'package:document_archive_api/src/models/user_session.dart';
import 'package:document_archive_api/src/screens/journal_details_screen.dart';
import 'package:document_archive_api/src/screens/journal_form_screen.dart';
import 'package:document_archive_api/src/services/document_scan_service.dart';
import 'package:document_archive_api/src/services/journal_api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _jpeg({int width = 40, int height = 60}) =>
    img.encodeJpg(img.Image(width: width, height: height));

/// ماسح وهمي: كل مرة يرجع الدفعة الجاية من [batches]، أو null (إلغاء)،
/// أو يرمي [error].
class _FakeScanner extends DocumentScanService {
  _FakeScanner({this.supported = true, List<int?>? batches, this.error})
    : _batches = batches ?? [];

  final bool supported;
  final List<int?> _batches;
  final DocumentScanException? error;
  int calls = 0;

  @override
  bool get isSupported => supported;

  @override
  Future<List<Uint8List>?> scanPages() async {
    calls++;
    if (error != null) throw error!;
    final count = _batches.isEmpty ? null : _batches.removeAt(0);
    return count == null ? null : List.generate(count, (_) => _jpeg());
  }
}

class _FakeJournalApi extends JournalApiService {
  final uploads = <List<SelectedUploadFile>>[];

  @override
  Future<JournalModel> fetchJournalDetails({
    required UserSession session,
    required String journalId,
  }) async => JournalModel.empty();

  @override
  Future<List<AttachmentModel>> uploadAttachments({
    required UserSession session,
    required String journalId,
    required List<SelectedUploadFile> files,
  }) async {
    uploads.add(files);
    return const [];
  }
}

Widget _app(Widget child) => MaterialApp(
  builder: (context, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  home: child,
);

Future<void> _scrollToAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// عدد الصفحات داخل ملف الـ PDF.
int _pdfPageCount(Uint8List bytes) =>
    RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length;

void main() {
  test('اسم ملف المسح بالإنجليزي وفيه التاريخ والوقت', () {
    expect(
      DocumentScanService.scanFileName(DateTime(2026, 3, 7, 9, 5, 2)),
      'scan_20260307_090502.pdf',
    );
  });

  test('المسح متاح بالهاتف والتابلت بس', () {
    const service = DocumentScanService();
    try {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(service.isSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(service.isSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(service.isSupported, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('الصفحة الكبيرة تتصغر لـ 2000 بكسل وتبقى بنفس النسبة', () {
    final page = DocumentScanService.compressPage(
      _jpeg(width: 1500, height: 3000),
    );
    final decoded = img.decodeJpg(page)!;
    expect(decoded.height, DocumentScanService.maxPageSide);
    expect(decoded.width, 1000);
  });

  test('كل صفحات الدفعة تنحفظ بملف PDF واحد', () async {
    final bytes = await DocumentScanService.buildPdf([
      _jpeg(),
      _jpeg(width: 60, height: 40),
      _jpeg(),
    ]);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(_pdfPageCount(bytes), 3);
  });

  group('فورم اليومية', () {
    testWidgets('صفحات من أكثر من تصوير تتجمع بنفس الـ PDF', (tester) async {
      final scanner = _FakeScanner(batches: [2, 1]);
      await tester.pumpWidget(
        _app(JournalFormScreen(documentScanService: scanner)),
      );
      await tester.pumpAndSettle();

      // أول تصوير يفتح تلقائياً مع الشاشة.
      await _scrollToAndTap(tester, find.text('تصوير مستند'));
      expect(find.text('دفعة مسح (2 صفحة)'), findsOneWidget);

      await tester.tap(find.text('إضافة صفحات'));
      await tester.pumpAndSettle();
      expect(find.text('دفعة مسح (3 صفحة)'), findsOneWidget);
      expect(scanner.calls, 2);

      await tester.tap(find.textContaining('حفظ PDF'));
      await tester.pumpAndSettle();

      // رجعنا للفورم: مرفق واحد بيه 3 صفحات.
      expect(find.textContaining('3 صفحة ·'), findsOneWidget);
      expect(find.textContaining('scan_'), findsOneWidget);
    });

    testWidgets('نرجع نفتح الـ PDF المصور ونحذف صفحة منه', (tester) async {
      final scanner = _FakeScanner(batches: [3]);
      await tester.pumpWidget(
        _app(JournalFormScreen(documentScanService: scanner)),
      );
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, find.text('تصوير مستند'));
      await tester.tap(find.textContaining('حفظ PDF'));
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, find.byTooltip('إضافة أو ترتيب صفحات'));
      expect(find.text('دفعة مسح (3 صفحة)'), findsOneWidget);
      // ما يفتح الكامرة تلقائياً لما الدفعة بيها صفحات.
      expect(scanner.calls, 1);

      await tester.tap(find.byTooltip('حذف الصفحة').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('حفظ PDF'));
      await tester.pumpAndSettle();

      expect(find.textContaining('2 صفحة ·'), findsOneWidget);
      expect(find.textContaining('scan_'), findsOneWidget);
    });

    testWidgets('إلغاء التصوير ما يضيف شي', (tester) async {
      final scanner = _FakeScanner();
      await tester.pumpWidget(
        _app(JournalFormScreen(documentScanService: scanner)),
      );
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, find.text('تصوير مستند'));
      expect(find.text('تصوير صفحات'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مرفقات مختارة حالياً'), findsOneWidget);
    });

    testWidgets('الرجوع بدون حفظ يسأل قبل ما يحذف الصفحات', (tester) async {
      final scanner = _FakeScanner(batches: [2]);
      await tester.pumpWidget(
        _app(JournalFormScreen(documentScanService: scanner)),
      );
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, find.text('تصوير مستند'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('تطلع بدون حفظ؟'), findsOneWidget);

      await tester.tap(find.text('تجاهل الصفحات'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مرفقات مختارة حالياً'), findsOneWidget);
    });

    testWidgets('رفض إذن الكامرة يطلع رسالة واضحة', (tester) async {
      final scanner = _FakeScanner(
        error: const DocumentScanException('لازم تسمح للتطبيق يستخدم الكامرة'),
      );
      await tester.pumpWidget(
        _app(JournalFormScreen(documentScanService: scanner)),
      );
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, find.text('تصوير مستند'));
      expect(find.text('لازم تسمح للتطبيق يستخدم الكامرة'), findsOneWidget);
    });

    testWidgets('بالحاسبة زر التصوير ما يظهر', (tester) async {
      await tester.pumpWidget(
        _app(
          JournalFormScreen(
            documentScanService: _FakeScanner(supported: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('اختيار ملفات'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('تصوير مستند'), findsNothing);
    });
  });

  testWidgets('تفاصيل اليومية: رفع مرفق ← تصوير مستند يرفع PDF الدفعة', (
    tester,
  ) async {
    final api = _FakeJournalApi();
    final scanner = _FakeScanner(batches: [2, 2]);
    await tester.pumpWidget(
      _app(
        JournalDetailsScreen(
          session: UserSession(
            baseUrl: 'http://192.168.1.10:8081',
            token: 't',
            user: AppUser(
              id: '1',
              username: 'admin',
              fullName: 'مدير',
              role: 'admin',
            ),
          ),
          journalId: 'j1',
          journalApiService: api,
          documentScanService: scanner,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollToAndTap(tester, find.text('رفع مرفق'));
    expect(find.text('اختيار ملفات'), findsOneWidget);
    await tester.tap(find.text('تصوير مستند'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة صفحات'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('حفظ PDF'));
    await tester.pumpAndSettle();

    expect(api.uploads, hasLength(1));
    final uploaded = api.uploads.single.single;
    expect(uploaded.fileName, startsWith('scan_'));
    expect(_pdfPageCount(uploaded.bytes), 4);
    expect(find.text('تم رفع المرفقات بنجاح'), findsOneWidget);
  });
}
