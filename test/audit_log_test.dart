import 'package:document_archive_api/src/models/app_user.dart';
import 'package:document_archive_api/src/models/audit_log_model.dart';
import 'package:document_archive_api/src/models/user_session.dart';
import 'package:document_archive_api/src/services/api_client.dart';
import 'package:document_archive_api/src/services/audit_log_api_service.dart';
import 'package:document_archive_api/src/widgets/audit_log_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// يلتقط بارامترات الطلب بدل ما يرسله للسيرفر.
class _RecordingApiClient extends ApiClient {
  Map<String, String>? lastQuery;

  @override
  Future<Map<String, dynamic>> get({
    required String baseUrl,
    required String path,
    String? token,
    Map<String, String>? queryParameters,
  }) async {
    lastQuery = queryParameters;
    return {'items': <dynamic>[], 'pagination': <String, dynamic>{}};
  }
}

UserSession _session() => UserSession(
  baseUrl: 'http://localhost',
  token: 't',
  user: AppUser.fromJson({'id': 'u', 'username': 'admin', 'role': 'admin'}),
);

void main() {
  group('AuditLogModel', () {
    test('يقرأ القيم القديمة والجديدة والـ IP', () {
      final log = AuditLogModel.fromJson({
        'action': 'UPDATE',
        'oldValues': {'amount': 500000, 'details': 'أ'},
        'newValues': {'amount': 750000, 'details': 'ب'},
        'ipAddress': '10.0.0.5',
      });

      expect(log.hasChanges, isTrue);
      expect(log.changedFields, ['amount', 'details']);
      expect(log.ipAddress, '10.0.0.5');
    });

    test('السجلات القديمة (بدون الحقول الجديدة) ما تكسر', () {
      final log = AuditLogModel.fromJson({
        'action': 'LOGIN',
        'oldValues': null,
        'newValues': null,
      });

      expect(log.hasChanges, isFalse);
      expect(log.ipAddress, '');
      expect(log.displayUser, 'غير معروف');
    });
  });

  group('AuditLogApiService', () {
    test(
      'يحول أيام الفترة إلى لحظات UTC، ونهاية الفترة شاملة لليوم الأخير',
      () async {
        final client = _RecordingApiClient();
        await AuditLogApiService(apiClient: client).fetchAuditLogs(
          session: _session(),
          fromDay: DateTime(2026, 11, 1),
          toDay: DateTime(2026, 11, 30),
        );

        final query = client.lastQuery!;
        expect(query['from'], DateTime(2026, 11, 1).toUtc().toIso8601String());
        // to = بداية 1 كانون الأول، حتى يدخل يوم 30 كامل.
        expect(query['to'], DateTime(2026, 12, 1).toUtc().toIso8601String());
        expect(query['from'], endsWith('Z'));
      },
    );

    test('الفلاتر الفارغة ما تنرسل', () async {
      final client = _RecordingApiClient();
      await AuditLogApiService(
        apiClient: client,
      ).fetchAuditLogs(session: _session(), recordId: 'abc');

      expect(
        client.lastQuery!.keys,
        containsAll(['page', 'pageSize', 'recordId']),
      );
      expect(client.lastQuery!.containsKey('userId'), isFalse);
      expect(client.lastQuery!.containsKey('from'), isFalse);
    });
  });

  group('AuditLabels.formatValue', () {
    test('المبلغ بفواصل الآلاف', () {
      expect(AuditLabels.formatValue('amount', 1250000), '1,250,000');
      expect(AuditLabels.formatValue('amount', 999), '999');
      expect(AuditLabels.formatValue('amount', 1234.5), '1,234.5');
    });

    test('الفارغ يصير شرطة', () {
      expect(AuditLabels.formatValue('details', null), '—');
      expect(AuditLabels.formatValue('details', '  '), '—');
    });

    test('الشهر يطلع باسمه', () {
      expect(AuditLabels.formatValue('month', 11), 'تشرين الثاني');
      expect(AuditLabels.formatValue('month', 1), 'كانون الثاني');
    });

    test('المعرّفات تنقص', () {
      expect(
        AuditLabels.formatValue(
          'bank_id',
          '3bc7cfde-c94f-43bc-8db7-80ca1c960434',
        ),
        'معرّف 3bc7cfde…',
      );
    });
  });

  testWidgets('جدول التغييرات يعرض قبل وبعد بأسماء عربية', (tester) async {
    final log = AuditLogModel.fromJson({
      'action': 'UPDATE',
      'oldValues': {'amount': 500000},
      'newValues': {'amount': 750000},
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: AuditChangesTable(log: log)),
        ),
      ),
    );

    expect(find.text('المبلغ'), findsOneWidget);
    expect(find.text('قبل'), findsOneWidget);
    expect(find.text('بعد'), findsOneWidget);
    expect(find.text('500,000'), findsOneWidget);
    expect(find.text('750,000'), findsOneWidget);
  });

  testWidgets('جدول الإنشاء يعرض عمود قيمة واحد بدون "قبل"', (tester) async {
    final log = AuditLogModel.fromJson({
      'action': 'CREATE',
      'newValues': {'document_number': 'A-1'},
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AuditChangesTable(log: log)),
      ),
    );

    expect(find.text('القيمة'), findsOneWidget);
    expect(find.text('قبل'), findsNothing);
    expect(find.text('رقم المستند'), findsOneWidget);
  });
}
