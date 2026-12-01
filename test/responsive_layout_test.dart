import 'dart:convert';

import 'package:document_archive_api/src/models/app_user.dart';
import 'package:document_archive_api/src/models/journal_model.dart';
import 'package:document_archive_api/src/models/lookup_item.dart';
import 'package:document_archive_api/src/models/system_user.dart';
import 'package:document_archive_api/src/models/user_session.dart';
import 'package:document_archive_api/src/screens/audit_logs_screen.dart';
import 'package:document_archive_api/src/screens/change_password_screen.dart';
import 'package:document_archive_api/src/screens/connection_settings_screen.dart';
import 'package:document_archive_api/src/screens/journal_details_screen.dart';
import 'package:document_archive_api/src/screens/journal_form_screen.dart';
import 'package:document_archive_api/src/screens/journals_screen.dart';
import 'package:document_archive_api/src/screens/login_screen.dart';
import 'package:document_archive_api/src/screens/lookups_screen.dart';
import 'package:document_archive_api/src/screens/scan_batch_screen.dart';
import 'package:document_archive_api/src/screens/trash_screen.dart';
import 'package:document_archive_api/src/screens/user_form_screen.dart';
import 'package:document_archive_api/src/screens/users_screen.dart';
import 'package:document_archive_api/src/services/audit_log_api_service.dart';
import 'package:document_archive_api/src/services/auth_api_service.dart';
import 'package:document_archive_api/src/services/connection_settings_service.dart';
import 'package:document_archive_api/src/services/document_scan_service.dart';
import 'package:document_archive_api/src/services/journal_api_service.dart';
import 'package:document_archive_api/src/services/lookup_api_service.dart';
import 'package:document_archive_api/src/services/user_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// يعرض كل شاشة على قياسات هاتف وتابلت ويتأكد ما يصير تجاوز (overflow)
/// أو أي خطأ رسم. البيانات تجي من خادم وهمي بنصوص طويلة عمداً.

const _sizes = <String, Size>{
  'هاتف صغير 320': Size(320, 640),
  'هاتف 360': Size(360, 780),
  'هاتف 412': Size(412, 915),
  'هاتف أفقي': Size(780, 360),
  'تابلت عمودي': Size(800, 1280),
  'تابلت أفقي': Size(1280, 800),
};

const _journalId = '11111111-1111-1111-1111-111111111111';

Map<String, dynamic> _journalJson(int i) => {
  'id': i == 0 ? _journalId : '0000000$i-1111-1111-1111-111111111111',
  'fiscalYear': 2026,
  'month': 11,
  'documentTitle': 'صرف مستحقات المقاول عن أعمال صيانة البناية الرئيسية رقم $i',
  'journalNumber': 546564 + i,
  'documentType': 'مستند صرف',
  'documentNumber': 'SRF-2026-000$i',
  'documentDate': '2026-11-15',
  'amount': 1250000000.75,
  'details':
      'تفاصيل طويلة جداً عن اليومية حتى نتأكد إن النص يلتف بشكل صحيح على الشاشات الصغيرة ولا يطلع برا الإطار',
  'createdAt': '2026-11-30T10:39:23Z',
  'createdBy': 'مدير النظام الرئيسي',
  'attachmentsCount': 3,
  'classificationId': '22222222-2222-2222-2222-222222222222',
  'classificationCode': 'C-1001',
  'classificationName': 'رواتب ومخصصات الموظفين الدائميين',
  'bankId': '33333333-3333-3333-3333-333333333333',
  'bankCode': 'B-01',
  'bankName': 'مصرف الرافدين - الفرع الرئيسي',
  'chequeNumber': '9988776655',
  'chequeDate': '2026-11-16',
  'deletedAt': '2026-11-29T08:00:00Z',
  'deletedBy': 'مدير النظام الرئيسي',
  'attachments': [
    for (var a = 0; a < 3; a++)
      {
        'id': '4444444$a-4444-4444-4444-444444444444',
        'journalId': _journalId,
        'fileName':
            'كشف حساب مصرف الرافدين لشهر تشرين الثاني نسخة نهائية $a.pdf',
        'fileType': 'application/pdf',
        'fileSize': 2345678,
        'uploadedAt': '2026-11-30T10:38:51Z',
        'uploadedBy': 'مدير النظام الرئيسي',
      },
  ],
};

