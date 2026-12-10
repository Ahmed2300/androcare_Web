import 'package:elajtech/core/call/web/incoming_call_ring_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePlayer implements RingTonePlayer {
  int loops = 0;
  int stops = 0;
  Exception? loopError;

  @override
  Future<void> loop() async {
    loops++;
    if (loopError != null) throw loopError!;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  test('start يشغّل الحلقة مرة واحدة فقط مهما تعددت النداءات', () async {
    final player = _FakePlayer();
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    await controller.start();
    expect(player.loops, 1);
    expect(controller.isRinging, isTrue);
  });

  test('فشل autoplay لا يُسقط الرنين المنطقي (صمت بصري بدلاً من الاستثناء)', () async {
    final player = _FakePlayer()..loopError = Exception('NotAllowedError');
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    expect(controller.isRinging, isTrue);
  });

  test('stop يوقف ويصفر الحالة والنداءات اللاحقة لا تفعل شيئاً', () async {
    final player = _FakePlayer();
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    await controller.stop();
    await controller.stop();
    expect(player.stops, 1);
    expect(controller.isRinging, isFalse);
  });
}
