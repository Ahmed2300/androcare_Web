import 'package:meta/meta.dart';
/// Engine to resolve call termination, disconnection, and reconnection reasons
/// into user-friendly UI decisions and localized messages.
///
/// This is a pure Dart logic file with zero Flutter/Firebase dependencies,
/// making it completely unit testable across Web and Mobile.

enum CallEndAgoraEvent {
  none,
  userOfflineQuit,
  userOfflineDropped,
  connectionReconnecting,
  connectionInterrupted,
  connectionFailed,
  tokenExpired,
  tokenWillExpire,
}

enum CallEndReason {
  endedByUser,
  declined,
  missed,
  cancelledBeforeAnswer,
  connectionLost,
  tokenExpired,
  systemTimeout,
  unknown,
}

enum CallEndUiAction {
  none,
  showReconnectingBanner,
  waitingForRemote,
  endCall,
  renewToken,
}

@immutable
class CallEndDecision {
  const CallEndDecision({
    required this.action,
    required this.reason,
    required this.title,
    required this.message,
    this.canRedial = false,
    this.gracePeriodRemaining,
  });

  final CallEndUiAction action;
  final CallEndReason reason;
  final String title;
  final String message;
  final bool canRedial;
  final Duration? gracePeriodRemaining;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CallEndDecision &&
          runtimeType == other.runtimeType &&
          action == other.action &&
          reason == other.reason &&
          title == other.title &&
          message == other.message &&
          canRedial == other.canRedial;

  @override
  int get hashCode => Object.hash(action, reason, title, message, canRedial);

  @override
  String toString() =>
      'CallEndDecision(action: $action, reason: $reason, title: $title, canRedial: $canRedial)';
}

/// Parses raw Firestore reason strings into [CallEndReason].
CallEndReason parseCallEndReason(String? raw) {
  switch (raw) {
    case 'ended_by_user':
      return CallEndReason.endedByUser;
    case 'declined':
      return CallEndReason.declined;
    case 'missed':
      return CallEndReason.missed;
    case 'cancelled_before_answer':
    case 'cancelled':
      return CallEndReason.cancelledBeforeAnswer;
    case 'connection_lost':
      return CallEndReason.connectionLost;
    case 'token_expired':
      return CallEndReason.tokenExpired;
    case 'system_timeout':
      return CallEndReason.systemTimeout;
    default:
      return CallEndReason.unknown;
  }
}

/// Converts [CallEndReason] back to standard Firestore storage string.
String callEndReasonToString(CallEndReason reason) {
  switch (reason) {
    case CallEndReason.endedByUser:
      return 'ended_by_user';
    case CallEndReason.declined:
      return 'declined';
    case CallEndReason.missed:
      return 'missed';
    case CallEndReason.cancelledBeforeAnswer:
      return 'cancelled_before_answer';
    case CallEndReason.connectionLost:
      return 'connection_lost';
    case CallEndReason.tokenExpired:
      return 'token_expired';
    case CallEndReason.systemTimeout:
      return 'system_timeout';
    case CallEndReason.unknown:
      return 'ended_by_user';
  }
}

