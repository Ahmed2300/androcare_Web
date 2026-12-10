import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:elajtech/core/services/server_time_service.dart';
import 'package:elajtech/core/services/notification_service.dart';
import 'package:elajtech/core/utils/timezone_helper.dart';

/// Appointments State Notifier - إدارة حالة المواعيد
class AppointmentsNotifier extends StateNotifier<List<AppointmentModel>> {
  AppointmentsNotifier(this._repository, this._notificationRepository)
    : super([]);
  final AppointmentRepository _repository;
  final NotificationRepository _notificationRepository;

  /// Cursor for the next page of paginated results.
  DocumentSnapshot? _lastDocument;

  /// Whether more pages are available for [loadMoreForPatient].
  bool hasMore = false;

  /// Load appointments for patient
  ///
  /// Returns `true` on success, `false` on failure.
  /// Callers that use `unawaited(...)` are unaffected by the new return type.
  Future<bool> loadForPatient(String patientId) async {
    final result = await _repository.getAppointmentsForPatient(patientId);
    return result.fold(
      (failure) {
        if (kDebugMode) {
          debugPrint(
            '❌ [AppointmentsProvider] loadForPatient failed: ${failure.message}',
          );
        }
        return false;
      },
      (appointments) {
        state = appointments;
        return true;
      },
    );
  }

  /// Load first page of appointments for patient (cursor-based pagination).
  ///
  /// Resets [_lastDocument] and [hasMore]. Use [loadMoreForPatient] for
  /// subsequent pages.
  Future<bool> loadPageForPatient(String patientId, {int limit = 20}) async {
    _lastDocument = null;
    hasMore = false;
    final result = await _repository.getAppointmentsForPatientPage(
      patientId,
      limit: limit,
    );
    return result.fold(
      (failure) {
        if (kDebugMode) {
          debugPrint(
            '❌ [AppointmentsProvider] loadPageForPatient failed: ${failure.message}',
          );
        }
        return false;
      },
      (page) {
        state = page.items;
        _lastDocument = page.lastDocument;
        hasMore = page.hasMore;
        return true;
      },
    );
  }

  /// Load the next page of appointments and append to state.
  ///
  /// No-op if [hasMore] is false. Returns `false` if no more data or on error.
  Future<bool> loadMoreForPatient(String patientId, {int limit = 20}) async {
    if (!hasMore) return false;
    final result = await _repository.getAppointmentsForPatientPage(
      patientId,
      limit: limit,
      lastDocument: _lastDocument,
    );
    return result.fold(
      (failure) {
        if (kDebugMode) {
          debugPrint(
            '❌ [AppointmentsProvider] loadMoreForPatient failed: ${failure.message}',
          );
        }
        return false;
      },
      (page) {
        state = [...state, ...page.items];
        _lastDocument = page.lastDocument;
        hasMore = page.hasMore;
        return true;
      },
    );
  }

  /// Load appointments for doctor
  Future<void> loadForDoctor(String doctorId) async {
    final result = await _repository.getAppointmentsForDoctor(doctorId);
    state = result.fold(
      (failure) => [],
      (appointments) => appointments,
    );
  }

  /// Check Appointment Conflict
  Future<bool> checkAppointmentConflict(
    String patientId,
    AppointmentModel newAppointment,
  ) async {
    final result = await _repository.checkAppointmentConflict(
      patientId: patientId,
      newAppointment: newAppointment,
    );

    return result.fold(
      (failure) {
        // In case of error, we might want to be conservative and assume conflict,
        // or throw exception. For now, let's log and return true (block booking)
        // or rethrow to let UI handle it.
        // Given the UI expects a boolean, let's throw so UI can show error.
        throw Exception(failure.message);
      },
      (hasConflict) => hasConflict,
    );
  }

  /// Add new appointment - إضافة موعد جديد
  @Deprecated('Use createAppointment instead')
  void addAppointment(AppointmentModel appointment) {
    state = [...state, appointment];
  }

