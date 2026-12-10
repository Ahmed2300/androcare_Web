/// Ignore redundant argument values lint because explicit default values in `clearCallSession` are required for clarity.
// ignore_for_file: avoid_redundant_argument_values

/// Represents a medical appointment between a doctor and patient in the AndroCare360 system.
///
/// This model stores all appointment details including scheduling information,
/// participant IDs, status tracking, and video call integration with Agora SDK.
/// It supports both video consultations and in-clinic appointments.
///
/// **Firestore Collection:** `appointments`
///
/// **Status Values:**
/// - `pending`: Appointment requested, awaiting doctor confirmation
/// - `confirmed`: Doctor confirmed, appointment scheduled
/// - `scheduled`: Appointment has been scheduled with specific date/time
/// - `completed`: Appointment finished successfully
/// - `cancelled`: Appointment cancelled by doctor or patient
/// - `missed`: Patient did not attend the scheduled appointment
///
/// **Appointment Types:**
/// - `video`: Video consultation using Agora RTC
/// - `clinic`: In-person clinic visit
///
/// **Usage Example:**
/// ```dart
/// final appointment = AppointmentModel(
///   id: 'apt_123',
///   patientId: 'patient_456',
///   patientName: 'Ahmed Ali',
///   patientPhone: '+966500000001',
///   doctorId: 'doctor_789',
///   doctorName: 'Dr. Sarah Ahmed',
///   specialization: 'Nutrition',
///   appointmentDate: DateTime(2024, 3, 15),
///   timeSlot: '10:00 ص',
///   type: AppointmentType.video,
///   status: AppointmentStatus.confirmed,
///   fee: 150.0,
///   createdAt: DateTime.now(),
///   agoraChannelName: 'appointment_123',
///   meetingProvider: 'agora',
/// );
/// ```
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/utils/timezone_helper.dart';
import 'package:elajtech/shared/utils/json_helpers.dart';
import 'package:flutter/foundation.dart';

class AppointmentModel {
  AppointmentModel({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.patientPhone,
    required this.doctorId,
    required this.doctorName,
    required this.specialization,
    required this.appointmentDate,
    required this.timeSlot,
    required this.type,
    required this.status,
    required this.fee,
    required this.createdAt,
    this.notes,
    this.meetingLink,
    // حقول جدولة المواعيد
    this.scheduledDateTime,
    this.reminderSent = false,
    // ✅ جديد: Timestamp للتوقيت الصحيح (للتحقق من 24 ساعة)
    this.appointmentTimestamp,
    // 🎥 حقول Agora SDK
    this.agoraChannelName,
    this.agoraToken,
    this.agoraUid,
    this.meetingProvider = 'agora',
    this.callSessionId,
    this.callStartedAt,
    this.confirmationDeadlineAt,
    this.callSessionActive = false,
    this.bookingSource,
    this.assessmentId,
    this.assessmentResultBand,
    this.referralTargetKey,
    this.completedAt,
    this.confirmedAt,
    this.paymentStatus,
    this.paymentInvoiceId,
    this.paymentInvoiceUrl,
    this.paymentInvoiceKey,
    this.currency,
  });

  /// Creates an AppointmentModel from JSON data.
  ///
  /// This factory constructor parses JSON data from Firestore or API responses
  /// and creates an AppointmentModel instance. It handles type conversions and
  /// provides default values for optional fields.
  ///
  /// Parameters:
  /// - [json]: Map containing appointment data with all required fields
  ///
  /// Returns a fully initialized AppointmentModel instance.
  ///
  /// Throws [FormatException] if date strings are malformed.
  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    final status = _statusFromString(json['status'] as String?);

