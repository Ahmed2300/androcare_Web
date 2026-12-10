/// ربط الاستماع لرسائل postMessage من Service Worker — تصدير مشروط بـ
/// dart.library.js_interop (نمط web_call_engine.dart/ring_tone_player.dart)
/// ليبقى WebCallCoordinator قابلاً للاستيراد من fcm_service.dart/
/// call_handler_mixin.dart على كل المنصات دون كسر ترجمة الجوال/اختبارات VM
/// (package:web لا يُصرَّف خارج الويب).
library;

export 'web_call_coordinator_bindings_stub.dart'
    if (dart.library.js_interop) 'web_call_coordinator_bindings_web.dart'
    show cleanUrlAppointmentParam, listenForWebCallSwMessages;
