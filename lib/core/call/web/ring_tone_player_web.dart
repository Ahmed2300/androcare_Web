import 'dart:js_interop';
import 'package:elajtech/core/call/web/ring_tone_player.dart' as iface;
import 'package:web/web.dart' as web;

class WebRingTonePlayer implements iface.RingTonePlayer {
  WebRingTonePlayer() : _audio = web.HTMLAudioElement() {
    _audio
      ..src = 'assets/assets/sounds/incoming_call.wav'
      ..loop = true
      ..addEventListener(
        'error',
        ((web.Event _) {
          if (_audio.src.contains('assets/assets/')) {
            _audio.src = 'assets/sounds/incoming_call.wav';
          }
        }).toJS,
      );
  }

  final web.HTMLAudioElement _audio;
  bool _shouldPlay = false;

  @override
  Future<void> loop() async {
    _shouldPlay = true;
    _audio.currentTime = 0;
    try {
      await _audio.play().toDart;
      // إذا تم استدعاء stop() أثناء انتظار وعد التشغيل (in-flight play promise)، نوقف الصوت فوراً
      if (!_shouldPlay) {
        _audio
          ..pause()
          ..currentTime = 0;
      }
    } on Object catch (_) {
      // Autoplay policy أو تم إلغاؤه
    }
  }

  @override
  Future<void> stop() async {
    _shouldPlay = false;
    try {
      _audio
        ..pause()
        ..currentTime = 0;
    } on Object catch (_) {}
  }
}

iface.RingTonePlayer createRingTonePlayer() => WebRingTonePlayer();
