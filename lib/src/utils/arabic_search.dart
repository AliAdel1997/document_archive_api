import 'package:flutter/material.dart';

/// أدوات البحث العربي في الواجهة.
///
/// يجب أن تطابق قواعد التوحيد هنا دالة normalize_ar في قاعدة البيانات تماماً،
/// وإلا سيجد الخادم نتيجة لا تعرف الواجهة أي جزء منها تُبرزه.
class ArabicSearch {
  ArabicSearch._();

  /// التشكيل (U+064B..U+065F)، الألف الخنجرية (U+0670)، والتطويل (U+0640).
  static bool _isRemovable(int codeUnit) {
    return (codeUnit >= 0x064B && codeUnit <= 0x065F) ||
        codeUnit == 0x0670 ||
        codeUnit == 0x0640;
  }

  static const Map<String, String> _replacements = {
    'أ': 'ا',
    'إ': 'ا',
    'آ': 'ا',
    'ٱ': 'ا',
    'ى': 'ي',
    'ة': 'ه',
    'ؤ': 'و',
    'ئ': 'ي',
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
  };

  /// يوحد النص ويرجع أيضاً خريطة: لكل حرف في الناتج، موقعه في النص الأصلي.
  ///
  /// مثال: "أَحمد" → "احمد"، والخريطة [0, 2, 3, 4]
  /// (الفتحة في الموقع 1 حُذفت، فالحاء في الناتج رقم 1 أصلها في الموقع 2).
  static ({String text, List<int> sourceIndex}) _normalizeWithMap(
    String input,
  ) {
    final buffer = StringBuffer();
    final sourceIndex = <int>[];
    final lower = input.toLowerCase();

    for (var index = 0; index < lower.length; index++) {
      final char = lower[index];
      if (_isRemovable(char.codeUnitAt(0))) {
        continue;
      }
      buffer.write(_replacements[char] ?? char);
      sourceIndex.add(index);
    }

    return (text: buffer.toString(), sourceIndex: sourceIndex);
  }

  /// يوحد النص فقط (بدون خريطة).
  static String normalize(String input) => _normalizeWithMap(input).text;

  /// يقسم نص البحث إلى كلمات بنفس طريقة الخادم.
  static List<String> splitTerms(String query) {
    return query
        .trim()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .take(8)
        .toList();
  }

  /// يبني TextSpan يُبرز كل كلمات البحث داخل النص، مع احترام التوحيد العربي.
  static TextSpan highlight(
    String source,
    List<String> terms, {
    required TextStyle style,
    required TextStyle highlightStyle,
  }) {
    if (source.isEmpty || terms.isEmpty) {
      return TextSpan(text: source, style: style);
    }

    final normalized = _normalizeWithMap(source);
    // نعلّم كل حرف أصلي يقع داخل تطابق.
    final marked = List<bool>.filled(source.length, false);

    for (final term in terms) {
      final needle = normalize(term);
      if (needle.isEmpty) {
        continue;
      }

      var start = normalized.text.indexOf(needle);
      while (start != -1) {
        final end = start + needle.length - 1;
        final originalStart = normalized.sourceIndex[start];
        final originalEnd = normalized.sourceIndex[end];
        // نعلّم من بداية التطابق لنهايته في النص الأصلي،
        // فيشمل التشكيل الواقع بين الحروف المتطابقة.
        for (var i = originalStart; i <= originalEnd; i++) {
          marked[i] = true;
        }
        start = normalized.text.indexOf(needle, start + 1);
      }
    }

    // نجمع الحروف المتجاورة ذات نفس الحالة في مقاطع.
    final spans = <TextSpan>[];
    var segmentStart = 0;
    for (var i = 1; i <= source.length; i++) {
      if (i == source.length || marked[i] != marked[segmentStart]) {
        spans.add(
          TextSpan(
            text: source.substring(segmentStart, i),
            style: marked[segmentStart] ? highlightStyle : null,
          ),
        );
        segmentStart = i;
      }
    }

    return TextSpan(style: style, children: spans);
  }
}
