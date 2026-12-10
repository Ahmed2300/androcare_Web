import 'package:elajtech/features/patient/consultation/presentation/screens/agora_video_call_screen.dart'
    deferred as agora_call_screen;
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Pushes native AgoraVideoCallScreen on Mobile (Android & iOS) and VM test environments.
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
  await agora_call_screen.loadLibrary();
  if (!context.mounted) return null;
  final callAppointment = appointment.copyWith(
    agoraToken: agoraToken ?? appointment.agoraToken,
    agoraChannelName: agoraChannelName ?? appointment.agoraChannelName,
    agoraUid: agoraUid ?? appointment.agoraUid,
    status: isDoctor ? AppointmentStatus.calling : AppointmentStatus.inProgress,
    callSessionActive: true,
  );

  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute<Map<String, dynamic>>(
      builder: (context) => agora_call_screen.AgoraVideoCallScreen(
        appointment: callAppointment,
        isTestCall: isTestCall,
        firebaseAuth: firebaseAuth,
      ),
    ),
  );
}