    return AppointmentModel(
      id: json['id'] as String,
      patientId: json['patientId'] as String,
      patientName: json['patientName'] as String,
      patientPhone: json['patientPhone'] as String,
      doctorId: json['doctorId'] as String,
      doctorName: json['doctorName'] as String,
      specialization: json['specialization'] as String,
      appointmentDate: parseRiyadhDate(json['appointmentDate']),
      timeSlot: json['timeSlot'] as String,
      type: AppointmentType.values.firstWhere(
        (e) => e.toString() == 'AppointmentType.${json['type']}',
        orElse: () => AppointmentType.video,
      ),
      status: status,
      fee: (json['fee'] as num).toDouble(),
      notes: json['notes'] as String?,
      meetingLink: json['meetingLink'] as String?,
      createdAt: JsonHelpers.parseDateTime(json['createdAt']),
      // حقول جدولة المواعيد
      scheduledDateTime: JsonHelpers.parseDateTimeOrNull(
        json['scheduledDateTime'],
      ),
      reminderSent: json['reminderSent'] as bool? ?? false,
      // ✅ جديد: قراءة appointmentTimestamp
      appointmentTimestamp: _parseAppointmentTimestamp(
        json['appointmentTimestamp'],
      ),
      // 🎥 حقول Agora SDK
      agoraChannelName:
          (json['channelName'] ?? json['agoraChannelName']) as String?,
      agoraToken: json['agoraToken'] as String?,
      agoraUid: _parseAgoraUid(json['agoraUid']),
      meetingProvider: json['meetingProvider'] as String? ?? 'agora',
      callSessionId: json['callSessionId'] as String?,
      callStartedAt: JsonHelpers.parseDateTimeOrNull(json['callStartedAt']),
      confirmationDeadlineAt: JsonHelpers.parseDateTimeOrNull(
        json['confirmationDeadlineAt'],
      ),
      callSessionActive: json['callSessionActive'] as bool? ?? false,
      bookingSource: json['bookingSource'] as String?,
      assessmentId: json['assessmentId'] as String?,
      assessmentResultBand: json['assessmentResultBand'] as String?,
      referralTargetKey: json['referralTargetKey'] as String?,
      completedAt: JsonHelpers.parseDateTimeOrNull(json['completedAt']),
      confirmedAt: JsonHelpers.parseDateTimeOrNull(json['confirmedAt']),
      paymentStatus: json['paymentStatus'] as String?,
      paymentInvoiceId: json['paymentInvoiceId'] as String?,
      paymentInvoiceUrl: json['paymentInvoiceUrl'] as String?,
      paymentInvoiceKey: json['paymentInvoiceKey'] as String?,
      currency: json['currency'] as String?,
    );
  }

  factory AppointmentModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (!snapshot.exists) {
      throw StateError('Appointment document ${snapshot.id} does not exist');
    }

    final data = snapshot.data();
    if (data == null) {
      throw StateError('Appointment document ${snapshot.id} has no data');
    }

    try {
      final idVal = data['id'];
      final docId = (idVal is String && idVal.isNotEmpty) ? idVal : snapshot.id;
      return AppointmentModel.fromJson({
        ...data,
        'id': docId,
      });
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(
          '[AppointmentModel.fromFirestore] Parse error for ${snapshot.id}: $error',
        );
        debugPrint('[AppointmentModel.fromFirestore] StackTrace: $stackTrace');
      }
      rethrow;
    }
  }

  /// Unique identifier for the appointment
  final String id;

  /// ID of the patient for this appointment
  final String patientId;

  /// Full name of the patient
  final String patientName;

  /// Patient's phone number for contact
  final String patientPhone;

  /// ID of the doctor assigned to this appointment
  final String doctorId;

  /// Full name of the doctor
  final String doctorName;

  /// Medical specialization for this appointment (e.g., 'Nutrition', 'Physiotherapy')
  final String specialization;

  /// Date of the appointment (without time component)
  final DateTime appointmentDate;

  /// Time slot for the appointment (e.g., '10:00 ص', '02:00 م')
  final String timeSlot;

  /// Type of appointment: video consultation or clinic visit
  final AppointmentType type;

  /// Current status of the appointment
  final AppointmentStatus status;

  /// Consultation fee in SAR
  final double fee;

  /// Optional notes or special instructions for the appointment
  final String? notes;

  /// Timestamp when the appointment was created
  final DateTime createdAt;

  /// Optional meeting link (for backward compatibility with non-Agora systems)
  final String? meetingLink;

  // حقول جدولة المواعيد الجديدة
  /// The actual scheduled date and time (may differ from appointmentDate/timeSlot)
  ///
  /// This field stores the precise DateTime when the appointment is scheduled,
  /// useful for reminder notifications and calendar integration.
  final DateTime? scheduledDateTime;

  /// Indicates whether a reminder notification has been sent to the patient
  final bool reminderSent;

  /// Precise timestamp for the appointment (used for 24-hour validation checks)
  ///
  /// This Firestore Timestamp ensures accurate time tracking across time zones
  /// and is used to validate appointment timing rules.
  final DateTime? appointmentTimestamp;

  /// Agora channel name for video calls (e.g., 'appointment_123')
  ///
  /// This unique channel identifier is used to establish video connections
  /// between doctor and patient using Agora RTC SDK.
  final String? agoraChannelName;

  /// Agora authentication token (generated server-side, short-lived)
  ///
  /// This token is generated by Cloud Functions in the europe-west1 region
  /// and provides secure access to the Agora video channel.
  final String? agoraToken;

  /// Agora user ID (unique identifier for the user in the channel)
  ///
  /// This numeric ID identifies the participant within the Agora video session.
  final int? agoraUid;

  /// Meeting provider identifier ('agora' or 'zoom' for backward compatibility)
  final String meetingProvider;

  /// Active call session identifier for the appointment lifecycle.
  final String? callSessionId;

  /// Timestamp when the live call session started.
  final DateTime? callStartedAt;

  /// Deadline for the doctor confirmation step after a call ends.
  final DateTime? confirmationDeadlineAt;

  /// Whether the existing call session is still active for patient rejoin.
  final bool callSessionActive;

  /// Booking entry point, such as direct booking or assessment referral.
  final String? bookingSource;

  /// Optional source assessment identifier when booked from a self-assessment.
  final String? assessmentId;

  /// Optional result band captured from the assessment flow.
  final String? assessmentResultBand;

  /// Optional referral group key used to pre-filter specialists.
  final String? referralTargetKey;

  /// Timestamp when this appointment's status transitioned to `completed` (PR-002).
  /// Set server-side by the confirmAppointmentCompletion Cloud Function.
  /// Used as the primary time axis for analytics time-series queries.
  final DateTime? completedAt;

  /// Timestamp when this appointment first moved from `pending` to
  /// `confirmed` or `scheduled` (PR-005).
  /// Used by analytics to calculate average doctor response time.
  final DateTime? confirmedAt;

  /// Payment status ('unpaid', 'paid', 'failed', 'refunded')
  final String? paymentStatus;

  /// Fawaterak payment invoice ID
  final String? paymentInvoiceId;

  /// Fawaterak payment invoice checkout URL
  final String? paymentInvoiceUrl;

  /// Fawaterak payment unique invoice key
  final String? paymentInvoiceKey;

  /// عملة رسوم الموعد كما صدرت من الخادم (null يعني SAR افتراضياً).
  final String? currency;

  /// Converts this AppointmentModel to JSON format for Firestore storage.
  ///
  /// This method serializes all appointment data into a Map suitable for
  /// storing in Firestore or sending via API. It handles DateTime conversions
  /// and Firestore Timestamp formatting.
  ///
  /// Returns a `Map<String, dynamic>` containing all appointment data.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'patientPhone': patientPhone,
      'doctorId': doctorId,
      'doctorName': doctorName,
      'specialization': specialization,
      // date-only: منع تسرب وقت-اليوم إلى الحقل المخزن (مصدر خلل انزياح +24h نفسه)
      'appointmentDate':
          DateTime(appointmentDate.year, appointmentDate.month, appointmentDate.day)
              .toIso8601String(),
      'timeSlot': timeSlot,
      'type': type.name,
      'status': _statusToString(status),
      'fee': fee,
      'notes': notes,
      'meetingLink': meetingLink,
      'createdAt': createdAt.toIso8601String(),
      // حقول جدولة المواعيد
      'scheduledDateTime': scheduledDateTime?.toIso8601String(),
      'reminderSent': reminderSent,
      // ✅ جديد: إرسال appointmentTimestamp
      'appointmentTimestamp': _formatAppointmentTimestamp(),
      // 🎥 حقول Agora SDK
      'agoraChannelName': agoraChannelName,
      'agoraToken': agoraToken,
      'agoraUid': agoraUid,
      'meetingProvider': meetingProvider,
      'callSessionId': callSessionId,
      'callStartedAt': callStartedAt?.toIso8601String(),
      'confirmationDeadlineAt': confirmationDeadlineAt?.toIso8601String(),
      'callSessionActive': callSessionActive,
      'bookingSource': bookingSource,
      'assessmentId': assessmentId,
      'assessmentResultBand': assessmentResultBand,
      'referralTargetKey': referralTargetKey,
      'completedAt':
          completedAt != null ? Timestamp.fromDate(completedAt!) : null,
      'confirmedAt': confirmedAt?.toIso8601String(),
      'paymentStatus': paymentStatus,
      'paymentInvoiceId': paymentInvoiceId,
      'paymentInvoiceUrl': paymentInvoiceUrl,
      'paymentInvoiceKey': paymentInvoiceKey,
      'currency': currency,
    };
  }

  /// Normalizes a date value (String, Timestamp, DateTime) to a local Date (year, month, day)
  /// in Riyadh timezone (UTC+3) to prevent local device timezone offsets from shifting the day.
  static DateTime parseRiyadhDate(dynamic value) {
    if (value == null) return DateTime.now();

    if (value is Timestamp) {
      final dtUtc = value.toDate().toUtc();
      final riyadhDt = dtUtc.add(const Duration(hours: 3));
      return DateTime(riyadhDt.year, riyadhDt.month, riyadhDt.day);
    }

    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) {
        if (value.contains('Z') || value.contains('+')) {
          final dtUtc = parsed.toUtc();
          final riyadhDt = dtUtc.add(const Duration(hours: 3));
          return DateTime(riyadhDt.year, riyadhDt.month, riyadhDt.day);
        }
        return DateTime(parsed.year, parsed.month, parsed.day);
      }
    }

    if (value is DateTime) {
      return DateTime(value.year, value.month, value.day);
    }

    return DateTime.now();
  }

  /// Helper method to parse appointmentTimestamp from Firestore data.
  ///
  /// This method handles both Firestore Timestamp objects and ISO8601 string
  /// formats, ensuring compatibility with different data sources.
  ///
  /// Parameters:
  /// - [value]: The timestamp value from Firestore (can be Timestamp or String)
  ///
  /// Returns a DateTime object or null if parsing fails.
  static DateTime? _parseAppointmentTimestamp(dynamic value) {
    if (value == null) return null;

    // إذا كان Timestamp من Firestore
    if (value is Timestamp) {
      return value.toDate();
    }

    // إذا كان String، حاول تحويله
    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }

  static int? _parseAgoraUid(dynamic value) {
    if (value is int) {
      return value;
    }

    if (value is String) {
      return int.tryParse(value);
    }

    return null;
  }

  /// Helper method to format appointmentTimestamp for Firestore storage.
  ///
  /// Converts the DateTime to a Firestore Timestamp object for proper
  /// storage and querying in Firestore.
  ///
  /// Returns a Firestore Timestamp or null if appointmentTimestamp is null.
  dynamic _formatAppointmentTimestamp() {
    if (appointmentTimestamp == null) return null;

    // ✅ إرسال كـ Timestamp من Firestore
    return Timestamp.fromDate(appointmentTimestamp!);
  }

  /// Combines appointmentDate and timeSlot into a single DateTime object.
  ///
  /// This getter parses the timeSlot string (which can be in 12-hour format
  /// with Arabic or English AM/PM indicators, or 24-hour format) and combines
  /// it with the appointmentDate to create a complete DateTime.
  ///
  /// Supported formats:
  /// - "11:00 ص" or "11:00 AM" (12-hour with Arabic/English AM)
  /// - "02:00 م" or "02:00 PM" (12-hour with Arabic/English PM)
  /// - "14:00" (24-hour format)
  ///
  /// Returns the combined DateTime, or appointmentDate if parsing fails.
  DateTime get fullDateTime {
    if (appointmentTimestamp != null) {
      return appointmentTimestamp!.toLocal();
    }
    try {
      final normalizedTimeSlot = _normalizeArabicDigits(timeSlot);
      final parts = normalizedTimeSlot.split(' ');
      if (parts.length == 2) {
        // Handle "11:00 AM" or "11:00 ص"
        final timeParts = parts[0].split(':');
        if (timeParts.length == 2) {
          var hour = int.parse(timeParts[0]);
          final minute = int.parse(timeParts[1]);
          final period = parts[1].trim();

          if ((period == 'م' || period == 'PM' || period == 'pm') &&
              hour != 12) {
            hour += 12;
          }
          if ((period == 'ص' || period == 'AM' || period == 'am') &&
              hour == 12) {
            hour = 0;
          }

          return DateTime(
            appointmentDate.year,
            appointmentDate.month,
            appointmentDate.day,
            hour,
            minute,
          );
        }
      } else {
        // Fallback for "HH:mm" (24-hour format)
        final timeParts = normalizedTimeSlot.split(':');
        if (timeParts.length == 2) {
          final hour = int.parse(timeParts[0]);
          final minute = int.parse(timeParts[1]);
          return DateTime(
            appointmentDate.year,
            appointmentDate.month,
            appointmentDate.day,
            hour,
            minute,
          );
        }
      }

      return appointmentDate;
    } on Exception catch (_) {
      return appointmentDate;
    }
  }

  /// Returns [completedAt] if available, otherwise falls back to [fullDateTime].
  /// Used for ordering appointments by their actual completion or end time.
  DateTime get effectiveEndOrFullDateTime => completedAt ?? fullDateTime;

  /// تاريخ الموعد بالتوقيت المحلي لجهاز المستخدم (مشتق من [fullDateTime]).
  DateTime get localDate {
    final dt = fullDateTime;
    return DateTime(dt.year, dt.month, dt.day);
  }

  /// نص وقت الموعد بالتوقيت المحلي لجهاز المستخدم (مشتق من [appointmentTimestamp] إن وُجد).
  String get localTimeSlot {
    if (appointmentTimestamp != null) {
      return TimeZoneHelper.formatArabicTimeSlot(
        appointmentTimestamp!.toLocal(),
      );
    }
    return timeSlot;
  }


  /// Normalizes Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩) and Persian/Urdu digits (۰۱۲۳۴۵۶۷۸۹)
  /// to standard Western Arabic digits (0123456789).
  ///
  /// يقوم بتحويل الأرقام العربية الشرقية (٠١٢٣٤٥٦٧٨٩) والأرقام الفارسية/الأوردية (۰۱۲۳۴۵۶۷۸۹)
  /// إلى الأرقام الغربية القياسية (0123456789).
  static String _normalizeArabicDigits(String input) {
    const arabicIndicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const persianUrduDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    const standardDigits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

    var result = input;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabicIndicDigits[i], standardDigits[i]);
      result = result.replaceAll(persianUrduDigits[i], standardDigits[i]);
    }
    return result;
  }

  /// Creates a copy of this AppointmentModel with the specified fields replaced.
  ///
  /// This method allows creating a modified copy of the appointment while
  /// preserving all other fields. Useful for updating appointment status,
  /// adding Agora credentials, or modifying scheduling information.
  ///
  /// All parameters are optional. If a parameter is not provided, the
  /// corresponding field from the original model is used.
  ///
  /// Returns a new AppointmentModel instance with the updated fields.
  AppointmentModel copyWith({
    String? id,
    String? patientId,
    String? patientName,
    String? patientPhone,
    String? doctorId,
    String? doctorName,
    String? specialization,
    DateTime? appointmentDate,
    String? timeSlot,
    AppointmentType? type,
    AppointmentStatus? status,
    double? fee,
    String? notes,
    String? meetingLink,
    DateTime? createdAt,
    // حقول جدولة المواعيد
    DateTime? scheduledDateTime,
    bool? reminderSent,
    // ✅ جديد: appointmentTimestamp
    DateTime? appointmentTimestamp,
    // 🎥 حقول Agora SDK
    String? agoraChannelName,
    String? agoraToken,
    int? agoraUid,
    String? meetingProvider,
    String? callSessionId,
    DateTime? callStartedAt,
    DateTime? confirmationDeadlineAt,
    bool? callSessionActive,
    String? bookingSource,
    String? assessmentId,
    String? assessmentResultBand,
    String? referralTargetKey,
    DateTime? completedAt,
    DateTime? confirmedAt,
    String? paymentStatus,
    String? paymentInvoiceId,
    String? paymentInvoiceUrl,
    String? paymentInvoiceKey,
    String? currency,
  }) {
    final nextStatus = status ?? this.status;
    final now = DateTime.now().toUtc();
    final shouldStampCompleted = nextStatus == AppointmentStatus.completed &&
        this.status != AppointmentStatus.completed;
    final shouldStampConfirmed = this.status == AppointmentStatus.pending &&
        confirmedAt == null &&
        this.confirmedAt == null &&
        (nextStatus == AppointmentStatus.confirmed ||
            nextStatus == AppointmentStatus.scheduled);

    return AppointmentModel(
      id: id ?? this.id,
      patientId: patientId ?? this.patientId,
      patientName: patientName ?? this.patientName,
      patientPhone: patientPhone ?? this.patientPhone,
      doctorId: doctorId ?? this.doctorId,
      doctorName: doctorName ?? this.doctorName,
      specialization: specialization ?? this.specialization,
      appointmentDate: appointmentDate ?? this.appointmentDate,
      timeSlot: timeSlot ?? this.timeSlot,
      type: type ?? this.type,
      status: nextStatus,
      fee: fee ?? this.fee,
      notes: notes ?? this.notes,
      meetingLink: meetingLink ?? this.meetingLink,
      createdAt: createdAt ?? this.createdAt,
      // حقول جدولة المواعيد
      scheduledDateTime: scheduledDateTime ?? this.scheduledDateTime,
      reminderSent: reminderSent ?? this.reminderSent,
      // ✅ جديد: appointmentTimestamp
      appointmentTimestamp: appointmentTimestamp ?? this.appointmentTimestamp,
      // 🎥 حقول Agora SDK
      agoraChannelName: agoraChannelName ?? this.agoraChannelName,
      agoraToken: agoraToken ?? this.agoraToken,
      agoraUid: agoraUid ?? this.agoraUid,
      meetingProvider: meetingProvider ?? this.meetingProvider,
      callSessionId: callSessionId ?? this.callSessionId,
      callStartedAt: callStartedAt ?? this.callStartedAt,
      confirmationDeadlineAt:
          confirmationDeadlineAt ?? this.confirmationDeadlineAt,
      callSessionActive: callSessionActive ?? this.callSessionActive,
      bookingSource: bookingSource ?? this.bookingSource,
      assessmentId: assessmentId ?? this.assessmentId,
      assessmentResultBand: assessmentResultBand ?? this.assessmentResultBand,
      referralTargetKey: referralTargetKey ?? this.referralTargetKey,
      completedAt:
          completedAt ?? (shouldStampCompleted ? now : this.completedAt),
      confirmedAt:
          confirmedAt ?? (shouldStampConfirmed ? now : this.confirmedAt),
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentInvoiceId: paymentInvoiceId ?? this.paymentInvoiceId,
      paymentInvoiceUrl: paymentInvoiceUrl ?? this.paymentInvoiceUrl,
      paymentInvoiceKey: paymentInvoiceKey ?? this.paymentInvoiceKey,
      currency: currency ?? this.currency,
    );
  }

  /// Clears call session data, useful when rescheduling a missed appointment.
  AppointmentModel clearCallSession() {
    return AppointmentModel(
      id: id,
      patientId: patientId,
      patientName: patientName,
      patientPhone: patientPhone,
      doctorId: doctorId,
      doctorName: doctorName,
      specialization: specialization,
      appointmentDate: appointmentDate,
      timeSlot: timeSlot,
      type: type,
      status: status,
      fee: fee,
      notes: notes,
      meetingLink: meetingLink,
      createdAt: createdAt,
      scheduledDateTime: scheduledDateTime,
      reminderSent: reminderSent,
      appointmentTimestamp: appointmentTimestamp,
      agoraChannelName: null,
      agoraToken: null,
      agoraUid: null,
      meetingProvider: meetingProvider,
      callSessionId: null,
      callStartedAt: null,
      confirmationDeadlineAt: confirmationDeadlineAt,
      callSessionActive: false,
      bookingSource: bookingSource,
      assessmentId: assessmentId,
      assessmentResultBand: assessmentResultBand,
      referralTargetKey: referralTargetKey,
      completedAt: completedAt,
      confirmedAt: confirmedAt,
      paymentStatus: paymentStatus,
      paymentInvoiceId: paymentInvoiceId,
      paymentInvoiceUrl: paymentInvoiceUrl,
      paymentInvoiceKey: paymentInvoiceKey,
      currency: currency,
    );
  }

  /// True when the appointment is expired based on its scheduled time or status.
  ///
  /// Rules:
  /// - `completed` / `cancelled` → always expired immediately.
  /// - `calling` / `inProgress` → get a 45-minute consultation & grace window.
  ///   call is never cut off mid-session (2 h for clinic).
  /// - All other states → 30-min slot + 15-min grace window = 45 mins total.
  ///   Unattended appointments move to "Previous" as "missed" after 45 minutes.
  ///   (30-min consultation slot + 15-min grace window).
  bool get isExpired => isExpiredAt(DateTime.now());

  /// True when the appointment is expired based on a specific reference time.
  bool isExpiredAt(DateTime now) {
    if (status == AppointmentStatus.completed ||
        status == AppointmentStatus.cancelled) {
      return true;
    }

    // Active call states get a grace window so an ongoing session isn't
    // cut off prematurely before the doctor/patient can finish.
    final isActiveCallState = status == AppointmentStatus.calling ||
        status == AppointmentStatus.inProgress;

    if (type == AppointmentType.clinic) {
      // Clinic appointments always use a 2-hour window regardless of status.
      return now.isAfter(fullDateTime.add(const Duration(hours: 2)));
    }

    // Video appointments: active calls or appointments within the 30-minute consultation window
    // that have started or can be reconnected.
    final canReconnect = callSessionActive ||
        status == AppointmentStatus.notCompleted ||
        status == AppointmentStatus.endedPendingConfirmation ||
        callStartedAt != null;

    if (isActiveCallState || canReconnect) {
      final baseTime = (callStartedAt != null && callStartedAt!.isAfter(fullDateTime))
          ? callStartedAt!
          : fullDateTime;
      return now.isAfter(baseTime.add(const Duration(minutes: 45)));
    }
    final expirationTime = fullDateTime.add(const Duration(minutes: 45));
    return now.isAfter(expirationTime);
  }
}

