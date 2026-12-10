import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter/foundation.dart';

/// المصدر الوحيد لحكم "انتهاء المكالمة" — مستخدم من WebCallSession وغطاء
/// الرنين الويبي (جولة 2: منع انحراف الشرطين عن بعضهما كما حدث مع 'calling').
/// ⚠️ ringing ليست نهائية: الموبايل يكتبها عند مجرد ظهور CallKit
/// (fcm_service.dart:139/:596) — الرنين الويبي يجب أن يستمر بعدها.
bool isTerminalCallStatus(String? callStatus) {
  const terminal = {'ended', 'declined', 'cancelled', 'missed'};
  return callStatus != null && terminal.contains(callStatus);
}

/// تحليل التوقيت الزمني من أنواع البيانات المختلفة (DateTime, String, int, Timestamp)
DateTime? parseCallTimestamp(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  if (raw is Timestamp) return raw.toDate();
  if (raw is String) return DateTime.tryParse(raw);
  if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
  return null;
}

/// يتحقق مما إذا كانت المكالمة حية وجارية الآن وليست مكالمة شبحية أو قديمة.
bool isLiveIncomingCall({
  required String? status,
  required String? callStatus,
  required bool? callSessionActive,
  required dynamic rawCallStartedAt,
  required dynamic rawCallEndedAt,
  int maxAgeSeconds = 120,
}) {
  if (callSessionActive != true) return false;

  final startedAt = parseCallTimestamp(rawCallStartedAt);
  final endedAt = parseCallTimestamp(rawCallEndedAt);

  // إذا وجد تاريخ انتهاء وتاريخ بدء وكلاهما محدد، وكان الانتهاء بعد البدء أو مساوياً له، فالمكالمة منتهية.
  // أما إذا كان البدء قيد المزامنة (startedAt == null) وجلسة الاتصال نشطة، أو البدء أحدث من الانتهاء، فهذا اتصال نشط.
  if (endedAt != null && startedAt != null) {
    if (!startedAt.isAfter(endedAt)) {
      return false;
    }
  }

  if (isTerminalCallStatus(status) || isTerminalCallStatus(callStatus)) return false;
  if (status == 'completed' || status == 'cancelled' || status == 'declined' || status == 'missed') return false;
  if (callStatus == 'patient_answered' || callStatus == 'in_progress' || status == 'in_progress') return false;
  if (status != 'calling' && callStatus != 'calling' && callStatus != 'ringing') return false;

  // إذا كانت المكالمة نشطة وبدأت للتو لكن السيرفر لم يزامن التاريخ بعد، نعتبرها حية
  if (startedAt == null) return true;

  final ageSeconds = DateTime.now().difference(startedAt).inSeconds;
  // التسامح مع فارق التوقيت بين أجهزة العملاء وسيرفر جوجل حتى -30 ثانية
  return ageSeconds >= -60 && ageSeconds <= maxAgeSeconds;
}

/// يتحقق مما إذا كان الموعد لديه مكالمة جارية ونشطة بالفعل (بعد القبول) لإعادة الاتصال التلقائي عند التحديث (Refresh).
bool isOngoingActiveCall({
  required String? status,
  required String? callStatus,
  required bool? callSessionActive,
  required dynamic rawCallStartedAt,
  required dynamic rawCallEndedAt,
  int maxDurationMinutes = 60,
}) {
  if (callSessionActive != true) return false;

  final startedAt = parseCallTimestamp(rawCallStartedAt);
  final endedAt = parseCallTimestamp(rawCallEndedAt);

  // التحقق النسبي بين وقت البدء والانتهاء
  if (endedAt != null && startedAt != null) {
    if (!startedAt.isAfter(endedAt)) {
      return false;
    }
  }

  if (isTerminalCallStatus(status) || isTerminalCallStatus(callStatus)) return false;
  if (status == 'completed' || status == 'cancelled' || status == 'declined' || status == 'missed') return false;

  // مكالمة تم قبولها وقيد الجلسة
  final isAnsweredOrInProgress = callStatus == 'patient_answered' ||
      callStatus == 'in_progress' ||
      status == 'in_progress';
  if (!isAnsweredOrInProgress) return false;

  if (startedAt == null) return true; // إذا لم يُسجل التوقيت بدقة نعتمد على callSessionActive النشط
  final ageMinutes = DateTime.now().difference(startedAt).inMinutes;
  return ageMinutes >= 0 && ageMinutes <= maxDurationMinutes;
}

/// يحدد ما إذا كان يجب استعادة شاشة المكالمة الواردة بناءً على حالة الموعد وإذن الانضمام.
///
/// Determines whether a pending incoming call screen should be restored for
/// [status] or active call flags ([hasFreshJoinAuthorization],
/// [hasAcceptedFromCallKit], [hasActiveNativeCall]).
bool shouldRestoreIncomingCall(
  AppointmentStatus status, {
  bool hasFreshJoinAuthorization = false,
  bool hasAcceptedFromCallKit = false,
  bool hasActiveNativeCall = false,
}) {
  if (hasFreshJoinAuthorization ||
      hasAcceptedFromCallKit ||
      hasActiveNativeCall) {
    if (kDebugMode) {
      debugPrint(
        '📞 [CallStatusUtils] shouldRestoreIncomingCall'
        ' | status=${status.name}'
        ' | hasFreshJoinAuthorization=$hasFreshJoinAuthorization'
        ' | hasAcceptedFromCallKit=$hasAcceptedFromCallKit'
        ' | hasActiveNativeCall=$hasActiveNativeCall'
        ' | decision=true',
      );
    }
    return true;
  }

  final shouldRestore =
      status == AppointmentStatus.calling ||
      status == AppointmentStatus.inProgress ||
      status == AppointmentStatus.confirmed ||
      status == AppointmentStatus.scheduled;

  if (kDebugMode) {
    debugPrint(
      '📞 [CallStatusUtils] shouldRestoreIncomingCall'
      ' | status=${status.name}'
      ' | hasFreshJoinAuthorization=$hasFreshJoinAuthorization'
      ' | hasAcceptedFromCallKit=$hasAcceptedFromCallKit'
      ' | hasActiveNativeCall=$hasActiveNativeCall'
      ' | decision=$shouldRestore',
    );
  }

  return shouldRestore;
}
