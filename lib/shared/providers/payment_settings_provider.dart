import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Payment configuration settings fetched from Firestore `system_config/payment_settings`.
///
/// **English**: Contains global and platform-specific toggles for payment gateways.
/// **Arabic**: يحتوي على إعدادات تشغيل أو تعطيل بوابات الدفع على مستوى التطبيق والمنصة.
class PaymentSettings {
  const PaymentSettings({
    this.enablePaymentGateway = true,
    this.iosPaymentEnabled = false,
    this.androidPaymentEnabled = true,
  });

  /// Factory constructor to create [PaymentSettings] from Firestore document data.
  factory PaymentSettings.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const PaymentSettings();
    return PaymentSettings(
      enablePaymentGateway: data['enable_payment_gateway'] != false,
      iosPaymentEnabled: data['ios_payment_enabled'] == true,
      androidPaymentEnabled: data['android_payment_enabled'] != false,
    );
  }

  final bool enablePaymentGateway;
  final bool iosPaymentEnabled;
  final bool androidPaymentEnabled;

  /// Whether payments are enabled for the current platform and global environment.
  ///
  /// **English**: Evaluates global flag and active OS (iOS vs Android).
  /// **Arabic**: يتحقق مما إذا كانت المدفوعات مفعلة للمنصة الحالية (iOS أو Android).
  bool get isCurrentPlatformPaymentEnabled =>
      isEnabledFor(isWeb: kIsWeb, platform: defaultTargetPlatform);

  /// تقييم تفعيل الدفع لمنصة محددة (قابل للاختبار بدون kIsWeb الثابت زمن الترجمة).
  ///
  /// **English**: Web (PWA) follows the global flag only — the per-store
  /// iOS/Android reviewer kill-switches do not apply to the web build.
  /// **Arabic**: الويب (PWA) يتبع الراية العامة فقط؛ مفاتيح متاجر الجوال
  /// (وضع المراجع) لا تنطبق على نسخة الويب.
  bool isEnabledFor({required bool isWeb, required TargetPlatform platform}) {
    if (!enablePaymentGateway) return false;
    if (isWeb) return true;
    if (platform == TargetPlatform.iOS) {
      return iosPaymentEnabled;
    }
    if (platform == TargetPlatform.android) {
      return androidPaymentEnabled;
    }
    return enablePaymentGateway;
  }
}

/// Real-time stream of [PaymentSettings] from Firestore (`databaseId: 'elajtech'`).
final paymentSettingsStreamProvider = StreamProvider<PaymentSettings>((ref) {
  if (Firebase.apps.isEmpty) {
    return Stream.value(const PaymentSettings());
  }

  final firestore = FirebaseFirestore.instanceFor(
    app: Firebase.app(),
    databaseId: 'elajtech',
  );

  return firestore
      .collection('system_config')
      .doc('payment_settings')
      .snapshots()
      .map<PaymentSettings>((snapshot) {
        if (!snapshot.exists || snapshot.data() == null) {
          return const PaymentSettings();
        }
        return PaymentSettings.fromMap(snapshot.data());
      })
      .handleError((Object error, StackTrace stackTrace) {
        if (kDebugMode) {
          debugPrint('⚠️ [PaymentSettings] Stream error: $error');
        }
      });
});

/// Reactive boolean provider indicating whether payment gateways are active
/// on the running platform.
///
/// **English**: Use `ref.watch(isPaymentEnabledProvider)` across UI to hide/show
/// payment buttons, fees, currencies, and package purchases.
/// **Arabic**: مزود حالة بولياني يحدد ما إذا كانت بوابات الدفع مفعلة في الجهاز الحالي.
final isPaymentEnabledProvider = Provider<bool>((ref) {
  final settingsAsync = ref.watch(paymentSettingsStreamProvider);
  return settingsAsync.when(
    data: (settings) => settings.isCurrentPlatformPaymentEnabled,
    loading: () => true,
    error: (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ [isPaymentEnabledProvider] Falling back to default: $error',
        );
      }
      return true;
    },
  );
});