/// Defines the type of medical appointment.
///
/// **Values:**
/// - `video`: Video consultation using Agora RTC SDK
/// - `clinic`: In-person clinic visit
enum AppointmentType {
  /// Video consultation appointment
  video, // استشارة فيديو
  /// In-clinic appointment
  clinic, // زيارة عيادة
}

/// Defines the current status of an appointment.
///
/// **Status Flow:**
/// 1. `pending` → Patient requests appointment
/// 2. `confirmed` → Doctor confirms the appointment
/// 3. `scheduled` → Appointment is scheduled with specific date/time
/// 4. `completed` → Appointment successfully finished
/// 5. `cancelled` → Appointment cancelled by either party
/// 6. `missed` → Patient did not attend
enum AppointmentStatus {
  /// Appointment requested, awaiting doctor confirmation
  pending, // قيد الانتظار
  /// Doctor confirmed the appointment
  confirmed, // مؤكد
  /// Appointment has been scheduled
  scheduled, // مجدول (تم الجدولة)
  /// Doctor started the call and the patient is still ringing
  calling,

  /// The patient joined and the call is live
  inProgress,

  /// Patient explicitly declined the incoming call
  declined,

  /// The call ended and awaits doctor confirmation
  endedPendingConfirmation,

  /// Appointment completed successfully
  completed, // مكتمل
  /// Session ended without successful completion
  notCompleted,

