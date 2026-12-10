import 'dart:async';

import 'package:elajtech/shared/widgets/app_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/errors/exceptions.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/features/patient/appointments/presentation/widgets/reschedule_appointment_sheet.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_webview_screen.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_status_screen.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/widgets/pulsing_indicator.dart';
import 'package:url_launcher/url_launcher.dart';

/// Appointment Card Widget — بطاقة الموعد
///
/// Displays a single appointment with status-aware action areas:
/// - "Waiting for Call" non-interactive label when outside the 10-minute join window
/// - "Join Meeting" button when inside the join window or a live session is active
/// - "Reschedule" button for pending/confirmed appointments more than 2 hours away
/// - "View Medical Record" icon for completed appointments
class AppointmentCardWidget extends ConsumerStatefulWidget {
  const AppointmentCardWidget({
    required this.appointment,
    this.onJoinMeeting,
    this.onConfirmationRequiredTap,
    this.onRescheduled,
    this.onMedicalRecordTap,
    this.isJoining = false,
    this.isDoctorView = false,
    /// When true, the card is rendered in the Previous/History tab.
    /// Missed appointments in the past tab show 'منتهي' instead of
    /// the red 'مكالمة فائتة' badge, since the slot has already expired.
    this.isPastTab = false,
    super.key,
  });

  final AppointmentModel appointment;
  final Future<void> Function()? onJoinMeeting;
  final Future<void> Function()? onConfirmationRequiredTap;

  /// Called after a successful reschedule with the new DateTime.
  final void Function(DateTime newDateTime)? onRescheduled;

  /// Called when the patient taps the "View Medical Record" icon on a completed card.
  final void Function()? onMedicalRecordTap;

  final bool isJoining;
  final bool isDoctorView;
  final bool isPastTab;

  static const Map<AppointmentStatus, String> patientStatusLabels = {
    AppointmentStatus.scheduled: 'مجدول',
    AppointmentStatus.calling: 'الطبيب يتصل',
    AppointmentStatus.inProgress: 'في الاجتماع',
    AppointmentStatus.missed: 'مكالمة فائتة',
    AppointmentStatus.declined: 'تم رفض المكالمة',
    AppointmentStatus.endedPendingConfirmation: 'في انتظار التأكيد',
    AppointmentStatus.completed: 'مكتمل',
    AppointmentStatus.notCompleted: 'الجلسة غير مكتملة',
  };

  @override
  ConsumerState<AppointmentCardWidget> createState() =>
      _AppointmentCardWidgetState();
}

class _AppointmentCardWidgetState extends ConsumerState<AppointmentCardWidget> {
  // ─── Computed Booleans ──────────────────────────────────────────────────────



  /// True when the current time is within 10 minutes before the appointment's
  /// scheduled start (and the status is confirmed).
  bool get _isInJoinWindow {
    if (widget.appointment.status != AppointmentStatus.confirmed) return false;
    final fullDt = widget.appointment.fullDateTime;
    return DateTime.now().isAfter(
      fullDt.subtract(const Duration(minutes: 10)),
    );
  }

  /// True when the appointment has fresh Agora credentials from doctor's call.
  bool get _hasAgoraCredentials {
    final token = widget.appointment.agoraToken;
    final channel = widget.appointment.agoraChannelName;
    return token != null &&
        token.isNotEmpty &&
        channel != null &&
        channel.isNotEmpty;
  }

  /// True when the "Join Meeting" button should be shown.
  bool get _canJoinMeeting {
    if (widget.appointment.isExpired) return false;
    if (widget.appointment.status == AppointmentStatus.completed ||
        widget.appointment.status == AppointmentStatus.cancelled ||
        widget.appointment.status == AppointmentStatus.declined) {
      return false;
    }

    final hasLiveCallWindow =
        widget.appointment.callStartedAt != null &&
        widget.appointment.status != AppointmentStatus.completed;

    return widget.appointment.status == AppointmentStatus.calling ||
        widget.appointment.status == AppointmentStatus.inProgress ||
        widget.appointment.status == AppointmentStatus.notCompleted ||
        widget.appointment.status == AppointmentStatus.endedPendingConfirmation ||
        (widget.appointment.status == AppointmentStatus.missed &&
            widget.appointment.callSessionActive) ||
        hasLiveCallWindow ||
        _isInJoinWindow ||
        _hasAgoraCredentials;
  }

