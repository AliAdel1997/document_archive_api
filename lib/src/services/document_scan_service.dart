import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:http_parser/http_parser.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'connection_settings_service.dart';
import 'journal_api_service.dart';

/// خطأ برسالة جاهزة للعرض للمستخدم.
class DocumentScanException implements Exception {
  const DocumentScanException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// تصوير المستندات بكامرة الهاتف أو التابلت (سكان).
///
/// الماسح يكشف حواف الورقة ويقصها ويعدل المنظور، ويرجع الصفحات كصور JPEG
/// مضغوطة. الصفحات تتجمع بدفعة وحدة (حتى من أكثر من تصوير) وبعدها تنحفظ
/// بملف PDF واحد بـ [buildPdf].
class DocumentScanService {
  const DocumentScanService();

  /// أطول ضلع للصفحة بالبكسل بعد الضغط: يعادل تقريباً A4 بدقة 240 نقطة
  /// بالإنج، يكفي للقراءة والطباعة وحجم الصفحة يبقى بحدود 200 إلى 500 كيلوبايت.
  static const int maxPageSide = 2000;
  static const int jpegQuality = 80;

  /// المسح متاح بس على أندرويد و iOS.
  bool get isSupported => ConnectionSettingsService.isMobileDevice;

  /// يفتح الماسح ويرجع الصفحات كصور JPEG مضغوطة، أو null إذا المستخدم ألغى.
  Future<List<Uint8List>?> scanPages() async {
    final ScanResult? result;
    try {
      result = await CunningDocumentScanner.scanDocuments(
        iosScannerOptions: IosScannerOptions(
          imageFormat: IosImageFormat.jpg,
          jpgCompressionQuality: 0.9,
        ),
      );
    } on CunningDocumentScannerException catch (error) {
      if (error.code == 'permission_denied') {
        throw const DocumentScanException(
          'لازم تسمح للتطبيق يستخدم الكامرة حتى تصور المستند. '
          'فعّلها من إعدادات الهاتف ← التطبيقات ← أرشفة المستندات ← الأذونات.',
        );
      }
      throw DocumentScanException('تعذر تشغيل الماسح: ${error.message}');
    } catch (_) {
      throw const DocumentScanException('تعذر تشغيل ماسح المستندات.');
    }

    if (result == null || result.images.isEmpty) {
      return null;
    }

    try {
      final pages = <Uint8List>[];
      for (final path in result.images) {
        final original = await File(path).readAsBytes();
        // فك وضغط الصورة ثقيل، فيصير بـ isolate منفصل حتى ما تعلگ الشاشة.
        pages.add(await Isolate.run(() => compressPage(original)));
      }
      return pages;
    } catch (_) {
      throw const DocumentScanException('تعذر قراءة الصفحات المصورة.');
    } finally {
      // الملفات المؤقتة مال الماسح ما نحتاجها بعد ما قريناها.
      try {
        await CunningDocumentScanner.cleanCache();
      } catch (_) {}
    }
  }

  /// يصغّر الصفحة إذا كانت كبيرة ويعيد ضغطها JPEG.
  static Uint8List compressPage(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return bytes;
    }

    var page = img.bakeOrientation(decoded);
    final longest = math.max(page.width, page.height);
    if (longest > maxPageSide) {
      page = page.width >= page.height
          ? img.copyResize(page, width: maxPageSide)
          : img.copyResize(page, height: maxPageSide);
    }

    final compressed = img.encodeJpg(page, quality: jpegQuality);
    // إذا الأصل أصغر (صورة مضغوطة أصلاً) نخليه مثل ما هو.
    return compressed.length < bytes.length ? compressed : bytes;
  }

  /// يجمع الصفحات بملف PDF واحد. كل صفحة بعرض A4 وطولها حسب نسبة الصورة،
  /// فما ينقص أو يتمطط شي من المستند.
  static Future<Uint8List> buildPdf(List<Uint8List> pages) async {
    final document = pw.Document(
      title: 'مستند ممسوح',
      creator: 'أرشفة المستندات',
    );

    for (final bytes in pages) {
      final image = pw.MemoryImage(bytes);
      final width = PdfPageFormat.a4.width;
      final ratio = (image.width ?? 1) / (image.height ?? 1);
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(width, width / ratio),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(image, fit: pw.BoxFit.fill),
        ),
      );
    }

    return document.save();
  }

  /// يحول الدفعة لملف جاهز للرفع.
  static Future<SelectedUploadFile> buildUploadFile(
    List<Uint8List> pages, {
    DateTime? time,
  }) async {
    return SelectedUploadFile(
      fileName: scanFileName(time ?? DateTime.now()),
      bytes: await buildPdf(pages),
      mediaType: MediaType('application', 'pdf'),
    );
  }

  /// اسم الملف بالإنجليزي حتى ما تصير مشاكل ترميز بالرفع، مثل
  /// scan_20261201_143005.pdf
  static String scanFileName(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return 'scan_${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}.pdf';
  }
}
