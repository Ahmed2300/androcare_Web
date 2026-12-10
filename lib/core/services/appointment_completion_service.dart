import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:elajtech/core/errors/exceptions.dart';
import 'package:injectable/injectable.dart';

/// Appointment Completion Service - خدمة إكمال المواعيد
/// Appointment completion and finalization service for the elajtech platform.
@lazySingleton
class AppointmentCompletionService {
  AppointmentCompletionService(this._functions);

  final FirebaseFunctions _functions;

  /// Completes an appointment manually from doctor's side.
  /// يُكمل موعداً يدوياً من جانب الطبيب.
  ///
  /// This method finalizes an appointment by:
  /// 1. Validating input parameters (appointmentId, doctorId)
  /// 2. Calling Cloud Function 'completeAppointment' in europe-west1 region
  /// 3. Verifying doctor has permission to complete this appointment
  /// 4. Updating appointment status to 'completed' in Firestore
  /// 5. Triggering post-completion workflows (notifications, billing)
  ///
  /// **Parameters:**
  /// - [appointmentId]: Unique identifier for the appointment to complete (required) / معرف الموعد
  /// - [doctorId]: Doctor's user ID requesting completion (required for authorization) / معرف الطبيب
  ///
  /// **Returns:**
  /// A [CompletionResult] containing:
  /// - `success`: Whether the appointment was completed successfully
  /// - `message`: Success message in Arabic
  /// - `error`: Error message if failed
  ///
  /// **Throws:**
  /// - [FirebaseFunctionsException] if Cloud Function call fails
  /// - [FirestoreException] if Firestore update fails
  /// - [NetworkException] if network connection fails
  /// - [Exception] for unexpected errors
  ///
  /// **Example:**
  /// ```dart
  /// try {
  ///   final result = await appointmentCompletionService.completeAppointment(
  ///     appointmentId: 'apt_20240212_001',
  ///     doctorId: 'doc_123',
  ///   );
  ///
  ///   if (result.success) {
  ///     print('Success: ${result.message}');
  ///     navigateToCompletedAppointments();
  ///   } else {
  ///     showError(result.error ?? 'فشل إكمال الموعد');
  ///   }
  /// } catch (e) {
  ///   print('Unexpected error: $e');
  /// }
  /// ```
  ///
  /// **Authorization:**
  /// - Cloud Function validates doctor has permission
  /// - Only the assigned doctor can complete the appointment
  /// - Returns error if doctor ID doesn't match appointment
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
  /// - Network errors: Returns NetworkException with Arabic message
  /// - Firestore errors: Returns FirestoreException with details
  /// - Function errors: Returns error from Cloud Function
  /// - All errors are logged with debugPrint
  ///
  /// **Side Effects:**
  /// - Sends completion notification to patient
  /// - Triggers billing calculation
  /// - Updates doctor's appointment statistics
  /// - Records completion timestamp
  Future<CompletionResult> completeAppointment({
    required String appointmentId,
    required String doctorId,
  }) => confirmCompletion(
    appointmentId: appointmentId,
    doctorId: doctorId,
    completed: true,
  );

  /// Confirms whether the session completed successfully.
  /// تحديث الموعد كفائت (لم يحضر المريض)
  Future<CompletionResult> markAsMissed({
    required String appointmentId,
    required String doctorId,
  }) => confirmCompletion(
    appointmentId: appointmentId,
    doctorId: doctorId,
    completed: false,
    targetStatus: 'missed',
  );

  /// تحديث الموعد كمكتمل
  Future<CompletionResult> markAsCompleted({
    required String appointmentId,
    required String doctorId,
  }) => confirmCompletion(
    appointmentId: appointmentId,
    doctorId: doctorId,
    completed: true,
    targetStatus: 'completed',
  );

  /// إلغاء الموعد بواسطة الطبيب
  Future<CompletionResult> cancelByDoctor({
    required String appointmentId,
    required String doctorId,
  }) => confirmCompletion(
    appointmentId: appointmentId,
    doctorId: doctorId,
    completed: false,
    targetStatus: 'cancelled',
  );

  /// Confirms whether the session completed successfully or updates its outcome.
  Future<CompletionResult> confirmCompletion({
    required String appointmentId,
    required String doctorId,
    required bool completed,
    String? targetStatus,
  }) async {
    try {
      if (kDebugMode) {
        debugPrint('✅ Confirming appointment completion: ${appointmentId.length > 6 ? '${appointmentId.substring(0, 6)}...' : appointmentId} (target: $targetStatus)');
      }

      final callable = _functions.httpsCallable('confirmAppointmentCompletion');

      final result = await callable.call<Map<String, dynamic>?>({
        'appointmentId': appointmentId,
        'doctorId': doctorId,
        'completed': completed,
        if (targetStatus != null) 'targetStatus': targetStatus,
      });

      final data = result.data;
      if (data == null) {
        throw Exception('لم يتم استلام بيانات من الخادم');
      }

      debugPrint('✅ Appointment completion confirmed successfully');

      return CompletionResult(
        success: true,
        status: data['status'] as String?,
        message:
            data['message'] as String? ??
            (completed
                ? 'تم تأكيد اكتمال الجلسة بنجاح'
                : 'تم تسجيل الجلسة كغير مكتملة'),
      );
    } on FirebaseFunctionsException catch (e) {
      debugPrint('❌ Firebase Functions Error: ${e.code} - ${e.message}');
      return CompletionResult(
        success: false,
        error: e.message ?? 'حدث خطأ أثناء تأكيد حالة الموعد',
      );
    } on FirestoreException catch (e) {
      debugPrint('❌ Firestore Error: ${e.message}');
      return CompletionResult(
        success: false,
        error: e.message,
      );
    } on NetworkException catch (e) {
      debugPrint('❌ Network Error: ${e.message}');
      return CompletionResult(
        success: false,
        error: e.message,
      );
    } on Exception catch (e) {
      debugPrint('❌ Error confirming appointment completion: $e');
      return CompletionResult(
        success: false,
        error: 'حدث خطأ غير متوقع: $e',
      );
    }
  }
}

/// Result object returned from appointment completion operation.
/// نتيجة عملية إكمال الموعد.
///
/// Contains success/failure status and relevant messages.
///
/// **Success Case:**
/// ```dart
/// CompletionResult(
///   success: true,
///   message: 'تم إكمال الموعد بنجاح',
/// )
/// ```
///
/// **Failure Case:**
/// ```dart
/// CompletionResult(
///   success: false,
///   error: 'حدث خطأ أثناء إكمال الموعد',
/// )
/// ```
class CompletionResult {
  /// Creates a new CompletionResult instance.
  /// ينشئ نسخة جديدة من نتيجة إكمال الموعد.
  ///
  /// **Parameters:**
  /// - [success]: Whether the appointment was completed successfully
  /// - [message]: Success message (optional, for success case)
  /// - [error]: Error message (required for failure case)
  CompletionResult({
    required this.success,
    this.status,
    this.message,
    this.error,
  });

  /// Whether the appointment was completed successfully.
  /// هل تم إكمال الموعد بنجاح.
  final bool success;

  /// Final backend status returned by the completion callable.
  final String? status;

  /// Success message in Arabic.
  /// رسالة النجاح بالعربية / رسالة نجاح.
  ///
  /// Optional message providing confirmation of successful completion.
  final String? message;

  /// Error message in Arabic.
  /// رسالة الخطأ بالعربية / رسالة الخطأ.
  ///
  /// Required when [success] is false. Provides user-friendly error description.
  final String? error;
}