  bool get _isUpcomingAppointment =>
      (widget.appointment.fullDateTime.isAfter(DateTime.now()) ||
          !widget.appointment.isExpired ||
          widget.appointment.callSessionActive ||
          widget.appointment.status == AppointmentStatus.calling ||
          widget.appointment.status == AppointmentStatus.inProgress ||
          widget.appointment.status == AppointmentStatus.notCompleted ||
          widget.appointment.status == AppointmentStatus.endedPendingConfirmation) &&
      widget.appointment.status != AppointmentStatus.cancelled &&
      widget.appointment.status != AppointmentStatus.completed &&
      widget.appointment.status != AppointmentStatus.declined;

  bool get _hasValidMeetingLink {
    final link = widget.appointment.meetingLink;
    return link != null &&
        link.isNotEmpty &&
        link != 'pending' &&
        (link.startsWith('http://') || link.startsWith('https://'));
  }

  bool get _showMeetingUnavailable =>
      !widget.isDoctorView &&
      !_isUnpaid &&
      widget.appointment.type == AppointmentType.video &&
      _isUpcomingAppointment &&
      !_canJoinMeeting &&
      !_hasValidMeetingLink;

  /// True when the join action area (button + badge) should be visible.
  ///
  /// Shows the join button only when the meeting is actually actionable or
  /// very close in time — avoids showing a disabled button on every future
  /// video appointment (which would confuse the patient).
  ///
  /// Conditions to show:
  /// 1. Doctor has initiated the call (Agora credentials on appointment), OR
  /// 2. A valid external meeting link exists, OR
  /// 3. The appointment is within the 10-minute join window, OR
  /// 4. The appointment is live (calling / inProgress / missed+active).
  bool get _showJoinActionForUpcomingVideo {
    if (widget.isDoctorView) return false;
    if (_isUnpaid) return false;
    if (widget.appointment.type != AppointmentType.video) return false;
    if (!_isUpcomingAppointment) return false;
    if (widget.appointment.status == AppointmentStatus.completed ||
        widget.appointment.status == AppointmentStatus.cancelled ||
        widget.appointment.status == AppointmentStatus.declined) {
      return false;
    }
    
    final isExpired = widget.appointment.isExpired;
    // Show only when there is something actionable or imminent.
    return (_hasAgoraCredentials && !isExpired) ||
        _hasValidMeetingLink ||
        _isInJoinWindow ||
        (widget.appointment.callStartedAt != null &&
            !isExpired &&
            widget.appointment.status != AppointmentStatus.completed) ||
        (!isExpired && widget.appointment.status == AppointmentStatus.calling) ||
        (!isExpired && widget.appointment.status == AppointmentStatus.inProgress) ||
        (!isExpired && widget.appointment.status == AppointmentStatus.notCompleted) ||
        (!isExpired && widget.appointment.status == AppointmentStatus.endedPendingConfirmation) ||
        (widget.appointment.status == AppointmentStatus.missed &&
            widget.appointment.callSessionActive &&
            !isExpired);
  }

  bool get _isJoinActionEnabled => _canJoinMeeting || _hasValidMeetingLink;

  String get _meetingUnavailableMessage {
    if (widget.appointment.status == AppointmentStatus.pending) {
      return 'في انتظار تأكيد الطبيب للموعد';
    }
    if (widget.appointment.status == AppointmentStatus.confirmed) {
      return 'سيتم تفعيل رابط الاجتماع قبل موعدك';
    }
    return 'رابط الاجتماع غير متاح بعد';
  }

