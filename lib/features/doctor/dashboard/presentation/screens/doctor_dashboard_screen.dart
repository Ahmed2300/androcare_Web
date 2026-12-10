import 'dart:async';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/services/notification_service.dart';
import 'package:elajtech/core/widgets/web_notify_banner.dart';
import 'package:elajtech/features/appointments/presentation/screens/doctor_appointments_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/doctor/patients/presentation/screens/my_patients_screen.dart';
import 'package:elajtech/features/doctor/profile/presentation/screens/doctor_profile_screen.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:elajtech/shared/widgets/apple/apple_widgets.dart';
import 'package:elajtech/shared/widgets/notification_icon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';

/// Doctor Dashboard Screen - لوحة تحكم الطبيب (Apple Clean Design)
class DoctorDashboardScreen extends ConsumerStatefulWidget {
  const DoctorDashboardScreen({super.key});

  @override
  ConsumerState<DoctorDashboardScreen> createState() =>
      _DoctorDashboardScreenState();
}

class _DoctorDashboardScreenState extends ConsumerState<DoctorDashboardScreen>
    with WidgetsBindingObserver {
  DateTime _lastCheckTime = DateTime.now();
  StreamSubscription<List<NotificationModel>>? _notificationsSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_notificationsSubscription?.cancel());
    _notificationsSubscription = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadData();
    }
  }

  void _loadData() {
    final auth = ref.read(authProvider);
    final user = auth.user;
    if (!auth.isAuthenticated || user == null) {
      unawaited(_notificationsSubscription?.cancel());
      _notificationsSubscription = null;
      return;
    }

    unawaited(ref.read(appointmentsProvider.notifier).loadForDoctor(user.id));

    // Cancel previous subscription if already active to prevent duplicates
    unawaited(_notificationsSubscription?.cancel());

    // Listen for new notifications with safe error handling
    _notificationsSubscription = GetIt.I<NotificationRepository>()
        .getNotificationsStream(user.id)
        .listen(
      (notifications) {
        if (!mounted) return;

        var shouldReload = false;

        for (final note in notifications) {
          if (note.createdAt.isAfter(_lastCheckTime)) {
            // FCM already delivers the push notification; only reload doctor data
            // here to prevent duplicate local notifications on Android/iOS.
            shouldReload = true;
          }
        }
        _lastCheckTime = DateTime.now();

        if (shouldReload) {
          unawaited(
            ref.read(appointmentsProvider.notifier).loadForDoctor(user.id),
          );
        }
      },
      onError: (Object error, StackTrace stack) {
        if (kDebugMode) {
          debugPrint(
            '⚠️ [DoctorDashboard] Handled notifications stream error: $error',
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (!next.isAuthenticated || next.user == null) {
        unawaited(_notificationsSubscription?.cancel());
        _notificationsSubscription = null;
      }
    });

    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final allAppointments = ref.watch(appointmentsProvider);

    // Obtain reactive current date and time updated every 10 seconds
    final now = ref.watch(timeTickerProvider).value ?? DateTime.now();

    // Filter appointments for this doctor
    final doctorAppointments =
        allAppointments.where((apt) => apt.doctorId == user?.id).toList();

    // Get today's appointments
    final today = DateTime(now.year, now.month, now.day);
    final todayAppointments = doctorAppointments.where((apt) {
      final aptDay = DateTime(
        apt.appointmentDate.year,
        apt.appointmentDate.month,
        apt.appointmentDate.day,
      );
      return aptDay.isAtSameMomentAs(today) && !apt.isExpiredAt(now);
    }).toList()
      ..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));

    final upcomingCount = doctorAppointments
        .where(
          (apt) =>
              !apt.isExpiredAt(now) &&
              apt.appointmentDate
                  .isAfter(now.subtract(const Duration(days: 1))),
        )
        .length;

    // Schedule Reminders for Doctor (30 mins before)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final apt in todayAppointments) {
        if (apt.status == AppointmentStatus.cancelled) continue;

        final reminderTime = apt.fullDateTime.subtract(
          const Duration(minutes: 30),
        );
        if (reminderTime.isAfter(DateTime.now())) {
          unawaited(
            NotificationService().scheduleNotification(
              id: apt.id.hashCode,
              title: 'تذكير بموعد',
              body: 'لديك موعد مع ${apt.patientName} بعد 30 دقيقة',
              scheduledDate: reminderTime,
            ),
          );
        }
      }
    });

    final backgroundColor =
        isDarkMode ? const Color(0xFF121212) : const Color(0xFFF8FAFC);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: const Text(
          'لوحة التحكم',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: isDarkMode
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.04),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.person_outline_rounded, size: 22),
              tooltip: 'الملف الشخصي',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => const DoctorProfileScreen(),
                  ),
                );
              },
            ),
          ),
          if (user != null)
            Container(
              margin: const EdgeInsets.only(left: 12, right: 4),
              decoration: BoxDecoration(
                color: isDarkMode
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.04),
                shape: BoxShape.circle,
              ),
              child: NotificationIcon(userId: user.id),
            ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const WebNotifyBanner(
              dismissPrefsKey: 'pwa_notify_banner_dismissed_doctor',
              title: 'فعّل إشعارات المواعيد والمكالمات',
              subtitle:
                  'ليصلك إشعار الحجوزات الجديدة والمكالمات الواردة حتى في الخلفية',
            ),

            // ── Apple Hero Banner ──
            AppleHeroBanner(
              title: 'مرحباً د. ${user?.fullName ?? ''}',
              chipText: todayAppointments.isEmpty
                  ? 'لا توجد مواعيد متبقية اليوم'
                  : 'لديك ${todayAppointments.length} ${todayAppointments.length == 1 ? "موعد" : "مواعيد"} اليوم',
              chipIcon: todayAppointments.isEmpty
                  ? Icons.check_circle_outline_rounded
                  : Icons.calendar_today_rounded,
            ),

            const SizedBox(height: 20),

            // ── Apple Stat Cards ──
            Row(
              children: [
                Expanded(
                  child: AppleStatCard(
                    icon: Icons.calendar_month_rounded,
                    title: 'المواعيد القادمة',
                    value: '$upcomingCount',
                    accentColor: const Color(0xFF0284C7), // Sky Blue
                    badgeBgColor: const Color(0xFFE0F2FE),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) =>
                              const DoctorAppointmentsScreen(),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final allPatientsAsync = ref.watch(allPatientsProvider);
                      return AppleStatCard(
                        icon: Icons.people_alt_rounded,
                        title: 'المرضى',
                        value: allPatientsAsync.when(
                          data: (patients) => '${patients.length}',
                          loading: () => '...',
                          error: (err, stack) => '0',
                        ),
                        accentColor: const Color(0xFF16A34A), // Emerald
                        badgeBgColor: const Color(0xFFDCFCE7),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => const MyPatientsScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // ── Today's Appointments Section Header ──
            AppleSectionHeader(
              title: 'مواعيد اليوم',
              count: todayAppointments.length,
              onViewAll: todayAppointments.isNotEmpty
                  ? () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) =>
                              const DoctorAppointmentsScreen(),
                        ),
                      );
                    }
                  : null,
            ),
            const SizedBox(height: 14),

            // ── Today's Appointments List / Empty State ──
            if (todayAppointments.isEmpty)
              AppleEmptyState(
                icon: Icons.event_available_rounded,
                title: 'لا توجد مواعيد متبقية اليوم',
                message:
                    'جميع مواعيد اليوم مكتملة أو يمكنك استعراض المواعيد القادمة',
                actionLabel: 'استعراض جدول المواعيد',
                onAction: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => const DoctorAppointmentsScreen(),
                    ),
                  );
                },
              )
            else
              ...todayAppointments.take(4).map((appointment) {
                final isVideo = appointment.type == AppointmentType.video;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AppleListCard(
                    avatar: Text(
                      appointment.patientName.isNotEmpty
                          ? appointment.patientName.characters.first
                          : 'P',
                    ),
                    title: appointment.patientName,
                    metaIcon: isVideo
                        ? Icons.videocam_rounded
                        : Icons.local_hospital_rounded,
                    metaText: isVideo ? 'استشارة فيديو' : 'زيارة عيادة',
                    metaIconColor:
                        isVideo ? AppleColors.sky : AppleColors.emerald,
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppleColors.accent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppleRadius.chip),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 13,
                            color: AppleColors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            appointment.timeSlot,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppleColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
