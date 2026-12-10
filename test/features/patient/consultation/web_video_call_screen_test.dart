@TestOn('browser')
library;

import 'dart:async';

import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/web_video_call_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeEngine implements WebCallEngine {
  final StreamController<WebCallEngineEvent> eventsController =
      StreamController<WebCallEngineEvent>.broadcast();

  @override
  Stream<WebCallEngineEvent> get events => eventsController.stream;
  @override
  String get connectionState => 'CONNECTED';

  @override
  Future<void> ensureSdkLoaded() async {}
  @override
  Future<void> join({
    required String appId,
    required String token,
    required String channel,
    required int uid,
  }) async {
    eventsController.add(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED',
      ),
    );
  }

  @override
  Future<void> publishLocalTracks({
    required String localContainerId,
    Object? localContainer,
  }) async {}
  @override
  Future<void> playRemoteVideo(int uid, {Object? container}) async {}
  @override
  Future<void> playLocalVideo({Object? container}) async {}
  @override
  Future<void> setMicMuted(bool muted) async {}
  @override
  Future<void> setCameraEnabled(bool enabled) async {}
  @override
  Future<void> renewToken(String token) async {}
  @override
  Future<void> leave() async {}
  @override
  Future<void> dispose() async => eventsController.close();
}

void main() {
  testWidgets('الشاشة تدخل joined عند CONNECTED وتعرض أدوات التحكم', (
    tester,
  ) async {
    final engine = _FakeEngine();
    await tester.pumpWidget(
      MaterialApp(
        home: WebVideoCallScreen(
          appointmentId: 'test-appt',
          engine: engine,
          session: WebCallSession(),
        ),
      ),
    );
    engine.eventsController.add(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web-call-controls')), findsOneWidget);
    expect(find.byKey(const Key('web-call-mic')), findsOneWidget);
    expect(find.byKey(const Key('web-call-cam')), findsOneWidget);
    expect(find.byKey(const Key('web-call-end')), findsOneWidget);
  });

  testWidgets('انقطاع الاتصال يعرض غطاء إعادة الاتصال', (tester) async {
    final engine = _FakeEngine();
    await tester.pumpWidget(
      MaterialApp(
        home: WebVideoCallScreen(
          appointmentId: 'test-appt',
          engine: engine,
          session: WebCallSession(),
        ),
      ),
    );
    engine.eventsController.add(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED',
      ),
    );
    await tester.pumpAndSettle();
    engine.eventsController.add(
      const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'DISCONNECTED',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('جارٍ إعادة الاتصال… ابقَ على المكالمة'), findsOneWidget);
  });
}