  /// True when the non-interactive "Waiting for Call" label should be shown.
  bool get showWaitingForCall {
    if (widget.isDoctorView) return false;
    if (_isUnpaid || widget.appointment.isExpired) return false;
    return (widget.appointment.status == AppointmentStatus.pending ||
            widget.appointment.status == AppointmentStatus.confirmed) &&
        !_canJoinMeeting &&
        !_hasAgoraCredentials;
  }

  /// True when the "Reschedule" button should be shown.
  ///
  /// Hidden if:
  /// - status is not pending/confirmed/scheduled
  /// - appointment is in the past
  /// - appointment is less than 2 hours away
  bool get _canReschedule {
    if (widget.isDoctorView) return false;
    if (_isUnpaid) return false;
    // If an appointment is in the past tab and its status is one of the following,
    // it is displayed as "فائت" or "منتهي" (missed). We allow the user to reschedule these.
    if (widget.isPastTab) {
      final status = widget.appointment.status;
      if (status == AppointmentStatus.calling ||
          status == AppointmentStatus.missed ||
          status == AppointmentStatus.pending ||
          status == AppointmentStatus.confirmed ||
          status == AppointmentStatus.scheduled) {
        return true;
      }
    }
    if (widget.appointment.status != AppointmentStatus.pending &&
        widget.appointment.status != AppointmentStatus.confirmed &&
        widget.appointment.status != AppointmentStatus.scheduled) {
      return false;
    }
    return widget.appointment.fullDateTime.isAfter(
      DateTime.now().add(const Duration(hours: 2)),
    );
  }

  /// True when the "View Medical Record" icon should be shown.
  bool get showMedicalRecordIcon =>
      widget.appointment.status == AppointmentStatus.completed;

  bool get _isUnpaid =>
      widget.appointment.paymentStatus == 'unpaid' &&
      widget.appointment.status != AppointmentStatus.cancelled;

  // ─── Methods ────────────────────────────────────────────────────────────────

