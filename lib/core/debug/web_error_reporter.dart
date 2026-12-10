/// Surfaces uncaught errors on the web build as a small collapsible pill.
///
/// تصدير مشروط ليبقى قابلاً للاستيراد والاستدعاء على كل المنصات دون كسر
/// الترجمة على الموبايل أو اختبارات VM (حيث لا يتوفر package:web).
library;

export 'web_error_reporter_stub.dart'
    if (dart.library.js_interop) 'web_error_reporter_web.dart'
    show installWebErrorReporter;