Map<String, dynamic> _auditJson(int i) => {
  'id': 'aaaaaaa$i-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  'userId': 'u',
  'username': 'admin',
  'fullName': 'مدير النظام الرئيسي',
  'action': i.isEven ? 'UPDATE' : 'LOGIN_FAILED',
  'tableName': 'journals',
  'recordId': _journalId,
  'description':
      'تحديث اليومية رقم 546564 (3 حقل) مع وصف طويل يلتف على أكثر من سطر',
  'createdAt': '2026-11-30T10:39:23Z',
  'ipAddress': '192.168.100.200',
  'oldValues': {
    'document_title': 'مستند تجريبي قديم بعنوان طويل جداً',
    'amount': 500000,
    'month': 10,
  },
  'newValues': {
    'document_title': 'مستند تجريبي جديد بعنوان طويل جداً',
    'amount': 750000000,
    'month': 11,
  },
};

Map<String, dynamic> _userJson(int i) => {
  'id': '5555555$i-5555-5555-5555-555555555555',
  'fullName': 'موظف الحسابات صاحب الاسم الطويل رقم $i',
  'username': 'accountant_user_$i',
  'role': i == 0 ? 'admin' : 'accountant',
  'isActive': i != 2,
  'createdAt': '2026-11-01T08:00:00Z',
};

Map<String, dynamic> _lookupJson(int i) => {
  'id': '6666666$i-6666-6666-6666-666666666666',
  'code': 'CODE-$i',
  'name': 'تبويب بإسم طويل للتجربة على الشاشات الصغيرة رقم $i',
  'isActive': true,
  'usageCount': 12,
};

