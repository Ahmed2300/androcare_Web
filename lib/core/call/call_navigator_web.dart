import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/web_video_call_screen.dart'
    deferred as web_call_screen;
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Pushes WebVideoCallScreen on Web environments (browsers).
Future<Map<String, dynamic>?> navigateToCallScreen(
  BuildContext context, {
  required AppointmentModel appointment,
  String? agoraToken,
  String? agoraChannelName,
  int? agoraUid,
  bool isDoctor = false,
  bool isTestCall = false,
  FirebaseAuth? firebaseAuth,
}) async {
  await web_call_screen.loadLibrary();
  if (!context.mounted) return null;
  if (getIt.isRegistered<WebCallCoordinator>()) {
    getIt<WebCallCoordinator>().setActiveCall(appointment.id, isOutgoing: isDoctor);
  }
  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute<Map<String, dynamic>>(
      builder: (context) => web_call_screen.WebVideoCallScreen(
        appointmentId: appointment.id,
        initialToken: agoraToken ?? appointment.agoraToken,
        initialChannel: agoraChannelName ?? appointment.agoraChannelName,
        initialUid: agoraUid ?? appointment.agoraUid,
        isDoctor: isDoctor,
        isTestCall: isTestCall,
      ),
    ),
  );
}
