import 'dart:async';
import 'dart:ui' as ui;
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/providers/theme_provider.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/common/privacy_policy_screen.dart';
// import 'package:elajtech/core/services/firestore_service.dart'; // Unused
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/features/patient/navigation/presentation/helpers/patient_navigation_helper.dart';
import 'package:elajtech/features/patient/profile/presentation/screens/edit_profile_screen.dart';
import 'package:elajtech/features/patient/profile/presentation/widgets/appointment_reschedule_dialog.dart';
import 'package:elajtech/features/auth/presentation/screens/link_phone_screen.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:elajtech/shared/widgets/biometric_switch.dart';
import 'package:elajtech/shared/widgets/notification_icon.dart';
import 'package:elajtech/shared/widgets/pulsing_indicator.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/core/call/call_navigator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';

class _PatientProfileAccessDenied extends StatelessWidget {
  const _PatientProfileAccessDenied();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الملف الشخصي')),
    body: const Center(
      child: Text('غير مصرح بعرض الملف الشخصي'),
    ),
  );
}

/// Patient Profile Screen - Ø´Ø§Ø´Ø© Ø§Ù„Ù…Ù„Ù Ø§Ù„Ø´Ø®ØµÙŠ Ù„Ù„Ù…Ø±ÙŠØ¶
class PatientProfileScreen extends ConsumerWidget {
  const PatientProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Get current user from auth provider
    final authState = ref.watch(authProvider);
    final user = authState.user;

    if (authState.isLoading || !authState.isAuthenticated || user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!user.isActive || user.userType != UserType.patient) {
      return const _PatientProfileAccessDenied();
    }

    final patientName = user.fullName;
    final patientEmail = user.email;
    final patientPhone = user.phoneNumber ?? 'لا يوجد رقم هاتف';

