import 'package:elajtech/core/services/fcm_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // isCallRelatedMessage لم تتغير (phase3 T6) — لكن دلالتها في فرع الويب
  // تغيّرت: الرسائل التي تُقيَّم true هنا تُوجَّه الآن إلى WebCallCoordinator
  // بدل أن تُتجاهل كما كان سابقاً (انظر fcm_service.dart:_handleWebForegroundMessage).
  group('FCMService.isCallRelatedMessage', () {
    test('يرجع true لأنواع المكالمات كافة — تُوجَّه للمنسق في فرع الويب', () {
      expect(
          FCMService.isCallRelatedMessage({'type': 'incoming_call'}), isTrue,);
      expect(FCMService.isCallRelatedMessage({'type': 'call_ended'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'cancel_call'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'missed_call'}), isTrue);
      expect(
          FCMService.isCallRelatedMessage({'type': 'call_declined'}), isTrue,);
      expect(FCMService.isCallRelatedMessage({'action': 'end_call'}), isTrue);
      expect(
        FCMService.isCallRelatedMessage(
            {'type': 'appointment_reminder', 'action': 'end_call'},),
        isTrue,
      );
    });

    test('يرجع false للإشعارات المعلوماتية والفارغة', () {
      expect(
          FCMService.isCallRelatedMessage(
              {'type': 'appointment_reminder_patient'},),
          isFalse,);
      expect(
          FCMService.isCallRelatedMessage(
              {'type': 'appointment_booked_doctor'},),
          isFalse,);
      expect(FCMService.isCallRelatedMessage(<String, String>{}), isFalse);
      expect(FCMService.isCallRelatedMessage({'type': null}), isFalse);
    });
  });

  group('FCMService.shouldRefreshOnResume', () {
    test('يرجع true عند أول عودة (لا مرجع سابق)', () {
      expect(FCMService.shouldRefreshOnResume(null, DateTime(2026, 9, 26, 12)), isTrue,);
    });
    test('يرجع false داخل أقل من 5 دقائق من آخر تجديد', () {
      final last = DateTime(2026, 9, 26, 12);
      expect(
        FCMService.shouldRefreshOnResume(last, last.add(const Duration(minutes: 4)),),
        isFalse,
      );
    });
    test('يرجع true بعد 5 دقائق أو أكثر', () {
      final last = DateTime(2026, 9, 26, 12);
      expect(
        FCMService.shouldRefreshOnResume(last, last.add(const Duration(minutes: 5)),),
        isTrue,
      );
    });
  });
}
