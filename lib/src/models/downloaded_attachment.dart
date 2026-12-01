import 'dart:typed_data';

/// هذا الموديل يحمل بيانات الملف بعد تنزيله من الخادم.
class DownloadedAttachment {
  DownloadedAttachment({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;

  /// يرجع الامتداد بشكل صغير للمقارنة.
  String get extension {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1) {
      return '';
    }
    return fileName.substring(dotIndex).toLowerCase();
  }

  /// يحدد إذا كان الملف PDF.
  bool get isPdf =>
      mimeType.toLowerCase().contains('pdf') || extension == '.pdf';

  /// يحدد إذا كان الملف صورة.
  bool get isImage =>
      mimeType.toLowerCase().startsWith('image/') ||
      extension == '.png' ||
      extension == '.jpg' ||
      extension == '.jpeg' ||
      extension == '.gif' ||
      extension == '.bmp' ||
      extension == '.webp';

  /// يحدد إذا كان الملف نصياً ويمكن عرضه داخل التطبيق.
  bool get isTextPreviewable =>
      mimeType.toLowerCase().startsWith('text/') ||
      extension == '.csv' ||
      extension == '.txt' ||
      extension == '.log' ||
      extension == '.json' ||
      extension == '.xml';

  /// يحدد إذا كان الملف من نوع Office ويُفضل فتحه بتطبيقه الافتراضي.
  bool get isOfficeDocument =>
      extension == '.doc' ||
      extension == '.docx' ||
      extension == '.xls' ||
      extension == '.xlsx' ||
      extension == '.rtf';

  /// هل يمكن عرض الملف داخل التطبيق؟
  bool get canPreviewInApp => isPdf || isImage || isTextPreviewable;
}