    return Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي')),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Profile Header — بطاقة hero عائمة مطابقة للوحة الطبيب
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppleRadius.hero),
                  gradient: AppleGradients.hero,
                  boxShadow: AppleShadows.hero(),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: -20,
                      top: -20,
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 40,
                      bottom: -30,
                      child: Container(
                        width: 90,
                        height: 90,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          // Profile Image
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            child: const Icon(
                              Icons.person,
                              size: 50,
                              color: AppleColors.accent,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Patient Name
                          Text(
                            patientName,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 8),

                          // Edit Profile Button
                          TextButton.icon(
                            onPressed: () async {
                              await Navigator.push<void>(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (context) =>
                                      const EditProfileScreen(),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.edit,
                              color: Colors.white,
                              size: 18,
                            ),
                            label: const Text(
                              AppStrings.editProfile,
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Personal Information Section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.personalInfo,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  _InfoCard(
                    icon: Icons.email_outlined,
                    title: AppStrings.email,
                    value: patientEmail,
                  ),
                  const SizedBox(height: 12),

                  _InfoCard(
                    icon: Icons.phone_outlined,
                    title: AppStrings.phoneNumber,
                    value: patientPhone,
                  ),

                  // ── ربط رقم الهاتف (يظهر فقط إذا لم يكن هناك رقم مرتبط) ──
                  if (user.phoneNumber?.isEmpty ?? true) ...[
                    const SizedBox(height: 12),
                    _SettingsTile(
                      icon: Icons.link,
                      title: 'ربط رقم الهاتف',
                      onTap: () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const LinkPhoneScreen(),
                          ),
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Settings Section
                  Text(
                    AppStrings.settings,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  _SettingsTile(
                    icon: Icons.medical_services_outlined,
                    title: AppStrings.medicalRecords,
                    onTap: () async {
                      await PatientNavigationHelper.openMedicalRecords(context);
                    },
                  ),
                  _SettingsTile(
                    icon: Icons.calendar_today_outlined,
                    title: AppStrings.appointments,
                    onTap: () async {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) =>
                              const AppointmentsManagementScreen(),
                        ),
                      );
                    },
                  ),
                  if (ref.watch(isPaymentEnabledProvider))
                    _SettingsTile(
                      icon: Icons.card_membership_outlined,
                      title: 'باقاتي',
                      onTap: () async {
                        await PatientNavigationHelper.openMyPackages(context);
                      },
                    ),
                  _SettingsTile(
                    icon: Icons.dark_mode_outlined,
                    title: AppStrings.darkMode,
                    trailing: Switch(
                      value: ref.watch(themeModeProvider) == ThemeMode.dark,
                      onChanged: (value) {
                        // Intentionally not awaited - theme toggle happens in background
                        unawaited(
                          ref.read(themeModeProvider.notifier).toggleTheme(),
                        );
                      },
                    ),
                  ),
                  const BiometricSettingsTile(),
                  _SettingsTile(
                    icon: Icons.privacy_tip_outlined,
                    title: 'سياسة الخصوصية',
                    onTap: () async {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => const PrivacyPolicyScreen(),
                        ),
                      );
                    },
                  ),
                  _SettingsTile(
                    icon: Icons.logout,
                    title: AppStrings.logout,
                    iconColor: AppColors.error,
                    titleColor: AppColors.error,
                    onTap: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('تسجيل الخروج'),
                          content: const Text(
                            'هل تريد تسجيل الخروج من التطبيق؟',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () async {
                                // 1. إغلاق dialog التأكيد
                                if (context.mounted) {
                                  Navigator.pop(context);
                                }

                                // 2. تنفيذ تسجيل الخروج
                                await ref.read(authProvider.notifier).logout();

                                // 3. Fix: pop PatientProfileScreen من الـ Stack
                                // AuthWrapper يُعيد LoginScreen لكنه مخفي تحت
                                // PatientProfileScreen — popUntil يكشف LoginScreen
                                if (context.mounted) {
                                  Navigator.of(context).popUntil(
                                    (route) => route.isFirst,
                                  );
                                }
                              },
                              child: const Text(
                                'تسجيل الخروج',
                                style: TextStyle(color: AppColors.error),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 12),
                  const Divider(),
                  _SettingsTile(
                    icon: Icons.delete_forever,
                    title: 'حذف الحساب',
                    iconColor: AppColors.error,
                    titleColor: AppColors.error,
                    onTap: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('حذف الحساب نهائياً'),
                          content: const Text(
                            'هل أنت متأكد من رغبتك في حذف الحساب؟ سيتم فقدان جميع بياناتك وسجلاتك الطبية بشكل نهائي ولا يمكن استرجاعها.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('إلغاء'),
                            ),
                            TextButton(
                              onPressed: () async {
                                Navigator.pop(context); // Close dialog

                                // Show loading
                                unawaited(
                                  showDialog<void>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (context) => const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                                );

                                await ref
                                    .read(authProvider.notifier)
                                    .deleteAccount();

                                if (context.mounted) {
                                  Navigator.pop(context); // Close loading

                                  final error = ref.read(authProvider).error;
                                  if (error != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(error),
                                        backgroundColor: AppColors.error,
                                      ),
                                    );
                                  } else {
                                    // Success - Navigate to Login (State listener in main usually handles this, but we force it here)
                                    await Navigator.of(
                                      context,
                                    ).pushNamedAndRemoveUntil(
                                      '/',
                                      (route) => false,
                                    );
                                  }
                                }
                              },
                              child: const Text(
                                'حذف نهائي',
                                style: TextStyle(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 100),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Info Card Widget
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppleColors.card,
      borderRadius: BorderRadius.circular(AppleRadius.listCard),
      border: Border.all(color: AppleColors.border),
      boxShadow: AppleShadows.listCard(),
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppleColors.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppleRadius.badge),
          ),
          child: Icon(icon, color: AppleColors.accent, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppleColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppleColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Settings Tile Widget
class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.onTap,
    this.trailing,
    this.iconColor,
    this.titleColor,
  });
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? iconColor;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final badgeColor = iconColor ?? AppleColors.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppleRadius.listCard),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppleColors.card,
              borderRadius: BorderRadius.circular(AppleRadius.listCard),
              border: Border.all(color: AppleColors.border),
              boxShadow: AppleShadows.listCard(),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppleRadius.badge),
                  ),
                  child: Icon(icon, color: badgeColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: titleColor ?? AppleColors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                trailing ??
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppleColors.textHint,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Appointments Management Screen - O'OO'Oc OO_OOñOc OU,U.U^OO1USO_
/// Appointments Management Screen - إدارة المواعيد
class AppointmentsManagementScreen extends ConsumerStatefulWidget {
  const AppointmentsManagementScreen({super.key});

  @override
  ConsumerState<AppointmentsManagementScreen> createState() =>
      _AppointmentsManagementScreenState();
}

class _AppointmentsManagementScreenState
    extends ConsumerState<AppointmentsManagementScreen> {
  String? _joiningAppointmentId;
  String? _selectedDoctorId;
  AppointmentStatus? _selectedStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = ref.read(authProvider).user;
      if (user != null) {
        try {
          await ref.read(appointmentsProvider.notifier).loadForPatient(user.id);
        } on Exception catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('حدث خطأ: $e'),
                backgroundColor: AppColors.error,
              ),
            );
          }
        }
      }
    });
  }

  Future<void> _joinMeeting(AppointmentModel appointment) async {
    final user = ref.read(authProvider).user;
    if (user == null) return;

    setState(() => _joiningAppointmentId = appointment.id);

    try {
      final callData = await GetIt.I<VideoConsultationService>().patientJoinCall(
        appointmentId: appointment.id,
        patientId: user.id,
      );

      ref
          .read(appointmentsProvider.notifier)
          .updateAppointment(
            appointment.copyWith(
              status: AppointmentStatus.inProgress,
              callSessionActive: true,
              agoraToken: callData.agoraToken,
              agoraChannelName: callData.channelName,
              agoraUid: callData.uid,
            ),
          );

      if (!mounted) return;

      await navigateToCallScreen(
        context,
        appointment: appointment,
        agoraToken: callData.agoraToken,
        agoraChannelName: callData.channelName,
        agoraUid: callData.uid,
        firebaseAuth: GetIt.I<FirebaseAuth>(),
      );

      if (mounted) {
        final user = ref.read(authProvider).user;
        if (user != null) {
          unawaited(ref.read(appointmentsProvider.notifier).loadForPatient(user.id));
        }
      }
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _joiningAppointmentId = null);
    }
  }

  Future<void> _cancelAppointment(AppointmentModel appointment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء الموعد'),
        content: const Text('هل أنت متأكد من إلغاء هذا الموعد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('نعم، إلغاء'),
          ),
        ],
      ),
    );

    if ((confirmed ?? false) && mounted) {
      try {
        await ref
            .read(appointmentsProvider.notifier)
            .cancelAppointment(appointment.id, appointmentModel: appointment);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إلغاء الموعد بنجاح'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } on Exception catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e.toString().replaceAll('Exception: ', ''),
              ),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _rescheduleAppointment(AppointmentModel appointment) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AppointmentRescheduleDialog(appointment: appointment),
    );

    if (result != null && mounted) {
      final newDate = result['date'] as DateTime;
      final newTimeSlot = result['timeSlot'] as String;
      final newTimestamp = result['timestamp'] as DateTime?;

      var updatedAppointment = appointment.copyWith(
        appointmentDate: DateUtils.dateOnly(newDate),
        timeSlot: newTimeSlot,
        appointmentTimestamp: newTimestamp,
        status: AppointmentStatus.scheduled,
      );

      // إذا كان الموعد قديماً أو منتهياً أو فائتاً، تفريغ أي جلسة مكالمة سابقة
      if (appointment.isExpired ||
          appointment.status == AppointmentStatus.missed ||
          appointment.status == AppointmentStatus.calling) {
        updatedAppointment = updatedAppointment.clearCallSession().copyWith(
          status: AppointmentStatus.scheduled,
        );
      }

      final user = ref.read(authProvider).user;
      if (user == null) return;

      var loadingDialogShown = false;
      try {
        // Show loading dialog
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(
            child: CircularProgressIndicator(),
          ),
        ).ignore();
        loadingDialogShown = true;

        // Check for conflicts
        final hasConflict = await ref
            .read(appointmentsProvider.notifier)
            .checkAppointmentConflict(user.id, updatedAppointment);

        if (hasConflict) {
          if (mounted) {
            if (loadingDialogShown) Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'عذراً، لا يمكن إتمام الحجز لوجود تعارض مع موعد آخر في نفس التوقيت. يرجى اختيار وقت مختلف.',
                ),
                backgroundColor: AppColors.error,
              ),
            );
          }
          return;
        }

        await ref
            .read(appointmentsProvider.notifier)
            .rescheduleAppointment(
              updatedAppointment,
              previousTimestamp: appointment.appointmentTimestamp,
            );

        if (mounted && loadingDialogShown) {
          Navigator.pop(context); // Close loading dialog
          loadingDialogShown = false;
        }

        // Send notification logic
        try {
          final notification = NotificationModel(
            userId: appointment.doctorId,
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            title: 'تم تغيير الموعد',
            body:
                'لقد قام المريض بتغيير الموعد إلى ${DateFormat('dd/MM/yyyy', 'ar').format(newDate)} الساعة $newTimeSlot',
            type: NotificationType.appointment,
            createdAt: DateTime.now(),
            data: {
              'appointmentId': appointment.id,
              'newDate': newDate.toIso8601String(),
              'newTimeSlot': newTimeSlot,
            },
          );
          await GetIt.I<NotificationRepository>().saveNotification(
            notification,
          );
        } on Object catch (e) {
          debugPrint('Error saving notification: $e');
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تغيير الموعد بنجاح'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } on Object catch (e, stackTrace) {
        debugPrint('❌ [PatientProfileScreen] Reschedule error: $e\n$stackTrace');
        if (mounted) {
          if (loadingDialogShown) {
            Navigator.pop(context);
          }
          final errorMsg = e.toString()
              .replaceAll('Exception: ', '')
              .replaceAll('[firebase_functions/internal]', '')
              .trim();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMsg.isEmpty ? 'تعذر تغيير الموعد، يرجى المحاولة لاحقاً' : errorMsg),
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final currentUserId = authState.user?.id;
    final now = ref.watch(timeTickerProvider).value ?? DateTime.now();

    if (currentUserId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('المواعيد')),
        body: const Center(child: Text('يجب تسجيل الدخول')),
      );
    }

    final appointmentsAsync = ref.watch(
      patientAppointmentsStreamProvider(currentUserId),
    );

    return appointmentsAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('المواعيد')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, st) => Scaffold(
        appBar: AppBar(title: const Text('المواعيد')),
        body: Center(
          child: Text('حدث خطأ أثناء تحميل البيانات: $e'),
        ),
      ),
      data: (allAppointments) {
        final doctorsMap = <String, String>{};
        for (final appt in allAppointments) {
          doctorsMap[appt.doctorId] = appt.doctorName;
        }

        final filteredByDoctor = _selectedDoctorId == null
            ? allAppointments
            : allAppointments.where((a) => a.doctorId == _selectedDoctorId).toList();

        final filteredAppointments = _selectedStatus == null
            ? filteredByDoctor
            : filteredByDoctor.where((a) => a.status == _selectedStatus).toList();

        // Upcoming: pending, confirmed, scheduled, calling, inProgress
        final upcomingAppointments = filteredAppointments.where((apt) {
          if (apt.isExpiredAt(now)) {
            return false;
          }
          if (apt.status == AppointmentStatus.completed ||
              apt.status == AppointmentStatus.cancelled ||
              apt.status == AppointmentStatus.missed ||
              apt.status == AppointmentStatus.notCompleted ||
              apt.status == AppointmentStatus.declined) {
            return false;
          }
          return true;
        }).toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));

        // Past: completed, cancelled, missed, notCompleted, declined
        final pastAppointments = filteredAppointments.where((apt) {
          if (apt.isExpiredAt(now)) {
            return true;
          }
          if (apt.status == AppointmentStatus.completed ||
              apt.status == AppointmentStatus.cancelled ||
              apt.status == AppointmentStatus.missed ||
              apt.status == AppointmentStatus.notCompleted ||
              apt.status == AppointmentStatus.declined) {
            return true;
          }
          return false;
        }).toList()..sort((a, b) => b.fullDateTime.compareTo(a.fullDateTime));

        return DefaultTabController(
          length: 2,
          child: Directionality(
            textDirection: ui.TextDirection.rtl,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('المواعيد'),
                leading: Navigator.canPop(context)
                    ? const BackButton()
                    : const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: NotificationIcon(showBackground: true),
                      ),
                actions: Navigator.canPop(context)
                    ? const [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: NotificationIcon(showBackground: true),
                        ),
                      ]
                    : null,
                bottom: const TabBar(
                  tabs: [
                    Tab(text: 'مواعيد قادمة'),
                    Tab(text: 'مواعيد سابقة'),
                  ],
                ),
              ),
              body: Column(
                children: [
                  if (allAppointments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (doctorsMap.isNotEmpty) ...[
                                Expanded(
                                  child: InputDecorator(
                                    decoration: InputDecoration(
                                      labelText: 'تصفية حسب الطبيب',
                                      border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(AppleRadius.chip),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      prefixIcon: const Icon(Icons.person_outline, size: 18),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String?>(
                                        value: _selectedDoctorId,
                                        isExpanded: true,
                                        hint: const Text('كل الأطباء', style: TextStyle(fontSize: 12)),
                                        items: [
                                          const DropdownMenuItem<String?>(
                                            child: Text('الكل', style: TextStyle(fontSize: 12)),
                                          ),
                                          ...doctorsMap.entries.map((entry) {
                                            return DropdownMenuItem<String?>(
                                              value: entry.key,
                                              child: Text(
                                                entry.value,
                                                style: const TextStyle(fontSize: 12),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            );
                                          }),
                                        ],
                                        onChanged: (value) {
                                          setState(() {
                                            _selectedDoctorId = value;
                                          });
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: InputDecorator(
                                  decoration: InputDecoration(
                                    labelText: 'تصفية حسب الحالة',
                                    border: OutlineInputBorder(
                                      borderRadius:
                                          BorderRadius.circular(AppleRadius.chip),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    prefixIcon: const Icon(Icons.filter_alt_outlined, size: 18),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<AppointmentStatus?>(
                                      value: _selectedStatus,
                                      isExpanded: true,
                                      hint: const Text('كل الحالات', style: TextStyle(fontSize: 12)),
                                      items: [
                                        const DropdownMenuItem<AppointmentStatus?>(
                                          child: Text('الكل', style: TextStyle(fontSize: 12)),
                                        ),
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
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Upcoming Tab
                        if (upcomingAppointments.isEmpty)
                          _buildEmptyState(
                            'لا توجد مواعيد قادمة',
                            Icons.event_available,
                          )
                        else
                          ListView.builder(
                            padding: const EdgeInsets.only(
                              left: 16,
                              right: 16,
                              top: 16,
                              bottom: 100, // Extra padding for bottom navigation
                            ),
                            itemCount: upcomingAppointments.length,
                            itemBuilder: (context, index) {
                              final appointment = upcomingAppointments[index];
                              return _AppointmentCard(
                                appointment: appointment,
                                isJoining: _joiningAppointmentId == appointment.id,
                                onCancel: () => _cancelAppointment(appointment),
                                onReschedule: () => _rescheduleAppointment(appointment),
                                onJoinMeeting: () => _joinMeeting(appointment),
                              );
                            },
                          ),

                        // Past Tab
                        if (pastAppointments.isEmpty)
                          _buildEmptyState('لا يوجد سجل مواعيد سابق', Icons.history)
                        else
                          ListView.builder(
                            padding: const EdgeInsets.only(
                              left: 16,
                              right: 16,
                              top: 16,
                              bottom: 100, // Extra padding for bottom navigation
                            ),
                            itemCount: pastAppointments.length,
                            itemBuilder: (context, index) {
                              final appointment = pastAppointments[index];
                              return _AppointmentCard(
                                appointment: appointment,
                                onCancel: () {}, // No actions for past
                                onReschedule: () => _rescheduleAppointment(appointment),
                                isPast: true,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: AppleColors.textHint),
          const SizedBox(height: 16),
          Text(
            message,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppleColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  DropdownMenuItem<AppointmentStatus?> _buildStatusDropdownItem(
    AppointmentStatus status,
    String label,
  ) {
    return DropdownMenuItem<AppointmentStatus?>(
      value: status,
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

const double p8 = 8;
const double p12 = 12;
const double p16 = 16;

/// Appointment Card Widget
class _AppointmentCard extends ConsumerWidget {
  const _AppointmentCard({
    required this.appointment,
    required this.onCancel,
    required this.onReschedule,
    this.onJoinMeeting,
    this.isJoining = false,
    this.isPast = false,
  });
  final AppointmentModel appointment;
  final VoidCallback onCancel;
  final VoidCallback onReschedule;
  final VoidCallback? onJoinMeeting;
  final bool isJoining;
  final bool isPast;

  bool _isValidMeetingLink(String? link) {
    if (link == null || link.isEmpty) return false;
    if (link == 'pending') return false;
    return link.startsWith('http://') || link.startsWith('https://');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateFormat = DateFormat('dd/MM/yyyy', 'ar');
    final now = ref.watch(timeTickerProvider).value ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final appointmentDay = appointment.localDate;
    final daysUntil = appointmentDay.difference(today).inDays;

    final isCompletedAndTappable =
        isPast && appointment.status == AppointmentStatus.completed;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBgColor = isDark ? AppColors.cardDark : AppleColors.card;
    final borderColor = isDark ? AppColors.borderDark : AppleColors.border;
    final shadowColor = isDark ? AppColors.shadowDark : Colors.black;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppleColors.textPrimary;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppleColors.textSecondary;
    final surfaceBgColor = isDark ? AppColors.surfaceDark : AppleColors.scaffoldBg;

    // Use the model's isExpired which applies the correct per-status rules.
    final isExpired = appointment.isExpiredAt(now);

    Widget buildStatusBadge(AppointmentStatus status) {
      Color color;
      Color bgColor;
      IconData statusIcon;
      String text;
      var displayStatus = status;
      if (isExpired) {
        if (status == AppointmentStatus.calling ||
            status == AppointmentStatus.missed ||
            status == AppointmentStatus.pending ||
            status == AppointmentStatus.confirmed ||
            status == AppointmentStatus.scheduled) {
          displayStatus = AppointmentStatus.missed;
        } else if (status == AppointmentStatus.inProgress) {
          displayStatus = AppointmentStatus.notCompleted;
        }
      }

      // ألوان الحالة تتبع لهجات Apple (emerald/sky/danger)؛ الأيقونة تحمل
      // الدلالة إلى جانب اللون حتى لا يعتمد الفهم على اللون وحده.
      switch (displayStatus) {
        case AppointmentStatus.pending:
          color = AppleColors.sky;
          bgColor = AppleColors.skyBg;
          statusIcon = Icons.hourglass_top_rounded;
          text = 'قيد الانتظار';
        case AppointmentStatus.confirmed:
        case AppointmentStatus.scheduled:
          color = AppleColors.emerald;
          bgColor = AppleColors.emeraldBg;
          statusIcon = Icons.check_circle_rounded;
          text = 'مؤكد';
        case AppointmentStatus.calling:
          color = AppleColors.sky;
          bgColor = AppleColors.skyBg;
          statusIcon = Icons.phone_in_talk_rounded;
          text = 'اتصال وارد...';
        case AppointmentStatus.inProgress:
          color = AppleColors.emerald;
          bgColor = AppleColors.emeraldBg;
          statusIcon = Icons.podcasts_rounded;
          text = 'مكالمة نشطة';
        case AppointmentStatus.completed:
          color = AppleColors.emerald;
          bgColor = AppleColors.emeraldBg;
          statusIcon = Icons.check_circle_rounded;
          text = 'مكتمل';
        case AppointmentStatus.cancelled:
          color = AppleColors.danger;
          bgColor = AppleColors.dangerBg;
          statusIcon = Icons.cancel_rounded;
          text = 'ملغي';
        case AppointmentStatus.missed:
          color = AppleColors.danger;
          bgColor = AppleColors.dangerBg;
          statusIcon = Icons.event_busy_rounded;
          text = 'فائت';
        case AppointmentStatus.declined:
          color = AppleColors.danger;
          bgColor = AppleColors.dangerBg;
          statusIcon = Icons.block_rounded;
          text = 'مرفوض';
        case AppointmentStatus.endedPendingConfirmation:
          color = AppleColors.sky;
          bgColor = AppleColors.skyBg;
          statusIcon = Icons.hourglass_bottom_rounded;
          text = 'بانتظار التأكيد';
        case AppointmentStatus.notCompleted:
          color = AppleColors.danger;
          bgColor = AppleColors.dangerBg;
          statusIcon = Icons.error_rounded;
          text = 'غير مكتمل';
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppleRadius.chip),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(statusIcon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    final typeBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: appointment.type == AppointmentType.video
            ? AppleColors.skyBg
            : AppleColors.emeraldBg,
        borderRadius: BorderRadius.circular(AppleRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            appointment.type == AppointmentType.video
                ? Icons.videocam_rounded
                : Icons.local_hospital_rounded,
            size: 14,
            color: appointment.type == AppointmentType.video
                ? AppleColors.sky
                : AppleColors.emerald,
          ),
          const SizedBox(width: 6),
          Text(
            appointment.type == AppointmentType.video ? 'استشارة مرئية' : 'زيارة عيادة',
            style: TextStyle(
              color: appointment.type == AppointmentType.video
                  ? AppleColors.sky
                  : AppleColors.emerald,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    final isCallActive = !isExpired && (appointment.status == AppointmentStatus.calling ||
        appointment.status == AppointmentStatus.inProgress ||
        appointment.callSessionActive);

    final hasMeetingLink = _isValidMeetingLink(appointment.meetingLink);
    final canJoin = isCallActive || hasMeetingLink;

    final cardContent = Padding(
      padding: const EdgeInsets.all(p16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Doctor Info, Type & Status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DoctorImageWidget(doctorId: appointment.doctorId),
              const SizedBox(width: p12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appointment.doctorName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      appointment.specialization,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: p8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  buildStatusBadge(appointment.status),
                  const SizedBox(height: p8),
                  typeBadge,
                ],
              ),
            ],
          ),

          const SizedBox(height: p16),

          // Unified Scheduling Capsule (Date & Time)
          Container(
            padding: const EdgeInsets.symmetric(vertical: p12, horizontal: p16),
            decoration: BoxDecoration(
              color: surfaceBgColor,
              borderRadius: BorderRadius.circular(AppleRadius.chip),
              border: Border.all(color: borderColor.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: AppleColors.accent,
                ),
                const SizedBox(width: p8),
                Text(
                  dateFormat.format(appointment.localDate),
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '•',
                    style: TextStyle(
                      color: AppleColors.accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: AppleColors.accent,
                ),
                const SizedBox(width: p8),
                Text(
                  DateFormat('hh:mm a', 'ar').format(appointment.fullDateTime),
                  style: TextStyle(
                    color: textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          // Days Until Banner (Upcoming only)
          if (!isPast) ...[
            const SizedBox(height: p12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: p12, vertical: p8),
              decoration: BoxDecoration(
                color: daysUntil <= 1
                    ? AppColors.warning.withValues(alpha: 0.1)
                    : AppColors.info.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppleRadius.chip),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: daysUntil <= 1 ? AppColors.warning : AppColors.info,
                  ),
                  const SizedBox(width: p8),
                  Text(
                    daysUntil == 0
                        ? 'الموعد اليوم'
                        : daysUntil < 0
                            ? 'الموعد الآن'
                            : daysUntil == 1
                                ? 'الموعد غداً'
                                : 'بعد $daysUntil أيام',
                    style: TextStyle(
                      color: daysUntil <= 1 ? AppColors.warning : AppColors.info,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Notes Section
          if (appointment.notes != null && appointment.notes!.isNotEmpty) ...[
            const SizedBox(height: p12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[850] : AppleColors.scaffoldBg,
                borderRadius: BorderRadius.circular(AppleRadius.chip),
              ),
              child: Text(
                'ملاحظات: ${appointment.notes}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
              ),
            ),
          ],

          // Agora Join Button or Wait container (Upcoming video calls only)
          if (!isPast && appointment.type == AppointmentType.video) ...[
            const SizedBox(height: p16),
            SizedBox(
              width: double.infinity,
              height: 48, // Critical: Enforce minimum vertical height of 48dp
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: isJoining
                    ? ElevatedButton.icon(
                        key: const ValueKey('joining'),
                        onPressed: null,
                        icon: const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppleColors.accent,
                          ),
                        ),
                        label: const Text('جاري الانضمام للمكالمة...'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppleColors.accent.withValues(alpha: 0.1),
                          disabledBackgroundColor: AppleColors.accent.withValues(alpha: 0.1),
                          foregroundColor: AppleColors.accent,
                          disabledForegroundColor: AppleColors.accent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppleRadius.pill),
                          ),
                        ),
                      )
                    : canJoin
                        ? ElevatedButton.icon(
                            key: const ValueKey('active_join'),
                            onPressed: () async {
                              if (isCallActive) {
                                onJoinMeeting?.call();
                              } else if (hasMeetingLink) {
                                final url = Uri.parse(appointment.meetingLink!);
                                if (await canLaunchUrl(url)) {
                                  await launchUrl(
                                    url,
                                    mode: LaunchMode.externalApplication,
                                  );
                                } else {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'تعذر فتح الرابط، تأكد من بيانات المكالمة',
                                        ),
                                        backgroundColor: AppColors.warning,
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                            icon: const Icon(Icons.videocam_rounded, size: 20),
                            label: const Text(
                              'انضمام للمكالمة الفيديو',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppleColors.accent, // Elevate call action using accent theme color
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppleRadius.pill),
                              ),
                              elevation: 0,
                            ),
                          )
                        : Container(
                            key: const ValueKey('pending_join'),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.primary.withValues(alpha: 0.12)
                                  : AppleColors.accent.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(AppleRadius.pill),
                              border: Border.all(
                                color: AppleColors.accent.withValues(alpha: 0.25),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const PulsingIndicator(
                                  color: AppleColors.accent,
                                  size: 7,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'بانتظار بدء الطبيب للمكالمة',
                                  style: TextStyle(
                                    color: isDark ? AppColors.primaryLight : AppleColors.accent,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
              ),
            ),
          ],

          // Action Buttons: Reschedule & Cancel (Upcoming only)
          if (!isPast) ...[
            const SizedBox(height: p16),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48, // Critical: Enforce minimum 48dp touch target vertical height
                    child: OutlinedButton.icon(
                      onPressed: onReschedule,
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: const Text('تغيير الموعد'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppleColors.accent,
                        side: const BorderSide(color: AppleColors.accent, width: 1.2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppleRadius.pill),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48, // Critical: Enforce minimum 48dp touch target vertical height
                    child: OutlinedButton.icon(
                      onPressed: onCancel,
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('إلغاء'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppleColors.danger,
                        side: const BorderSide(color: AppleColors.danger, width: 1.2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppleRadius.pill),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (isExpired && (appointment.status == AppointmentStatus.calling ||
                                   appointment.status == AppointmentStatus.missed ||
                                   appointment.status == AppointmentStatus.pending ||
                                   appointment.status == AppointmentStatus.confirmed ||
                                   appointment.status == AppointmentStatus.scheduled)) ...[
            // Allow rescheduling missed/expired appointments in the past tab
            const SizedBox(height: p16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: onReschedule,
                icon: const Icon(Icons.calendar_month_outlined, size: 20),
                label: const Text(
                  'تغيير الموعد',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppleColors.accent,
                  side: BorderSide(
                    color: AppleColors.accent.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppleRadius.pill),
                  ),
                ),
              ),
            ),
          ],

          // EMR History Action Link (Past Completed only)
          if (isCompletedAndTappable) ...[
            const SizedBox(height: p12),
            const Divider(height: 24, color: AppleColors.border),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.folder_open_rounded,
                  size: 16,
                  color: AppleColors.emerald,
                ),
                SizedBox(width: 6),
                Text(
                  'عرض السجل الطبي للموعد',
                  style: TextStyle(
                    color: AppleColors.emerald,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(AppleRadius.listCard),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: shadowColor.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : AppleShadows.listCard(),
      ),
      margin: const EdgeInsets.only(bottom: 16),
      child: isCompletedAndTappable
          ? InkWell(
              onTap: () async {
                await PatientNavigationHelper.openMedicalRecords(context);
              },
              borderRadius: BorderRadius.circular(AppleRadius.listCard),
              child: cardContent,
            )
          : cardContent,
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
      _future = GetIt.I<FirebaseFirestore>()
          .collection('users')
          .doc(widget.doctorId)
          .get()
          .then((doc) {
        final img = doc.data()?['profileImage'] as String?;
        _cache[widget.doctorId] = img;
        return img;
      });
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
