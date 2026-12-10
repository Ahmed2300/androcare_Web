// @dart=3.3
// PwaInstallService — تنفيذ الويب (js_interop + package:web).
// يُختار تلقائياً على الويب عبر التصدير الشرطي في pwa_install_service.dart.

import 'dart:async';
import 'dart:js_interop';

import 'package:elajtech/core/services/pwa_install_common.dart' as common;
import 'package:elajtech/core/services/pwa_install_common.dart' show PwaInstallState;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:web/web.dart' as web;

/// حدث beforeinstallprompt كما يعرّفه Chrome (غير قياسي)
@JS('BeforeInstallPromptEvent')
extension type _BeforeInstallPromptEvent._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
}

class PwaInstallService {
  PwaInstallService._internal();
  static final PwaInstallService instance = PwaInstallService._internal();

  _BeforeInstallPromptEvent? _deferredPrompt;
  final StreamController<PwaInstallState> _stateController =
      StreamController<PwaInstallState>.broadcast();
  PwaInstallState _state = PwaInstallState.unknown;
  bool _initialized = false;

  PwaInstallState get state => _state;
  Stream<PwaInstallState> get stateStream => _stateController.stream;

  /// جاهز لإظهار زر التثبيت الأصلي (beforeinstallprompt مُلتقط ولم يُستهلك)
  bool get canInstall => _state == PwaInstallState.installable;

  /// يعمل كتطبيق مثبت حالياً (standalone)
  bool get isInstalled =>
      _state == PwaInstallState.installed ||
      (kIsWeb &&
          web.window.matchMedia('(display-mode: standalone)').matches);

  final common.PwaIosInfo ios =
      common.parseIosUserAgent(kIsWeb ? web.window.navigator.userAgent : '');

  bool get isIos => ios.isIos;

  /// iOS 16.4+ يدعم Web Push لكن فقط للـ PWA المثبتة
  bool get iosPushCapable => ios.pushCapable;

  bool get needsIosManualInstall => isIos && !isInstalled;

  void init() {
    if (!kIsWeb || _initialized) return;
    _initialized = true;

    if (isInstalled) _setState(PwaInstallState.installed);

    web.window.addEventListener(
      'beforeinstallprompt',
      ((web.Event e) {
        e.preventDefault();
        _deferredPrompt = e as _BeforeInstallPromptEvent;
        _setState(PwaInstallState.installable);
      }).toJS,
    );

    web.window.addEventListener(
      'appinstalled',
      ((web.Event e) {
        _deferredPrompt = null;
        _setState(PwaInstallState.installed);
      }).toJS,
    );
  }

  /// استدعاء نافذة التثبيت الأصلية. يرجع false إن لم يكن هناك prompt ملتقطاً
  /// (مثلاً iOS — استخدم needsIosManualInstall لتعليمات "أضف إلى الشاشة الرئيسية").
  Future<bool> promptInstall() async {
    final prompt = _deferredPrompt;
    if (prompt == null) return false;
    try {
      await prompt.prompt().toDart;
      _deferredPrompt = null;
      _setState(PwaInstallState.unknown);
      return true;
    } on Object {
      return false;
    }
  }

  void _setState(PwaInstallState s) {
    if (_state == s) return;
    _state = s;
    if (!_stateController.isClosed) _stateController.add(s);
  }

  /// منطق خالص قابل للاختبار — كشف iOS وإصداره وقدرته على الـ Web Push
  static common.PwaIosInfo parseIosUserAgent(String ua) =>
      common.parseIosUserAgent(ua);
}
