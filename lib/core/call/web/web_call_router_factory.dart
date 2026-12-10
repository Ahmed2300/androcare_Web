/// مصنع راوتر الإنتاج — تصدير مشروط بـ dart.library.js_interop (نمط
/// web_call_coordinator_bindings.dart): التنفيذ الويبي يستورد شاشة المكالمة
/// (dart:ui_web عبر HtmlElementView) لذا لا يُصرَّف خارج المتصفح، بينما يبقى
/// WebCallCoordinator نفسه قابلاً للاستيراد من fcm_service.dart/
/// call_handler_mixin.dart واختبارات VM دون كسر الترجمة.
library;

export 'web_call_router_factory_stub.dart'
    if (dart.library.js_interop) 'web_call_router_factory_web.dart'
    show createProductionRouter;
