// PwaInstallCommon — المنطق الخالص المشترك لخدمة تثبيت الـ PWA.
// ملف آمن لكل المنصات (VM/جوال/ويب) — لا يستورد dart:js_interop أو package:web.

/// حالة توفر التثبيت على الويب
enum PwaInstallState { unknown, installable, installed }

/// نتيجة تحليل User-Agent لنظام iOS
typedef PwaIosInfo = ({bool isIos, int major, int minor, bool pushCapable});

/// منطق خالص قابل للاختبار — كشف iOS وإصداره وقدرته على الـ Web Push
/// (يتطلب iOS 16.4+ مع PWA مثبتة لدعم Web Push)
PwaIosInfo parseIosUserAgent(String ua) {
  final isIphone = ua.contains('iPhone');
  final isIpad = ua.contains('iPad');
  // iPadOS 13+ يقدّم نفس UA لنظام macOS مع "Mobile"
  final isIpadOsMac = ua.contains('Macintosh') && ua.contains('Mobile');
  final isIos = isIphone || isIpad || isIpadOsMac;

  var major = 0;
  var minor = 0;
  final match = RegExp(r'OS (\d+)_(\d+)').firstMatch(ua);
  if (match != null) {
    major = int.parse(match.group(1)!);
    minor = int.parse(match.group(2)!);
  }

  final pushCapable = isIos && (major > 16 || (major == 16 && minor >= 4));
  return (isIos: isIos, major: major, minor: minor, pushCapable: pushCapable);
}
