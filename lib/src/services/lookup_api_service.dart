import '../models/lookup_item.dart';
import '../models/user_session.dart';
import 'api_client.dart';

/// خدمة عامة لقائمة مرجعية واحدة. نفس الكلاس يخدم التبويبات والمصارف،
/// والفرق فقط في [kind].
///
/// تحمل الـ session معها حتى تستطيع الشاشات (مثل نموذج المستند) استخدامها
/// دون أن تعرف شيئاً عن التوكن أو رابط الخادم.
class LookupApiService {
  LookupApiService({
    required this.kind,
    required this.session,
    ApiClient? apiClient,
  }) : _apiClient = apiClient ?? ApiClient();

  final LookupKind kind;
  final UserSession session;
  final ApiClient _apiClient;

  Future<List<LookupItem>> list({
    bool includeInactive = false,
    String search = '',
  }) async {
    final response = await _apiClient.get(
      baseUrl: session.baseUrl,
      path: kind.basePath,
      token: session.token,
      queryParameters: {
        if (includeInactive) 'includeInactive': 'true',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );

    final items = response['items'];
    return items is List
        ? items
              .map((item) => LookupItem.fromJson(item as Map<String, dynamic>))
              .toList()
        : <LookupItem>[];
  }

  Future<LookupItem> create({
    required String code,
    required String name,
    bool isActive = true,
  }) async {
    final response = await _apiClient.post(
      baseUrl: session.baseUrl,
      path: kind.basePath,
      token: session.token,
      body: {'code': code, 'name': name, 'isActive': isActive},
    );
    return LookupItem.fromJson(response['item'] as Map<String, dynamic>);
  }

  Future<LookupItem> update(
    String id, {
    required String code,
    required String name,
    required bool isActive,
  }) async {
    final response = await _apiClient.put(
      baseUrl: session.baseUrl,
      path: '${kind.basePath}/$id',
      token: session.token,
      body: {'code': code, 'name': name, 'isActive': isActive},
    );
    return LookupItem.fromJson(response['item'] as Map<String, dynamic>);
  }

  Future<void> delete(String id) async {
    await _apiClient.delete(
      baseUrl: session.baseUrl,
      path: '${kind.basePath}/$id',
      token: session.token,
    );
  }
}
