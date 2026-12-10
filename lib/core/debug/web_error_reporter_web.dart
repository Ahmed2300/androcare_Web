import 'dart:js_interop';

import 'package:flutter/foundation.dart';
// `package:web` is provided transitively by Flutter Web SDK.
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

/// Surfaces uncaught errors on the web build as a small collapsible pill.
///
/// Release-web builds only print errors to the browser console, which is
/// unreachable from a patient's phone — production failures were reported
/// as silent freezes. Collapsed by default so it never covers UI; expand by
/// tapping the pill, or append ?debug=1 to the URL to auto-expand.
void installWebErrorReporter() {
  final isDebugSession =
      kDebugMode || web.window.location.search.contains('debug=1');
  if (!isDebugSession) {
    return;
  }

  final pill = web.HTMLButtonElement()
    ..id = 'web-error-reporter'
    ..style.position = 'fixed'
    ..style.bottom = '8px'
    ..style.left = '8px'
    ..style.zIndex = '2147483647'
    ..style.background = 'rgba(60,0,0,0.92)'
    ..style.color = '#ffd7d7'
    ..style.font = '12px/1.4 monospace'
    ..style.padding = '6px 10px'
    ..style.border = '1px solid rgba(255,120,120,0.5)'
    ..style.borderRadius = '16px'
    ..style.direction = 'ltr'
    ..style.display = 'none'
    ..textContent = '⛔ 0';
  final list = web.HTMLDivElement()
    ..id = 'web-error-reporter-list'
    ..style.position = 'fixed'
    ..style.bottom = '44px'
    ..style.left = '8px'
    ..style.right = '8px'
    ..style.maxHeight = '32%'
    ..style.overflowY = 'auto'
    ..style.zIndex = '2147483647'
    ..style.background = 'rgba(60,0,0,0.92)'
    ..style.color = '#ffd7d7'
    ..style.font = '11px/1.4 monospace'
    ..style.padding = '6px 10px'
    ..style.whiteSpace = 'pre-wrap'
    ..style.direction = 'ltr'
    ..style.display = 'none';
  web.document.body?.append(pill);
  web.document.body?.append(list);
  var count = 0;
  var appCheckThrottleCount = 0;
  const appCheckEntryPrefix = '[appcheck-throttle]';
  final entries = <String>[];

  void render() {
    pill.style.display = 'block';
    pill.textContent = '⛔ $count';
    while (list.firstChild != null) {
      list.removeChild(list.firstChild!);
    }
    for (final e in entries) {
      final item = web.HTMLDivElement()
        ..style.borderTop = '1px solid rgba(255,255,255,0.25)'
        ..style.padding = '4px 0'
        ..textContent = e;
      list.appendChild(item);
    }
    list.scrollTop = list.scrollHeight;
  }

  void push(String label, Object? error, [StackTrace? stack, String? note]) {
    final entry = '$error${note == null ? '' : '\n[$note]'}';

    // أخطاء App Check الناتجة عن عدم ترخيص localhost في reCAPTCHA Enterprise
    // لا تشير لعطل في التطبيق ولا يجب أن تظهر للمستخدم كشريط أحمر يغطي الواجهة.
    if (entry.contains('appCheck/recaptcha-error')) {
      if (kDebugMode) {
        debugPrint('ℹ️ [web_error_reporter] ignored dev recaptcha-error: $entry');
      }
      return;
    }

    // أخطاء عدم توفر خدمة الإشعارات في بعض المتصفحات (مثل الهواتف بدون خدمات دفع أو التصفح المخفي)
    // لا تشير لعطل في المنصة فالويب يعتمد على التحديثات اللحظية لـ Firestore ولا يجب إزعاج المستخدم بها.
    if (entry.contains('push service not available') ||
        entry.contains('AbortError') ||
        entry.contains('Registration failed - push service') ||
        entry.contains('messaging/permission-blocked') ||
        entry.contains('messaging/token-unsubscribe-failed') ||
        entry.contains('Notification permission')) {
      if (kDebugMode) {
        debugPrint('ℹ️ [web_error_reporter] ignored web push service error: $entry');
      }
      return;
    }

    count += 1;
    // أخطاء خنق App Check تتكرر مع كل طلب (حتى 24 ساعة) — تُطوى في مدخل
    // واحد حتى لا تغرق السجل وتخفي أخطاء أخرى حقيقية.
    final isAppCheckThrottle = entry.contains('appCheck/throttled') ||
        entry.contains('appCheck/initial-throttle');
    if (isAppCheckThrottle && appCheckThrottleCount > 0) {
      appCheckThrottleCount += 1;
      entries
        ..removeWhere((e) => e.startsWith(appCheckEntryPrefix))
        ..add(
          '$appCheckEntryPrefix ×$appCheckThrottleCount (App Check rate-limited)',
        );
      render();
      return;
    }
    if (isAppCheckThrottle) {
      appCheckThrottleCount = 1;
      entries.add('$appCheckEntryPrefix ×1 (App Check rate-limited)');
    } else {
      entries.add('#$count [$label] $entry'
          '${stack == null ? '' : '\n$stack'}');
    }
    while (entries.length > 20) {
      entries.removeAt(0);
    }
    render();
  }

  pill.addEventListener(
    'click',
    (() {
      list.style.display = list.style.display == 'none' ? 'block' : 'none';
    }).toJS,
  );
  // ?debug=1 يوسّع السجل تلقائياً لجلسات التشخيص الحي
  if (web.window.location.search.contains('debug=1')) {
    list.style.display = 'block';
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    final context = details.context;
    push(
      'flutter',
      details.exception,
      details.stack,
      context == null ? null : 'context: ${context.toDescription()}',
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    push('platform', error, stack);
    return false; // let the default console dump happen too
  };
  web.window.addEventListener(
    'error',
    ((web.ErrorEvent event) {
      final msg = event.message.trim();
      final filename = event.filename.trim();

      // تجاهل أخطاء أجزاء الكود القديمة (stale chunks / deferred parts) الناتجة عن تكييش المتصفح لنسخة سابقة
      if ((msg.contains("Unexpected token '<'") || msg.contains('SyntaxError')) &&
          (filename.contains('.part.js') || filename.contains('main.dart.js'))) {
        debugPrint('ℹ️ [web_error_reporter] Ignored stale chunk mismatch error: $filename ($msg)');
        return;
      }

      // تجاهل أخطاء إضافات المتصفح وسكربتات الطرف الثالث غير المؤثرة
      if (filename.startsWith('chrome-extension://') ||
          filename.startsWith('moz-extension://') ||
          filename.contains('recaptcha') ||
          filename.contains('gstatic.com') ||
          filename.contains('google.com')) {
        return;
      }

      final errorDetail = event.error.dartify()?.toString();

      // تجاهل أخطاء إشعارات المتصفح وخدمة Push غير المتاحة
      if (msg.contains('push service not available') ||
          msg.contains('AbortError') ||
          msg.contains('Registration failed') ||
          (errorDetail != null &&
              (errorDetail.contains('push service not available') ||
                  errorDetail.contains('AbortError')))) {
        debugPrint('ℹ️ [web_error_reporter] Ignored push service unavailable window error: $msg');
        return;
      }

      // إذا كانت الرسالة عامة وبدون ملف ولا خطأ حقيقي (Cross-origin script error)
      if ((msg.isEmpty || msg == 'Uncaught' || msg == 'Script error.' || msg == 'Script error') &&
          filename.isEmpty &&
          event.error == null) {
        return;
      }

      final fileInfo = filename.isNotEmpty ? '$filename:${event.lineno}:${event.colno}' : null;
      final effectiveMsg = msg.isNotEmpty && msg != 'Uncaught' ? msg : (errorDetail ?? 'Uncaught script error');

      push('window', effectiveMsg, null, fileInfo != null ? 'at: $fileInfo' : null);
    }).toJS,
  );
  web.window.addEventListener(
    'unhandledrejection',
    ((web.PromiseRejectionEvent event) {
      final reason = event.reason.dartify();
      final reasonStr = reason?.toString() ?? '';
      if (reasonStr.contains('appCheck/recaptcha-error') ||
          reasonStr.contains('appCheck/throttled') ||
          reasonStr.contains('recaptcha') ||
          reasonStr.contains('push service not available') ||
          reasonStr.contains('AbortError') ||
          reasonStr.contains('Registration failed')) {
        return;
      }
      push('promise', reason);
    }).toJS,
  );
}
