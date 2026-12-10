import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';

import 'package:elajtech/core/services/agora_models.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';

/// Factory that builds the [RtcEngineEventHandler] for `AgoraService`.
///
/// All mutable state is accessed via closures to keep this file
/// free of direct coupling to AgoraService internals.
RtcEngineEventHandler buildAgoraEventHandler({
  required StreamController<AgoraEvent> eventController,
  required void Function(int? uid) onLocalUidSet,
  required void Function() onLeaveChannelClearState,
  required Set<int> remoteUsers,
  required String? Function() getCurrentChannel,
  required String? Function() getCurrentAppointmentId,
  required String? Function() getCurrentUserId,
  required CallMonitoringService callMonitoringService,
}) {
  return RtcEngineEventHandler(
    // عند الانضمام للقناة بنجاح
    onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
      if (kDebugMode) debugPrint('✅ Joined channel: ${connection.channelId}');
      onLocalUidSet(connection.localUid);
      eventController.add(
        AgoraEvent(
          type: AgoraEventType.joinedChannel,
          channelId: connection.channelId,
          uid: connection.localUid,
        ),
      );
    },

    // عند انضمام مستخدم بعيد
    onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
      if (kDebugMode) debugPrint('👤 Remote user joined: $remoteUid');
      remoteUsers.add(remoteUid);
      eventController.add(
        AgoraEvent(
          type: AgoraEventType.userJoined,
          channelId: connection.channelId,
          uid: remoteUid,
        ),
      );
    },

    // عند مغادرة مستخدم بعيد
    onUserOffline:
        (
          RtcConnection connection,
          int remoteUid,
          UserOfflineReasonType reason,
        ) {
          if (kDebugMode) {
            debugPrint('👤 Remote user left: $remoteUid (reason: $reason)');
          }
          remoteUsers.remove(remoteUid);
          eventController.add(
            AgoraEvent(
              type: AgoraEventType.userLeft,
              channelId: connection.channelId,
              uid: remoteUid,
              isDropped: reason == UserOfflineReasonType.userOfflineDropped,
            ),
          );
        },

    // عند حدوث خطأ
    onError: (ErrorCodeType err, String msg) {
      if (kDebugMode) debugPrint('❌ Agora error: $err - $msg');

      // ✅ معالجة انتهاء صلاحية التوكن (error code 109)
      // Token expired mid-call — emit a dedicated event so the UI can
      // request a fresh token via VideoConsultationService.patientJoinCall()
      if (err == ErrorCodeType.errTokenExpired) {
        if (kDebugMode) {
          debugPrint(
            '⚠️ [AgoraService] Token expired — emitting tokenExpired event',
          );
        }
        eventController.add(
          AgoraEvent(
            type: AgoraEventType.tokenExpired,
            channelId: getCurrentChannel(),
          ),
        );
        return;
      }

      eventController.add(
        AgoraEvent(
          type: AgoraEventType.error,
          error: msg,
        ),
      );
    },

    // ✅ تجديد التوكن الاستباقي (Preemptive token renewal)
    onTokenPrivilegeWillExpire: (connection, token) {
      if (kDebugMode) {
        debugPrint('⚠️ [AgoraService] Token will expire soon! Requesting renewal...');
      }
      eventController.add(
        AgoraEvent(
          type: AgoraEventType.tokenPrivilegeWillExpire,
          channelId: connection.channelId,
        ),
      );
    },

    // ✅ مؤشرات جودة الشبكة (Network Quality Indicators)
    onNetworkQuality: (connection, remoteUid, txQuality, rxQuality) {
      eventController.add(
        AgoraEvent(
          type: AgoraEventType.networkQuality,
          channelId: connection.channelId,
          uid: remoteUid,
          txQuality: txQuality,
          rxQuality: rxQuality,
        ),
      );
    },

    // عند مغادرة القناة
    onLeaveChannel: (RtcConnection connection, RtcStats stats) {
      if (kDebugMode) debugPrint('📴 Left channel: ${connection.channelId}');
      onLeaveChannelClearState();
      remoteUsers.clear();
      onLocalUidSet(null);
      eventController.add(
        AgoraEvent(
          type: AgoraEventType.leftChannel,
          channelId: connection.channelId,
        ),
      );
    },

    // عند تغيير حالة الاتصال
    onConnectionStateChanged:
        (
          RtcConnection connection,
          ConnectionStateType state,
          ConnectionChangedReasonType reason,
        ) async {
          if (kDebugMode) {
            debugPrint('🔌 Connection state: $state (reason: $reason)');
          }
          eventController.add(
            AgoraEvent(
              type: AgoraEventType.connectionStateChanged,
              connectionState: state,
            ),
          );

          // تسجيل فشل الاتصال إذا حدث
          final currentAppointmentId = getCurrentAppointmentId();
          final currentUserId = getCurrentUserId();
          if ((state == ConnectionStateType.connectionStateFailed ||
                  state ==
                      ConnectionStateType.connectionStateDisconnected) &&
              currentAppointmentId != null &&
              currentUserId != null) {
            await callMonitoringService.logConnectionFailure(
              appointmentId: currentAppointmentId,
              userId: currentUserId,
              reason: 'Connection state: $state, Reason: $reason',
              metadata: {
                'connectionState': state.toString(),
                'connectionReason': reason.toString(),
              },
            );
          }
        },

    // عند تغيير حالة الفيديو المحلي
    onLocalVideoStateChanged:
        (
          VideoSourceType source,
          LocalVideoStreamState state,
          LocalVideoStreamReason reason,
        ) async {
          if (kDebugMode) {
            debugPrint('📹 Local video state: $state (reason: $reason)');
          }

          // تسجيل أخطاء الكاميرا
          final currentAppointmentId = getCurrentAppointmentId();
          final currentUserId = getCurrentUserId();
          if (state == LocalVideoStreamState.localVideoStreamStateFailed &&
              currentAppointmentId != null &&
              currentUserId != null) {
            await callMonitoringService.logMediaDeviceError(
              appointmentId: currentAppointmentId,
              userId: currentUserId,
              deviceType: 'camera',
              errorMessage: 'Camera failed: $reason',
            );
          }
        },

    // عند تغيير حالة الصوت المحلي
    onLocalAudioStateChanged:
        (
          RtcConnection connection,
          LocalAudioStreamState state,
          LocalAudioStreamReason reason,
        ) async {
          if (kDebugMode) {
            debugPrint('🎤 Local audio state: $state (reason: $reason)');
          }

          // تسجيل أخطاء الميكروفون
          final currentAppointmentId = getCurrentAppointmentId();
          final currentUserId = getCurrentUserId();
          if (state == LocalAudioStreamState.localAudioStreamStateFailed &&
              currentAppointmentId != null &&
              currentUserId != null) {
            await callMonitoringService.logMediaDeviceError(
              appointmentId: currentAppointmentId,
              userId: currentUserId,
              deviceType: 'microphone',
              errorMessage: 'Microphone failed: $reason',
            );
          }
        },
  );
}