http.Response _ok(Map<String, dynamic> body) => http.Response(
  jsonEncode({'success': true, ...body}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

final _pagination = {'page': 1, 'pageSize': 20, 'total': 5, 'totalPages': 1};

http.Client _fakeServer() => MockClient((request) async {
  final path = request.url.path;
  if (path == '/journals' || path == '/journals/trash') {
    return _ok({
      'items': [for (var i = 0; i < 5; i++) _journalJson(i)],
      'pagination': _pagination,
      'summary': {'totalAmount': 6250000003.75},
    });
  }
  if (path == '/journals/next-number') {
    return _ok({'nextDocumentNumber': 'SRF-2026-0006'});
  }
  if (path.startsWith('/journals/')) {
    return _ok({'journal': _journalJson(0)});
  }
  if (path == '/audit-logs') {
    return _ok({
      'items': [for (var i = 0; i < 4; i++) _auditJson(i)],
      'pagination': _pagination,
    });
  }
  if (path == '/users') {
    return _ok({
      'users': [for (var i = 0; i < 4; i++) _userJson(i)],
    });
  }
  if (path == '/classifications' || path == '/banks') {
    return _ok({
      'items': [for (var i = 0; i < 4; i++) _lookupJson(i)],
    });
  }
  return _ok({});
});

UserSession _session() => UserSession(
  baseUrl: 'http://192.168.1.10:8081',
  token: 't',
  user: AppUser.fromJson({
    'id': 'u',
    'username': 'admin',
    'fullName': 'مدير النظام الرئيسي',
    'role': 'admin',
  }),
);

final _screens = <String, Widget Function()>{
  'الدخول': () => LoginScreen(
    authApiService: AuthApiService(),
    connectionSettingsService: ConnectionSettingsService(),
    initialBaseUrl: 'http://192.168.1.10:8081',
    onBaseUrlChanged: (_) async {},
    onLoginSuccess: (_) async {},
  ),
  'اليوميات': () => JournalsScreen(
    session: _session(),
    journalApiService: JournalApiService(),
    connectionSettingsService: ConnectionSettingsService(),
    onBaseUrlChanged: (_) async {},
    onLogout: () async {},
  ),
  'تفاصيل اليومية': () => JournalDetailsScreen(
    session: _session(),
    journalId: _journalId,
    journalApiService: JournalApiService(),
  ),
  'إضافة يومية': () => JournalFormScreen(
    suggestDocumentNumber: (_, _) async => 'SRF-2026-0006',
    classificationService: LookupApiService(
      session: _session(),
      kind: LookupKind.classifications,
    ),
    bankService: LookupApiService(session: _session(), kind: LookupKind.banks),
    canManageLookups: true,
  ),
  'تعديل يومية': () => JournalFormScreen(
    initialJournal: JournalModel.fromJson(_journalJson(0)),
    classificationService: LookupApiService(
      session: _session(),
      kind: LookupKind.classifications,
    ),
    bankService: LookupApiService(session: _session(), kind: LookupKind.banks),
    canManageLookups: true,
  ),
  'سلة المحذوفات': () =>
      TrashScreen(session: _session(), journalApiService: JournalApiService()),
  'سجل الحركات': () => AuditLogsScreen(
    session: _session(),
    auditLogApiService: AuditLogApiService(),
    userApiService: UserApiService(),
  ),
  'المستخدمين': () =>
      UsersScreen(session: _session(), userApiService: UserApiService()),
  'إضافة مستخدم': () => const UserFormScreen(),
  'تعديل مستخدم': () =>
      UserFormScreen(initialUser: SystemUser.fromJson(_userJson(1))),
  'تغيير كلمة المرور': () => ChangePasswordScreen(
    session: _session(),
    userApiService: UserApiService(),
  ),
  'إعدادات الاتصال': () => ConnectionSettingsScreen(
    initialBaseUrl: 'http://192.168.1.10:8081',
    authApiService: AuthApiService(),
    connectionSettingsService: ConnectionSettingsService(),
  ),
  'القوائم': () => LookupsScreen(session: _session()),
  'دفعة مسح': () => ScanBatchScreen(
    scanService: const DocumentScanService(),
    initialPages: List.generate(
      7,
      (i) => img.encodeJpg(img.Image(width: 40, height: i.isEven ? 60 : 30)),
    ),
  ),
};

typedef _Interaction = Future<void> Function(WidgetTester tester);

/// أجزاء ما تطلع إلا بعد ضغطة: نفتحها ونفحصها هي هم.
final _interactions = <String, (Widget Function(), _Interaction)>{
  'اليوميات + الفلاتر المتقدمة': (
    _screens['اليوميات']!,
    (tester) async {
      await _scrollAndTap(tester, find.textContaining('فلاتر متقدمة'));
      await _settle(tester);
      expect(find.text('المبلغ من'), findsOneWidget);
    },
  ),
  'اليوميات + قائمة الهاتف': (
    _screens['اليوميات']!,
    (tester) async {
      final menu = find.byTooltip('القائمة');
      // بالشاشات العريضة ما اكو قائمة، الأزرار ظاهرة بالشريط.
      if (menu.evaluate().isEmpty) return;
      await tester.tap(menu);
      await _settle(tester);
      expect(find.text('تسجيل الخروج'), findsOneWidget);
      expect(find.text('سلة المحذوفات'), findsOneWidget);
    },
  ),
  'سجل الحركات + التفاصيل': (
    _screens['سجل الحركات']!,
    (tester) async {
      await _scrollAndTap(tester, find.textContaining('تحديث اليومية'));
      await _settle(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('قبل'), findsOneWidget);
    },
  ),
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final cases = <String, (Widget Function(), _Interaction?)>{
    for (final screen in _screens.entries) screen.key: (screen.value, null),
    ..._interactions,
  };

  for (final entry in cases.entries) {
    group(entry.key, () {
      for (final size in _sizes.entries) {
        testWidgets(size.key, (tester) async {
          await http.runWithClient(() async {
            await _expectCleanLayout(
              tester,
              size.value,
              entry.value.$1,
              interact: entry.value.$2,
            );
          }, _fakeServer);
        });
      }
    });
  }
}

/// ينزل بالقائمة لحد ما يبين العنصر ثم يضغطه.
Future<void> _scrollAndTap(WidgetTester tester, Finder target) async {
  final list = find
      .byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      )
      .first;
  // القائمة ما تبني العناصر البعيدة، فننزل خطوة خطوة لحد ما يتبني.
  for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
    await tester.drag(list, const Offset(0, -150));
    await tester.pump();
  }
  await tester.ensureVisible(target.first);
  await tester.pump();
  await tester.tap(target.first);
}

