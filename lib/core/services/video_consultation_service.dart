import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/errors/exceptions.dart';
import 'package:elajtech/features/user/domain/usecases/validate_patient_fcm_token_usecase.dart';

/// Video Consultation Service - خدمة الاستشارات المرئية
/// Video consultation management service for the elajtech telemedicine platform.
///
/// **Responsibilities / المسؤوليات:**
/// - Initiating video calls from doctor's side / بدء مكالمة الفيديو من جانب الطبيب
/// - Calling Cloud Function to create Agora token / استدعاء Cloud Function لإنشاء Agora token
/// - Sending VoIP notification to patient / إرسال VoIP notification للمريض
/// - Returning Agora credentials for doctor to join / إرجاع بيانات Agora للطبيب للانضمام
/// - Managing consultation session state / إدارة حالة جلسة الاستشارة
/// - Integrating with Agora RTC engine for real-time video streaming / التكامل مع محرك Agora RTC للبث المباشر
///
/// **Security / الأمان:**
/// - No sensitive data stored in the app / لا يتم تخزين أي بيانات سرية في التطبيق
/// - Agora tokens generated server-side only (short-lived) / يتم توليد Agora token من الخادم فقط (قصير الأمد)
/// - Lazy initialization of Firebase Functions instance / التهيئة الكسولة لنسخة Firebase Functions
///
/// **Usage Example:**
/// ```dart
/// final service = getIt<VideoConsultationService>();
///
/// // Start a video consultation
/// final result = await service.startVideoCall(
///   appointmentId: 'apt_123',
///   doctorId: 'doc_456',
/// );
///
/// if (result.success) {
///   // Join Agora channel with returned credentials
///   await agoraEngine.joinChannel(
///     token: result.agoraToken!,
///     channelId: result.agoraChannelName!,
///     uid: result.agoraUid!,
///   );
/// } else {
///   print('Error: ${result.error}');
/// }
/// ```
///
/// **Cloud Functions Integration:**
/// - Region: 'europe-west1'
/// - Function: 'startAgoraCall'
/// - Returns: Agora channel credentials and token
///
/// **Integration Points:**
/// - Works with AgoraService for video streaming
/// - Triggers VoIP notifications via Cloud Functions
/// - Updates appointment status in Firestore
/// - Logs call events via CallMonitoringService
///
/// @see AgoraService for video engine integration
/// @see CallMonitoringService for event logging
/// @see StartCallResult for return value structure
@lazySingleton
class VideoConsultationService {
  /// Injected via DI in normal app flow.
  /// Nullable to support background-isolate instantiation (FCMService handler),
  /// where GetIt is not available and startVideoCall is never called.
  VideoConsultationService([this._validateFcmToken]);

  final ValidatePatientFcmTokenUseCase? _validateFcmToken;

  /// Lazy-initialized FirebaseFunctions instance
  /// تأخير التهيئة لضمان أن Firebase App جاهز قبل استخدام الدوال السحابية
  FirebaseFunctions? _functionsInstance;

  /// Getter for FirebaseFunctions instance with lazy initialization
  /// يتم إنشاء النسخة فقط عند أول استخدام فعلي
  FirebaseFunctions get _functions {
    _functionsInstance ??= FirebaseFunctions.instanceFor(
      region: 'europe-west1',
    );
    return _functionsInstance!;
  }

  Future<User?> _ensureAuthenticatedUser() async {
    var user = FirebaseAuth.instance.currentUser;
    user ??= await FirebaseAuth.instance
        .authStateChanges()
        .firstWhere((candidate) => candidate != null)
        .timeout(const Duration(seconds: 10));

    await user?.getIdToken(true);
    return user;
  }

