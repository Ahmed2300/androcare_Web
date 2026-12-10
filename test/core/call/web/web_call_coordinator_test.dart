import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingRouter implements WebCallRouter {
  final List<String> pushed = [];
  final List<String> errors = [];
  int dismissed = 0;

  @override
  void showRing({required Map<String, dynamic> callData}) =>
      pushed.add('ring:${callData['appointmentId']}');

  @override
  void openCallScreen({
    required String appointmentId,
    String? initialToken,
    String? initialChannel,
    int? initialUid,
  }) =>
      pushed.add('call:$appointmentId');

  @override
  void dismissRing() => dismissed++;

  @override
  void showCallError(String message) => errors.add(message);
}

void main() {
  test('incoming_call بقناة جديدة لنفس الموعد يعيد إظهار الرنين (redial)', () {
    final router = _RecordingRouter();
    WebCallCoordinator.forTest(router: router)
      ..handleFcmData({
        'type': 'incoming_call',
        'appointmentId': 'a1',
        'channelName': 'channel_1',
      })
      ..handleFcmData({
        'type': 'incoming_call',
        'appointmentId': 'a1',
        'channelName': 'channel_2',
      });
    expect(router.pushed, ['ring:a1', 'ring:a1']);
  });

  test('incoming_call يرن مرة واحدة لكل موعد ويهمل التكرار', () async {
    final router = _RecordingRouter();
    WebCallCoordinator.forTest(router: router)
      ..handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'})
      ..handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'});
    expect(router.pushed, ['ring:a1']);
  });

  test('call_ended/cancel_call يمسحان الرنين ويزرعان آخر حدث للشاشة', () async {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router);
    Map<String, dynamic>? last;
    c.callEvents.listen((e) => last = e);
    c
      ..handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'})
      ..handleSwMessage({
        'kind': 'call_event',
        'data': {
          'type': 'call_ended',
          'appointmentId': 'a1',
          'action': 'end_call',
        },
      });
    // بث broadcast يسلّم أحداثه في microtask — لا فحص متزامن
    await Future<void>.delayed(Duration.zero);
    expect(router.dismissed, 1);
    expect(last, isNotNull);
    expect(last!['type'], 'call_ended');
  });

  test('missed_call يُتجاهل هنا (SW يعرضه إشعاراً عادياً)', () {
    final router = _RecordingRouter();
    WebCallCoordinator.forTest(router: router)
        .handleFcmData({'type': 'missed_call', 'appointmentId': 'a1'});
    expect(router.pushed, isEmpty);
  });

  test('رسالة SW بلا بيانات كاملة لا تُسقط المنسق', () {
    final router = _RecordingRouter();
    WebCallCoordinator.forTest(router: router)
      ..handleSwMessage({'kind': 'call_event'})
      ..handleSwMessage({'kind': 'other'});
    expect(router.pushed, isEmpty);
  });

  test('تجاهل أي مكالمة واردة جديدة إذا كان المستخدم في مكالمة نشطة بالفعل', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router)
      ..setActiveCall('active_appt');
    expect(c.isCallActive, isTrue);
    expect(c.activeCallId, 'active_appt');

    // محاولة رنين جديد لموعد آخر
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'other_appt'});
    expect(router.pushed, isEmpty);

    // إنهاء المكالمة النشطة
    c.clearActiveCall('active_appt');
    expect(c.isCallActive, isFalse);
    expect(c.activeCallId, isNull);

    // الآن يُسمح بالرنين
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'other_appt'});
    expect(router.pushed, ['ring:other_appt']);
  });

  test('إعادة اتصال لنفس الموعد النشط (redial) تعيد إظهار الرنين', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router)
      ..setActiveCall('appt_1');
    expect(c.isCallActive, isTrue);

    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'appt_1'});
    expect(router.pushed, ['ring:appt_1']);
    expect(c.activeCallId, isNull);
  });

  test('حجب الرنين للمكالمة الصادرة: عندما يكون المستخدم هو المتصل (طبيب) لا يرن متصفحه', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router)
      ..setActiveCall('doctor_appt', isOutgoing: true);
    expect(c.isCallActive, isTrue);
    expect(c.isOutgoingCall, isTrue);

    // وصول إشعار incoming_call لمكالمة الطبيب الصادرة
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'doctor_appt'});
    // يجب ألا يظهر أي رنين أبداً للطبيب المتصل
    expect(router.pushed, isEmpty);
    expect(c.activeCallId, 'doctor_appt');
  });

  test('حجب الرنين إذا كان معرف المستخدم الحالي يطابق doctorId أو callerId', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(
      router: router,
      currentUserIdGetter: () => 'doc_123',
    );

    c.handleFcmData({
      'type': 'incoming_call',
      'appointmentId': 'appt_99',
      'doctorId': 'doc_123',
    });
    expect(router.pushed, isEmpty);

    c.handleFcmData({
      'type': 'incoming_call',
      'appointmentId': 'appt_100',
      'callerId': 'doc_123',
    });
    expect(router.pushed, isEmpty);

    // إذا كان المريض هو المتلقي (معرف مختلف)، يرن بنجاح
    c.handleFcmData({
      'type': 'incoming_call',
      'appointmentId': 'appt_101',
      'doctorId': 'other_doc',
    });
    expect(router.pushed, ['ring:appt_101']);
  });
}
