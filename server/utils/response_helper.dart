import 'dart:convert';

import 'package:shelf/shelf.dart';

/// هذا الملف يوحد شكل الاستجابات JSON ورسائل الخطأ.
class ResponseHelper {
  static const Map<String, String> _defaultHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  /// يرجع JSON مخصص مع دمج أي headers إضافية.
  static Response json(
    Map<String, dynamic> body, {
    int statusCode = 200,
    Map<String, String>? headers,
  }) {
    return Response(
      statusCode,
      body: jsonEncode(body),
      headers: {..._defaultHeaders, if (headers != null) ...headers},
    );
  }

  /// يرجع استجابة نجاح بسيطة.
  static Response success(Map<String, dynamic> body, {int statusCode = 200}) {
    return json({'success': true, ...body}, statusCode: statusCode);
  }

  /// يرجع استجابة خطأ موحدة.
  static Response error(
    String message, {
    int statusCode = 400,
    dynamic errors,
  }) {
    return json({
      'success': false,
      'message': message,
      if (errors != null) 'errors': errors,
    }, statusCode: statusCode);
  }

  /// يرجع خطأ داخلي عام عند وجود Exception غير متوقع.
  static Response serverError([String message = 'حدث خطأ داخلي في الخادم']) {
    return error(message, statusCode: 500);
  }

  /// يقرأ الـ JSON من الطلب ويرجعه كـ Map.
  static Future<Map<String, dynamic>> parseJsonBody(Request request) async {
    final body = await request.readAsString();

    if (body.trim().isEmpty) {
      throw const ApiException(message: 'Body الطلب مطلوب', statusCode: 400);
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const ApiException(message: 'صيغة JSON غير صحيحة', statusCode: 400);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const ApiException(message: 'صيغة JSON غير صحيحة', statusCode: 400);
    }

    return decoded;
  }
}

/// هذا الاستثناء يساعد routes على إرجاع كود مناسب مع رسالة واضحة.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode = 400,
    this.errors,
  });

  final String message;
  final int statusCode;
  final dynamic errors;

  @override
  String toString() =>
      'ApiException(statusCode: $statusCode, message: $message)';
}