  /// Appointment cancelled
  cancelled, // ملغي
  /// Patient missed the appointment
  missed, // فائت
}

AppointmentStatus _statusFromString(String? value) {
  switch (value) {
    case 'pending':
      return AppointmentStatus.pending;
    case 'confirmed':
      return AppointmentStatus.confirmed;
    case 'scheduled':
      return AppointmentStatus.scheduled;
    case 'calling':
      return AppointmentStatus.calling;
    case 'in_progress':
      return AppointmentStatus.inProgress;
    case 'declined':
      return AppointmentStatus.declined;
    case 'ended_pending_confirmation':
      return AppointmentStatus.endedPendingConfirmation;
    case 'completed':
      return AppointmentStatus.completed;
    case 'not_completed':
      return AppointmentStatus.notCompleted;
    case 'cancelled':
      return AppointmentStatus.cancelled;
    case 'missed':
      return AppointmentStatus.missed;
    default:
      return AppointmentStatus.pending;
  }
}

String _statusToString(AppointmentStatus status) {
  switch (status) {
    case AppointmentStatus.pending:
      return 'pending';
    case AppointmentStatus.confirmed:
      return 'confirmed';
    case AppointmentStatus.scheduled:
      return 'scheduled';
    case AppointmentStatus.calling:
      return 'calling';
    case AppointmentStatus.inProgress:
      return 'in_progress';
    case AppointmentStatus.declined:
      return 'declined';
    case AppointmentStatus.endedPendingConfirmation:
      return 'ended_pending_confirmation';
    case AppointmentStatus.completed:
      return 'completed';
    case AppointmentStatus.notCompleted:
      return 'not_completed';
    case AppointmentStatus.cancelled:
      return 'cancelled';
    case AppointmentStatus.missed:
      return 'missed';
  }
}

