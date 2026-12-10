// هذا الملف يستورد lib/core/services/pwa_install_service.dart الذي يعتمد
// dart:js_interop و package:web — غير متاحين على منصة VM الافتراضية لـ
// `flutter test`. @TestOn('browser') يجعل الملف يُستثنى (skipped) بأمان أثناء
// `flutter test` الكاملة الافتراضية، ويُشغَّل فعلياً عبر
// `flutter test --platform chrome test/core/services/pwa_install_service_test.dart`.
@TestOn('browser')
library;

import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PwaInstallService.parseIosUserAgent', () {
    test('iPhone iOS 17 يُكتشف ويستحق الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15',
      );
      expect(r.isIos, isTrue);
      expect(r.major, 17);
      expect(r.pushCapable, isTrue);
    });

    test('iPhone iOS 16.4 بالحد الأدنى يستحق الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 16_4 like Mac OS X)',
      );
      expect(r.isIos, isTrue);
      expect(r.pushCapable, isTrue);
    });

    test('iPhone iOS 15 لا يدعم الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 15_6 like Mac OS X)',
      );
      expect(r.isIos, isTrue);
      expect(r.pushCapable, isFalse);
    });

    test('iPadOS 13+ (يتموه كـ Macintosh + Mobile) يُكتشف', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/17.0 Mobile/15E148 Safari',
      );
      expect(r.isIos, isTrue);
    });

    test('Chrome سطح مكتب ليس iOS', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0.0.0 Safari/537.36',
      );
      expect(r.isIos, isFalse);
      expect(r.pushCapable, isFalse);
    });
  });
}
