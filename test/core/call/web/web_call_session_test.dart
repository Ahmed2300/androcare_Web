import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('انقطاع الاتصال أثناء المكالمة ينتقل لإعادة الاتصال ثم يعود joined', () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      );
    expect(s.phase, WebCallPhase.joined);
    s.onEngineEvent(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'DISCONNECTED',
      ),
    );
    expect(s.phase, WebCallPhase.reconnecting);
    s.onEngineEvent(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED',
      ),
    );
    expect(s.phase, WebCallPhase.joined);
  });

  test('مستند الموعد: انتهاء/رفض/إلغاء/فوات ينهي الجلسة بسبب محدد', () {
    for (final reason in ['ended', 'declined', 'cancelled', 'missed']) {
      final s = WebCallSession()
        ..onEngineEvent(
          const WebCallEngineEvent(
            type: WebCallEngineEventType.connectionStateChanged,
            connectionState: 'CONNECTED',
          ),
        )
        ..onAppointmentData({'callStatus': reason, 'callSessionActive': true});
      expect(s.phase, WebCallPhase.ended, reason: reason);
      expect(s.endReason, reason);
    }
  });

  test('patient_answered مع callSessionActive:false لا يقطع مبكراً', () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      )
      ..onAppointmentData({
        'callStatus': 'patient_answered',
        'callSessionActive': false,
      });
    expect(s.phase, WebCallPhase.joined);
  });

  test('callStatus:ended مع callSessionActive:false ينهي الجلسة', () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      )
      ..onAppointmentData({'callStatus': 'ended', 'callSessionActive': false});
    expect(s.phase, WebCallPhase.ended);
  });

  test('missed مع callSessionActive:true (مسار handleMissedCall) ينهي الجلسة',
      () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      )
      ..onAppointmentData({'callStatus': 'missed', 'callSessionActive': true});
    expect(s.phase, WebCallPhase.ended);
  });

  test('إلغاء الموعد أو إعادته إلى scheduled مع callSessionActive:false ينهي الجلسة', () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      )
      ..onAppointmentData({
        'status': 'scheduled',
        'callSessionActive': false,
      });
    expect(s.phase, WebCallPhase.ended);
    expect(s.endReason, 'cancelled');
  });

  test('وجود callEndedAt مع callSessionActive:false ينهي الجلسة بـ ended', () {
    final s = WebCallSession()
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      )
      ..onAppointmentData({
        'callEndedAt': '2026-10-19T14:00:00Z',
        'callSessionActive': false,
      });
    expect(s.phase, WebCallPhase.ended);
    expect(s.endReason, 'ended');
  });

  test('عزل القنوات: تجاهل تحديثات القنوات القديمة والمحافظة على الجلسة الحالية نشطة', () {
    final s = WebCallSession(expectedChannelName: 'channel_new')
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      );
    expect(s.phase, WebCallPhase.joined);

    // وصول لقطة كاش أو تحديث لقناة قديمة يجب تجاهله
    s.onAppointmentData({
      'agoraChannelName': 'channel_old',
      'callStatus': 'ended',
      'callSessionActive': false,
      'status': 'ended_pending_confirmation',
    });
    expect(s.phase, WebCallPhase.joined);

    // وصول تحديث يخص القناة الحالية
    s.onAppointmentData({
      'agoraChannelName': 'channel_new',
      'callStatus': 'ended',
      'callSessionActive': false,
    });
    expect(s.phase, WebCallPhase.ended);
  });

  test('إعادة الاتصال (Redial): إذا كان callStartedAt أحدث من callEndedAt، لا تنتهي المكالمة', () {
    final s = WebCallSession(expectedChannelName: 'channel_redial')
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      );
    expect(s.phase, WebCallPhase.joined);

    // وصول مستند يحتوي على تاريخ انتهاء قديم وتاريخ بدء جديد
    s.onAppointmentData({
      'agoraChannelName': 'channel_redial',
      'callStatus': 'ended',
      'callStartedAt': '2026-10-27T21:05:00Z',
      'callEndedAt': '2026-10-27T21:00:00Z',
      'callSessionActive': true,
    });
    expect(s.phase, WebCallPhase.joined);

    // انتهاء فعلي لاحق بعد تاريخ البدء
    s.onAppointmentData({
      'agoraChannelName': 'channel_redial',
      'callStatus': 'ended',
      'callStartedAt': '2026-10-27T21:05:00Z',
      'callEndedAt': '2026-10-27T21:10:00Z',
      'callSessionActive': false,
    });
    expect(s.phase, WebCallPhase.ended);
    expect(s.endReason, 'ended');
  });

  test('عزل القنوات: تجاهل تحديثات الكاش التي لا تحمل اسم قناة (null) والمحافظة على الجلسة الحالية نشطة', () {
    final s = WebCallSession(expectedChannelName: 'channel_new')
      ..onEngineEvent(
        const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED',
        ),
      );
    expect(s.phase, WebCallPhase.joined);

    // وصول لقطة كاش لا تحتوي على اسم القناة
    s.onAppointmentData({
      'callSessionActive': false,
      'status': 'scheduled',
      'callEndReason': 'cancelled_before_answer',
    });
    expect(s.phase, WebCallPhase.joined);
    expect(s.endReason, isNull);
  });
}
