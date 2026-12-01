import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';

/// معلومات عن الطلب الحالي متاحة لأي كود يشتغل أثناء معالجته،
/// بدون ما نمررها باراميتر من الـ route لحد الخدمة.
///
/// الفكرة: الـ middleware يشغّل باقي معالجة الطلب داخل Zone خاصة،
/// وأي كود (حتى بعد await) يقدر يقرأ القيم المحفوظة بيها.
/// كل طلب له Zone منفصلة، فما تتداخل قيم طلبين يشتغلون بنفس الوقت.
class RequestContext {
  RequestContext._();

  static const _ipAddressKey = #requestContextIpAddress;

  /// عنوان IP للجهاز اللي أرسل الطلب الحالي، أو null خارج طلب HTTP
  /// (مثل إنشاء المدير الافتراضي عند تشغيل السيرفر).
  static String? get ipAddress => Zone.current[_ipAddressKey] as String?;

  /// يحفظ عنوان IP للطلب حتى يقرأه سجل الحركات.
  ///
  /// نقرأ العنوان من الاتصال نفسه ونتجاهل ترويسة X-Forwarded-For عمداً:
  /// السيرفر يُوصل مباشرة بدون proxy، وأي عميل يقدر يزوّر هاي الترويسة.
  static Middleware middleware() {
    return (Handler innerHandler) {
      return (Request request) {
        final connectionInfo =
            request.context['shelf.io.connection_info'] as HttpConnectionInfo?;

        return runZoned(
          () => innerHandler(request),
          zoneValues: {_ipAddressKey: connectionInfo?.remoteAddress.address},
        );
      };
    };
  }
}