  /// Calls onJoinMeeting and handles FAILED_PRECONDITION / NOT_FOUND /
  /// DEADLINE_EXCEEDED with specific SnackBars. Logs outcome analytics.
  ///
  /// Guard includes _hasAgoraCredentials so the button works when the doctor
  /// has initiated a call (token written to appointment) but no meetingLink exists.
  Future<void> _joinMeeting() async {
    final onJoin = widget.onJoinMeeting;
    // Nothing to do if no callback, no meeting link, and no Agora credentials.
    if (onJoin == null && !_hasValidMeetingLink && !_hasAgoraCredentials) {
      return;
    }

    try {
      if (onJoin != null && _canJoinMeeting) {
        await onJoin();
      } else if (_hasValidMeetingLink) {
        final url = Uri.parse(widget.appointment.meetingLink!);
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } else {
          throw Exception('تعذر فتح رابط الاجتماع');
        }
      }

      // Success — session was active
      unawaited(
        getIt<CallMonitoringService>().logJoinMeetingTap(
          appointmentId: widget.appointment.id,
          userId: widget.appointment.patientId,
          outcome: 'navigated',
        ),
      );
    } on AgoraException catch (e) {
      if (!mounted) return;
      if (e.code == 'FAILED_PRECONDITION') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لم يبدأ الطبيب المكالمة بعد — يرجى الانتظار'),
          ),
        );
        unawaited(
          getIt<CallMonitoringService>().logJoinMeetingTap(
            appointmentId: widget.appointment.id,
            userId: widget.appointment.patientId,
            outcome: 'session_not_started',
          ),
        );
      } else if (e.code == 'NOT_FOUND' || e.code == 'DEADLINE_EXCEEDED') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الاجتماع لم يعد متاحاً')),
        );
        unawaited(
          getIt<CallMonitoringService>().logJoinMeetingTap(
            appointmentId: widget.appointment.id,
            userId: widget.appointment.patientId,
            outcome: 'session_expired',
          ),
        );
      } else {
        rethrow;
      }
    }
  }

  Future<void> _openRescheduleSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RescheduleAppointmentSheet(
        appointment: widget.appointment,
        onRescheduled: (newDateTime) {
          widget.onRescheduled?.call(newDateTime);
        },
      ),
    );
  }

  // ─── UI Helpers ─────────────────────────────────────────────────────────────

  String _statusLabel() {
    var displayStatus = widget.appointment.status;

    // If the appointment slot time has NOT passed yet, a 'missed' status
    // simply means the doctor tried to call once — the slot is still valid.
    // Show 'مجدول' instead of the alarming red 'فائت' badge.
    if (!widget.appointment.isExpired &&
        displayStatus == AppointmentStatus.missed) {
      return 'مجدول';
    }

    if (widget.appointment.isExpired) {
      if (displayStatus == AppointmentStatus.calling ||
          displayStatus == AppointmentStatus.missed ||
          displayStatus == AppointmentStatus.pending ||
          displayStatus == AppointmentStatus.confirmed ||
          displayStatus == AppointmentStatus.scheduled) {
        // In the Previous/History tab an expired missed appointment
        // shows 'فائت' (missed) — not the red 'فائت' badge.
        if (widget.isPastTab) return 'فائت';
        displayStatus = AppointmentStatus.missed;
      } else if (displayStatus == AppointmentStatus.inProgress) {
        displayStatus = AppointmentStatus.notCompleted;
      }
    }

    // قرار المنتج 2026-09-20: الدفع الناجح = تأكيد الحجز من جهة المريض —
    // pending المدفوع يظهر «مؤكد» لا «قيد الانتظار» (يطابق إشعار «تم تأكيد حجزك»)
    if (displayStatus == AppointmentStatus.pending &&
        widget.appointment.paymentStatus == 'paid') {
      return 'مؤكد';
    }

    final exactPatientLabel =
        AppointmentCardWidget.patientStatusLabels[displayStatus];
    if (exactPatientLabel != null) return exactPatientLabel;

    switch (displayStatus) {
      case AppointmentStatus.pending:
        return 'قيد الانتظار';
      case AppointmentStatus.confirmed:
        return 'مؤكد';
      case AppointmentStatus.cancelled:
        return 'ملغي';
      case AppointmentStatus.scheduled:
      case AppointmentStatus.calling:
      case AppointmentStatus.inProgress:
      case AppointmentStatus.missed:
      case AppointmentStatus.declined:
      case AppointmentStatus.endedPendingConfirmation:
      case AppointmentStatus.completed:
      case AppointmentStatus.notCompleted:
        return AppointmentCardWidget.patientStatusLabels[displayStatus]!;
    }
  }

  Color _statusColor() {
    var displayStatus = widget.appointment.status;

    // Future slot with missed status → show neutral 'scheduled' colour.
    if (!widget.appointment.isExpired &&
        displayStatus == AppointmentStatus.missed) {
      return Colors.purple;
    }

    if (widget.appointment.isExpired) {
      if (displayStatus == AppointmentStatus.calling ||
          displayStatus == AppointmentStatus.missed ||
          displayStatus == AppointmentStatus.pending ||
          displayStatus == AppointmentStatus.confirmed ||
          displayStatus == AppointmentStatus.scheduled) {
        // Past tab: use deep orange for expired missed appointments.
        if (widget.isPastTab) return Colors.deepOrange;
        displayStatus = AppointmentStatus.missed;
      } else if (displayStatus == AppointmentStatus.inProgress) {
        displayStatus = AppointmentStatus.notCompleted;
      }
    }

    // قرار المنتج 2026-09-20: الدفع الناجح = تأكيد الحجز من جهة المريض —
    // pending المدفوع يظهر بلون «مؤكد» لا «قيد الانتظار»
    if (displayStatus == AppointmentStatus.pending &&
        widget.appointment.paymentStatus == 'paid') {
      return Colors.blue;
    }

    switch (displayStatus) {
      case AppointmentStatus.pending:
        return Colors.orange;
      case AppointmentStatus.confirmed:
        return Colors.blue;
      case AppointmentStatus.scheduled:
        return Colors.purple;
      case AppointmentStatus.calling:
        return AppColors.primary;
      case AppointmentStatus.inProgress:
        return Colors.teal;
      case AppointmentStatus.missed:
        return Colors.deepOrange;
      case AppointmentStatus.declined:
        return Colors.redAccent;
      case AppointmentStatus.endedPendingConfirmation:
        return Colors.amber.shade700;
      case AppointmentStatus.completed:
        return AppColors.success;
      case AppointmentStatus.notCompleted:
        return Colors.brown;
      case AppointmentStatus.cancelled:
        return AppColors.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _statusColor();
    assert(
      AppointmentCardWidget.patientStatusLabels.length == 8,
      'Patient status label map must include the 8 FR-036 labels.',
    );

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DoctorImageWidget(doctorId: widget.appointment.doctorId),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Header row: doctor name + status badge ──────────────────
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.appointment.doctorName,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (showMedicalRecordIcon) ...[
                            Tooltip(
                              message: 'عرض السجل الطبي',
                              child: InkWell(
                                onTap: widget.onMedicalRecordTap,
                                borderRadius: BorderRadius.circular(24),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    Icons.article_outlined,
                                    semanticLabel: 'عرض السجل الطبي',
                                  ),
                                ),
                              ),
                            ),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _statusLabel(),
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
                      Text(widget.appointment.specialization),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.appointment.localTimeSlot} • '
                        '${widget.appointment.localDate.day}/'
                        '${widget.appointment.localDate.month}/'
                        '${widget.appointment.localDate.year}',
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Doctor confirmation chip (doctor view only) ─────────────────
            if (widget.isDoctorView &&
                widget.appointment.status ==
                    AppointmentStatus.endedPendingConfirmation) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: widget.onConfirmationRequiredTap == null
                    ? null
                    : () => widget.onConfirmationRequiredTap!.call(),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Confirmation Required',
                    style: TextStyle(
                      color: Colors.amber.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],

            // ── Call action area ─────────────────────────────────────────────
            if (showWaitingForCall) ...[
              const SizedBox(height: 12),
              Semantics(
                label: 'في انتظار المكالمة',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : AppColors.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PulsingIndicator(
                        color: AppColors.primary,
                        size: 6,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'في انتظار المكالمة',
                        style: TextStyle(
                          color: isDark ? AppColors.primaryLight : AppColors.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (_showJoinActionForUpcomingVideo) ...[
              const SizedBox(height: 16),
              // ── Live indicator badge ────────────────────────────────────
              if (_isJoinActionEnabled)
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PulsingIndicator(
                            color: AppColors.success,
                            size: 7,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _canJoinMeeting
                                ? 'الاجتماع جاهز الآن'
                                : 'رابط الاجتماع متاح',
                            style: const TextStyle(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              // ── Join button ─────────────────────────────────────────────
              Semantics(
                button: true,
                label: 'انضم للاجتماع',
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: widget.isJoining || !_isJoinActionEnabled
                        ? null
                        : _joinMeeting,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isJoinActionEnabled
                          ? AppColors.success
                          : Colors.grey.shade300,
                      foregroundColor: Colors.white,
                      elevation: _isJoinActionEnabled ? 2 : 0,
                      shadowColor: AppColors.success.withValues(alpha: 0.4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: widget.isJoining
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'جاري الانضمام...',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.videocam_rounded, size: 22),
                              const SizedBox(width: 8),
                              Text(
                                !_isJoinActionEnabled
                                    ? 'الانضمام غير متاح بعد'
                                    : (_canJoinMeeting
                                          ? ((widget.appointment.status == AppointmentStatus.notCompleted ||
                                              widget.appointment.status == AppointmentStatus.endedPendingConfirmation)
                                              ? 'إعادة الانضمام للاجتماع'
                                              : 'انضم للاجتماع')
                                          : 'فتح رابط الاجتماع'),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ],

            if (_showMeetingUnavailable) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link_off, color: Colors.orange),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_meetingUnavailableMessage)),
                  ],
                ),
              ),
            ],

            // ── Reschedule button ────────────────────────────────────────────
            if (_canReschedule) ...[
              const SizedBox(height: 10),
              Semantics(
                button: true,
                label: 'تغيير الموعد',
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _openRescheduleSheet,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.calendar_month_outlined, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'تغيير الموعد',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            // ── View medical record button (completed appointments) ──────────
            if (showMedicalRecordIcon && widget.onMedicalRecordTap != null) ...[
              const SizedBox(height: 10),
              Semantics(
                button: true,
                label: 'عرض السجل الطبي',
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: widget.onMedicalRecordTap,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.success,
                      side: BorderSide(
                        color: AppColors.success.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.folder_open_outlined, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'عرض السجل الطبي',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            if (widget.appointment.status == AppointmentStatus.endedPendingConfirmation && !widget.isDoctorView) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Colors.amber.shade800,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'طبيبك يقوم الآن بإنهاء الوصفة الطبية والملاحظات',
                        style: TextStyle(
                          color: Colors.amber.shade900,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_isUnpaid &&
                !widget.isDoctorView &&
                ref.watch(isPaymentEnabledProvider)) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () async {
                    final invoiceUrl = widget.appointment.paymentInvoiceUrl;
                    if (invoiceUrl != null && invoiceUrl.isNotEmpty) {
                        final resultUrl = await Navigator.push<String>(
                          context,
                          MaterialPageRoute<String>(
                            builder: (context) => PaymentWebViewScreen(
                              initialUrl: invoiceUrl,
                              appointmentId: widget.appointment.id,
                              doctorName: widget.appointment.doctorName,
                              fee: widget.appointment.fee,
                              currency: widget.appointment.currency,
                              serviceTitle: widget.appointment.type == AppointmentType.video
                                  ? 'استشارة طبية مرئية'
                                  : 'استشارة طبية بالعيادة',
                            ),
                          ),
                        );

                        if (context.mounted) {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => PaymentStatusScreen(
                                appointmentId: widget.appointment.id,
                                patientId: widget.appointment.patientId,
                                paymentUrl: invoiceUrl,
                                doctorName: widget.appointment.doctorName,
                                fee: widget.appointment.fee,
                                resultUrl: resultUrl,
                              ),
                            ),
                          );
                        }
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('رابط الدفع غير متوفر لهذا الموعد'),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 2,
                    shadowColor: AppColors.primary.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.payment, size: 22),
                      SizedBox(width: 8),
                      Text(
                        'دفع الآن',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DoctorImageWidget extends StatefulWidget {
  const _DoctorImageWidget({required this.doctorId});
  final String doctorId;

  @override
  State<_DoctorImageWidget> createState() => _DoctorImageWidgetState();
}

class _DoctorImageWidgetState extends State<_DoctorImageWidget> {
  static final Map<String, String?> _cache = {};
  Future<String?>? _future;

  @override
  void initState() {
    super.initState();
    if (!_cache.containsKey(widget.doctorId)) {
      if (GetIt.I.isRegistered<FirebaseFirestore>()) {
        _future = GetIt.I<FirebaseFirestore>()
            .collection('users')
            .doc(widget.doctorId)
            .get()
            .then((doc) {
          final img = doc.data()?['profileImage'] as String?;
          _cache[widget.doctorId] = img;
          return img;
        }).catchError((_) => null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cache.containsKey(widget.doctorId)) {
      return _buildImage(_cache[widget.doctorId]);
    }

    return FutureBuilder<String?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            ),
          );
        }
        final img = snapshot.data;
        return _buildImage(img);
      },
    );
  }

  Widget _buildImage(String? profileImage) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(14),
      ),
      child: profileImage != null && profileImage.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AppNetworkImage(
                imageUrl: profileImage,
                fit: BoxFit.cover,
                width: 54,
                height: 54,
                placeholder: const Icon(
                  Icons.person,
                  color: Colors.white,
                  size: 28,
                ),
                errorWidget: const Icon(
                  Icons.person,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            )
          : const Icon(
              Icons.person,
              color: Colors.white,
              size: 28,
            ),
    );
  }
}