/// Evaluates the combined Agora event, Firestore state, and timing
/// to produce a deterministic, user-friendly UI decision.
CallEndDecision resolveCallEndState({
  CallEndAgoraEvent agoraEvent = CallEndAgoraEvent.none,
  String? firestoreEndReason,
  String? firestoreEndedBy, // 'doctor' | 'patient' | 'system'
  bool isCurrentUserDoctor = false,
  Duration? elapsedSinceUserDropped,
  Duration callDuration = Duration.zero,
  Duration maxDroppedGracePeriod = const Duration(seconds: 45),
}) {
  final parsedFirestoreReason = firestoreEndReason != null
      ? parseCallEndReason(firestoreEndReason)
      : null;

  // 1. Token renewal triggers (non-fatal, request new token)
  if (agoraEvent == CallEndAgoraEvent.tokenWillExpire) {
    return const CallEndDecision(
      action: CallEndUiAction.renewToken,
      reason: CallEndReason.tokenExpired,
      title: 'تجديد الجلسة',
      message: 'جاري تحديث رمز الاتصال الآمن...',
    );
  }

  // 2. Explicit Firestore end reason takes highest priority when call is terminating
  if (parsedFirestoreReason != null &&
      parsedFirestoreReason != CallEndReason.unknown) {
    return _buildDecisionForReason(
      reason: parsedFirestoreReason,
      endedBy: firestoreEndedBy,
      isCurrentUserDoctor: isCurrentUserDoctor,
      callDuration: callDuration,
    );
  }

  // 3. Local connection problems (temporary / weak connection)
  if (agoraEvent == CallEndAgoraEvent.connectionReconnecting ||
      agoraEvent == CallEndAgoraEvent.connectionInterrupted) {
    return const CallEndDecision(
      action: CallEndUiAction.showReconnectingBanner,
      reason: CallEndReason.connectionLost,
      title: 'إعادة الاتصال',
      message: 'اتصالك بالإنترنت ضعيف، جاري إعادة المحاولة...',
    );
  }

  // 4. Fatal local connection failure
  if (agoraEvent == CallEndAgoraEvent.connectionFailed) {
    return const CallEndDecision(
      action: CallEndUiAction.endCall,
      reason: CallEndReason.connectionLost,
      title: 'انقطع الاتصال',
      message: 'تعذر الاتصال بالخادم. يرجى التحقق من اتصال الإنترنت.',
      canRedial: true,
    );
  }

  // 5. Fatal token expiration
  if (agoraEvent == CallEndAgoraEvent.tokenExpired) {
    return const CallEndDecision(
      action: CallEndUiAction.endCall,
      reason: CallEndReason.tokenExpired,
      title: 'انتهت الجلسة',
      message: 'انتهت صلاحية جلسة الاتصال الآمنة.',
      canRedial: true,
    );
  }

  // 6. Remote user voluntarily left the room (userOfflineQuit)
  if (agoraEvent == CallEndAgoraEvent.userOfflineQuit) {
    final otherPartyLabel = isCurrentUserDoctor ? 'المريض' : 'الطبيب';
    return CallEndDecision(
      action: CallEndUiAction.endCall,
      reason: CallEndReason.endedByUser,
      title: 'انتهت المكالمة',
      message: 'أنهى $otherPartyLabel المكالمة.',
      canRedial: true,
    );
  }

  // 7. Remote user dropped unexpectedly (network timeout / dropped)
  if (agoraEvent == CallEndAgoraEvent.userOfflineDropped) {
    final elapsed = elapsedSinceUserDropped ?? Duration.zero;

    // Grace period check: wait for reconnection or Firestore update
    if (elapsed < maxDroppedGracePeriod) {
      final remaining = maxDroppedGracePeriod - elapsed;
      return CallEndDecision(
        action: CallEndUiAction.waitingForRemote,
        reason: CallEndReason.connectionLost,
        title: 'جاري الانتظار',
        message: 'انقطع اتصال الطرف الآخر، جاري انتظار عودته...',
        gracePeriodRemaining: remaining,
        );
    } else {
      // Grace period expired without reconnection
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.connectionLost,
        title: 'انقطع الاتصال',
        message: 'انقطع الاتصال بالشبكة لتعذر الوصول للطرف الآخر.',
        canRedial: true,
      );
    }
  }

  // Default neutral state
  return const CallEndDecision(
    action: CallEndUiAction.none,
    reason: CallEndReason.unknown,
    title: '',
    message: '',
  );
}

CallEndDecision _buildDecisionForReason({
  required CallEndReason reason,
  required String? endedBy,
  required bool isCurrentUserDoctor,
  required Duration callDuration,
}) {
  switch (reason) {
    case CallEndReason.endedByUser:
      final endedByOther = (isCurrentUserDoctor && endedBy == 'patient') ||
          (!isCurrentUserDoctor && endedBy == 'doctor');
      final otherPartyLabel = isCurrentUserDoctor ? 'المريض' : 'الطبيب';

      final message = endedByOther
          ? 'أنهى $otherPartyLabel المكالمة.'
          : (callDuration.inSeconds > 0
              ? 'تم إنهاء الاستشارة بنجاح.'
              : 'تم إنهاء المكالمة.');

      return CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.endedByUser,
        title: 'انتهت المكالمة',
        message: message,
        canRedial: isCurrentUserDoctor,
      );

    case CallEndReason.declined:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.declined,
        title: 'تم رفض المكالمة',
        message: 'اعتذر الطرف الآخر عن استقبال المكالمة حالياً.',
        canRedial: true,
      );

    case CallEndReason.missed:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.missed,
        title: 'مكالمة فائتة',
        message: 'لم يتم الرد على المكالمة في الوقت المحدد.',
        canRedial: true,
      );

    case CallEndReason.cancelledBeforeAnswer:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.cancelledBeforeAnswer,
        title: 'تم إلغاء المكالمة',
        message: 'تم إلغاء طلب المكالمة من قِبل الطبيب قبل الرد.',
        );

    case CallEndReason.connectionLost:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.connectionLost,
        title: 'انقطع الاتصال',
        message: 'انقطع الاتصال بالشبكة لتعذر الوصول للطرف الآخر.',
        canRedial: true,
      );

    case CallEndReason.tokenExpired:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.tokenExpired,
        title: 'انتهت الجلسة',
        message: 'انتهت صلاحية جلسة الاتصال الآمنة.',
        canRedial: true,
      );

    case CallEndReason.systemTimeout:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.systemTimeout,
        title: 'انتهى وقت المكالمة',
        message: 'انتهى الوقت المحدد لجلسة الاتصال الطبية.',
        canRedial: true,
      );

    case CallEndReason.unknown:
      return const CallEndDecision(
        action: CallEndUiAction.endCall,
        reason: CallEndReason.unknown,
        title: 'انتهت المكالمة',
        message: 'تم إنهاء الجلسة.',
        canRedial: true,
      );
  }
}
