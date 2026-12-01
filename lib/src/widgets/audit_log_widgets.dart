import 'package:flutter/material.dart';

import '../models/audit_log_model.dart';
import '../models/user_session.dart';
import '../services/api_client.dart';
import '../services/audit_log_api_service.dart';
import '../utils/arabic_months.dart';

/// تسميات وأيقونات وألوان سجل العمليات، مشتركة بين شاشة السجل
/// ونافذة "سجل التعديلات" بتفاصيل اليومية حتى تبقى متطابقة.
class AuditLabels {
  AuditLabels._();

  static const actions = [
    'LOGIN',
    'LOGIN_FAILED',
    'ACCOUNT_LOCKED',
    'CREATE',
    'UPDATE',
    'DELETE',
    'MOVE_TO_TRASH',
    'RESTORE_FROM_TRASH',
    'PERMANENT_DELETE',
    'UPLOAD_ATTACHMENT',
    'DELETE_ATTACHMENT',
    'CREATE_USER',
    'UPDATE_USER',
    'DELETE_USER',
    'CHANGE_PASSWORD',
  ];

  static const tables = [
    'journals',
    'attachments',
    'users',
    'classifications',
    'banks',
  ];

  /// أسماء الحقول بالعربي. الحقل غير المعروف ينعرض باسمه الأصلي.
  static const _fieldLabels = {
    'fiscal_year': 'السنة المالية',
    'month': 'الشهر',
    'journal_number': 'رقم اليومية',
    'document_type': 'نوع المستند',
    'document_title': 'عنوان المستند',
    'document_number': 'رقم المستند',
    'document_date': 'تاريخ المستند',
    'amount': 'المبلغ',
    'details': 'التفاصيل',
    'classification_id': 'التبويب',
    'bank_id': 'المصرف',
    'cheque_number': 'رقم الصك',
    'cheque_date': 'تاريخ الصك',
  };

  static String actionLabel(String action) {
    switch (action) {
      case 'LOGIN':
        return 'تسجيل دخول';
      case 'LOGIN_FAILED':
        return 'دخول فاشل';
      case 'ACCOUNT_LOCKED':
        return 'قفل حساب';
      case 'CREATE':
        return 'إضافة';
      case 'UPDATE':
        return 'تعديل';
      case 'DELETE':
        return 'حذف';
      case 'MOVE_TO_TRASH':
        return 'نقل إلى السلة';
      case 'RESTORE_FROM_TRASH':
        return 'استعادة مستند';
      case 'PERMANENT_DELETE':
        return 'حذف نهائي';
      case 'UPLOAD_ATTACHMENT':
        return 'رفع مرفق';
      case 'DELETE_ATTACHMENT':
        return 'حذف مرفق';
      case 'CREATE_USER':
        return 'إضافة مستخدم';
      case 'UPDATE_USER':
        return 'تعديل مستخدم';
      case 'DELETE_USER':
        return 'حذف مستخدم';
      case 'CHANGE_PASSWORD':
        return 'تغيير كلمة مرور';
      default:
        return action.isEmpty ? 'عملية' : action;
    }
  }

  static String tableLabel(String tableName) {
    switch (tableName) {
      case 'users':
        return 'المستخدمون';
      case 'journals':
        return 'المستندات';
      case 'attachments':
        return 'المرفقات';
      case 'classifications':
        return 'التبويبات';
      case 'banks':
        return 'المصارف';
      default:
        return tableName.isEmpty ? '-' : tableName;
    }
  }

  static String fieldLabel(String field) => _fieldLabels[field] ?? field;

  static IconData actionIcon(String action) {
    switch (action) {
      case 'LOGIN':
        return Icons.login_outlined;
      case 'LOGIN_FAILED':
        return Icons.no_accounts_outlined;
      case 'ACCOUNT_LOCKED':
        return Icons.lock_outline;
      case 'CREATE':
      case 'CREATE_USER':
        return Icons.add_circle_outline;
      case 'UPDATE':
      case 'UPDATE_USER':
      case 'CHANGE_PASSWORD':
        return Icons.edit_outlined;
      case 'DELETE':
      case 'DELETE_USER':
      case 'DELETE_ATTACHMENT':
      case 'PERMANENT_DELETE':
        return Icons.delete_outline;
      case 'MOVE_TO_TRASH':
        return Icons.delete_sweep_outlined;
      case 'RESTORE_FROM_TRASH':
        return Icons.restore;
      case 'UPLOAD_ATTACHMENT':
        return Icons.upload_file_outlined;
      default:
        return Icons.history_outlined;
    }
  }

