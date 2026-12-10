import 'package:elajtech/core/services/voip_platform_handler.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VoIPPlatformHandler.endAllCalls', () {
    test('completes without throwing on the current test platform', () async {
      await expectLater(VoIPPlatformHandler.endAllCalls(), completes);
    });
  });

  group('VoIPPlatformHandler.showIncomingCall', () {
    test('completes without throwing given minimal params', () async {
      final params = CallKitParams(id: 'test-call-id', nameCaller: 'Test');
      await expectLater(
        VoIPPlatformHandler.showIncomingCall(params: params),
        completes,
      );
    });
  });
}
