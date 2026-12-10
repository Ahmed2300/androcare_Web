import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الحالات النهائية فقط: ended/declined/cancelled/missed', () {
    for (final t in ['ended', 'declined', 'cancelled', 'missed']) {
      expect(isTerminalCallStatus(t), isTrue, reason: t);
    }
  });

  test(
      'ringing وcalling وpatient_answered وnull ليست نهائية (P0 جولة 2: '
      'الموبايل يكتب ringing عند وصول الدفع — fcm_service.dart:139/:596)', () {
    for (final t in ['ringing', 'calling', 'patient_answered', null, '']) {
      expect(isTerminalCallStatus(t), isFalse, reason: '$t');
    }
  });

  group('isLiveIncomingCall', () {
    final now = DateTime.now();

    test('مكالمة نشطة حديثة ترن بشكل صحيح', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 15)),
          rawCallEndedAt: null,
        ),
        isTrue,
      );
    });

    test('تسامح فارق التوقيت (Clock Skew) عندما يكون توقيت الجهاز متأخراً عن السيرفر', () {
      // توقيت السيرفر في المستقبل بالنسبة لجهاز المريض بـ 10 ثوانٍ
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: now.add(const Duration(seconds: 10)),
          rawCallEndedAt: null,
        ),
        isTrue,
      );
    });

    test('تسامح التوقيت الأولي غير المتزامن (null timestamp) قبل حسم السيرفر', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: null,
          rawCallEndedAt: null,
        ),
        isTrue,
      );
    });

    test('مكالمة قديمة (أكبر من 120 ثانية) تُرفض ولا ترن', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 130)),
          rawCallEndedAt: null,
        ),
        isFalse,
      );
    });

    test('مكالمة منتهية بوجود callEndedAt تُرفض فوراً', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 10)),
          rawCallEndedAt: now.subtract(const Duration(seconds: 5)),
        ),
        isFalse,
      );
    });

    test('إعادة اتصال بعد مكالمة منتهية (startedAt أحدث من endedAt) تُقبل كرنين حي', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 2)),
          rawCallEndedAt: now.subtract(const Duration(seconds: 40)),
        ),
        isTrue,
      );
    });

    test('إعادة اتصال وقيد مزامنة وقت البدء (startedAt == null مع وجود endedAt قديم) تُقبل كرنين حي', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: true,
          rawCallStartedAt: null,
          rawCallEndedAt: now.subtract(const Duration(seconds: 40)),
        ),
        isTrue,
      );
    });

    test('مكالمة تمت الإجابة عليها أو قيد الجلسة لا ترن كرنين جديد', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'patient_answered',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 10)),
          rawCallEndedAt: null,
        ),
        isFalse,
      );

      expect(
        isLiveIncomingCall(
          status: 'in_progress',
          callStatus: 'in_progress',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(seconds: 10)),
          rawCallEndedAt: null,
        ),
        isFalse,
      );
    });

    test('حالة نهائية للموعد (completed/cancelled/declined/missed) تُرفض', () {
      for (final s in ['completed', 'cancelled', 'declined', 'missed']) {
        expect(
          isLiveIncomingCall(
            status: s,
            callStatus: 'calling',
            callSessionActive: true,
            rawCallStartedAt: now.subtract(const Duration(seconds: 10)),
            rawCallEndedAt: null,
          ),
          isFalse,
          reason: 'status=$s',
        );
      }
    });

    test('جلسة غير نشطة callSessionActive=false تُرفض', () {
      expect(
        isLiveIncomingCall(
          status: 'calling',
          callStatus: 'calling',
          callSessionActive: false,
          rawCallStartedAt: now.subtract(const Duration(seconds: 10)),
          rawCallEndedAt: null,
        ),
        isFalse,
      );
    });
  });

  group('isOngoingActiveCall', () {
    final now = DateTime.now();

    test('مكالمة جارية مقبولة تُقبل لإعادة الاتصال التلقائي عند التحديث', () {
      expect(
        isOngoingActiveCall(
          status: 'confirmed',
          callStatus: 'patient_answered',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(minutes: 5)),
          rawCallEndedAt: null,
        ),
        isTrue,
      );
    });

    test('مكالمة منتهية بوجود callEndedAt تُرفض', () {
      expect(
        isOngoingActiveCall(
          status: 'confirmed',
          callStatus: 'patient_answered',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(minutes: 10)),
          rawCallEndedAt: now.subtract(const Duration(minutes: 1)),
        ),
        isFalse,
      );
    });

    test('مكالمة بحالة نهائية (ended) تُرفض', () {
      expect(
        isOngoingActiveCall(
          status: 'confirmed',
          callStatus: 'ended',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(minutes: 5)),
          rawCallEndedAt: null,
        ),
        isFalse,
      );
    });

    test('إعادة اتصال جارية بعد انتهاء سابق (startedAt أحدث من endedAt) تُقبل كجلسة نشطة', () {
      expect(
        isOngoingActiveCall(
          status: 'in_progress',
          callStatus: 'in_progress',
          callSessionActive: true,
          rawCallStartedAt: now.subtract(const Duration(minutes: 2)),
          rawCallEndedAt: now.subtract(const Duration(minutes: 10)),
        ),
        isTrue,
      );
    });
  });
}
