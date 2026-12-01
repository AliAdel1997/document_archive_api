import 'journal_model.dart';

/// هذا الموديل يحمل قائمة اليوميات مع معلومات الصفحات.
class PaginatedJournals {
  PaginatedJournals({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
    this.totalAmount = 0,
  });

  /// مجموع مبالغ كل النتائج المطابقة (وليس الصفحة الحالية فقط).
  final double totalAmount;

  final List<JournalModel> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  /// يبني النتيجة من JSON الراجع من الـ API.
  factory PaginatedJournals.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'];
    final pagination = json['pagination'];
    final summary = json['summary'];

    return PaginatedJournals(
      items: itemsJson is List
          ? itemsJson.map((item) => JournalModel.fromJson(item)).toList()
          : <JournalModel>[],
      page: int.tryParse(pagination?['page']?.toString() ?? '') ?? 1,
      pageSize: int.tryParse(pagination?['pageSize']?.toString() ?? '') ?? 20,
      total: int.tryParse(pagination?['total']?.toString() ?? '') ?? 0,
      totalPages:
          int.tryParse(pagination?['totalPages']?.toString() ?? '') ?? 0,
      totalAmount:
          double.tryParse(summary?['totalAmount']?.toString() ?? '') ?? 0,
    );
  }
}
