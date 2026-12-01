import '../models/audit_log_model.dart';
import '../models/user_session.dart';
import 'api_client.dart';

/// أوامر قراءة سجل العمليات من الـ API.
class AuditLogApiService {
  AuditLogApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// [fromDay] و[toDay] أيام بتوقيت الجهاز (الوقت ينهمل)، والاثنين شاملين.
  /// نحولهم هنا للحظات UTC لأن السيرفر يخزن بتوقيت UTC وما يعرف توقيتنا.
  Future<PaginatedAuditLogs> fetchAuditLogs({
    required UserSession session,
    String search = '',
    String action = '',
    String userId = '',
    String recordId = '',
    String tableName = '',
    DateTime? fromDay,
    DateTime? toDay,
    int page = 1,
    int pageSize = 30,
  }) async {
    final queryParameters = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (action.trim().isNotEmpty) 'action': action.trim(),
      if (userId.isNotEmpty) 'userId': userId,
      if (recordId.isNotEmpty) 'recordId': recordId,
      if (tableName.isNotEmpty) 'tableName': tableName,
      if (fromDay != null) 'from': _startOfDayUtc(fromDay),
      // to غير شامل بالسيرفر، فنرسل بداية اليوم اللي بعده.
      if (toDay != null)
        'to': _startOfDayUtc(DateTime(toDay.year, toDay.month, toDay.day + 1)),
    };

    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: '/audit-logs',
      token: session.token,
      queryParameters: queryParameters,
    );

    return PaginatedAuditLogs.fromJson(response);
  }

  /// منتصف ليل اليوم بتوقيت الجهاز، محوّل إلى UTC.
  static String _startOfDayUtc(DateTime day) {
    return DateTime(day.year, day.month, day.day).toUtc().toIso8601String();
  }
}