  static Color actionColor(String action) {
    switch (action) {
      case 'DELETE':
      case 'DELETE_USER':
      case 'DELETE_ATTACHMENT':
      case 'PERMANENT_DELETE':
      case 'ACCOUNT_LOCKED':
        return const Color(0xFFB42318);
      case 'LOGIN_FAILED':
      case 'MOVE_TO_TRASH':
        return const Color(0xFFB45309);
      case 'RESTORE_FROM_TRASH':
        return const Color(0xFF0F766E);
      case 'LOGIN':
        return const Color(0xFF2563EB);
      case 'UPLOAD_ATTACHMENT':
        return const Color(0xFF7C3AED);
      default:
        return const Color(0xFF0F766E);
    }
  }

  /// يحول وقت ISO (UTC من السيرفر) إلى "يوم/شهر/سنة ساعة:دقيقة" بتوقيت الجهاز.
  static String formatDateTime(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) {
      return value;
    }

    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }

  /// يعرض قيمة حقل بشكل مقروء.
  static String formatValue(String field, dynamic value) {
    if (value == null || (value is String && value.trim().isEmpty)) {
      return '—';
    }
    if (field == 'amount' && value is num) {
      return _groupThousands(value);
    }
    if (field.endsWith('_id')) {
      // السجل يحفظ المعرّف بس. نعرض بدايته حتى يبين إنه تغيّر.
      final text = value.toString();
      return text.length > 8 ? 'معرّف ${text.substring(0, 8)}…' : text;
    }
    if (field == 'month' && value is int) {
      return ArabicMonths.name(value);
    }
    if (value is bool) {
      return value ? 'نعم' : 'لا';
    }
    return value.toString();
  }

  static String _groupThousands(num value) {
    final isNegative = value < 0;
    final parts = value.abs().toString().split('.');
    final digits = parts.first;
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    final fraction = parts.length > 1 ? '.${parts[1]}' : '';
    return '${isNegative ? '-' : ''}$buffer$fraction';
  }
}

/// جدول التغييرات: "الحقل | قبل | بعد" للتعديل، أو "الحقل | القيمة" للإنشاء.
class AuditChangesTable extends StatelessWidget {
  const AuditChangesTable({super.key, required this.log});

  final AuditLogModel log;

