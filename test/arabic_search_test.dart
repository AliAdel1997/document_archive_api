import 'package:document_archive_api/src/utils/arabic_search.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// يرجع الأجزاء المُبرزة فقط من TextSpan لتسهيل المقارنة.
List<String> highlighted(String source, List<String> terms) {
  const marker = TextStyle(fontWeight: FontWeight.bold);
  final span = ArabicSearch.highlight(
    source,
    terms,
    style: const TextStyle(),
    highlightStyle: marker,
  );
  return (span.children ?? const [])
      .whereType<TextSpan>()
      .where((child) => child.style == marker)
      .map((child) => child.text!)
      .toList();
}

void main() {
  group('normalize (يجب أن يطابق normalize_ar في قاعدة البيانات)', () {
    test('يوحد الهمزات ويحذف التشكيل', () {
      expect(ArabicSearch.normalize('أَحْمَد'), ArabicSearch.normalize('احمد'));
    });

    test('التاء المربوطة والألف المقصورة', () {
      expect(ArabicSearch.normalize('فاتورة'), 'فاتوره');
      expect(ArabicSearch.normalize('مصطفى'), 'مصطفي');
    });

    test('التطويل والأرقام الهندية والأحرف اللاتينية', () {
      expect(ArabicSearch.normalize('رواتـــب'), 'رواتب');
      expect(ArabicSearch.normalize('٤٥٢٠٢'), '45202');
      expect(ArabicSearch.normalize('ABC'), 'abc');
    });
  });

  group('splitTerms', () {
    test('يقسم على المسافات المتعددة ويتجاهل الفراغات', () {
      expect(ArabicSearch.splitTerms('  رواتب   تشرين '), ['رواتب', 'تشرين']);
    });

    test('حد أقصى 8 كلمات مثل الخادم', () {
      expect(ArabicSearch.splitTerms(List.filled(12, 'x').join(' ')).length, 8);
    });
  });

  group('highlight', () {
    test('يُبرز الكلمة الأصلية مع تشكيلها عند البحث بدون تشكيل', () {
      // البحث "احمد" يجب أن يُبرز "أَحْمَد" كاملة بتشكيلها.
      expect(highlighted('فاتورة أَحْمَد', ['احمد']), ['أَحْمَد']);
    });

    test('يُبرز عدة كلمات في مواضع مختلفة', () {
      expect(highlighted('رواتب الموظفين لشهر تشرين', ['تشرين', 'رواتب']), [
        'رواتب',
        'تشرين',
      ]);
    });

    test('يُبرز كل التكرارات', () {
      expect(highlighted('صرف ثم صرف', ['صرف']), ['صرف', 'صرف']);
    });

    test('التاء المربوطة: البحث بالهاء يُبرز النص الأصلي بالتاء', () {
      expect(highlighted('فاتورة كهرباء', ['فاتوره']), ['فاتورة']);
    });

    test('الأرقام الهندية في البحث تُبرز الأرقام العربية في النص', () {
      expect(highlighted('رقم 45202', ['٤٥٢']), ['452']);
    });

    test('بدون تطابق يرجع النص كاملاً بدون إبراز', () {
      expect(highlighted('رواتب', ['كهرباء']), isEmpty);
    });

    test('نص فارغ أو كلمات فارغة لا تسبب خطأ', () {
      expect(highlighted('', ['x']), isEmpty);
      expect(highlighted('نص', []), isEmpty);
    });
  });
}
