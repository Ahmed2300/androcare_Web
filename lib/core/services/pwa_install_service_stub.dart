// PwaInstallService — تنفيذ غير الويب (VM/الجوال).
// يُختار تلقائياً عبر التصدير الشرطي في pwa_install_service.dart عندما لا تكون
// مكتبات الويب متاحة — يوفر نفس الواجهة العامة بقيم آمنة محايدة، ليُصرَّف
// استيراد الشاشات على كل المنصات (خاصة اختبارات flutter test على الـ VM).

import 'dart:async';

import 'package:elajtech/core/services/pwa_install_common.dart' as common;

class PwaInstallService {
  PwaInstallService._internal();
  static final PwaInstallService instance = PwaInstallService._internal();

  final StreamController<common.PwaInstallState> _stateController =
      StreamController<common.PwaInstallState>.broadcast();
  final common.PwaInstallState _state = common.PwaInstallState.unknown;

  common.PwaInstallState get state => _state;
  Stream<common.PwaInstallState> get stateStream => _stateController.stream;

  /// على غير الويب لا يوجد beforeinstallprompt — لا تثبيت أصلي
  bool get canInstall => false;

  /// يعمل كتطبيق مثبت حالياً (standalone) — دائماً false على غير الويب
  bool get isInstalled => false;

  final common.PwaIosInfo ios = common.parseIosUserAgent('');

  bool get isIos => ios.isIos;

  bool get iosPushCapable => ios.pushCapable;

  bool get needsIosManualInstall => false;

  void init() {
    // لا عملية تهيئة مطلوبة على غير الويب
  }

  /// لا نافذة تثبيت أصلية على غير الويب — الواجهة تعرض تعليمات iOS يدوياً عند الحاجة
  Future<bool> promptInstall() async => false;

  /// منطق خالص قابل للاختبار — نفس تنفيذ الويب (من الملف المشترك)
  static common.PwaIosInfo parseIosUserAgent(String ua) =>
      common.parseIosUserAgent(ua);
}
