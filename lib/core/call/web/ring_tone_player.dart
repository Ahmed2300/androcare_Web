/// واجهة مشغل نغمة الرنين — التنفيذ الويبي عبر Audio API، والبديل no-op.
///
/// التصدير المشروط بـ dart.library.js_interop (وليس dart.library.html كنمط
/// pwa_install_service.dart) تعمداً: جاهزية wasm مستقبلاً — لا "يصحَّح" إلى html.
library;

export 'ring_tone_player_stub.dart'
    if (dart.library.js_interop) 'ring_tone_player_web.dart'
    show createRingTonePlayer;

abstract class RingTonePlayer {
  Future<void> loop();
  Future<void> stop();
}
