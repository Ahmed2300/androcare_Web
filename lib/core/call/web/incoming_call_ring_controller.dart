import 'package:elajtech/core/call/web/ring_tone_player.dart';
import 'package:flutter/foundation.dart';

export 'package:elajtech/core/call/web/ring_tone_player.dart'
    show RingTonePlayer;

/// يدير حلقة رنين المكالمة الواردة: start/stop متماثلان ومتسامحان —
/// فشل autoplay (المتصفح يمنع الصوت) لا يُسقط حالة الرنين المنطقية.
class IncomingCallRingController {
  IncomingCallRingController({RingTonePlayer? player})
      : _player = player ?? createRingTonePlayer();

  final RingTonePlayer _player;
  bool _ringing = false;

  bool get isRinging => _ringing;

  @mustCallSuper
  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    try {
      await _player.loop();
    } on Object catch (_) {
      // Autoplay محجوب: الرنين البصري (الغطاء) يبقى هو الإشعار الأساسي.
    }
  }

  Future<void> stop() async {
    _ringing = false;
    try {
      await _player.stop();
    } on Object catch (_) {}
  }
}