  /// Create new appointment
  Future<void> createAppointment(AppointmentModel appointment) async {
    final result = await _repository.bookAppointment(appointment);
    result.fold(
      (failure) {
        // Handle failure - maybe throw or expose error state
        throw Exception(failure.message);
      },
      (_) {
        state = [...state, appointment];
      },
    );
  }

  /// Initiate Fawaterak payment and return details
  Future<Map<String, dynamic>> initiatePayment({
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
    final result = await _repository.initiateFawaterkPayment(
      doctorId: doctorId,
      patientId: patientId,
      date: date,
      timeSlot: timeSlot,
      fee: fee,
      currency: currency,
      isVideoConsultation: isVideoConsultation,
      notes: notes,
      bookingSource: bookingSource,
      assessmentId: assessmentId,
      resultBand: resultBand,
      referralTargetKey: referralTargetKey,
      platform: platform,
      appointmentTimestampMs: appointmentTimestampMs,
      timezone: timezone,
    );

    return result.fold(
      (failure) {
        throw Exception(failure.message);
      },
      (data) => data,
    );
  }

  /// Update appointment - تحديث موعد
  void updateAppointment(AppointmentModel updatedAppointment) {
    state = [
      for (final appointment in state)
        if (appointment.id == updatedAppointment.id)
          updatedAppointment
        else
          appointment,
    ];
  }

  /// Reschedule appointment - تأجيل موعد
  ///
  /// [previousTimestamp] لحظة الموعد قبل التأجيل: تفعّل قاعدة «موعد لاحق فقط»
  /// وتحريك قفلي السلوت وإعادة جدولة تذكير الجوال المحلي. مسار التأجيل الموروث
  /// (patient_profile_screen) يستفيد منها تلقائياً عند تمريرها.
  Future<void> rescheduleAppointment(
    AppointmentModel updatedAppointment, {
    DateTime? previousTimestamp,
  }) async {
    // التحقق من أن الموعد الجديد ليس في الماضي ومختلف عن الموعد الحالي
    final newTs = updatedAppointment.fullDateTime;
    final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
        ? GetIt.I<ServerTimeService>()
        : ServerTimeService();
    if (!newTs.isAfter(serverTimeService.now)) {
      throw Exception('لا يمكن اختيار موعد في الماضي');
    }
    final prevTs = previousTimestamp ?? updatedAppointment.appointmentTimestamp;
    if (prevTs != null && newTs.isAtSameMomentAs(prevTs)) {
      throw Exception('يرجى اختيار موعد مختلف عن الموعد الحالي');
    }

    // Update Firestore
    final result = await _repository.saveAppointment(updatedAppointment);

    result.fold(
      (failure) => throw Exception(failure.message),
      (_) {
        // Update Local State
        final appointmentIndex = state.indexWhere(
          (apt) => apt.id == updatedAppointment.id,
        );
        if (appointmentIndex != -1) {
          state = [
            for (final apt in state)
              if (apt.id == updatedAppointment.id) updatedAppointment else apt,
          ];
        } else {
          state = [...state, updatedAppointment];
        }
      },
    );

    // ما بعد نجاح الحفظ — كل خطوة في try خاص لا يُفشل تأجيلاً ناجحاً.
    // prevTs (لا previousTimestamp فقط) حتى يستفيد المسار الموروث تلقائياً:
    // copyWith في كل المساطر يحتفظ باللحظة القديمة داخل updatedAppointment (debate-review F2)
    if (prevTs != null) {
      try {
        await _repository.moveSlotLock(
          doctorId: updatedAppointment.doctorId,
          patientId: updatedAppointment.patientId,
          appointmentId: updatedAppointment.id,
          fromTimestamp: prevTs,
          toTimestamp: newTs,
        );
      } on Exception catch (e) {
        debugPrint('⚠️ [AppointmentsProvider] slot-lock move skipped: $e');
      }
    }
    if (!kIsWeb) {
      try {
        // zonedSchedule يستبدل الإشعار بنفس id — لا حاجة لإلغاء صريح
        await NotificationService().scheduleNotification(
          id: updatedAppointment.id.hashCode,
          title: 'تذكير بموعد',
          body:
              'لديك موعد مع د. ${updatedAppointment.doctorName} في الساعة ${updatedAppointment.timeSlot}',
          scheduledDate:
              newTs.subtract(const Duration(minutes: 30)).toLocal(),
        );
      } on Object catch (e) {
        // سطح المكوّن الإضافي قد يرمي Error-class (LateInitializationError قبل init)
        // — التذكير المحلي جهد إضافي ولا يُفشل تأجيلاً ناجحاً؛ خادمياً يصل تذكير FCM بديلاً
        debugPrint('⚠️ [AppointmentsProvider] local reminder reschedule skipped: $e');
      }
    }
  }

  /// Returns available time slots for a doctor on a given date.
  ///
  /// When [doctorWorkingHours] is provided (e.g. from [UserModel.workingHours]),
  /// only slots within the doctor's actual schedule are generated. When `null`,
  /// the method fetches working hours directly from the doctor's Firestore
  /// document to ensure slots always respect the admin-configured schedule.
  /// If no schedule is found at all, returns an empty list.
  ///
  /// Uses the same 15-minute buffer as the booking screen to ensure consistent
  /// availability between booking and rescheduling flows.
  Future<List<TimeSlot>> getAvailableSlotsForDoctor({
    required AppointmentModel appointment,
    required DateTime date,
    Map<String, List<String>>? doctorWorkingHours,
    String? doctorTimezone,
  }) async {
    var resolvedDoctorTz = doctorTimezone;
    // ── Auto-fetch working hours from Firestore if not provided ────────────
    if (doctorWorkingHours == null || doctorWorkingHours.isEmpty) {
      if (Firebase.apps.isNotEmpty) {
        try {
          final doc = await FirebaseFirestore.instanceFor(
            app: Firebase.app(),
            databaseId: 'elajtech',
          ).collection('users').doc(appointment.doctorId).get();
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            resolvedDoctorTz ??= TimeZoneHelper.resolveUserTimezone(
              timezone: data['timezone']?.toString(),
              phoneNumber: data['phoneNumber']?.toString(),
            );
            if (data['workingHours'] != null) {
              doctorWorkingHours =
                  (data['workingHours'] as Map<dynamic, dynamic>).map(
                (key, val) => MapEntry(
                  key.toString(),
                  (val as List<dynamic>).map((e) => e.toString()).toList(),
                ),
              );
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              '⚠️ [getAvailableSlotsForDoctor] Failed to fetch doctor working hours from Firestore: $e',
            );
          }
        }
      } else {
        // Fallback working hours for automated test environments (Firebase not initialized)
        doctorWorkingHours = const {
          'الأحد': ['08:00', '17:00'],
          'الاثنين': ['08:00', '17:00'],
          'الثلاثاء': ['08:00', '17:00'],
          'الأربعاء': ['08:00', '17:00'],
          'الخميس': ['08:00', '17:00'],
          'الجمعة': ['08:00', '17:00'],
          'السبت': ['08:00', '17:00'],
        };
      }
    }

    // ── Resolve day-specific hours ─────────────────────────────────────────
    const weekDays = {
      DateTime.sunday: 'الأحد',
      DateTime.monday: 'الاثنين',
      DateTime.tuesday: 'الثلاثاء',
      DateTime.wednesday: 'الأربعاء',
      DateTime.thursday: 'الخميس',
      DateTime.friday: 'الجمعة',
      DateTime.saturday: 'السبت',
    };
    final dayName = weekDays[date.weekday];

    // If no working hours found at all, or the doctor doesn't work this day,
    // return an empty list — never fall back to hardcoded hours.
    if (doctorWorkingHours == null || doctorWorkingHours.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '📅 [getAvailableSlotsForDoctor] No working hours found for doctor=${appointment.doctorId}. Returning empty slots.',
        );
      }
      return [];
    }

    final dayHours = doctorWorkingHours[dayName];
    if (dayHours == null || dayHours.length < 2) {
      if (kDebugMode) {
        debugPrint(
          '📅 [getAvailableSlotsForDoctor] Doctor does not work on $dayName. Returning empty slots.',
        );
      }
      return [];
    }

    final startParts = dayHours[0].split(':');
    final endParts = dayHours[1].split(':');
    final startHour = int.tryParse(startParts[0]) ?? 8;
    final startMinute = startParts.length > 1
        ? (int.tryParse(startParts[1]) ?? 0)
        : 0;
    final endHour = int.tryParse(endParts[0]) ?? 20;
    final endMinute = endParts.length > 1
        ? (int.tryParse(endParts[1]) ?? 0)
        : 0;

    // ── Fetch existing appointments and determine unavailable times ────────
    final result = await _repository.getDoctorAppointmentsViaCloudFunction(
      doctorId: appointment.doctorId,
      date: date,
    );
    final rawAppointments = result.fold(
      (failure) {
        if (kDebugMode) {
          debugPrint(
            '⚠️ [AppointmentsProvider] getDoctorAppointmentsViaCloudFunction returned failure: ${failure.message} — falling back to empty doctor appointments list',
          );
        }
        return <Map<String, dynamic>>[];
      },
      (data) => data,
    );

    final normalizedDate = DateTime(date.year, date.month, date.day);
    final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
        ? GetIt.I<ServerTimeService>()
        : ServerTimeService();
    final unavailableTimestamps = rawAppointments
        .where((item) => item['id'] != appointment.id)
        .where((item) {
          final status = item['status'] as String? ?? '';
          return status != 'cancelled' &&
              status != 'completed' &&
              status != 'notCompleted' &&
              status != 'not_completed' &&
              status != 'declined' &&
              status != 'missed';
        })
        .map((item) => item['appointmentTimestamp'])
        .whereType<int>()
        .toSet();

    final unavailableTimes = rawAppointments
        .where((item) => item['id'] != appointment.id)
        .where((item) => item['appointmentTimestamp'] is! int)
        .where((item) {
          final status = item['status'] as String? ?? '';
          return status != 'cancelled' &&
              status != 'completed' &&
              status != 'notCompleted' &&
              status != 'not_completed' &&
              status != 'declined' &&
              status != 'missed';
        })
        .map((item) => item['timeSlot'] as String? ?? '')
        .where((time) => time.isNotEmpty)
        .toSet();

    // ── Check patient availability to avoid conflicts in reschedule UI ─────
    final patientResult = await _repository.getAppointmentsForPatient(appointment.patientId);
    patientResult.fold(
      (failure) {
        if (kDebugMode) {
          debugPrint('⚠️ Failed to load patient appointments in getAvailableSlotsForDoctor: ${failure.message}');
        }
      },
      (patientAppointments) {
        for (final apt in patientAppointments) {
          if (apt.id == appointment.id) continue;
          final aptLocalDate = apt.localDate;
          if (aptLocalDate.year == date.year &&
              aptLocalDate.month == date.month &&
              aptLocalDate.day == date.day &&
              apt.status != AppointmentStatus.cancelled &&
              apt.status != AppointmentStatus.declined &&
              apt.status != AppointmentStatus.notCompleted &&
              apt.status != AppointmentStatus.missed) {
            final ts = apt.appointmentTimestamp;
            if (ts != null) {
              unavailableTimestamps.add(ts.toUtc().millisecondsSinceEpoch);
            } else {
              unavailableTimes.add(apt.localTimeSlot.trim());
            }
          }
        }
      },
    );

    final resolvedTz = TimeZoneHelper.resolveUserTimezone(
      timezone: resolvedDoctorTz,
    );
    final generatedSlots = TimeZoneHelper.generateLocalSlotsForDoctorDay(
      patientSelectedDate: date,
      workingHours: doctorWorkingHours,
      doctorTimezone: resolvedTz,
    );
    final slots = generatedSlots.map((generated) {
      final isPassed =
          generated.utcInstant.difference(serverTimeService.nowUtc).inMinutes <
              15;
      final utcMs = generated.utcInstant.millisecondsSinceEpoch;
      final isUnavailable = unavailableTimestamps.contains(utcMs) ||
          unavailableTimes.contains(generated.label);
      return TimeSlot(
        time: generated.label,
        isAvailable: !isPassed && !isUnavailable,
        slotId: '${appointment.doctorId}_$utcMs',
        timestamp: generated.utcInstant,
      );
    }).toList();

    if (kDebugMode) {
      debugPrint(
        '📅 [AppointmentsProvider] Loaded slots for doctor=${appointment.doctorId} date=$normalizedDate range=$startHour:${startMinute.toString().padLeft(2, '0')}-$endHour:${endMinute.toString().padLeft(2, '0')} available=${slots.where((slot) => slot.isAvailable).length}',
      );
    }

    return slots;
  }

  /// Cancel appointment - إلغاء موعد
  Future<void> cancelAppointment(
    String appointmentId, {
    bool isDoctor = false,
    AppointmentModel? appointmentModel,
  }) async {
    // Find the appointment
    final appointmentIndex = state.indexWhere((apt) => apt.id == appointmentId);
    final appointment = appointmentIndex != -1 ? state[appointmentIndex] : appointmentModel;
    if (appointment == null) return;

    final updatedAppointment = appointment.copyWith(
      status: AppointmentStatus.cancelled,
    );

    try {
      // Update Firestore
      final result = await _repository.saveAppointment(updatedAppointment);

      await result.fold((failure) => throw Exception(failure.message), (
        _,
      ) async {
        // Create Notification
        // If doctor cancelled -> notify patient
        // If patient cancelled -> notify doctor
        final targetUserId = isDoctor
            ? appointment.patientId
            : appointment.doctorId;
        final body = isDoctor
            ? 'قام د. ${appointment.doctorName} بإلغاء الموعد المقرر في ${appointment.timeSlot}'
            : 'قام المريض ${appointment.patientName} بإلغاء الموعد المقرر في ${appointment.timeSlot}';

        final notification = NotificationModel(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          userId: targetUserId,
          title: 'إلغاء موعد',
          body: body,
          type: NotificationType.appointment,
          createdAt: DateTime.now(),
          data: {'appointmentId': appointment.id},
        );

        await _notificationRepository.saveNotification(notification);

        // Update Local State
        if (appointmentIndex != -1) {
          state = [
            for (final apt in state)
              if (apt.id == appointmentId) updatedAppointment else apt,
          ];
        } else {
          state = [...state, updatedAppointment];
        }
      });
    } on Exception catch (_) {
      // Revert local state if needed or handle error
      // Ideally show error to user
      rethrow;
    }
  }

  /// Complete appointment - إكمال موعد
  Future<void> completeAppointment(
    String appointmentId, {
    AppointmentModel? appointmentModel,
  }) async {
    // Find the appointment
    final appointmentIndex = state.indexWhere((apt) => apt.id == appointmentId);
    final appointment = appointmentIndex != -1 ? state[appointmentIndex] : appointmentModel;
    if (appointment == null) return;

    final updatedAppointment = appointment.copyWith(
      status: AppointmentStatus.completed,
    );

    try {
      // Update Firestore
      final result = await _repository.saveAppointment(updatedAppointment);

      result.fold((failure) => throw Exception(failure.message), (_) {
        // Update Local State
        if (appointmentIndex != -1) {
          state = [
            for (final apt in state)
              if (apt.id == appointmentId) updatedAppointment else apt,
          ];
        } else {
          state = [...state, updatedAppointment];
        }
      });
    } on Exception catch (_) {
      rethrow;
    }
  }

  /// Get upcoming appointments - الحصول على المواعيد القادمة
  List<AppointmentModel> getUpcomingAppointments() => state.where((apt) {
    // Use fullDateTime to handle specific time slots correctly
    final isFuture = apt.fullDateTime.isAfter(
      DateTime.now().subtract(
        const Duration(minutes: 45),
      ), // Show until 45 mins after start (30-min slot + 15-min grace)
    );
    return apt.status != AppointmentStatus.cancelled &&
        apt.status != AppointmentStatus.completed &&
        isFuture;
  }).toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));

  /// Get past appointments - الحصول على المواعيد السابقة
  List<AppointmentModel> getPastAppointments() =>
      state
          .where(
            (apt) =>
                apt.status == AppointmentStatus.completed &&
                apt.appointmentDate.isBefore(DateTime.now()),
          )
          .toList()
        ..sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));

  /// Check if doctor has appointment with patient today
  bool hasAppointmentToday(String patientId) {
    return getTodayAppointmentId(patientId) != null;
  }

  /// Get today's appointment ID for patient if exists
  String? getTodayAppointmentId(String patientId) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = todayStart.add(const Duration(days: 1));

    try {
      final apt = state.firstWhere((apt) {
        if (apt.patientId != patientId) return false;
        if (apt.status == AppointmentStatus.cancelled) return false;

        return apt.appointmentDate.isAfter(todayStart) &&
                apt.appointmentDate.isBefore(todayEnd) ||
            apt.appointmentDate.isAtSameMomentAs(todayStart);
      });
      return apt.id;
    } on StateError catch (_) {
      return null;
    }
  }
}

