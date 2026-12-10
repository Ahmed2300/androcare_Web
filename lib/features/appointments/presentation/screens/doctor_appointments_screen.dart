import 'dart:async';
import 'dart:ui' as ui;

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/services/appointment_completion_service.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/core/widgets/connectivity_banner.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/medical_records/presentation/screens/patient_medical_record_screen.dart';
import 'package:elajtech/core/call/call_navigator.dart';
import 'package:elajtech/features/user/domain/usecases/validate_patient_fcm_token_usecase.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Doctor Appointments Screen - شاشة مواعيد الطبيب (Apple Clean Design)
class DoctorAppointmentsScreen extends ConsumerStatefulWidget {
  const DoctorAppointmentsScreen({super.key});

  @override
  ConsumerState<DoctorAppointmentsScreen> createState() =>
      _DoctorAppointmentsScreenState();
}

class _DoctorAppointmentsScreenState
    extends ConsumerState<DoctorAppointmentsScreen> {
  bool _isPromptVisible = false;
  String? _lastPromptedAppointmentId;
  AppointmentStatus? _selectedStatus;

  DropdownMenuItem<AppointmentStatus?> _buildStatusDropdownItem(
    AppointmentStatus? status,
    String label,
  ) {
    return DropdownMenuItem<AppointmentStatus?>(
      value: status,
      child: Text(
        label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDarkMode ? const Color(0xFF121212) : const Color(0xFFF8FAFC);

    final ref = this.ref;
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final allAppointments = ref.watch(appointmentsProvider);

    // Obtain reactive current date and time updated every 10 seconds
    final now = ref.watch(timeTickerProvider).value ?? DateTime.now();

    // Filter appointments for this doctor
    final myAppointments = allAppointments.where((apt) {
      return apt.doctorId == user?.id;
    }).toList();

    // 1. Upcoming Appointments (pending, confirmed, scheduled) - ASC
    final upcomingAppointments = myAppointments.where((apt) {
      if (apt.isExpiredAt(now)) {
        return false;
      }
      if (apt.status == AppointmentStatus.completed ||
          apt.status == AppointmentStatus.cancelled) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));

    // 2. Past Appointments (completed, cancelled, missed) - DESC
    final pastAppointments = myAppointments.where((apt) {
      if (apt.isExpiredAt(now)) {
        return true;
      }
      if (apt.status == AppointmentStatus.completed ||
          apt.status == AppointmentStatus.cancelled) {
        return true;
      }
      return false;
    }).toList()..sort((a, b) => b.effectiveEndOrFullDateTime.compareTo(a.effectiveEndOrFullDateTime));

    final filteredUpcoming = _selectedStatus == null
        ? upcomingAppointments
        : upcomingAppointments.where((apt) => apt.status == _selectedStatus).toList();

    final filteredPast = _selectedStatus == null
        ? pastAppointments
        : pastAppointments.where((apt) {
            var displayStatus = apt.status;
            if (apt.isExpiredAt(now)) {
              if (displayStatus == AppointmentStatus.calling ||
                  displayStatus == AppointmentStatus.missed ||
                  displayStatus == AppointmentStatus.pending ||
                  displayStatus == AppointmentStatus.confirmed ||
                  displayStatus == AppointmentStatus.scheduled) {
                displayStatus = AppointmentStatus.missed;
              } else if (displayStatus == AppointmentStatus.inProgress) {
                displayStatus = AppointmentStatus.notCompleted;
              }
            }
            return displayStatus == _selectedStatus || apt.status == _selectedStatus;
          }).toList();

    final pendingConfirmationAppointment = upcomingAppointments
        .cast<AppointmentModel?>()
        .firstWhere(
          (appointment) =>
              appointment?.status == AppointmentStatus.endedPendingConfirmation,
          orElse: () => null,
        );

    if (pendingConfirmationAppointment == null) {
      _lastPromptedAppointmentId = null;
    } else if (!_isPromptVisible &&
        _lastPromptedAppointmentId != pendingConfirmationAppointment.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        _isPromptVisible = true;
        _lastPromptedAppointmentId = pendingConfirmationAppointment.id;
        await _showAppointmentCompletionDialog(
          context,
          ref,
          pendingConfirmationAppointment,
        );
        _isPromptVisible = false;
      });
    }

    return FeatureErrorBoundary(
      screenName: 'DoctorAppointmentsScreen',
      builder: (_) => DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: backgroundColor,
          appBar: AppBar(
            backgroundColor: backgroundColor,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: true,
            title: const Text(
              'مواعيدي',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
          ),
          body: Column(
            children: [
              const ConnectivityBanner(),

              // ── Apple iOS Segmented Tab Bar Control ──
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                height: 44,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF1E1E1E) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TabBar(
                  indicator: BoxDecoration(
                    color: isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      if (!isDarkMode)
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                    ],
                  ),
                  labelColor: AppColors.primary,
                  unselectedLabelColor: isDarkMode ? Colors.white60 : const Color(0xFF64748B),
                  labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(text: 'القادمة'),
                    Tab(text: 'السابقة'),
                  ],
                ),
              ),

              // ── Apple Filter Dropdown Container ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDarkMode
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE2E8F0),
                    ),
                    boxShadow: [
                      if (!isDarkMode)
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                    ],
                  ),
                  child: DropdownButton<AppointmentStatus?>(
                    value: _selectedStatus,
                    isExpanded: true,
                    icon: const Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    underline: const SizedBox(),
                    items: [
                      _buildStatusDropdownItem(null, 'كل المواعيد'),
                      _buildStatusDropdownItem(AppointmentStatus.completed, 'مكتمل'),
                      _buildStatusDropdownItem(AppointmentStatus.confirmed, 'مؤكد'),
                      _buildStatusDropdownItem(AppointmentStatus.scheduled, 'مجدول'),
                      _buildStatusDropdownItem(AppointmentStatus.pending, 'قيد الانتظار'),
                      _buildStatusDropdownItem(AppointmentStatus.cancelled, 'ملغي'),
                      _buildStatusDropdownItem(AppointmentStatus.missed, 'فائت'),
                      _buildStatusDropdownItem(AppointmentStatus.notCompleted, 'غير مكتمل'),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedStatus = value;
                      });
                    },
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // ── Appointments List View ──
              Expanded(
                child: TabBarView(
                  children: [
                    _AppointmentsList(
                      appointments: filteredUpcoming,
                      emptyMessage: 'لا توجد مواعيد قادمة',
                      isUpcoming: true,
                    ),
                    _AppointmentsList(
                      appointments: filteredPast,
                      emptyMessage: 'لا توجد مواعيد سابقة',
                      isUpcoming: false,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppointmentsList extends StatelessWidget {
  const _AppointmentsList({
    required this.appointments,
    required this.emptyMessage,
    required this.isUpcoming,
  });
  final List<AppointmentModel> appointments;
  final String emptyMessage;
  final bool isUpcoming;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    if (appointments.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
            decoration: BoxDecoration(
              color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDarkMode
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE5E7EB),
              ),
              boxShadow: [
                if (!isDarkMode)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isUpcoming
                        ? const Color(0xFFE0F2FE)
                        : const Color(0xFFF1F5F9),
                  ),
                  child: Icon(
                    isUpcoming
                        ? Icons.event_available_rounded
                        : Icons.history_toggle_off_rounded,
                    size: 34,
                    color: isUpcoming
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  emptyMessage,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : const Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isUpcoming
                      ? 'جميع مواعيدك القادمة ستظهر هنا فور حجزها'
                      : 'سجل المواعيد المكتملة والسابقة سيظهر هنا',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDarkMode ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      itemCount: appointments.length,
      itemBuilder: (context, index) {
        final appointment = appointments[index];
        final isPast =
            appointment.status == AppointmentStatus.completed ||
            appointment.status == AppointmentStatus.notCompleted ||
            appointment.status == AppointmentStatus.cancelled ||
            appointment.status == AppointmentStatus.missed;

        return _AppointmentCard(appointment: appointment, isPast: isPast);
      },
    );
  }
}

Future<void> _showAppointmentCompletionDialog(
  BuildContext context,
  WidgetRef ref,
  AppointmentModel appointment,
) async {
  final doctorId = ref.read(authProvider).user?.id;
  if (doctorId == null) {
    return;
  }

  // Pre-capture notifier and messenger before opening dialog to prevent
  // "Bad state: Cannot use 'ref' after the widget was disposed"
  final appointmentsNotifier = ref.read(appointmentsProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      var isLoading = false;
      return StatefulBuilder(
        builder: (dialogContext, setState) {
          return Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            elevation: 10,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDCFCE7),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.assignment_turned_in_rounded,
                      size: 32,
                      color: Color(0xFF16A34A),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'تأكيد نتيجة الجلسة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (isLoading)
                    const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(height: 16),
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text(
                          'جاري التحديث...',
                          style: TextStyle(color: AppColors.textSecondaryLight),
                        ),
                      ],
                    )
                  else ...[
                    const Text(
                      'هل اكتملت الجلسة الطبية مع المريض بنجاح؟',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: Color(0xFF64748B),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 28),
                    ElevatedButton(
                      onPressed: () async {
                        setState(() => isLoading = true);
                        final result = await GetIt.instance<AppointmentCompletionService>()
                            .confirmCompletion(
                              appointmentId: appointment.id,
                              doctorId: doctorId,
                              completed: true,
                            );

                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }

                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              result.message ?? result.error ?? 'تم تحديث حالة الموعد',
                            ),
                            backgroundColor: result.success
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        );

                        if (result.success) {
                          appointmentsNotifier.updateAppointment(
                            appointment.copyWith(status: AppointmentStatus.completed),
                          );
                          unawaited(
                            appointmentsNotifier.loadForDoctor(appointment.doctorId),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'نعم، مكتملة',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () async {
                        setState(() => isLoading = true);
                        final result = await GetIt.instance<AppointmentCompletionService>()
                            .confirmCompletion(
                              appointmentId: appointment.id,
                              doctorId: doctorId,
                              completed: false,
                              targetStatus: 'missed',
                            );

                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }

                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              result.message ?? result.error ?? 'تم تسجيل الموعد كفائت',
                            ),
                            backgroundColor: result.success
                                ? AppColors.primary
                                : AppColors.error,
                          ),
                        );

                        if (result.success) {
                          appointmentsNotifier.updateAppointment(
                            appointment.copyWith(
                              status: AppointmentStatus.missed,
                            ),
                          );
                          unawaited(
                            appointmentsNotifier.loadForDoctor(appointment.doctorId),
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.deepOrange,
                        side: const BorderSide(color: Colors.deepOrange, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'لا، المريض لم يحضر (إنهاء الموعد)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () {
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF64748B),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: const Text(
                        'تراجع / أود إعادة الاتصال',
                        style: TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _AppointmentCard extends ConsumerWidget {
  const _AppointmentCard({required this.appointment, this.isPast = false});
  final AppointmentModel appointment;
  final bool isPast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDarkMode ? const Color(0xFF1E1E1E) : Colors.white;
    final borderColor = isDarkMode ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE5E7EB);

    final dateFormat = DateFormat('dd/MM/yyyy', 'ar');
    final now = ref.watch(timeTickerProvider).value ?? DateTime.now();

    final isExpired = appointment.isExpiredAt(now);

    var displayStatus = appointment.status;
    if (appointment.type == AppointmentType.clinic) {
      final hasTimePassed = now.isAfter(appointment.fullDateTime);
      if (hasTimePassed &&
          (displayStatus == AppointmentStatus.confirmed ||
           displayStatus == AppointmentStatus.scheduled ||
           displayStatus == AppointmentStatus.pending)) {
        displayStatus = AppointmentStatus.endedPendingConfirmation;
      }
    } else {
      if (isExpired) {
        if (displayStatus == AppointmentStatus.calling ||
            displayStatus == AppointmentStatus.missed ||
            displayStatus == AppointmentStatus.pending ||
            displayStatus == AppointmentStatus.confirmed ||
            displayStatus == AppointmentStatus.scheduled) {
          displayStatus = AppointmentStatus.missed;
        } else if (displayStatus == AppointmentStatus.inProgress) {
          displayStatus = AppointmentStatus.notCompleted;
        }
      }
    }

    final effectiveIsPast = isPast || isExpired;

    final badgeIsFutureMissed =
        !isExpired && displayStatus == AppointmentStatus.missed;
    final badgeIsPastMissed =
        effectiveIsPast && displayStatus == AppointmentStatus.missed;

    final badgeLabel = badgeIsFutureMissed
        ? 'مجدول'
        : badgeIsPastMissed
            ? 'فائت'
            : _getStatusText(displayStatus);

    final badgeColorInfo = badgeIsFutureMissed
        ? const _BadgeStyleInfo(
            color: Color(0xFF6B21A8),
            bgColor: Color(0xFFF3E8FF),
            icon: Icons.event_note_rounded,
          )
        : badgeIsPastMissed
            ? const _BadgeStyleInfo(
                color: Color(0xFFB91C1C),
                bgColor: Color(0xFFFEE2E2),
                icon: Icons.cancel_rounded,
              )
            : _getAppleBadgeStyle(displayStatus);

    final isCompletedAndTappable =
        effectiveIsPast && 
        (displayStatus == AppointmentStatus.completed || 
         displayStatus == AppointmentStatus.missed || 
         displayStatus == AppointmentStatus.notCompleted);
        
    final appointmentEnd = appointment.fullDateTime.add(const Duration(minutes: 45));
    final canStillReconnect = now.isBefore(appointmentEnd) &&
        (displayStatus == AppointmentStatus.notCompleted ||
         displayStatus == AppointmentStatus.missed ||
         displayStatus == AppointmentStatus.declined ||
         displayStatus == AppointmentStatus.endedPendingConfirmation ||
         displayStatus == AppointmentStatus.calling ||
         displayStatus == AppointmentStatus.inProgress);

    final requiresCompletionConfirmation =
        displayStatus == AppointmentStatus.endedPendingConfirmation;

    final isVideo = appointment.type == AppointmentType.video;

    final cardContent = Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Patient Info & Status Row ──
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    appointment.patientName.isNotEmpty
                        ? appointment.patientName.characters.first
                        : 'P',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appointment.patientName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : const Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Directionality(
                      textDirection: ui.TextDirection.ltr,
                      child: Text(
                        appointment.patientPhone,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDarkMode ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Apple Pill Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isDarkMode
                      ? badgeColorInfo.color.withValues(alpha: 0.18)
                      : badgeColorInfo.bgColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      badgeColorInfo.icon,
                      size: 13,
                      color: badgeColorInfo.color,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      badgeLabel,
                      style: TextStyle(
                        color: badgeColorInfo.color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ── Date & Time & Type Details Row ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDarkMode
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 6),
                Text(
                  dateFormat.format(appointment.localDate),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(width: 14),
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 6),
                Text(
                  DateFormat('hh:mm a', 'ar').format(appointment.fullDateTime),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const Spacer(),
                // Type chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isVideo
                        ? const Color(0xFFE0F2FE)
                        : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isVideo
                            ? Icons.videocam_rounded
                            : Icons.local_hospital_rounded,
                        size: 12,
                        color: isVideo
                            ? const Color(0xFF0284C7)
                            : const Color(0xFF16A34A),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isVideo ? 'استشارة فيديو' : 'زيارة عيادة',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isVideo
                              ? const Color(0xFF0284C7)
                              : const Color(0xFF16A34A),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (requiresCompletionConfirmation) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () async {
                  await _showCompleteDialog(context, ref);
                },
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: const Text(
                    'يتطلب تأكيد نتيجة الجلسة',
                    style: TextStyle(
                      color: Color(0xFFB45309),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],

          if (appointment.notes != null) ...[
            const SizedBox(height: 10),
            Text(
              'ملاحظات: ${appointment.notes}',
              style: TextStyle(
                fontSize: 13,
                color: isDarkMode ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ],

          // ── Tappable Patient Record Banner for Completed / Past ──
          if (isCompletedAndTappable) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.assignment_ind_rounded,
                    size: 16,
                    color: Color(0xFF047857),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'اضغط لعرض سجل المريض',
                      style: TextStyle(
                        color: Color(0xFF047857),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 12,
                    color: Color(0xFF047857),
                  ),
                ],
              ),
            ),
          ],

          // ── Video Consultation Actions ──
          if ((!effectiveIsPast || canStillReconnect) && appointment.type == AppointmentType.video) ...[
            const SizedBox(height: 14),

            if (appointment.meetingLink != null &&
                appointment.meetingLink!.isNotEmpty &&
                appointment.meetingLink != 'pending' &&
                appointment.meetingLink!.startsWith('https://')) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final url = Uri.parse(appointment.meetingLink!);
                    if (await canLaunchUrl(url)) {
                      await launchUrl(
                        url,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  icon: const Icon(Icons.videocam_rounded, size: 18),
                  label: const Text('الانضمام للاجتماع'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0284C7),
                    side: const BorderSide(color: Color(0xFF0284C7)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ] else ...[
              _StartCallButton(
                appointment: appointment,
                isReconnecting: canStillReconnect,
                isValidStatus: displayStatus == AppointmentStatus.pending ||
                    displayStatus == AppointmentStatus.confirmed ||
                    displayStatus == AppointmentStatus.scheduled ||
                    canStillReconnect,
              ),
            ],
          ],

          // ── Appointment Action Controls (Comprehensive Doctor Management) ──
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              // Case 1: Clinic attendance confirmation
              if (appointment.type == AppointmentType.clinic &&
                  displayStatus == AppointmentStatus.endedPendingConfirmation) ...[
                TextButton(
                  onPressed: () async {
                    await _showConfirmAttendanceDialog(context, ref, attended: false);
                  },
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                  child: const Text('تسجيل غياب'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    await _showConfirmAttendanceDialog(context, ref, attended: true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('تأكيد الحضور'),
                ),
              ]
              // Case 2: Ended call requiring completion confirmation
              else if (requiresCompletionConfirmation) ...[
                ElevatedButton.icon(
                  onPressed: () async {
                    await _showCompleteDialog(context, ref);
                  },
                  icon: const Icon(Icons.assignment_turned_in_rounded, size: 16),
                  label: const Text('تأكيد الجلسة'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ]
              // Case 3: Past / Expired appointment controls
              else if (effectiveIsPast) ...[
                // Cancel button (if not already cancelled or completed)
                if (appointment.status != AppointmentStatus.cancelled &&
                    appointment.status != AppointmentStatus.completed) ...[
                  TextButton(
                    onPressed: () async {
                      await _showCancelDialog(context, ref);
                    },
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                    child: const Text('إلغاء الموعد'),
                  ),
                ],
                // Mark as missed (if not already missed or completed or cancelled)
                if (displayStatus != AppointmentStatus.missed &&
                    displayStatus != AppointmentStatus.notCompleted &&
                    displayStatus != AppointmentStatus.completed &&
                    displayStatus != AppointmentStatus.cancelled) ...[
                  TextButton(
                    onPressed: () async {
                      await _showMarkAsMissedDialog(context, ref);
                    },
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
                    child: const Text('تسجيل كفائت'),
                  ),
                ],
                // Mark as completed (if not already completed)
                if (displayStatus != AppointmentStatus.completed) ...[
                  ElevatedButton.icon(
                    onPressed: () async {
                      await _showMarkAsCompletedDialog(context, ref);
                    },
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('تحديد كمكتمل'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
                // Patient record button
                OutlinedButton.icon(
                  onPressed: () async {
                    await _openPatientRecord(context);
                  },
                  icon: const Icon(Icons.assignment_ind_rounded, size: 15),
                  label: const Text('سجل المريض'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF047857),
                    side: const BorderSide(color: Color(0xFFA7F3D0)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ]
              // Case 4: Upcoming appointments controls
              else ...[
                if (appointment.status != AppointmentStatus.cancelled &&
                    appointment.status != AppointmentStatus.completed) ...[
                  TextButton(
                    onPressed: () async {
                      await _showCancelDialog(context, ref);
                    },
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                    child: const Text('إلغاء الموعد'),
                  ),
                ],
                ElevatedButton.icon(
                  onPressed: () async {
                    await _showCompleteDialog(context, ref);
                  },
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('تأكيد الاكتمال'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _openPatientRecord(context);
                  },
                  icon: const Icon(Icons.assignment_ind_rounded, size: 15),
                  label: const Text('سجل المريض'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF047857),
                    side: const BorderSide(color: Color(0xFFA7F3D0)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          if (!isDarkMode)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: isCompletedAndTappable
          ? InkWell(
              onTap: () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => PatientMedicalRecordScreen(
                      patientId: appointment.patientId,
                      patientName: appointment.patientName,
                    ),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(20),
              child: cardContent,
            )
          : cardContent,
    );
  }

  Future<void> _showCancelDialog(BuildContext context, WidgetRef ref) async {
    final doctorId = ref.read(authProvider).user?.id;
    final appointmentsNotifier = ref.read(appointmentsProvider.notifier);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        title: Text(
          appointment.status == AppointmentStatus.calling
              ? 'إلغاء المكالمة'
              : 'إلغاء الموعد',
        ),
        content: Text(
          appointment.status == AppointmentStatus.calling
              ? 'هل أنت متأكد من إلغاء المكالمة الجارية وإعادة الموعد إلى الحالة المجدولة؟'
              : 'هل أنت متأكد من إلغاء هذا الموعد؟ سيتم إشعار المريض بذلك.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('تراجع'),
          ),
          TextButton(
            onPressed: () async {
              if (appointment.status == AppointmentStatus.calling &&
                  doctorId != null) {
                await GetIt.instance<VideoConsultationService>().cancelCall(
                  appointmentId: appointment.id,
                  doctorId: doctorId,
                );

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                appointmentsNotifier.updateAppointment(
                  appointment.copyWith(
                    status: AppointmentStatus.scheduled,
                    callSessionActive: false,
                  ),
                );
                return;
              }

              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              await appointmentsNotifier.cancelAppointment(appointment.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('نعم، إلغاء'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCompleteDialog(BuildContext context, WidgetRef ref) async {
    await _showAppointmentCompletionDialog(context, ref, appointment);
  }

  Future<void> _openPatientRecord(BuildContext context) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => PatientMedicalRecordScreen(
          patientId: appointment.patientId,
          patientName: appointment.patientName,
        ),
      ),
    );
  }

  Future<void> _showMarkAsCompletedDialog(BuildContext context, WidgetRef ref) async {
    final doctorId = ref.read(authProvider).user?.id;
    if (doctorId == null) return;
    final appointmentsNotifier = ref.read(appointmentsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var isLoading = false;
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: const Text('تأكيد اكتمال الموعد'),
              content: isLoading
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('جاري التحديث...'),
                      ],
                    )
                  : const Text('هل تمت الجلسة الطبية مع المريض بنجاح وتريد تسجيل الموعد كمكتمل؟'),
              actions: [
                if (!isLoading) ...[
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('تراجع'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      setState(() => isLoading = true);
                      final result = await GetIt.instance<AppointmentCompletionService>().markAsCompleted(
                        appointmentId: appointment.id,
                        doctorId: doctorId,
                      );
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(result.message ?? result.error ?? 'تم إكمال الموعد بنجاح'),
                          backgroundColor: result.success ? AppColors.success : AppColors.error,
                        ),
                      );
                      if (result.success) {
                        appointmentsNotifier.updateAppointment(
                          appointment.copyWith(status: AppointmentStatus.completed),
                        );
                        unawaited(appointmentsNotifier.loadForDoctor(appointment.doctorId));
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('نعم، مكتمل'),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showMarkAsMissedDialog(BuildContext context, WidgetRef ref) async {
    final doctorId = ref.read(authProvider).user?.id;
    if (doctorId == null) return;
    final appointmentsNotifier = ref.read(appointmentsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var isLoading = false;
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: const Text('تسجيل الموعد كفائت'),
              content: isLoading
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('جاري التحديث...'),
                      ],
                    )
                  : const Text('هل لم يحضر المريض الموعد وتريد تسجيل حالته كفائت (غياب)؟'),
              actions: [
                if (!isLoading) ...[
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('تراجع'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      setState(() => isLoading = true);
                      final result = await GetIt.instance<AppointmentCompletionService>().markAsMissed(
                        appointmentId: appointment.id,
                        doctorId: doctorId,
                      );
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(result.message ?? result.error ?? 'تم تسجيل الموعد كفائت'),
                          backgroundColor: result.success ? const Color(0xFFB91C1C) : AppColors.error,
                        ),
                      );
                      if (result.success) {
                        appointmentsNotifier.updateAppointment(
                          appointment.copyWith(status: AppointmentStatus.missed),
                        );
                        unawaited(appointmentsNotifier.loadForDoctor(appointment.doctorId));
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB91C1C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('تأكيد التسجيل كفائت'),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  _BadgeStyleInfo _getAppleBadgeStyle(AppointmentStatus status) {
    switch (status) {
      case AppointmentStatus.pending:
        return const _BadgeStyleInfo(
          color: Color(0xFFB45309),
          bgColor: Color(0xFFFEF3C7),
          icon: Icons.hourglass_bottom_rounded,
        );
      case AppointmentStatus.confirmed:
        return const _BadgeStyleInfo(
          color: Color(0xFF0369A1),
          bgColor: Color(0xFFE0F2FE),
          icon: Icons.task_alt_rounded,
        );
      case AppointmentStatus.scheduled:
        return const _BadgeStyleInfo(
          color: Color(0xFF6B21A8),
          bgColor: Color(0xFFF3E8FF),
          icon: Icons.event_note_rounded,
        );
      case AppointmentStatus.calling:
        return const _BadgeStyleInfo(
          color: Color(0xFF0284C7),
          bgColor: Color(0xFFE0F2FE),
          icon: Icons.phone_in_talk_rounded,
        );
      case AppointmentStatus.inProgress:
        return const _BadgeStyleInfo(
          color: Color(0xFF0F766E),
          bgColor: Color(0xFFCCFBF1),
          icon: Icons.graphic_eq_rounded,
        );
      case AppointmentStatus.declined:
        return const _BadgeStyleInfo(
          color: Color(0xFFC2410C),
          bgColor: Color(0xFFFFEDD5),
          icon: Icons.remove_circle_outline_rounded,
        );
      case AppointmentStatus.endedPendingConfirmation:
        return const _BadgeStyleInfo(
          color: Color(0xFFB45309),
          bgColor: Color(0xFFFEF3C7),
          icon: Icons.error_outline_rounded,
        );
      case AppointmentStatus.completed:
        return const _BadgeStyleInfo(
          color: Color(0xFF15803D),
          bgColor: Color(0xFFDCFCE7),
          icon: Icons.check_circle_rounded,
        );
      case AppointmentStatus.notCompleted:
        return const _BadgeStyleInfo(
          color: Color(0xFF78350F),
          bgColor: Color(0xFFFEF3C7),
          icon: Icons.warning_amber_rounded,
        );
      case AppointmentStatus.cancelled:
        return const _BadgeStyleInfo(
          color: Color(0xFF475569),
          bgColor: Color(0xFFF1F5F9),
          icon: Icons.block_rounded,
        );
      case AppointmentStatus.missed:
        return const _BadgeStyleInfo(
          color: Color(0xFFB91C1C),
          bgColor: Color(0xFFFEE2E2),
          icon: Icons.cancel_rounded,
        );
    }
  }

  String _getStatusText(AppointmentStatus status) {
    if (status == AppointmentStatus.endedPendingConfirmation &&
        appointment.type == AppointmentType.clinic) {
      return 'بانتظار تأكيد الحضور';
    }
    switch (status) {
      case AppointmentStatus.pending:
        return 'قيد الانتظار';
      case AppointmentStatus.confirmed:
        return 'مؤكد';
      case AppointmentStatus.scheduled:
        return 'مجدول';
      case AppointmentStatus.calling:
        return 'جارٍ الاتصال';
      case AppointmentStatus.inProgress:
        return 'في الجلسة';
      case AppointmentStatus.declined:
        return 'تم الرفض';
      case AppointmentStatus.endedPendingConfirmation:
        return 'بانتظار التأكيد';
      case AppointmentStatus.completed:
        return 'مكتمل';
      case AppointmentStatus.notCompleted:
        return 'غير مكتمل';
      case AppointmentStatus.cancelled:
        return 'ملغي';
      case AppointmentStatus.missed:
        return 'فائت';
    }
  }

  Future<void> _showConfirmAttendanceDialog(
    BuildContext context,
    WidgetRef ref, {
    required bool attended,
  }) async {
    final doctorId = ref.read(authProvider).user?.id;
    if (doctorId == null) return;
    final appointmentsNotifier = ref.read(appointmentsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var isLoading = false;
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Text(attended ? 'تأكيد حضور المريض' : 'تسجيل غياب المريض'),
              content: isLoading
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('جاري الحفظ...'),
                      ],
                    )
                  : Text(
                      attended
                          ? 'هل حضرت الجلسة العيادية مع المريض بنجاح؟'
                          : 'هل لم يحضر المريض الموعد في العيادة؟',
                    ),
              actions: [
                if (!isLoading) ...[
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      setState(() => isLoading = true);
                      final result = await GetIt.instance<AppointmentCompletionService>()
                          .confirmCompletion(
                            appointmentId: appointment.id,
                            doctorId: doctorId,
                            completed: attended,
                          );

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }

                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            result.message ??
                                result.error ??
                                (attended
                                    ? 'تم تأكيد حضور المريض'
                                    : 'تم تسجيل غياب المريض'),
                          ),
                          backgroundColor: result.success
                              ? AppColors.success
                              : AppColors.error,
                        ),
                      );

                      if (result.success) {
                        appointmentsNotifier.updateAppointment(
                              appointment.copyWith(
                                status: attended
                                    ? AppointmentStatus.completed
                                    : AppointmentStatus.notCompleted,
                              ),
                            );
                        unawaited(
                          appointmentsNotifier.loadForDoctor(appointment.doctorId),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: attended ? AppColors.success : Colors.red,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(attended ? 'تأكيد الحضور' : 'تسجيل غياب'),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _BadgeStyleInfo {
  const _BadgeStyleInfo({
    required this.color,
    required this.bgColor,
    required this.icon,
  });
  final Color color;
  final Color bgColor;
  final IconData icon;
}

/// زر بدء المكالمة - Start Call Button (Apple Clean Styling)
class _StartCallButton extends ConsumerStatefulWidget {
  const _StartCallButton({
    required this.appointment,
    this.isReconnecting = false,
    this.isValidStatus = true,
  });
  final AppointmentModel appointment;
  final bool isReconnecting;
  final bool isValidStatus;

  @override
  ConsumerState<_StartCallButton> createState() => _StartCallButtonState();
}

class _StartCallButtonState extends ConsumerState<_StartCallButton> {
  bool _isLoading = false;
  Timer? _timer;
  late Duration _timeUntilWindow;

  @override
  void initState() {
    super.initState();
    _updateTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());
  }

  void _updateTime() {
    if (!mounted) return;
    final now = DateTime.now();
    final callWindowStart = widget.appointment.fullDateTime.subtract(const Duration(minutes: 10));
    final diff = callWindowStart.difference(now);
    
    setState(() {
      _timeUntilWindow = diff;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    if (duration.isNegative) return '00:00';
    if (duration.inDays > 0) {
      return '${duration.inDays} يوم و ${duration.inHours % 24} ساعة';
    }
    final hours = duration.inHours;
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  Future<void> _startCall({bool isTestCall = false}) async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      if (!isTestCall) {
        final guardResult = await GetIt.instance<ValidatePatientFcmTokenUseCase>()(
          widget.appointment.patientId,
        );
        if (!mounted) return;
        if (guardResult.isLeft()) {
          guardResult.fold(
            (failure) => _showError(failure.message),
            (_) {},
          );
          return;
        }
      }

      final authState = ref.read(authProvider);
      final doctorId = authState.user?.id;

      if (doctorId == null) {
        _showError('يرجى تسجيل الدخول مرة أخرى');
        return;
      }

      final result = await GetIt.instance<VideoConsultationService>().startVideoCall(
        appointmentId: widget.appointment.id,
        doctorId: doctorId,
        patientId: widget.appointment.patientId,
      );

      if (!mounted) return;

      if (!result.success) {
        _showError(result.error ?? 'فشل بدء المكالمة');
        return;
      }

      if (result.agoraToken == null ||
          result.agoraChannelName == null ||
          result.agoraUid == null) {
        if (kDebugMode) {
          debugPrint('❌ Cloud Function returned incomplete data:');
          debugPrint('   - agoraToken: ${result.agoraToken != null ? "✅" : "❌"}');
          debugPrint(
            '   - agoraChannelName: ${result.agoraChannelName != null ? "✅" : "❌"}',
          );
          debugPrint('   - agoraUid: ${result.agoraUid != null ? "✅" : "❌"}');
        }

        _showError(
          'فشل في الحصول على بيانات المكالمة من الخادم. يرجى المحاولة مرة أخرى.',
        );
        return;
      }

      ref.read(appointmentsProvider.notifier).updateAppointment(
        widget.appointment.copyWith(
          status: AppointmentStatus.calling,
          agoraChannelName: result.agoraChannelName,
          agoraToken: result.agoraToken,
          agoraUid: result.agoraUid,
        ),
      );

      final navigationResult = await navigateToCallScreen(
        context,
        appointment: widget.appointment,
        agoraToken: result.agoraToken,
        agoraChannelName: result.agoraChannelName,
        agoraUid: result.agoraUid,
        isDoctor: true,
        isTestCall: isTestCall,
      );

      if (!mounted) return;

      if (navigationResult?['markedCompleted'] == true) {
        ref.read(appointmentsProvider.notifier).updateAppointment(
          widget.appointment.copyWith(status: AppointmentStatus.completed),
        );
        unawaited(
          ref.read(appointmentsProvider.notifier).loadForDoctor(doctorId),
        );
        return;
      }

      if (navigationResult?['showCompletionDialog'] == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            _showAppointmentCompletionDialog(
              context,
              ref,
              widget.appointment.copyWith(
                status: AppointmentStatus.endedPendingConfirmation,
              ),
            ),
          );
        });
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message ?? 'تم بدء المكالمة بنجاح'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } on Exception catch (e) {
      _showError('حدث خطأ: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCallSessionActive = widget.appointment.callSessionActive ||
        widget.appointment.status == AppointmentStatus.calling ||
        widget.appointment.status == AppointmentStatus.inProgress;
    final isCallWindowOpen = _timeUntilWindow.isNegative;
    final isEnabled = !_isLoading && (isCallSessionActive || isCallWindowOpen) && widget.isValidStatus;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: isEnabled ? _startCall : null,
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.call_rounded, size: 18),
            label: Text(
              _isLoading 
                  ? 'جاري الاتصال...' 
                  : !widget.isValidStatus
                      ? 'غير متاح للاتصال'
                      : isCallSessionActive
                          ? 'الانضمام للمكالمة'
                          : isCallWindowOpen
                              ? (widget.isReconnecting ? 'إعادة الاتصال' : 'بدء الاتصال')
                              : 'متاح بعد ${_formatDuration(_timeUntilWindow)}',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.grey.shade300,
              disabledForegroundColor: Colors.grey.shade600,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: !_isLoading ? () => _startCall(isTestCall: true) : null,
            icon: const Icon(Icons.videocam_rounded, size: 18),
            label: const Text(
              'اتصال تجريبي (تجاوز نافذة الموعد)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF0284C7),
              side: const BorderSide(color: Color(0xFF0284C7), width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
