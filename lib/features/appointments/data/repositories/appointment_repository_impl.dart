import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/constants/app_constants.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/models/paginated_result.dart';
import 'package:elajtech/core/network/connectivity_guard.dart';
import 'package:elajtech/core/network/connectivity_service.dart';
import 'package:elajtech/core/services/connection_service.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/core/services/appointment_conflict_validation_service.dart';
import 'package:elajtech/core/services/token_refresh_service.dart';
import 'package:injectable/injectable.dart';
import 'package:flutter/foundation.dart';
// ✅ جديد: استيراد timezone لدعم توقيت الرياض
import 'package:timezone/timezone.dart' as tz;
import 'package:get_it/get_it.dart';
import 'package:elajtech/core/services/server_time_service.dart';

/// Connectivity check callback used as an optional DI-safe constructor param.
typedef ConnectionChecker = Future<bool> Function();

/// Appointment Repository implementation for the AndroCare360 system.
///
/// This repository implements the [AppointmentRepository] interface and handles
/// all Firestore operations for appointment management including booking, retrieval,
/// conflict detection, and timezone handling for Riyadh (Asia/Riyadh).
///
/// **CRITICAL DATABASE RULES:**
/// - Must use `databaseId: 'elajtech'` for ALL Firestore operations
/// - Never use FirebaseFirestore.instance directly
/// - Collection name: 'appointments' (from AppConstants.collections.appointments)
/// - All operations include comprehensive error handling
/// - All write operations are logged for debugging
/// - Timezone: All timestamps use Asia/Riyadh timezone
///
/// **Dependency Injection:**
/// Registered as @LazySingleton with injectable package. Access via:
/// ```dart
/// final appointmentRepository = getIt<AppointmentRepository>();
/// ```
///
/// **Error Handling:**
/// All methods return `Either<Failure, T>` from dartz package:
/// - Left(ServerFailure): Operation failed with error message
/// - Right(T): Operation succeeded with result
///
/// **Failure Types:**
/// - ServerFailure: Database operation errors, network issues, timeouts
///
/// **Conflict Detection:**
/// Uses compound Firestore indexes for efficient conflict checking:
/// - Patient-centric index: patientId + status + appointmentTimestamp
/// - Doctor-centric index: doctorId + status + appointmentTimestamp
/// - Includes retry logic for index propagation delays
///
/// **Retry Logic:**
/// - Max retry attempts: 1
/// - Retry delay: 2500ms
/// - Query timeout: 10 seconds
/// - Handles 'failed-precondition' errors during index propagation
///
/// **Usage Example:**
/// ```dart
/// final appointment = AppointmentModel(...);
/// final result = await appointmentRepository.saveAppointment(appointment);
/// result.fold(
///   (failure) => showError(failure.message),
///   (_) => showSuccess('تم حجز الموعد بنجاح'),
/// );
/// ```
@LazySingleton(as: AppointmentRepository)
class AppointmentRepositoryImpl implements AppointmentRepository {
  /// The [_firestore] instance is configured with databaseId: 'elajtech'
  /// in firebase_module.dart and injected by GetIt.
  AppointmentRepositoryImpl(
    this._firestore,
    this._functions,
    this._connectivity,
    this._tokenRefreshService, {
    @ignoreParam ConnectionChecker? hasConnection,
  }) : _hasConnection = hasConnection ?? ConnectionService.checkConnection;

  /// Firestore instance configured for 'elajtech' database
  final FirebaseFirestore _firestore;

  /// Firebase Functions instance configured for 'europe-west1'
  final FirebaseFunctions _functions;

  /// خدمة الاتصال — تُستخدم لفحص الاتصال قبل عمليات الكتابة
  /// Connectivity service — checked before every write operation.
  final ConnectivityService _connectivity;

  final TokenRefreshService _tokenRefreshService;

  final ConnectionChecker _hasConnection;

  static const String _networkFailureMessage =
      'لا يوجد اتصال بالإنترنت. يرجى المحاولة عند عودة الاتصال.';
  static const String _genericFailureMessage =
      'تعذر إكمال العملية. يرجى المحاولة مرة أخرى.';
  static const String _slotAlreadyBookedMessage =
      'عذراً، هذا الموعد تم حجزه للتو. يرجى اختيار وقت آخر.';

  /// Maximum number of retry attempts for failed-precondition errors
  static const int _maxRetryAttempts = 1;

  /// Delay between retry attempts
  static const Duration _retryDelay = Duration(milliseconds: 2500);

  /// Timeout duration for Firestore queries
  static const Duration _queryTimeout = Duration(seconds: 10);

