import 'package:document_archive_api/src/models/journal_model.dart';
import 'package:document_archive_api/src/models/lookup_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final withLookups = JournalModel.fromJson({
    'id': 'j1',
    'fiscalYear': 2026,
    'month': 11,
    'documentTitle': 'رواتب',
    'journalNumber': 1,
    'documentType': 'مستند صرف',
    'documentNumber': '10',
    'documentDate': '2026-11-19',
    'amount': 100,
    'classificationId': 'c1',
    'classificationCode': '2-1-1',
    'classificationName': 'رواتب الموظفين',
    'bankId': 'b1',
    'bankName': 'مصرف الرافدين',
  });

  group('copyWith مع القيمة الحارسة', () {
    test('عدم تمرير المعرّف يُبقي القيمة', () {
      final copy = withLookups.copyWith(amount: 5);
      expect(copy.classificationId, 'c1');
      expect(copy.bankId, 'b1');
    });

    test('تمرير null يمسح القيمة (اختيار "بدون")', () {
      // هذا ما كان سيفشل بنمط "?? this.x" التقليدي.
      final copy = withLookups.copyWith(classificationId: null, bankId: null);
      expect(copy.classificationId, isNull);
      expect(copy.bankId, isNull);
    });

    test('تمرير قيمة جديدة يغيرها', () {
      expect(withLookups.copyWith(bankId: 'b2').bankId, 'b2');
    });
  });

  test('toRequestBody يرسل المعرّفين، و null عند المسح', () {
    expect(withLookups.toRequestBody()['classificationId'], 'c1');
    final cleared = withLookups.copyWith(classificationId: null);
    expect(cleared.toRequestBody().containsKey('classificationId'), isTrue);
    expect(cleared.toRequestBody()['classificationId'], isNull);
  });

  test('التسميات المعروضة', () {
    expect(withLookups.classificationLabel, '2-1-1 - رواتب الموظفين');
    expect(withLookups.bankLabel, 'مصرف الرافدين');
    expect(JournalModel.empty().classificationLabel, isEmpty);
  });

  test('LookupItem.label بدون رمز يعرض الاسم فقط', () {
    const bank = LookupItem(id: '1', code: '', name: 'مصرف', isActive: true);
    const cls = LookupItem(id: '2', code: '2-1', name: 'رواتب', isActive: true);
    expect(bank.label, 'مصرف');
    expect(cls.label, '2-1 - رواتب');
  });

  group('بيانات الصك', () {
    final payment = withLookups.copyWith(
      chequeNumber: 'CHQ-1',
      chequeDate: '2026-11-20',
    );

    test('مستند الصرف يرسل بيانات الصك', () {
      final body = payment.toRequestBody();
      expect(body['chequeNumber'], 'CHQ-1');
      expect(body['chequeDate'], '2026-11-20');
      expect(payment.hasCheque, isTrue);
    });

    test('تحويل المستند إلى قيد يرسل الصك فارغاً', () {
      final entry = payment.copyWith(documentType: 'مستند قيد');
      expect(entry.isPayment, isFalse);
      expect(entry.toRequestBody()['chequeNumber'], '');
      expect(entry.toRequestBody()['chequeDate'], '');
    });

    test('قراءة الصك من JSON', () {
      final fromJson = JournalModel.fromJson({
        'documentType': 'مستند صرف',
        'chequeNumber': '77',
        'chequeDate': '2026-01-02',
      });
      expect(fromJson.chequeNumber, '77');
      expect(fromJson.chequeDate, '2026-01-02');
    });
  });
}