Future<void> _settle(WidgetTester tester) async {
  // نخلي الطلبات الوهمية والحركات تكمل وتنرسم البيانات.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _expectCleanLayout(
  WidgetTester tester,
  Size size,
  Widget Function() build, {
  _Interaction? interact,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final first = details.exceptionAsString().split('\n').first;
    // مكان الويدجت المسبب بالكود، حتى نعرف وين نصلح.
    final where = RegExp(
      r'lib/src/[\w/]+\.dart:\d+',
    ).firstMatch(details.toString())?.group(0);
    final text = where == null ? first : '$first ($where)';
    if (!errors.contains(text)) errors.add(text);
  };

  try {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: build()),
      ),
    );
    await _settle(tester);
    if (interact != null) {
      await interact(tester);
      await _settle(tester);
    }
  } finally {
    FlutterError.onError = previous;
  }

  final exception = tester.takeException();
  if (exception != null) errors.add(exception.toString().split('\n').first);

  errors.addAll(_offscreenBoxes(tester, size.width));

  expect(errors, isEmpty, reason: errors.join('\n'));
}

/// يلقى العناصر اللي ترسم برا حافة الشاشة أفقياً. هذا يمسك حالات ما يطلع
/// بيها خطأ overflow، مثل SizedBox بعرض ثابت داخل Wrap أعرض من الشاشة.
List<String> _offscreenBoxes(WidgetTester tester, double screenWidth) {
  final offending = <Element>{};
  final reports = <String>[];

  for (final element in tester.allElements) {
    final box = element.renderObject;
    if (element is! RenderObjectElement || box is! RenderBox || !box.hasSize) {
      continue;
    }
    if (!box.attached || _insideHorizontalScrollOrHidden(box)) continue;
    // تسمية الحقل العائمة تنرسم بـ Transform وحجمها الداخلي أعرض من
    // الظاهر، فنتجاهل ما بداخل InputDecorator (الحقل نفسه ينفحص كعنصر).
    if (_hasAncestorOfType<InputDecorator>(element)) continue;

    final left = box.localToGlobal(Offset.zero).dx;
    final right = left + box.size.width;
    if (left > -1 && right < screenWidth + 1) continue;

    var ancestorReported = false;
    element.visitAncestorElements((ancestor) {
      if (offending.contains(ancestor)) {
        ancestorReported = true;
        return false;
      }
      return true;
    });
    offending.add(element);
    if (ancestorReported) continue;

    final where = RegExp(
      r'lib/src/[\w/]+\.dart:\d+',
    ).firstMatch(element.toDiagnosticsNode().toStringDeep())?.group(0);
    final label = _firstText(element);
    reports.add(
      'خارج الشاشة: ${element.widget.runtimeType} '
      'عرض ${box.size.width.round()} من ${left.round()} إلى ${right.round()}'
      '${label == null ? '' : ' «$label»'}${where == null ? '' : ' ($where)'}',
    );
  }
  return reports;
}

bool _insideHorizontalScrollOrHidden(RenderObject box) {
  RenderObject? node = box.parent;
  while (node != null) {
    if (node is RenderViewportBase &&
        axisDirectionToAxis(node.axisDirection) == Axis.horizontal) {
      return true;
    }
    if (node is RenderOffstage && node.offstage) return true;
    if (node is RenderOpacity && node.opacity == 0) return true;
    if (node is RenderAnimatedOpacity && node.opacity.value == 0) return true;
    node = node.parent;
  }
  return false;
}

bool _hasAncestorOfType<T extends Widget>(Element element) {
  var found = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is T) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

String? _firstText(Element element) {
  String? found;
  void visit(Element child) {
    if (found != null) return;
    final widget = child.widget;
    if (widget is Text && widget.data != null) {
      found = widget.data;
      return;
    }
    child.visitChildren(visit);
  }

  visit(element);
  return found;
}
