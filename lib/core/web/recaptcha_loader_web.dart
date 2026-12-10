import 'package:web/web.dart' as web;

/// يحقن سكربت reCAPTCHA Enterprise في head الصفحة على منصة الويب.
///
/// Injects reCAPTCHA Enterprise script into document head on web.
void injectRecaptchaScript(String recaptchaSiteKey) {
  try {
    final alreadyInjected = web.document
        .querySelectorAll(
          'script[src*="recaptcha/enterprise.js?render=$recaptchaSiteKey"]',
        )
        .length;
    if (alreadyInjected == 0) {
      final script = web.HTMLScriptElement()
        ..src =
            'https://www.google.com/recaptcha/enterprise.js?render=$recaptchaSiteKey'
        ..async = true;
      web.document.head?.appendChild(script);
    }
  } on Object catch (_) {
    // فشل الحقن لا يجب أن يمنع إقلاع التطبيق — سلوك App Check الحالي
    // (403 + خنق) هو الوضع الراهن على أي حال، والخادم لا يفرض التحقق.
  }
}
