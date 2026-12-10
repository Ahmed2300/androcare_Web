// PwaInstallService — نقطة الاستيراد الموحدة لخدمة تثبيت الـ PWA.
//
// التصدير الشرطي: على الويب (تتوفر فيها dart:html) يُستخدم تنفيذ js_interop
// الفعلي، وعلى VM/الجوال يُستخدم stub محايد — ليُصرَّف الاستيراد على كل
// المنصات (package:web لا يُصرَّف خارج الويب، وهذا كان يُفشل اختبارات
// flutter test التي تستورد الشاشات transitively).
//
// الواجهة العامة الموحدة: PwaInstallState (من الملف المشترك) + PwaInstallService.
export 'pwa_install_common.dart' show PwaInstallState;
export 'pwa_install_service_stub.dart'
    if (dart.library.html) 'pwa_install_service_web.dart';