  /// Starts a video call consultation session.
  /// يبدأ جلسة استشارة مرئية.
  ///
  /// This method initiates a video consultation by:
  /// 1. Validating input parameters (appointmentId, doctorId)
  /// 2. Calling Cloud Function 'startAgoraCall' in europe-west1 region
  /// 3. Generating Agora channel credentials and token
  /// 4. Sending VoIP notification to patient
  /// 5. Returning Agora credentials for doctor to join
  ///
  /// **Parameters:**
  /// - [appointmentId]: Unique identifier for the appointment (required, non-empty) / معرف الموعد
  /// - [doctorId]: Doctor's user ID initiating the call (required, non-empty) / معرف الطبيب
  /// - [patientId]: Patient's user ID used to validate their FCM token (Rule 13) / معرف المريض للتحقق من رمز FCM
  ///
  /// **Returns:**
  /// A [StartCallResult] containing:
  /// - `success`: Whether the call was started successfully
  /// - `agoraChannelName`: Agora channel ID to join
  /// - `agoraToken`: Short-lived authentication token
  /// - `agoraUid`: Unique user ID for Agora session
  /// - `message`: Success message
  /// - `error`: Error message if failed
  ///
  /// **Throws:**
  /// - [FirebaseFunctionsException] if Cloud Function call fails
  /// - [SocketException] if network connection fails
  /// - [Exception] for unexpected errors
  ///
  /// **Example:**
  /// ```dart
  /// try {
  ///   final result = await videoConsultationService.startVideoCall(
  ///     appointmentId: 'apt_20240212_001',
  ///     doctorId: 'doc_123',
  ///   );
  ///
  ///   if (result.success) {
  ///     print('Channel: ${result.agoraChannelName}');
  ///     print('Token: ${result.agoraToken}');
  ///     // Proceed to join Agora channel
  ///   } else {
  ///     showError(result.error ?? 'Failed to start call');
  ///   }
  /// } catch (e) {
  ///   print('Unexpected error: $e');
  /// }
  /// ```
  ///
  /// **Validation Rules:**
  /// - appointmentId must not be empty
  /// - doctorId must not be empty
  /// - Returns error result if validation fails
  ///
  /// **Cloud Function Payload:**
  /// ```json
  /// {
  ///   "appointmentId": "apt_123",
  ///   "doctorId": "doc_456"
  /// }
  /// ```
  ///
  /// **Error Handling:**
  /// - Network errors: Returns user-friendly Arabic message
  /// - Function errors: Returns error from Cloud Function
  /// - Validation errors: Returns specific validation message
  /// - All errors are logged with debugPrint in debug mode
  Future<StartCallResult> startVideoCall({
    required String appointmentId,
    required String doctorId,
    required String patientId,
    bool skipFcmValidation = false,
  }) async {
    try {
      // ✅ Rule 13 / Rule 8.2: Validate patient FCM token before calling Cloud Function.
      // Guard runs when injected via DI and not explicitly bypassed; skipped in background-isolate path (_validateFcmToken == null).
      if (!skipFcmValidation) {
        final validator = _validateFcmToken;
        if (validator != null) {
          final tokenResult = await validator(patientId);
          final guardFailure = tokenResult.fold<Failure?>((f) => f, (_) => null);
          if (guardFailure != null) {
            if (kDebugMode) {
              debugPrint(
                '[VideoConsultationService] FCM guard blocked | pid:${patientId.length > 6 ? '${patientId.substring(0, 6)}...' : patientId}',
              );
            }
            return StartCallResult(success: false, error: guardFailure.message);
          }
        }
      }

      // ✅ Validate parameters before calling Cloud Function
      if (appointmentId.isEmpty) {
        if (kDebugMode) {
          debugPrint('❌ [VideoConsultationService] appointmentId is empty');
        }
        return StartCallResult(
          success: false,
          error: 'معرف الموعد مطلوب',
        );
      }

      if (doctorId.isEmpty) {
        if (kDebugMode) {
          debugPrint('❌ [VideoConsultationService] doctorId is empty');
        }
        return StartCallResult(
          success: false,
          error: 'معرف الطبيب مطلوب',
        );
      }

      if (kDebugMode) {
        debugPrint(
          '📞 [VideoConsultationService] Starting video call for appointment: $appointmentId',
        );
        debugPrint('👨‍⚕️ [VideoConsultationService] Doctor ID: ${doctorId.length > 6 ? '${doctorId.substring(0, 6)}...' : doctorId}');
        debugPrint('🌍 [VideoConsultationService] Region: europe-west1');
      }

      final callable = _functions.httpsCallable('startAgoraCall');

      final result = await callable.call<dynamic>({
        'appointmentId': appointmentId,
        'doctorId': doctorId,
        'force': true,
      });

      final rawData = result.data;
      final data = rawData != null ? Map<String, dynamic>.from(rawData as Map) : null;
      if (data == null) {
        throw const FirestoreException('لم يتم استلام بيانات من الخادم');
      }

      if (kDebugMode) {
        debugPrint(
          '✅ [VideoConsultationService] Agora call started successfully',
        );
        debugPrint(
          '📎 [VideoConsultationService] Channel: ${data['agoraChannelName']}',
        );
      }

      return StartCallResult(
        success: true,
        notificationFailed: data['notificationFailed'] as bool? ?? false,
        agoraChannelName: data['agoraChannelName'] as String?,
        agoraToken: data['agoraToken'] as String?,
        agoraUid: data['agoraUid'] as int?,
        message: data['message'] as String? ?? 'تم بدء الاتصال بنجاح',
      );
    } on FirebaseFunctionsException catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '❌ [VideoConsultationService] Firebase Functions Error: ${e.code} - ${e.message}',
        );
        debugPrint(
          '❌ [VideoConsultationService] Appointment: $appointmentId, Doctor: $doctorId',
        );
        debugPrint('❌ [VideoConsultationService] Stack trace: $stackTrace');
      }
      return StartCallResult(
        success: false,
        error: e.message ?? 'حدث خطأ أثناء بدء المكالمة',
      );
    } on SocketException catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ [VideoConsultationService] Network Error: ${e.message}');
        debugPrint(
          '❌ [VideoConsultationService] Appointment: $appointmentId, Doctor: $doctorId',
        );
        debugPrint('❌ [VideoConsultationService] Stack trace: $stackTrace');
      }
      return StartCallResult(
        success: false,
        error: 'خطأ في الاتصال بالشبكة: تحقق من اتصالك بالإنترنت',
      );
    } on Exception catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '❌ [VideoConsultationService] Unexpected error starting video call: $e',
        );
        debugPrint(
          '❌ [VideoConsultationService] Appointment: $appointmentId, Doctor: $doctorId',
        );
        debugPrint('❌ [VideoConsultationService] Stack trace: $stackTrace');
      }
      return StartCallResult(
        success: false,
        error: 'حدث خطأ غير متوقع: $e',
      );
    }
  }

  /// Marks a live appointment as in progress once the patient joins.
  Future<void> markCallInProgress({required String appointmentId}) async {
    final callable = _functions.httpsCallable('markCallInProgress');
    await callable.call<void>({'appointmentId': appointmentId});
  }

  /// Records the end-of-call reason and initiator in Firestore before leaving the channel.
  /// Uses a transaction/conditional check so the first writer wins.
  Future<void> recordCallEndReason({
    required String appointmentId,
    required String endedBy,
    required String endReason,
  }) async {
    try {
      final firestore = FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: 'elajtech',
      );
      final ref = firestore.collection('appointments').doc(appointmentId);
      await firestore.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists) return;
        final data = snap.data();
        if (data != null && (data['callEndReason'] == null || data['callEndReason'] == '')) {
          tx.update(ref, {
            'callEndedBy': endedBy,
            'callEndReason': endReason,
            'callEndedAt': FieldValue.serverTimestamp(),
          });
        }
      });
      if (kDebugMode) {
        debugPrint(
          '📞 [VideoConsultationService] recordCallEndReason: success appointmentId=$appointmentId endedBy=$endedBy endReason=$endReason',
        );
      }
    } on Object catch (e) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ [VideoConsultationService] recordCallEndReason: failed ($e)',
        );
      }
    }
  }

  /// Ends the active Agora call for the appointment.
  Future<void> endVideoCall({
    required String appointmentId,
    String? endedBy,
    String? endReason,
  }) async {
    final callable = _functions.httpsCallable('endAgoraCall');
    await callable.call<void>({
      'appointmentId': appointmentId,
      if (endedBy != null) 'endedBy': endedBy,
      if (endReason != null) 'endReason': endReason,
    });
  }

  /// Notifies backend that the patient explicitly accepted the incoming call.
  Future<void> notifyPatientAnswered({required String appointmentId}) async {
    if (kDebugMode) {
      debugPrint(
        '📞 [VideoConsultationService] notifyPatientAnswered:start appointmentId=$appointmentId',
      );
    }

    await _ensureAuthenticatedUser();

    final callable = _functions.httpsCallable('notifyPatientAnswered');
    await callable.call<void>({'appointmentId': appointmentId});

    if (kDebugMode) {
      debugPrint(
        '✅ [VideoConsultationService] notifyPatientAnswered:success appointmentId=$appointmentId',
      );
    }
  }

  /// Cancels an outgoing ringing call and resets the appointment to scheduled.
  Future<void> cancelCall({
    required String appointmentId,
    required String doctorId,
  }) async {
    final callable = _functions.httpsCallable('cancelCall');
    await callable.call<void>({
      'appointmentId': appointmentId,
      'doctorId': doctorId,
    });
  }

  /// Patient declines an incoming web call (phase3).
  /// رفض المريض لمكالمة ويب واردة.
  Future<void> handleCallDeclined({required String appointmentId}) async {
    try {
      await _ensureAuthenticatedUser();
      final callable = _functions.httpsCallable('handleCallDeclined');
      await callable.call<void>({'appointmentId': appointmentId});
    } on FirebaseFunctionsException {
      rethrow;
    } catch (e) {
      debugPrint(
        '📞 [VideoConsultationService] handleCallDeclined:error=$e appointmentId=$appointmentId',
      );
      rethrow;
    }
  }

  /// Allows the patient to rejoin an active or missed call session.
  Future<AgoraCallData> patientJoinCall({
    required String appointmentId,
    required String patientId,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint(
          '📞 [VideoConsultationService] patientJoinCall:start appointmentId=$appointmentId patientId=$patientId',
        );
      }

      await _ensureAuthenticatedUser();

      final callable = _functions.httpsCallable('patientJoinCall');
      final result = await callable.call<dynamic>({
        'appointmentId': appointmentId,
        'patientId': patientId,
      });

      // Defensive parsing — use dynamic access + toString() to handle any server type drift
      final rawData = result.data;
      if (rawData == null) {
        throw const AgoraException(
          'لم يتم استلام بيانات من الخادم',
          code: 'INVALID_DATA',
        );
      }
      final data = Map<String, dynamic>.from(rawData as Map);
      final agoraToken = data['agoraToken']?.toString();
      final channelName = (data['channelName'] ?? data['agoraChannelName'])
          ?.toString();
      final rawUid = data['uid'];
      final uid = rawUid is int
          ? rawUid
          : int.tryParse(rawUid?.toString() ?? '');

      if (agoraToken == null || channelName == null || uid == null) {
        throw const AgoraException(
          'بيانات المكالمة غير مكتملة من الخادم',
          code: 'INVALID_CALL_DATA',
        );
      }

      if (kDebugMode) {
        debugPrint(
          '✅ [VideoConsultationService] patientJoinCall:success appointmentId=$appointmentId channelName=$channelName uid=$uid',
        );
      }

      return AgoraCallData(
        agoraToken: agoraToken,
        channelName: channelName,
        uid: uid,
      );
    } on FirebaseFunctionsException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '❌ [VideoConsultationService] patientJoinCall:error code=${e.code} message=${e.message} appointmentId=$appointmentId patientId=$patientId',
        );
      }

      switch (e.code) {
        case 'deadline-exceeded':
          throw const AgoraException(
            'انتهت صلاحية جلسة الاجتماع',
            code: 'DEADLINE_EXCEEDED',
          );
        case 'permission-denied':
          throw const AgoraException(
            'أنت غير مصرح لك بالانضمام إلى هذا الاجتماع',
            code: 'PERMISSION_DENIED',
          );
        case 'failed-precondition':
          throw const AgoraException(
            'هذا الاجتماع لم يعد متاحاً',
            code: 'FAILED_PRECONDITION',
          );
        case 'not-found':
          throw const AgoraException(
            'لا توجد جلسة نشطة لهذا الموعد',
            code: 'NOT_FOUND',
          );
        default:
          throw AgoraException(
            e.message ?? 'تعذر الانضمام إلى الاجتماع حالياً',
            code: e.code,
            originalError: e,
          );
      }
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint(
          '❌ [VideoConsultationService] patientJoinCall:unexpected error=$e appointmentId=$appointmentId patientId=$patientId',
        );
      }
      rethrow;
    }
  }

  /// Renews an Agora token before expiration
  /// يجدد الرمز السري لأجورا قبل انتهاء صلاحيته
  Future<String> renewAgoraToken({
    required String appointmentId,
    required String channelName,
    required int currentUid,
  }) async {
    try {
      final callable = _functions.httpsCallable('renewAgoraToken');
      final result = await callable.call<dynamic>(<String, dynamic>{
        'appointmentId': appointmentId,
        'channelName': channelName,
        'currentUid': currentUid,
      });

      final rawData = result.data;
      if (rawData == null) throw Exception('No data received');
      final data = Map<String, dynamic>.from(rawData as Map);
      if (data['success'] == true && data['agoraToken'] != null) {
        return data['agoraToken'] as String;
      }

      throw Exception('Failed to renew token: Invalid response format');
    } on FirebaseFunctionsException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '❌ [VideoConsultationService] renewAgoraToken:error code=${e.code} message=${e.message}',
        );
      }
      throw AgoraException(
        e.message ?? 'تعذر تجديد رمز الاجتماع',
        code: e.code,
        originalError: e,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [VideoConsultationService] renewAgoraToken:unexpected error=$e');
      }
      rethrow;
    }
  }
}

