import 'dart:async';

import 'package:elajtech/core/call/call_navigator.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/agora_video_call_screen.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppointmentModel _buildTestAppointment({
  required String id,
  required AppointmentStatus status,
}) {
  return AppointmentModel(
    id: id,
    patientId: 'patient-456',
    patientName: 'أحمد',
    patientPhone: '+201000000000',
    doctorId: 'doctor-789',
    doctorName: 'د. محمد',
    specialization: 'Andrology',
    appointmentDate: DateTime.utc(2026, 10, 14),
    timeSlot: '02:30 PM',
    type: AppointmentType.video,
    status: status,
    fee: 300,
    createdAt: DateTime.utc(2026, 10, 14),
  );
}

void main() {
  group('CallNavigator Tests (Stub / VM)', () {
    testWidgets('navigateToCallScreen creates route with AgoraVideoCallScreen for patient', (tester) async {
      final appointment = _buildTestAppointment(
        id: 'appt-123',
        status: AppointmentStatus.scheduled,
      );

      Route<dynamic>? pushedRoute;
      final observer = _TestNavigatorObserver(
        onPushed: (route) => pushedRoute = route,
      );

      late BuildContext testContext;

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: Builder(
            builder: (context) {
              testContext = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );

      // Trigger navigation (observer captures the route synchronously)
      unawaited(
        navigateToCallScreen(
          testContext,
          appointment: appointment,
          agoraToken: 'test-token',
          agoraChannelName: 'test-channel',
          agoraUid: 12345,
        ),
      );

      expect(pushedRoute, isNotNull);
      expect(pushedRoute, isA<MaterialPageRoute<Map<String, dynamic>>>());

      final materialPageRoute = pushedRoute! as MaterialPageRoute<Map<String, dynamic>>;
      final widget = materialPageRoute.builder(testContext);

      expect(widget, isA<AgoraVideoCallScreen>());
      final callScreen = widget as AgoraVideoCallScreen;
      expect(callScreen.appointment.id, 'appt-123');
      expect(callScreen.appointment.agoraToken, 'test-token');
      expect(callScreen.appointment.agoraChannelName, 'test-channel');
      expect(callScreen.appointment.agoraUid, 12345);
      expect(callScreen.appointment.status, AppointmentStatus.inProgress);
      expect(callScreen.appointment.callSessionActive, isTrue);
    });

    testWidgets('navigateToCallScreen creates route with AgoraVideoCallScreen for doctor preserving status', (tester) async {
      final appointment = _buildTestAppointment(
        id: 'appt-doctor-1',
        status: AppointmentStatus.scheduled,
      );

      Route<dynamic>? pushedRoute;
      final observer = _TestNavigatorObserver(
        onPushed: (route) => pushedRoute = route,
      );

      late BuildContext testContext;

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [observer],
          home: Builder(
            builder: (context) {
              testContext = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );

      unawaited(
        navigateToCallScreen(
          testContext,
          appointment: appointment,
          agoraToken: 'doc-token',
          agoraChannelName: 'doc-channel',
          agoraUid: 99999,
          isDoctor: true,
          isTestCall: true,
        ),
      );

      expect(pushedRoute, isNotNull);
      final materialPageRoute = pushedRoute! as MaterialPageRoute<Map<String, dynamic>>;
      final widget = materialPageRoute.builder(testContext);

      expect(widget, isA<AgoraVideoCallScreen>());
      final callScreen = widget as AgoraVideoCallScreen;
      expect(callScreen.appointment.id, 'appt-doctor-1');
      expect(callScreen.appointment.agoraToken, 'doc-token');
      expect(callScreen.appointment.agoraChannelName, 'doc-channel');
      expect(callScreen.appointment.agoraUid, 99999);
      expect(callScreen.appointment.status, AppointmentStatus.scheduled);
      expect(callScreen.isTestCall, isTrue);
    });
  });
}

class _TestNavigatorObserver extends NavigatorObserver {
  _TestNavigatorObserver({required this.onPushed});

  final void Function(Route<dynamic> route) onPushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    onPushed(route);
  }
}
