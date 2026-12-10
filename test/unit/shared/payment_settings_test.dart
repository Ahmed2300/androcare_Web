// اختبارات منطق تفعيل الدفع لكل منصة — خطة 2026-09-18-mobile-packages-payment-fix
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaymentSettings.isEnabledFor', () {
    test('الويب يتبع الراية العامة فقط حتى لو كانت مفاتيح الجوال مغلقة', () {
      const settings = PaymentSettings(
        enablePaymentGateway: true,
        iosPaymentEnabled: false,
        androidPaymentEnabled: false,
      );
      expect(
        settings.isEnabledFor(isWeb: true, platform: TargetPlatform.android),
        isTrue,
      );
      expect(
        settings.isEnabledFor(isWeb: true, platform: TargetPlatform.iOS),
        isTrue,
      );
      expect(
        settings.isEnabledFor(isWeb: true, platform: TargetPlatform.windows),
        isTrue,
      );
    });

    test('الراية العامة تطفئ المدفوعات على كل المنصات بما فيها الويب', () {
      const settings = PaymentSettings(enablePaymentGateway: false);
      expect(
        settings.isEnabledFor(isWeb: true, platform: TargetPlatform.android),
        isFalse,
      );
      expect(
        settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS),
        isFalse,
      );
      expect(
        settings.isEnabledFor(isWeb: true, platform: TargetPlatform.windows),
        isFalse,
      );
    });

    test('أندرويد الأصلي يتبع مفتاح أندرويد فقط', () {
      const settings = PaymentSettings(
        enablePaymentGateway: true,
        iosPaymentEnabled: true,
        androidPaymentEnabled: false,
      );
      expect(
        settings.isEnabledFor(isWeb: false, platform: TargetPlatform.android),
        isFalse,
      );
      expect(
        settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS),
        isTrue,
      );
    });

    test('iOS الأصلي يبقى مغلقاً افتراضياً (وضع مراجع أبل)', () {
      const settings = PaymentSettings();
      expect(
        settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS),
        isFalse,
      );
      expect(
        settings.isEnabledFor(isWeb: false, platform: TargetPlatform.android),
        isTrue,
      );
    });

    test('القيم الافتراضية من Firestore: غياب الحقل يعني تفعيل أندرويد وإيقاف iOS', () {
      final settings = PaymentSettings.fromMap(<String, dynamic>{
        'enable_payment_gateway': true,
      });
      expect(settings.androidPaymentEnabled, isTrue);
      expect(settings.iosPaymentEnabled, isFalse);
      expect(settings.enablePaymentGateway, isTrue);
    });

    test('fromMap مع بيانات null يعيد القيم الافتراضية', () {
      final settings = PaymentSettings.fromMap(null);
      expect(settings.enablePaymentGateway, isTrue);
      expect(settings.iosPaymentEnabled, isFalse);
      expect(settings.androidPaymentEnabled, isTrue);
    });
  });
}
