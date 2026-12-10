import 'package:elajtech/core/call/web/ring_tone_player.dart' as iface;

class IoRingTonePlayer implements iface.RingTonePlayer {
  @override
  Future<void> loop() async {}
  @override
  Future<void> stop() async {}
}

iface.RingTonePlayer createRingTonePlayer() => IoRingTonePlayer();
