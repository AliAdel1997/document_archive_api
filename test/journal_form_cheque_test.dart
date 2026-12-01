import 'package:document_archive_api/src/screens/journal_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpForm(WidgetTester tester) async {
  // شاشة كبيرة حتى تظهر كل الحقول دون تمرير.
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: JournalFormScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> selectType(WidgetTester tester, String type) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(type).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('قسم الصك يظهر لمستند الصرف ويختفي لمستند القيد', (tester) async {
    await pumpForm(tester);

    // النوع الافتراضي "مستند صرف".
    expect(find.text('بيانات الصك'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'رقم الصك'), findsOneWidget);

    await selectType(tester, 'مستند قيد');
    expect(find.text('بيانات الصك'), findsNothing);

    await selectType(tester, 'مستند صرف');
    expect(find.text('بيانات الصك'), findsOneWidget);
  });

  testWidgets('رقم الصك بدون تاريخ يُظهر رسالة خطأ عند الحفظ', (tester) async {
    await pumpForm(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الصك'),
      'CHQ-1',
    );
    await tester.tap(find.text('إنشاء'));
    await tester.pumpAndSettle();

    expect(find.text('تاريخ الصك مطلوب مع رقم الصك'), findsOneWidget);
  });

  testWidgets('القيمة المكتوبة تبقى بعد إخفاء القسم وإظهاره', (tester) async {
    await pumpForm(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الصك'),
      'CHQ-9',
    );
    await selectType(tester, 'مستند قيد');
    await selectType(tester, 'مستند صرف');

    expect(find.text('CHQ-9'), findsOneWidget);
  });
}