  /// Saves a new appointment to Firestore with Riyadh timezone handling.
  ///
  /// This method creates or updates an appointment document in Firestore.
  /// It automatically converts the appointment time to Asia/Riyadh timezone
  /// and adds an appointmentTimestamp field for accurate time-based queries.
  ///
  /// **Timezone Handling:**
  /// - Converts fullDateTime to Asia/Riyadh timezone
  /// - Stores as appointmentTimestamp for query accuracy
  /// - Ensures consistent time handling across the system
  ///
  /// **Debug Logging:**
  /// Logs appointment ID, patient ID, doctor ID, timestamp, and database name.
  ///
  /// Parameters:
  /// - [appointment]: AppointmentModel to save (required)
  ///
  /// Returns:
  /// - Right(Unit): Appointment saved successfully
  /// - Left(ServerFailure): Save operation failed
  ///
  /// Example:
  /// ```dart
  /// final appointment = AppointmentModel(
  ///   id: 'apt_123',
  ///   patientId: 'patient_456',
  ///   doctorId: 'doctor_789',
  ///   appointmentDate: DateTime(2024, 3, 15),
  ///   timeSlot: '10:00 ص',
  ///   status: AppointmentStatus.pending,
  ///   // ... other fields
  /// );
  /// final result = await repository.saveAppointment(appointment);
  /// ```
  @override
  Future<Either<Failure, Unit>> saveAppointment(
    AppointmentModel appointment,
  ) async {
    try {
      final guard = connectivityGuard(_connectivity);
      if (guard != null) return Left(guard);

      // ✅ تحويل التاريخ إلى توقيت الرياض
      final riyadhTimezone = tz.getLocation('Asia/Riyadh');

      // ✅ إنشاء appointmentTimestamp من fullDateTime
      DateTime appointmentTimestamp;
      final localDateTime = appointment.fullDateTime;
      // تحويل المكونات الزمنية مباشرة إلى توقيت الرياض
      appointmentTimestamp = tz.TZDateTime(
        riyadhTimezone,
        localDateTime.year,
        localDateTime.month,
        localDateTime.day,
        localDateTime.hour,
        localDateTime.minute,
      );

      // ✅ إنشاء نسخة من الموعد مع appointmentTimestamp
      final appointmentWithTimestamp = appointment.copyWith(
        appointmentTimestamp: appointmentTimestamp,
      );

      final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
          ? GetIt.I<ServerTimeService>()
          : ServerTimeService();
      final now = tz.TZDateTime.from(serverTimeService.nowUtc, riyadhTimezone);

      // Check if past date first
      if (appointment.status != AppointmentStatus.cancelled &&
          appointment.status != AppointmentStatus.completed &&
          appointment.status != AppointmentStatus.missed &&
          appointment.status != AppointmentStatus.notCompleted) {
        if (appointmentTimestamp.isBefore(
          now.subtract(const Duration(minutes: 5)),
        )) {
          if (kDebugMode) {
            debugPrint(
              '❌ [AppointmentRepository] Cannot save appointment in the past',
            );
          }
          return const Left(ServerFailure('لا يمكن حجز موعد في وقت سابق'));
        }
      }

      // Then check if pending/confirmed/scheduled and starts in less than 15 minutes
      if (appointment.status == AppointmentStatus.pending ||
          appointment.status == AppointmentStatus.confirmed ||
          appointment.status == AppointmentStatus.scheduled) {
        if (appointmentTimestamp.isBefore(
          now.add(const Duration(minutes: 15)),
        )) {
          if (kDebugMode) {
            debugPrint(
              '❌ [AppointmentRepository] Cannot book/reschedule appointment less than 15 minutes in advance',
            );
          }
          return const Left(ServerFailure('عذراً، يجب حجز أو تعديل الموعد قبل 15 دقيقة على الأقل من وقت بدئه.'));
        }
      }

      if (kDebugMode) {
        debugPrint('🔵 [AppointmentRepository] Saving appointment:');
        debugPrint('   • Appointment ID: ${appointment.id}');
        debugPrint('   • Patient ID: ${appointment.patientId}');
        debugPrint('   • Doctor ID: ${appointment.doctorId}');
        debugPrint('   • Timestamp: $appointmentTimestamp');
        debugPrint('   • Database: elajtech (via injected _firestore)');
      }

      await _firestore
          .collection(AppConstants.collections.appointments)
          .doc(appointment.id)
          .set(appointmentWithTimestamp.toJson());

      // ✅ إذا تم إلغاء الموعد، نقوم بتفريغ الـ slot
      if (appointment.status == AppointmentStatus.cancelled) {
        final slotId =
            '${appointment.doctorId}_${appointmentWithTimestamp.appointmentTimestamp?.millisecondsSinceEpoch}';
        await _firestore.collection('appointment_slots').doc(slotId).delete();
        if (kDebugMode) {
          debugPrint('🗑️ [AppointmentRepository] Removed slot lock: $slotId');
        }
      }

      if (kDebugMode) {
        debugPrint('✅ [AppointmentRepository] Appointment saved successfully');
      }

      return const Right(unit);
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [AppointmentRepository] Save failed: ${e.runtimeType}');
      }
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// تحريك قفلي السلوت (الطبيب + المريض) من اللحظة القديمة إلى الجديدة بمعاملة واحدة.
  ///
  /// غير قاتلة: أي فشل يُسجَّل ولا يُفشل التأجيل. الاستبدال كامل (لا merge) حتى لا يرث
  /// القفل الجديد expiresAt قديماً؛ ويُنسخ expiresAt من القفل القديم إن وُجد.
  /// الحذف مشروط بالوجود: tx.delete لمستند غير موجود قد يُرفض قواعدياً (resource.data غير مقيَّم).
  @override
  Future<void> moveSlotLock({
    required String doctorId,
    required String patientId,
    required String appointmentId,
    required DateTime fromTimestamp,
    required DateTime toTimestamp,
  }) async {
    try {
      final oldId = '${doctorId}_${fromTimestamp.millisecondsSinceEpoch}';
      final newId = '${doctorId}_${toTimestamp.millisecondsSinceEpoch}';
      if (oldId == newId) return;
      final oldPatientId =
          'patient_${patientId}_${fromTimestamp.millisecondsSinceEpoch}';
      final newPatientId =
          'patient_${patientId}_${toTimestamp.millisecondsSinceEpoch}';
      final slots = _firestore.collection('appointment_slots');
      await _firestore.runTransaction((transaction) async {
        // كل القراءات قبل كل الكتابات — Firestore يرفض قراءة بعد كتابة داخل المعاملة (debate-review F1)
        final oldDoc = await transaction.get(slots.doc(oldId));
        final newDoc = await transaction.get(slots.doc(newId));
        final oldPatientDoc = await transaction.get(slots.doc(oldPatientId));
        if (newDoc.exists && newDoc.data()?['appointmentId'] != appointmentId) {
          final expiresAt = newDoc.data()?['expiresAt'] as Timestamp?;
          if (expiresAt == null || expiresAt.toDate().isAfter(DateTime.now())) {
            // السلوت الجديد لغير هذا الموعد: نتخلى عن الكتابة عليه فقط،
            // لكن ننظف أقفالنا القديمة حتى لا تتيم وتحجب الوقت القديم للأبد
            // (الحفظ الجديد محمي بفحص التعارض الخادمي في initiateFawaterkPayment) (debate-review الجولة 2)
            if (oldDoc.data()?['appointmentId'] == appointmentId) {
              transaction.delete(slots.doc(oldId));
            }
            if (oldPatientDoc.data()?['appointmentId'] == appointmentId) {
              transaction.delete(slots.doc(oldPatientId));
            }
            if (kDebugMode) {
              debugPrint('⚠️ [AppointmentRepository] moveSlotLock: new slot taken — released old locks, aborted move');
            }
            return;
          }
        }
        final lock = <String, dynamic>{
          'doctorId': doctorId,
          'patientId': patientId,
          'appointmentId': appointmentId,
          'timestamp': Timestamp.fromDate(toTimestamp),
          'createdAt': FieldValue.serverTimestamp(),
        };
        final oldData = oldDoc.data();
        if (oldData?['expiresAt'] != null) lock['expiresAt'] = oldData!['expiresAt'];
        final oldDoctorRef = slots.doc(oldId);
        final newDoctorRef = slots.doc(newId);
        final newPatientRef = slots.doc(newPatientId);
        transaction
          ..set(newDoctorRef, lock)
          ..set(newPatientRef, lock);
        if (oldDoc.exists) transaction.delete(oldDoctorRef);
        if (oldPatientDoc.exists) transaction.delete(slots.doc(oldPatientId));
      });
      if (kDebugMode) {
        debugPrint('🔀 [AppointmentRepository] Slot locks moved: $oldId → $newId');
      }
    } on Exception catch (e) {
      // غير قاتلة: التعارض يبقى محتمياً بفحص checkAppointmentConflict
      debugPrint('⚠️ [AppointmentRepository] moveSlotLock failed (non-fatal): $e');
    }
  }

  /// Retrieves all appointments for a specific patient.
  ///
  /// This method fetches all appointments associated with a patient ID,
  /// ordered by appointment date in descending order (newest first).
  ///
  /// Parameters:
  /// - [patientId]: ID of the patient (required)
  ///  /// Returns:
  /// - `Right(List<AppointmentModel>)`: List of patient's appointments
  /// - `Left(ServerFailure)`: Query failed
  ///
  /// Example:
  /// ```dart
  /// final result = await repository.getAppointmentsForPatient('patient_123');
  /// result.fold(
  ///   (failure) => showError('فشل تحميل المواعيد'),
  ///   (appointments) => displayAppointments(appointments),
  /// );
  /// ```
  @override
  Future<Either<Failure, List<AppointmentModel>>> getAppointmentsForPatient(
    String patientId,
  ) async {
    try {
      final query = await _firestore
          .collection(AppConstants.collections.appointments)
          .where('patientId', isEqualTo: patientId)
          .get();

      final appointments = <AppointmentModel>[];
      for (final doc in query.docs) {
        try {
          final appointment = AppointmentModel.fromFirestore(doc);
          final pStatus = appointment.paymentStatus;
          if (appointment.status == AppointmentStatus.pending &&
              (pStatus == 'unpaid' ||
                  pStatus == 'pending' ||
                  pStatus == 'failed' ||
                  pStatus == 'expired')) {
            continue;
          }
          appointments.add(appointment);
        } on Object catch (e, st) {
          if (kDebugMode) {
            debugPrint('[Appt] parse error doc:${doc.id.substring(0, 6)}... $e');
            debugPrint('$st');
          }
        }
      }

      appointments.sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));
      return Right(appointments);
    } on Exception {
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  @override
  Future<Either<Failure, PaginatedResult<AppointmentModel>>>
  getAppointmentsForPatientPage(
    String patientId, {
    int limit = 20,
    DocumentSnapshot? lastDocument,
  }) async {
    try {
      var query = _firestore
          .collection(AppConstants.collections.appointments)
          .where('patientId', isEqualTo: patientId)
          .limit(limit + 1);

      if (lastDocument != null) {
        query = query.startAfterDocument(lastDocument);
      }

      final snapshot = await query.get();
      final hasMore = snapshot.docs.length > limit;
      final docs = snapshot.docs.take(limit).toList();
      final appointments = <AppointmentModel>[];
      for (final doc in docs) {
        try {
          final apt = AppointmentModel.fromFirestore(doc);
          final pStatus = apt.paymentStatus;
          if (apt.status == AppointmentStatus.pending &&
              (pStatus == 'unpaid' ||
                  pStatus == 'pending' ||
                  pStatus == 'failed' ||
                  pStatus == 'expired')) {
            continue;
          }
          appointments.add(apt);
        } on Object catch (e, st) {
          if (kDebugMode) {
            debugPrint('[Appt] parse error doc:${doc.id.substring(0, 6)}... $e');
            debugPrint('$st');
          }
        }
      }

      return Right(
        PaginatedResult(
          items: appointments,
          hasMore: hasMore,
          lastDocument: docs.isNotEmpty ? docs.last : null,
        ),
      );
    } on Exception {
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// Retrieves all appointments for a specific doctor.
  ///
  /// This method fetches all appointments associated with a doctor ID.
  /// Results are not ordered by default.
  ///
  /// Parameters:
  /// - [doctorId]: ID of the doctor (required)
  ///
  /// Returns:
  /// - `Right(List<AppointmentModel>)`: List of doctor's appointments
  /// - `Left(ServerFailure)`: Query failed
  ///
  /// Example:
  /// ```dart
  /// final result = await repository.getAppointmentsForDoctor('doctor_789');
  /// result.fold(
  ///   (failure) => showError('فشل تحميل المواعيد'),
  ///   (appointments) => displayDoctorSchedule(appointments),
  /// );
  /// ```
  @override
  Future<Either<Failure, List<AppointmentModel>>> getAppointmentsForDoctor(
    String doctorId,
  ) async {
    try {
      // 🔒 Fetch all appointments for doctor and filter payment status in-memory
      // to support legacy appointments (where paymentStatus is null) and explicitly
      // exclude unconfirmed/failed payment states.
      final query = await _firestore
          .collection(AppConstants.collections.appointments)
          .where('doctorId', isEqualTo: doctorId)
          .get();

      final appointments = <AppointmentModel>[];
      for (final doc in query.docs) {
        try {
          final apt = AppointmentModel.fromFirestore(doc);
          
          final pStatus = apt.paymentStatus;
          if (apt.status == AppointmentStatus.pending &&
              (pStatus == 'unpaid' ||
                  pStatus == 'pending' ||
                  pStatus == 'failed' ||
                  pStatus == 'expired')) {
            continue; // Skip pending draft appointments with incomplete or failed payments
          }
          
          appointments.add(apt);
        } on Object catch (e, st) {
          if (kDebugMode) {
            debugPrint('[Appt] parse error doc:${doc.id.substring(0, 6)}... $e');
            debugPrint('$st');
          }
        }
      }

      return Right(appointments);
    } on Exception {
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  @override
  Future<Either<Failure, List<Map<String, dynamic>>>>
  getDoctorAppointmentsViaCloudFunction({
    required String doctorId,
    required DateTime date,
  }) async {
    try {
      if (!await _hasConnection()) {
        return const Left(NetworkConnectionFailure(_networkFailureMessage));
      }

      // تجديد توكن المصادقة لضمان عدم رفض الاستدعاء السحابي بـ unauthenticated
      await _tokenRefreshService.validateAndRefreshTokenIfNeeded();

      final startOfDay = DateTime(date.year, date.month, date.day);
      final endOfDay = startOfDay
          .add(const Duration(days: 1))
          .subtract(const Duration(milliseconds: 1));

      if (kDebugMode) {
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        debugPrint(
          '📊 [Doctor Slots CF] Loading doctor appointments via Cloud Function',
        );
        debugPrint('   • Doctor ID: ${doctorId.length > 6 ? '${doctorId.substring(0, 6)}...' : doctorId}');
        debugPrint('   • Date: $date');
        debugPrint('   • Time Range: $startOfDay → $endOfDay');
        debugPrint('   • Region: europe-west1 (via injected _functions)');
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      }

      final callable = _functions.httpsCallable(
        'checkDoctorAppointments',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
      );

      final result = await callable.call<Map<String, dynamic>?>(
        <String, dynamic>{
          'doctorId': doctorId,
          'startTimeMs': startOfDay.millisecondsSinceEpoch,
          'endTimeMs': endOfDay.millisecondsSinceEpoch,
        },
      );

      final rawData = result.data;
      final data = rawData != null ? Map<String, dynamic>.from(rawData) : <String, dynamic>{};

      final appointmentsData =
          (data['appointments'] as List<dynamic>? ?? const <dynamic>[])
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList();

      if (kDebugMode) {
        debugPrint(
          '✅ [Doctor Slots CF] Loaded ${appointmentsData.length} appointments',
        );
      }

      return Right(appointmentsData);
    } on FirebaseFunctionsException catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Doctor Slots CF] FirebaseFunctionsException: ${e.code}');
      }
      return const Left(ServerFailure(_genericFailureMessage));
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Doctor Slots CF] Unexpected error: ${e.runtimeType}');
      }
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// Executes a Firestore query with intelligent retry logic for index propagation.
  ///
  /// This helper method handles the 'failed-precondition' error that occurs when
  /// Firestore indexes are still propagating across distributed nodes. It implements
  /// a retry strategy with configurable attempts and delays.
  ///
  /// **Retry Strategy:**
  /// - Retries on 'failed-precondition' errors only
  /// - Maximum attempts: _maxRetryAttempts (1)
  /// - Delay between retries: _retryDelay (2500ms)
  /// - Query timeout: _queryTimeout (10 seconds)
  ///
  /// **Debug Logging:**
  /// Logs retry attempts, query results, timeouts, and errors.
  ///
  /// Parameters:
  /// - [query]: Firestore query to execute (required)
  /// - [queryName]: Descriptive name for logging (required)
  ///
  /// Returns QuerySnapshot on success.
  ///
  /// Throws:
  /// - FirebaseException: If all retries fail or other Firebase errors occur
  /// - TimeoutException: If query exceeds timeout duration
  ///
  /// Example usage:
  /// ```dart
  /// final result = await _executeQueryWithRetry(
  ///   query,
  ///   queryName: 'Patient Conflict Check',
  /// );
  /// ```
  Future<QuerySnapshot<Map<String, dynamic>>> _executeQueryWithRetry(
    Query<Map<String, dynamic>> query, {
    required String queryName,
  }) async {
    var attempt = 0;

    while (attempt <= _maxRetryAttempts) {
      try {
        if (kDebugMode && attempt > 0) {
          debugPrint(
            '🔄 [Retry] Attempting $queryName (Attempt ${attempt + 1}/${_maxRetryAttempts + 1})',
          );
        }

        final result = await query.get().timeout(_queryTimeout);

        if (kDebugMode) {
          debugPrint(
            '✅ [$queryName] Query succeeded with ${result.docs.length} results',
          );
        }

        return result;
      } on FirebaseException catch (e) {
        if (e.code == 'failed-precondition' && attempt < _maxRetryAttempts) {
          if (kDebugMode) {
            debugPrint('⚠️ [$queryName] Index not ready (failed-precondition)');
            debugPrint('   • Error: ${e.message}');
            debugPrint(
              '   • Waiting ${_retryDelay.inMilliseconds}ms before retry...',
            );
          }

          attempt++;
          await Future<void>.delayed(_retryDelay);
          continue;
        }

        // إذا فشلت جميع المحاولات أو كان الخطأ من نوع آخر، نعيد رمي الاستثناء
        rethrow;
      } on TimeoutException {
        if (kDebugMode) {
          debugPrint(
            '❌ [$queryName] Query timeout after ${_queryTimeout.inSeconds}s',
          );
        }
        rethrow;
      }
    }

    // هذا السطر لن يصل إليه أبداً، لكنه ضروري للتوافق مع Dart type system
    throw Exception('Unexpected error in _executeQueryWithRetry');
  }

  /// Checks for appointment conflicts for both patient and doctor.
  ///
  /// This method performs a comprehensive dual conflict check using compound
  /// Firestore indexes to efficiently detect scheduling conflicts. It checks:
  /// 1. Patient conflicts: Same patient, same day, active status
  /// 2. Doctor conflicts: Same doctor, same day, active status
  ///
  /// **Compound Indexes Used:**
  /// - Patient-centric: patientId + status + appointmentTimestamp
  /// - Doctor-centric: doctorId + status + appointmentTimestamp
  ///
  /// **Active Statuses Checked:**
  /// - pending, confirmed, scheduled, completed (excludes cancelled/missed)
  ///
  /// **Timezone Handling:**
  /// - Uses Asia/Riyadh timezone for day boundaries
  /// - Queries appointmentTimestamp field for accuracy
  ///
  /// **Parallel Execution:**
  /// - Runs both queries concurrently using Future.wait
  /// - Includes retry logic for index propagation delays
  ///
  /// **Conflict Validation:**
  /// - Uses AppointmentConflictValidationService for time slot validation
  /// - Checks for overlapping time slots
  /// - Provides detailed conflict reasons
  ///
  /// **Debug Logging:**
  /// Comprehensive logging of:
  /// - Query parameters and time ranges
  /// - Query results (patient and doctor conflicts)
  /// - Validation decisions
  /// - Error details
  ///
  /// Parameters:
  /// - [patientId]: ID of the patient booking the appointment (required)
  /// - [newAppointment]: Appointment to check for conflicts (required)
  ///
  /// Returns:
  /// - Right(true): Conflict detected, appointment cannot be booked
  /// - Right(false): No conflict, appointment can be booked
  /// - Left(ServerFailure): Check failed with error message
  ///
  /// Possible Failures:
  /// - 'الفهارس الأمنية لا تزال قيد الإعداد...': Indexes still propagating
  /// - 'لا يوجد اتصال بالإنترنت': Network error
  /// - 'انتهت مهلة الاتصال...': Query timeout
  ///
  /// Example:
  /// ```dart
  /// final result = await repository.checkAppointmentConflict(
  ///   patientId: 'patient_123',
  ///   newAppointment: appointment,
  /// );
  /// result.fold(
  ///   (failure) => showError(failure.message),
  ///   (hasConflict) {
  ///     if (hasConflict) {
  ///       showError('يوجد تعارض في المواعيد');
  ///     } else {
  ///       proceedWithBooking();
  ///     }
  ///   },
  /// );
  /// ```
  @override
  Future<Either<Failure, bool>> checkAppointmentConflict({
    required String patientId,
    required AppointmentModel newAppointment,
  }) async {
    try {
      if (!await _hasConnection()) {
        return const Left(NetworkConnectionFailure(_networkFailureMessage));
      }

      if (kDebugMode) {
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        debugPrint('🔍 [Dual Conflict Check] Starting validation...');
        debugPrint('   • Patient ID: ${patientId.length > 6 ? '${patientId.substring(0, 6)}...' : patientId}');
        debugPrint('   • Doctor ID: ${newAppointment.doctorId.length > 6 ? '${newAppointment.doctorId.substring(0, 6)}...' : newAppointment.doctorId}');
        debugPrint('   • Appointment Date: ${newAppointment.appointmentDate}');
        debugPrint('   • Appointment Time Slot: ${newAppointment.timeSlot}');
        debugPrint('   • Database: elajtech (via injected _firestore)');
      }

      // ✅ تحديد بداية ونهاية اليوم بتوقيت الرياض
      final riyadhTimezone = tz.getLocation('Asia/Riyadh');
      final startOfDay = tz.TZDateTime(
        riyadhTimezone,
        newAppointment.appointmentDate.year,
        newAppointment.appointmentDate.month,
        newAppointment.appointmentDate.day,
      );
      final endOfDay = startOfDay
          .add(const Duration(days: 1))
          .subtract(const Duration(milliseconds: 1));

      if (kDebugMode) {
        debugPrint('   • Time Range: $startOfDay → $endOfDay');
      }

      // قائمة الحالات النشطة
      final activeStatuses = [
        'pending',
        'confirmed',
        'scheduled',
        'calling',
        'in_progress',
        'ended_pending_confirmation',
        'completed',
      ];

      if (kDebugMode) {
        debugPrint('   • Active Statuses: ${activeStatuses.join(", ")}');
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      }

      // ✅ 1. استعلام مواعيد المريض (Patient-Centric Index)
      // الفهرس: patientId (ASC) + status (ASC) + appointmentTimestamp (ASC)
      if (kDebugMode) {
        debugPrint('📊 [Patient Query] Preparing query with compound index:');
        debugPrint('   • Index: patientId + status + appointmentTimestamp');
      }

      final patientQuery = _firestore
          .collection(AppConstants.collections.appointments)
          .where('patientId', isEqualTo: patientId)
          .where('status', whereIn: activeStatuses)
          .where(
            'appointmentTimestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay),
          )
          .where(
            'appointmentTimestamp',
            isLessThanOrEqualTo: Timestamp.fromDate(endOfDay),
          );

      // ✅ 2. استعلام مواعيد الطبيب (Doctor-Centric - Cloud Function)
      // تم نقل هذا الاستعلام إلى Cloud Function لتجاوز قيود التصاريح الأمنية
      if (kDebugMode) {
        debugPrint(
          '📊 [Doctor Query] Calling Cloud Function: checkDoctorAppointments',
        );
      }

      // ✅ استخدام الخادم في نفس المنطقة المرفوع عليها (europe-west1)
      final checkDoctorCall = _functions.httpsCallable(
        'checkDoctorAppointments',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
      );

      // ✅ تنفيذ الاستعلامين بشكل متوازي
      if (kDebugMode) {
        debugPrint(
          '⚡ [Parallel Execution] Running patient query and doctor cloud function...',
        );
      }

      final results = await Future.wait<dynamic>([
        _executeQueryWithRetry(
          patientQuery,
          queryName: 'Patient Conflict Check',
        ),
        () async {
          try {
            return await checkDoctorCall.call<Map<String, dynamic>>(<String, dynamic>{
              'doctorId': newAppointment.doctorId,
              'startTimeMs': startOfDay.millisecondsSinceEpoch,
              'endTimeMs': endOfDay.millisecondsSinceEpoch,
            });
          } on Object catch (e) {
            if (kDebugMode) {
              debugPrint('⚠️ [checkAppointmentConflict] Doctor Cloud Function query failed (non-fatal): $e');
            }
            return null;
          }
        }(),
      ]);

      final patientDocs =
          (results[0] as QuerySnapshot<Map<String, dynamic>>).docs;
      final doctorResult = results[1] as HttpsCallableResult<dynamic>?;
      final doctorRawData = doctorResult?.data;
      final doctorData = doctorRawData != null ? Map<String, dynamic>.from(doctorRawData as Map) : <String, dynamic>{};
      final doctorAppointmentsData =
          (doctorData['appointments'] ?? <dynamic>[]) as List<dynamic>;

      if (kDebugMode) {
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        debugPrint('📋 [Query Results Summary]:');
        debugPrint('   • Patient Conflicts Found: ${patientDocs.length}');
        debugPrint(
          '   • Doctor Conflicts Found: ${doctorAppointmentsData.length}',
        );
      }

      // دمج النتائج (مع إزالة التكرار)
      final allAppointments = <AppointmentModel>[];

      for (final doc in patientDocs) {
        final appointment = AppointmentModel.fromFirestore(doc);
        allAppointments.add(appointment);

        if (kDebugMode) {
          debugPrint(
            '   • Patient Appointment: ${doc.id} at ${appointment.timeSlot}',
          );
        }
      }

      for (final apptData in doctorAppointmentsData) {
        final data = Map<String, dynamic>.from(apptData as Map);
        // تجنب إضافة نفس الموعد مرتين (إذا كان المريض هو نفسه صاحب الطلب وتكرر الموعد)
        if (!allAppointments.any((app) => app.id == data['id'])) {
          // نحتاج لتحويل البيانات القادمة من Cloud Function إلى AppointmentModel
          // بما أن Cloud Function ترجع بيانات مختزلة، سنقوم بإنشاء موديل بسيط للتحقق فقط
          final appointment = AppointmentModel.fromJson({
            'id': data['id'] ?? '',
            'patientId': data['patientId'] ?? '',
            'patientName': '',
            'patientPhone': '',
            'doctorId': data['doctorId'] ?? '',
            'doctorName': data['doctorName'] ?? '',
            'specialization': '',
            'appointmentDate': newAppointment.appointmentDate.toIso8601String(),
            'timeSlot': data['timeSlot'] ?? '',
            'type': data['type'] == 'clinic' ? 'clinic' : 'video',
            'status': data['status'] ?? 'pending',
            'fee': 0.0,
            'createdAt': DateTime.now().toIso8601String(),
            'appointmentTimestamp': data['appointmentTimestamp'] != null
                ? Timestamp.fromMillisecondsSinceEpoch(data['appointmentTimestamp'] as int)
                : null,
          });

          allAppointments.add(appointment);

          if (kDebugMode) {
            debugPrint(
              '   • Doctor Appointment (via CF): ${data['id']} at ${appointment.timeSlot}',
            );
          }
        }
      }

      if (kDebugMode) {
        debugPrint('   • Total Unique Appointments: ${allAppointments.length}');
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      }

      // ✅ إنشاء appointmentTimestamp من fullDateTime
      final localDateTime = newAppointment.fullDateTime;
      final newApptTimestamp = tz.TZDateTime(
        riyadhTimezone,
        localDateTime.year,
        localDateTime.month,
        localDateTime.day,
        localDateTime.hour,
        localDateTime.minute,
      );
      final newAppointmentWithTimestamp = newAppointment.copyWith(
        appointmentTimestamp: newApptTimestamp,
      );

      // استخدام خدمة التحقق من التضارب
      if (kDebugMode) {
        debugPrint('🔍 [Conflict Validation] Running validation service...');
      }

      final validationResult = AppointmentConflictValidationService()
          .checkConflict(
            newAppointment: newAppointmentWithTimestamp,
            existingAppointments: allAppointments,
          );

      if (kDebugMode) {
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
        debugPrint('🎯 [Final Decision]:');
        debugPrint('   • Has Conflict: ${validationResult.hasConflict}');
        if (validationResult.hasConflict) {
          debugPrint('   • Conflict Reason: ${validationResult.message}');
        }
        debugPrint(
          '   • Decision: ${validationResult.hasConflict ? "BLOCK ❌" : "ALLOW ✅"}',
        );
        debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
      }

      return Right(validationResult.hasConflict);
    } on FirebaseException catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Firebase Exception]:');
        debugPrint('   • Code: ${e.code}');
        debugPrint('   • Message: ${e.message}');
        debugPrint('   • Stack Trace: ${e.stackTrace}');
      }

      if (e.code == 'failed-precondition') {
        // إذا وصلنا هنا، فهذا يعني أن جميع محاولات الـ Retry فشلت
        return const Left(
          ServerFailure(
            'الفهارس الأمنية لا تزال قيد الإعداد. يرجى المحاولة مرة أخرى بعد دقيقتين.',
          ),
        );
      }
      if (e.code == 'unavailable') {
        return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
      }
      return const Left(ServerFailure(_genericFailureMessage));
    } on SocketException catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Network Exception]: ${e.runtimeType}');
      }
      return const Left(ServerFailure('لا يوجد اتصال بالإنترنت'));
    } on TimeoutException catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Timeout Exception]: ${e.runtimeType}');
      }
      return const Left(
        ServerFailure('انتهت مهلة الاتصال. يرجى التحقق من اتصال الإنترنت'),
      );
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Unexpected Exception]: ${e.runtimeType}');
      }
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// Retrieves active appointments for a specific patient.
  ///
  /// This method fetches appointments with 'pending' or 'confirmed' status
  /// for a patient, ordered by appointment date in descending order.
  /// Excludes completed, cancelled, and missed appointments.
  ///
  /// **Active Statuses:**
  /// - pending: Awaiting doctor confirmation
  /// - confirmed: Doctor confirmed the appointment
  ///
  /// Parameters:
  /// - [patientId]: ID of the patient (required)
  ///
  /// Returns:
  /// - `Right(List<AppointmentModel>)`: List of active appointments
  /// - `Left(ServerFailure)`: Query failed
  ///
  /// Example:
  /// ```dart
  /// final result = await repository.getActiveAppointmentsForPatient('patient_123');
  /// result.fold(
  ///   (failure) => showError('فشل تحميل المواعيد النشطة'),
  ///   (appointments) => displayUpcomingAppointments(appointments),
  /// );
  /// ```
  @override
  Future<Either<Failure, List<AppointmentModel>>>
  getActiveAppointmentsForPatient(
    String patientId,
  ) async {
    try {
      final query = await _firestore
          .collection(AppConstants.collections.appointments)
          .where('patientId', isEqualTo: patientId)
          .where(
            'status',
            whereIn: [
              AppointmentStatus.pending.name,
              AppointmentStatus.confirmed.name,
              AppointmentStatus.endedPendingConfirmation.name,
            ],
          )
          .orderBy('appointmentDate', descending: true)
          .get();

      final appointments = <AppointmentModel>[];
      for (final doc in query.docs) {
        try {
          appointments.add(AppointmentModel.fromFirestore(doc));
        } on Object catch (e, st) {
          if (kDebugMode) {
            debugPrint('[Appt] parse error doc:${doc.id.substring(0, 6)}... $e');
            debugPrint('$st');
          }
        }
      }

      return Right(appointments);
    } on Exception {
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// Retrieves all active appointments for a specific date.
  ///
  /// This method fetches all appointments scheduled for a given date with
  /// active statuses (pending, confirmed, scheduled, completed). Excludes
  /// cancelled and missed appointments.
  ///
  /// **Timezone Handling:**
  /// - Uses Asia/Riyadh timezone for day boundaries
  /// - Queries appointmentTimestamp field for accuracy
  /// - Includes appointments from start of day (00:00:00) to end of day (23:59:59)
  ///
  /// **Active Statuses:**
  /// - pending: Awaiting confirmation
  /// - confirmed: Confirmed by doctor
  /// - scheduled: Scheduled with specific time
  /// - completed: Appointment finished
  ///
  /// **Use Cases:**
  /// - Doctor's daily schedule view
  /// - Clinic capacity planning
  /// - Conflict detection for specific dates
  ///
  /// Parameters:
  /// - [date]: Date to query appointments for (required)
  ///
  /// Returns:
  /// - `Right(List<AppointmentModel>)`: List of appointments for the date
  /// - `Left(ServerFailure)`: Query failed
  ///
  /// Example:
  /// ```dart
  /// final today = DateTime.now();
  /// final result = await repository.getActiveAppointmentsForDate(today);
  /// result.fold(
  ///   (failure) => showError('فشل تحميل مواعيد اليوم'),
  ///   (appointments) => displayDailySchedule(appointments),
  /// );
  /// ```
  @override
  Future<Either<Failure, List<AppointmentModel>>> getActiveAppointmentsForDate(
    DateTime date,
  ) async {
    try {
      // ✅ تحديد بداية ونهاية اليوم بتوقيت الرياض
      final startOfDay = DateTime(date.year, date.month, date.day);
      final endOfDay = startOfDay
          .add(const Duration(days: 1))
          .subtract(const Duration(milliseconds: 1));

      // ✅ استعلام قاعدة البيانات
      // نستخدم appointmentTimestamp للدقة في الوقت
      // ونستثني المواعيد الملغية
      final query = await _firestore
          .collection(AppConstants.collections.appointments)
          .where(
            'appointmentTimestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay),
          )
          .where(
            'appointmentTimestamp',
            isLessThanOrEqualTo: Timestamp.fromDate(endOfDay),
          )
          .where(
            'status',
            whereIn: const [
              'pending',
              'confirmed',
              'scheduled',
              'completed',
              'calling',
              'in_progress',
              'ended_pending_confirmation',
            ],
          )
          .get();

      final appointments = <AppointmentModel>[];
      for (final doc in query.docs) {
        try {
          appointments.add(AppointmentModel.fromFirestore(doc));
        } on Object catch (e, st) {
          if (kDebugMode) {
            debugPrint('[Appt] parse error doc:${doc.id.substring(0, 6)}... $e');
            debugPrint('$st');
          }
        }
      }

      return Right(appointments);
    } on Exception {
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// Books an appointment using a Firestore transaction to prevent race conditions.
  ///
  /// This method uses a separate 'appointment_slots' collection to act as a lock
  /// for a specific doctor's time slot. The document ID is formatted as:
  /// `doctor_[doctorId]_[timestamp_ms]`.
  @override
  Future<Either<Failure, Unit>> bookAppointment(
    AppointmentModel appointment,
  ) async {
    try {
      final guard = connectivityGuard(_connectivity);
      if (guard != null) return Left(guard);

      final riyadhTimezone = tz.getLocation('Asia/Riyadh');
      final appointmentTimestamp = tz.TZDateTime.from(
        appointment.fullDateTime,
        riyadhTimezone,
      );

      // 1. Validation: 15-minute minimum advance booking time
      final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
          ? GetIt.I<ServerTimeService>()
          : ServerTimeService();
      final now = tz.TZDateTime.from(serverTimeService.nowUtc, riyadhTimezone);
      if (appointmentTimestamp.isBefore(
        now.add(const Duration(minutes: 15)),
      )) {
        return const Left(ServerFailure('عذراً، يجب حجز الموعد قبل 15 دقيقة على الأقل من وقت بدئه.'));
      }

      // predictable slot ID for doctor locking
      final slotId =
          '${appointment.doctorId}_${appointmentTimestamp.millisecondsSinceEpoch}';
      final slotRef = _firestore.collection('appointment_slots').doc(slotId);
      final appointmentRef = _firestore
          .collection(AppConstants.collections.appointments)
          .doc(appointment.id);

      if (kDebugMode) {
        debugPrint(
          '🔄 [AppointmentRepository] Starting booking transaction...',
        );
        final maskedDoc = appointment.doctorId.length > 6
            ? '${appointment.doctorId.substring(0, 6)}...'
            : appointment.doctorId;
        debugPrint('   • Slot ID: ${maskedDoc}_${appointmentTimestamp.millisecondsSinceEpoch}');
      }

      await _firestore.runTransaction<void>((transaction) async {
        // 2. Check if doctor's slot is already taken
        final slotDoc = await transaction.get(slotRef);
        if (slotDoc.exists) {
          throw Exception(_slotAlreadyBookedMessage);
        }

        // 3. Mark slot as busy (Locking)
        transaction
          ..set(slotRef, {
            'appointmentId': appointment.id,
            'patientId': appointment.patientId,
            'doctorId': appointment.doctorId,
            'timestamp': Timestamp.fromDate(appointmentTimestamp),
            'createdAt': FieldValue.serverTimestamp(),
          })
          // 4. Save the actual appointment
          ..set(
            appointmentRef,
            appointment
                .copyWith(appointmentTimestamp: appointmentTimestamp)
                .toJson(),
          );
      });

      if (kDebugMode) {
        debugPrint('✅ [AppointmentRepository] Booking transaction completed');
      }

      return const Right(unit);
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint(
          '❌ [AppointmentRepository] Booking failed: ${e.runtimeType}',
        );
      }
      if (e.toString().contains(_slotAlreadyBookedMessage)) {
        return const Left(ServerFailure(_slotAlreadyBookedMessage));
      }
      return const Left(ServerFailure(_genericFailureMessage));
    }
  }

  /// مراقبة مواعيد المريض في الوقت الفعلي
  /// Real-time stream of all appointments for the patient.
  ///
  /// Uses Firestore [snapshots()] so the stream emits a new list whenever
  /// any appointment document changes — enabling the patient's UI to
  /// react immediately when the doctor starts a call.
  @override
  Stream<List<AppointmentModel>> watchAppointmentsForPatient(String patientId) {
    return _firestore
        .collection(AppConstants.collections.appointments)
        .where('patientId', isEqualTo: patientId)
        .snapshots()
        .map((snapshot) {
          final appointments = <AppointmentModel>[];
          for (final doc in snapshot.docs) {
            try {
              final apt = AppointmentModel.fromFirestore(doc);
              final pStatus = apt.paymentStatus;
              if (apt.status == AppointmentStatus.pending &&
                  (pStatus == 'unpaid' ||
                      pStatus == 'pending' ||
                      pStatus == 'failed' ||
                      pStatus == 'expired')) {
                continue;
              }
              appointments.add(apt);
            } on Object catch (e, st) {
              if (kDebugMode) {
                debugPrint(
                  '[Appt] stream parse error doc:${doc.id.substring(0, 6)}... $e',
                );
                debugPrint('$st');
              }
            }
          }
          appointments.sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));
          return appointments;
        });
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> initiateFawaterkPayment({
    required String doctorId,
    required String patientId,
    required DateTime date,
    required String timeSlot,
    required double fee,
    required String currency,
    required bool isVideoConsultation,
    String? notes,
    String? bookingSource,
    String? assessmentId,
    String? resultBand,
    String? referralTargetKey,
    String? platform,
    int? appointmentTimestampMs,
    String? timezone,
  }) async {
    try {
      final guard = connectivityGuard(_connectivity);
      if (guard != null) return Left(guard);

      try {
        if (kDebugMode) {
          debugPrint('ℹ️ [Fawaterak CF] Validating and refreshing auth token before calling Cloud Function...');
        }
        await _tokenRefreshService.validateAndRefreshTokenIfNeeded();

        final callable = _functions.httpsCallable(
          'initiateFawaterkPayment',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 20)),
        );

        final result = await callable.call<Map<String, dynamic>?>(
          <String, dynamic>{
            'doctorId': doctorId,
            'patientId': patientId,
            'date': date.toIso8601String(),
            'timeSlot': timeSlot,
            'fee': fee,
            'currency': currency,
            'isVideoConsultation': isVideoConsultation,
            'notes': notes,
            'bookingSource': bookingSource,
            'assessmentId': assessmentId,
            'assessmentResultBand': resultBand,
            'referralTargetKey': referralTargetKey,
            'platform': platform,
            'appointmentTimestampMs': appointmentTimestampMs,
            'timezone': timezone,
          },
        );

        final rawData = result.data;
        if (rawData == null) throw Exception('No data received');
        final data = Map<String, dynamic>.from(rawData);

        if (kDebugMode) {
          debugPrint('✅ [Fawaterak CF] Initiate payment result: $data');
        }

        return Right(data);
      } on FirebaseFunctionsException catch (cfError) {
        if (kDebugMode) {
          debugPrint('⚠️ [Fawaterak CF] Cloud Function failed: $cfError');
          debugPrint('   • Code: ${cfError.code}');
          debugPrint('   • Message: ${cfError.message}');
        }
        return Left(ServerFailure(cfError.message ?? 'فشل الاتصال بخدمة الدفع. يرجى المحاولة لاحقاً.'));
      } on Exception catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ [Fawaterak CF] Unexpected error: $e');
        }
        return Left(ServerFailure('حدث خطأ غير متوقع: $e'));
      }
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [Fawaterak Fallback] Unexpected error: $e');
      }
      final cleanMessage = e.toString().replaceAll('Exception: ', '');
      return Left(ServerFailure(cleanMessage));
    }
  }
}