/// Represents a time slot for appointment booking.
///
/// This model is used in the appointment booking UI to display
/// available and unavailable time slots to users.
class TimeSlot {
  TimeSlot({
    required this.time,
    required this.isAvailable,
    this.slotId,
    this.timestamp,
    this.isPatientBusy = false,
  });

  /// Time string in 12-hour format (e.g., '09:00 ص', '02:00 م')
  final String time;

  /// Indicates whether this time slot is available for booking
  final bool isAvailable;

  /// Optional stable slot identifier used by reschedule flows.
  /// Optional stable slot identifier used by reschedule flows.
  final String? slotId;

  /// Authoritative UTC timestamp for this slot.
  final DateTime? timestamp;

  /// Whether the current patient already has an appointment at this instant.
  final bool isPatientBusy;
}

/// Provides mock time slots for testing and development.
///
/// This class generates a list of sample time slots with availability
/// status for use in UI development and testing scenarios.
class MockTimeSlots {
  /// Returns a list of mock time slots for a typical working day.
  ///
  /// The time slots cover morning and afternoon hours with some
  /// slots marked as unavailable to simulate real booking scenarios.
  static List<TimeSlot> getTimeSlots() {
    return [
      TimeSlot(time: '09:00 ص', isAvailable: true),
      TimeSlot(time: '10:00 ص', isAvailable: true),
      TimeSlot(time: '11:00 ص', isAvailable: false),
      TimeSlot(time: '12:00 م', isAvailable: true),
      TimeSlot(time: '02:00 م', isAvailable: true),
      TimeSlot(time: '03:00 م', isAvailable: false),
      TimeSlot(time: '04:00 م', isAvailable: true),
      TimeSlot(time: '05:00 م', isAvailable: true),
    ];
  }
}