class AgoraCallData {
  AgoraCallData({
    required this.agoraToken,
    required this.channelName,
    required this.uid,
  });

  final String agoraToken;
  final String channelName;
  final int uid;
}

/// Result object returned from video call initiation.
/// نتيجة بدء المكالمة المرئية.
///
/// Contains all necessary information for the doctor to join the Agora video channel,
/// including authentication credentials and channel details.
///
/// **Success Case:**
/// ```dart
/// StartCallResult(
///   success: true,
///   agoraChannelName: 'channel_apt_123',
///   agoraToken: 'eyJhbGc...',
///   agoraUid: 12345,
///   message: 'تم بدء الاتصال بنجاح',
/// )
/// ```
///
/// **Failure Case:**
/// ```dart
/// StartCallResult(
///   success: false,
///   error: 'حدث خطأ أثناء بدء المكالمة',
/// )
/// ```
class StartCallResult {
  /// Creates a new StartCallResult instance.
  /// ينشئ نسخة جديدة من نتيجة بدء المكالمة.
  ///
  /// **Parameters:**
  /// - [success]: Whether the call was started successfully
  /// - [agoraChannelName]: Agora channel ID (required for success case)
  /// - [agoraToken]: Authentication token (required for success case)
  /// - [agoraUid]: User ID for Agora session (required for success case)
  /// - [message]: Success message (optional)
  /// - [error]: Error message (required for failure case)
  StartCallResult({
    required this.success,
    this.notificationFailed = false,
    this.agoraChannelName,
    this.agoraToken,
    this.agoraUid,
    this.message,
    this.error,
  });

  /// Whether the video call was started successfully.
  /// هل تم بدء المكالمة بنجاح.
  final bool success;

  /// Whether notification delivery to patient failed.
  /// هل فشل إرسال الإشعار للمريض.
  final bool notificationFailed;

  /// Agora channel name/ID to join.
  /// معرف قناة Agora للانضمام / معرف الاجتماع.
  ///
  /// This is the unique identifier for the video consultation session.
  /// Required when [success] is true.
  final String? agoraChannelName;

  /// Agora authentication token.
  /// رمز المصادقة لـ Agora.
  ///
  /// Short-lived token generated server-side for security.
  /// Required when [success] is true.
  final String? agoraToken;

  /// Agora user ID (UID) for this session.
  /// معرف المستخدم في جلسة Agora.
  ///
  /// Unique identifier for the doctor in this video session.
  /// Required when [success] is true.
  final int? agoraUid;

  /// Success or failure message in Arabic.
  /// رسالة نجاح/فشل بالعربية.
  ///
  /// Optional message providing additional context about the operation.
  final String? message;

  /// Error message in Arabic.
  /// رسالة الخطأ بالعربية.
  ///
  /// Required when [success] is false. Provides user-friendly error description.
  final String? error;
}
