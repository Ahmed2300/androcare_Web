import 'package:elajtech/core/services/fcm_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FCMService web startup resilience', () {
    test('shouldRefreshOnResume throttles within 5 minutes', () {
      final t0 = DateTime.utc(2026, 11, 27, 12, 0);
      expect(FCMService.shouldRefreshOnResume(null, t0), isTrue);
      expect(
        FCMService.shouldRefreshOnResume(t0, t0.add(const Duration(minutes: 4))),
        isFalse,
      );
      expect(
        FCMService.shouldRefreshOnResume(t0, t0.add(const Duration(minutes: 5))),
        isTrue,
      );
    });

    test('isCallRelatedMessage identifies all call push types', () {
      expect(FCMService.isCallRelatedMessage({'type': 'incoming_call'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'call_ended'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'action': 'end_call'}), isTrue);
      expect(
        FCMService.isCallRelatedMessage({'type': 'appointment_booked_patient'}),
        isFalse,
      );
    });
  });
}