  @override
  Widget build(BuildContext context) {
    final showBefore = log.oldValues.isNotEmpty;
    const headerStyle = TextStyle(
      fontWeight: FontWeight.w800,
      color: Color(0xFF64746F),
    );

    TableRow header() => TableRow(
      decoration: const BoxDecoration(color: Color(0xFFF1F5F3)),
      children: [
        const _Cell(child: Text('الحقل', style: headerStyle)),
        if (showBefore) const _Cell(child: Text('قبل', style: headerStyle)),
        _Cell(child: Text(showBefore ? 'بعد' : 'القيمة', style: headerStyle)),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        border: TableBorder.all(color: const Color(0xFFE1E7E4)),
        columnWidths: showBefore
            ? const {
                0: FlexColumnWidth(1),
                1: FlexColumnWidth(1.4),
                2: FlexColumnWidth(1.4),
              }
            : const {0: FlexColumnWidth(1), 1: FlexColumnWidth(2)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          header(),
          for (final field in log.changedFields)
            TableRow(
              children: [
                _Cell(
                  child: Text(
                    AuditLabels.fieldLabel(field),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (showBefore)
                  _Cell(
                    color: const Color(0xFFFEF3F2),
                    child: SelectableText(
                      AuditLabels.formatValue(field, log.oldValues[field]),
                      style: const TextStyle(color: Color(0xFFB42318)),
                    ),
                  ),
                _Cell(
                  color: showBefore ? const Color(0xFFECFDF3) : null,
                  child: SelectableText(
                    AuditLabels.formatValue(field, log.newValues[field]),
                    style: TextStyle(
                      color: showBefore ? const Color(0xFF067647) : null,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: child,
    );
  }
}

/// نافذة تفاصيل عملية واحدة: من سواها، ومتى، ومن أي جهاز، وشنو تغيّر.
Future<void> showAuditLogDetailsDialog(
  BuildContext context,
  AuditLogModel log,
) {
  return showDialog<void>(
    context: context,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Row(
          children: [
            Icon(
              AuditLabels.actionIcon(log.action),
              color: AuditLabels.actionColor(log.action),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(AuditLabels.actionLabel(log.action))),
          ],
        ),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (log.description.isNotEmpty) ...[
                  SelectableText(
                    log.description,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                ],
                _DetailLine(label: 'المستخدم', value: log.displayUser),
                _DetailLine(
                  label: 'الوقت',
                  value: AuditLabels.formatDateTime(log.createdAt),
                ),
                _DetailLine(
                  label: 'الجدول',
                  value: AuditLabels.tableLabel(log.tableName),
                ),
                _DetailLine(
                  label: 'عنوان الجهاز',
                  value: log.ipAddress.isEmpty ? 'غير مسجل' : log.ipAddress,
                ),
                const SizedBox(height: 14),
                if (log.hasChanges)
                  AuditChangesTable(log: log)
                else
                  const Text(
                    'لا توجد تفاصيل حقول لهذه العملية.',
                    style: TextStyle(color: Color(0xFF64746F)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(
                color: Color(0xFF64746F),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// نافذة "سجل التعديلات" لعنصر واحد (مثلاً يومية): كل العمليات عليه
/// من الأحدث للأقدم، وكل عملية بيها تفاصيل تنفتح لجدول التغييرات.
Future<void> showRecordHistoryDialog(
  BuildContext context, {
  required UserSession session,
  required String recordId,
  required String title,
  AuditLogApiService? auditLogApiService,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: _RecordHistoryDialog(
        session: session,
        recordId: recordId,
        title: title,
        service: auditLogApiService ?? AuditLogApiService(),
      ),
    ),
  );
}

class _RecordHistoryDialog extends StatefulWidget {
  const _RecordHistoryDialog({
    required this.session,
    required this.recordId,
    required this.title,
    required this.service,
  });

  final UserSession session;
  final String recordId;
  final String title;
  final AuditLogApiService service;

  @override
  State<_RecordHistoryDialog> createState() => _RecordHistoryDialogState();
}

class _RecordHistoryDialogState extends State<_RecordHistoryDialog> {
  /// حد أعلى معقول لعنصر واحد. السيرفر ما يقبل أكثر من 100 بالصفحة.
  static const _pageSize = 100;

  late Future<PaginatedAuditLogs> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.service.fetchAuditLogs(
      session: widget.session,
      recordId: widget.recordId,
      pageSize: _pageSize,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 680,
        height: 520,
        child: FutureBuilder<PaginatedAuditLogs>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              return Center(
                child: Text(
                  error is ApiClientException
                      ? error.message
                      : 'تعذر تحميل سجل التعديلات',
                ),
              );
            }

            final result = snapshot.data!;
            if (result.items.isEmpty) {
              return const Center(child: Text('لا توجد عمليات مسجلة'));
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result.total > result.items.length)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'يعرض آخر ${result.items.length} عملية من ${result.total}',
                      style: const TextStyle(color: Color(0xFF64746F)),
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
                    itemCount: result.items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) =>
                        _buildEntry(result.items[index]),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }

  Widget _buildEntry(AuditLogModel log) {
    final color = AuditLabels.actionColor(log.action);
    final leading = Icon(AuditLabels.actionIcon(log.action), color: color);
    final title = Text(
      log.description.isEmpty
          ? AuditLabels.actionLabel(log.action)
          : log.description,
      style: const TextStyle(fontWeight: FontWeight.w800),
    );
    final subtitle = Text(
      '${log.displayUser} · ${AuditLabels.formatDateTime(log.createdAt)}',
    );

    if (!log.hasChanges) {
      return ListTile(leading: leading, title: title, subtitle: subtitle);
    }

    return ExpansionTile(
      leading: leading,
      title: title,
      subtitle: subtitle,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [AuditChangesTable(log: log)],
    );
  }
}