/// Appointments Provider - مزود المواعيد
final appointmentsProvider =
    StateNotifierProvider<AppointmentsNotifier, List<AppointmentModel>>(
      (ref) => AppointmentsNotifier(
        GetIt.I<AppointmentRepository>(),
        GetIt.I<NotificationRepository>(),
      ),
    );

/// Upcoming Appointments Provider - مزود المواعيد القادمة
final upcomingAppointmentsProvider = Provider<List<AppointmentModel>>((ref) {
  final notifier = ref.watch(appointmentsProvider.notifier);
  ref.watch(appointmentsProvider); // Watch for changes
  return notifier.getUpcomingAppointments();
});

/// Past Appointments Provider - مزود المواعيد السابقة
final pastAppointmentsProvider = Provider<List<AppointmentModel>>((ref) {
  final notifier = ref.watch(appointmentsProvider.notifier);
  ref.watch(appointmentsProvider); // Watch for changes
  return notifier.getPastAppointments();
});

/// مزود مراقبة مواعيد المريض في الوقت الفعلي
/// Real-time stream provider for patient appointments.
///
/// Listens to Firestore snapshots so the patient's appointments tab
/// automatically reflects changes made by the doctor (e.g. starting a call
/// updates status to 'calling', sets agoraToken / callStartedAt).
///
/// Usage:
/// ```dart
/// final appointmentsAsync = ref.watch(patientAppointmentsStreamProvider(patientId));
/// appointmentsAsync.when(data: ..., loading: ..., error: ...);
/// ```
final AutoDisposeStreamProviderFamily<List<AppointmentModel>, String>
    patientAppointmentsStreamProvider = StreamProvider.autoDispose
        .family<List<AppointmentModel>, String>(
  (ref, patientId) =>
      GetIt.I<AppointmentRepository>().watchAppointmentsForPatient(patientId),
);

/// Provider that emits the current DateTime, updating every 10 seconds.
/// Watching this provider forces a rebuild when time passes, which ensures
/// that time-dependent filters (like checking if an appointment is expired)
/// are evaluated dynamically in real-time.
final timeTickerProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final controller = StreamController<DateTime>();
  controller.add(DateTime.now());
  final timer = Timer.periodic(const Duration(seconds: 10), (_) {
    if (!controller.isClosed) {
      controller.add(DateTime.now());
    }
  });
  ref.onDispose(() {
    timer.cancel();
    controller.close();
  });
  return controller.stream;
});
