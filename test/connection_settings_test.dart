import 'package:document_archive_api/src/services/connection_settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('mobileLocalhostWarning', () {
    test('بالهاتف: localhost و 127.0.0.1 يطلع عليهم تحذير', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(
        ConnectionSettingsService.mobileLocalhostWarning(
          'http://localhost:8081',
        ),
        contains('عنوان IP'),
      );
      expect(
        ConnectionSettingsService.mobileLocalhostWarning(
          'http://127.0.0.1:8081',
        ),
        isNotNull,
      );
      expect(ConnectionSettingsService.exampleBaseUrl, contains('192.168.'));
    });

    test('بالهاتف: عنوان الحاسبة بالشبكة مقبول', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(
        ConnectionSettingsService.mobileLocalhostWarning(
          'http://192.168.0.114:8081',
        ),
        isNull,
      );
    });

    test('بالحاسبة: localhost طبيعي وما يطلع تحذير', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;

      expect(
        ConnectionSettingsService.mobileLocalhostWarning(
          'http://localhost:8081',
        ),
        isNull,
      );
      expect(ConnectionSettingsService.exampleBaseUrl, 'http://localhost:8081');
    });
  });
}
