import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// هذا الكلاس يجمع أوامر HTTP المشتركة حتى تبقى الخدمات واضحة.
class ApiClient {
  /// ينفذ GET ويرجع JSON بعد التحقق من الخطأ.
  Future<Map<String, dynamic>> get({
    required String baseUrl,
    required String path,
    String? token,
    Map<String, String>? queryParameters,
  }) async {
    final uri = Uri.parse(
      baseUrl,
    ).replace(path: path, queryParameters: queryParameters);

    final response = await _runRequest(
      () => http.get(uri, headers: _headers(token: token)),
    );

    return decodeResponse(response);
  }

  /// ينفذ POST ويرجع JSON.
  Future<Map<String, dynamic>> post({
    required String baseUrl,
    required String path,
    String? token,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(baseUrl).replace(path: path);

    final response = await _runRequest(
      () => http.post(
        uri,
        headers: _headers(token: token),
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
    );

    return decodeResponse(response);
  }

  /// ينفذ PUT ويرجع JSON.
  Future<Map<String, dynamic>> put({
    required String baseUrl,
    required String path,
    required String token,
    required Map<String, dynamic> body,
  }) async {
    final uri = Uri.parse(baseUrl).replace(path: path);

    final response = await _runRequest(
      () => http.put(
        uri,
        headers: _headers(token: token),
        body: jsonEncode(body),
      ),
    );

    return decodeResponse(response);
  }

  /// ينفذ DELETE ويرجع JSON.
  Future<Map<String, dynamic>> delete({
    required String baseUrl,
    required String path,
    required String token,
  }) async {
    final uri = Uri.parse(baseUrl).replace(path: path);

    final response = await _runRequest(
      () => http.delete(uri, headers: _headers(token: token)),
    );

    return decodeResponse(response);
  }

  /// يجهز هيدر موحد لكل الطلبات.
  Map<String, String> _headers({String? token}) {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// يشغل الطلب ويلتقط أخطاء الاتصال برسالة أوضح للمستخدم.
  Future<http.Response> _runRequest(
    Future<http.Response> Function() action,
  ) async {
    try {
      return await action();
    } on SocketException {
      throw ApiClientException(
        'تعذر الوصول إلى الخادم. تأكد أن الـ API شغالة.',
      );
    } on HttpException {
      throw ApiClientException('حدثت مشكلة في الاتصال بالخادم.');
    } on FormatException {
      throw ApiClientException('رابط الخادم غير صحيح.');
    } on http.ClientException {
      throw ApiClientException('فشل الاتصال بالخادم. تحقق من الرابط والمنفذ.');
    }
  }

  /// يفك JSON ويتأكد من رسائل الخطأ.
  Map<String, dynamic> decodeResponse(http.Response response) {
    final bodyText = response.body.trim();
    Map<String, dynamic> body;
    try {
      final decoded = bodyText.isEmpty ? null : jsonDecode(bodyText);
      body = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      // الخادم رد بنص عادي وليس JSON. أشهر حالة: "Route not found" من نسخة
      // خادم قديمة لا تعرف هذا المسار. بدون هذا الفحص يظهر للمستخدم
      // "خطأ غير معروف" ولا يعرف أن الحل هو تحديث الخادم.
      notifyIfUnauthorized(response);
      throw ApiClientException(
        response.statusCode == 404
            ? 'الخادم لا يدعم هذه الميزة. يبدو أن نسخة الخادم قديمة: حدّثها ثم أعد تشغيلها.'
            : 'رد غير متوقع من الخادم (${response.statusCode})',
      );
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        body['success'] != false) {
      return body;
    }

    final message = body['message']?.toString() ?? 'حدث خطأ غير معروف';
    notifyIfUnauthorized(response);
    throw ApiClientException(message);
  }

  /// يستدعى عند رفض الخادم لتوكن الجلسة (401 على طلب يحمل توكن).
  /// يضبطه التطبيق لتسجيل الخروج تلقائياً والعودة لشاشة الدخول.
  static void Function()? onSessionExpired;

  /// مسارات ترجع 401 لأسباب لا تعني انتهاء الجلسة (مثل كلمة المرور الحالية الخاطئة).
  static const _nonSessionAuthPaths = {'/users/me/change-password'};

  /// يفحص الاستجابة ويبلغ التطبيق إذا انتهت صلاحية الجلسة.
  static void notifyIfUnauthorized(http.Response response) {
    if (response.statusCode != 401) {
      return;
    }

    final request = response.request;
    if (request == null) {
      return;
    }

    final hasToken = request.headers.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (!hasToken || _nonSessionAuthPaths.contains(request.url.path)) {
      return;
    }

    onSessionExpired?.call();
  }
}

/// هذا الاستثناء يستعمل لعرض رسائل واضحة داخل الواجهة.
class ApiClientException implements Exception {
  ApiClientException(this.message);

  final String message;

  @override
  String toString() => message;
}
