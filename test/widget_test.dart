import 'package:document_archive_api/src/app/archive_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('يعرض شاشة تسجيل الدخول عند بدء التطبيق', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const ArchiveApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('أرشفة مستندات الحسابات'), findsOneWidget);
    expect(find.text('دخول إلى النظام'), findsOneWidget);
  });
}
