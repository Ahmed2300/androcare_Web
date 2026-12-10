import 'dart:async';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/currency_constants.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/services/assessment_referral_tracking_service.dart';
import 'package:elajtech/core/services/notification_service.dart';
import 'package:elajtech/core/services/server_time_service.dart';
import 'package:elajtech/core/utils/timezone_helper.dart';
import 'package:elajtech/features/auth/presentation/widgets/guest_auth_prompt.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/self_assessment/data/models/quiz_models.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_status_screen.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/payment_webview_screen.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:get_it/get_it.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/shared/widgets/app_network_image.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';

/// Book Appointment Screen - شاشة حجز الموعد
class BookAppointmentScreen extends ConsumerStatefulWidget {
  const BookAppointmentScreen({
    required this.doctor,
    required this.isVideoConsultation,
    super.key,
    this.referralContext,
  });
  final UserModel doctor;
  final bool isVideoConsultation;
  final AssessmentReferralContext? referralContext;

  @override
  ConsumerState<BookAppointmentScreen> createState() =>
      _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends ConsumerState<BookAppointmentScreen> {
  // كان DateTime.now() يحمل وقت اليوم فيتسرب إلى 'date' المرسلة للخادم
  // فيفسرها UTC على الخادم وينزاح تاريخ العرض يوماً (بلاغ 30/9/2026)
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());
  DateTime _focusedDay = DateUtils.dateOnly(DateTime.now());
  String? _selectedTimeSlot;
  DateTime? _selectedSlotTimestamp;
  final _notesController = TextEditingController();
  bool _isLoading = false;
  bool _isLoadingSlots = false;
  Set<String> _bookedSlots = {};
  Set<int> _bookedSlotTimestamps = {};
  Set<String> _patientBusySlots = {};
  Set<int> _patientBusyTimestamps = {};
  late final AssessmentReferralTrackingService _trackingService;
  bool _bookingCompleted = false;

  Future<void> _loadBookedSlots() async {
    if (!mounted) return;
    setState(() {
      _isLoadingSlots = true;
      _bookedSlots = {};
      _bookedSlotTimestamps = {};
      _patientBusySlots = {};
      _patientBusyTimestamps = {};
    });

    try {
      final repository = GetIt.I<AppointmentRepository>();
      final result = await repository.getDoctorAppointmentsViaCloudFunction(
        doctorId: widget.doctor.id,
        date: _selectedDate,
      );
      if (!mounted) return;

      final user = ref.read(authProvider).user;
      final patientBusy = <String>{};
      final patientBusyTs = <int>{};
      if (user != null) {
        try {
          final result = await repository.getAppointmentsForPatient(user.id);
          result.fold(
            (failure) {
              debugPrint('❌ Failed to load patient appointments: ${failure.message}');
            },
            (appointments) {
              for (final apt in appointments) {
                final aptLocalDate = apt.localDate;
                if (aptLocalDate.year == _selectedDate.year &&
                    aptLocalDate.month == _selectedDate.month &&
                    aptLocalDate.day == _selectedDate.day &&
                    apt.status != AppointmentStatus.cancelled &&
                    apt.status != AppointmentStatus.declined &&
                    apt.status != AppointmentStatus.notCompleted &&
                    apt.status != AppointmentStatus.missed) {
                  final ts = apt.appointmentTimestamp;
                  if (ts != null) {
                    patientBusyTs.add(ts.toUtc().millisecondsSinceEpoch);
                  } else {
                    patientBusy.add(apt.localTimeSlot.trim());
                  }
                }
              }
            },
          );
        } on Object catch (e) {
          debugPrint('❌ Exception loading patient appointments: $e');
        }
      }

      result.fold(
        (failure) {
          debugPrint('❌ Failed to load booked slots: ${failure.message}');
        },
        (appointments) {
          final activeItems = appointments.where((item) {
            final status = item['status'] as String? ?? '';
            return status != 'cancelled' &&
                status != 'notCompleted' &&
                status != 'not_completed' &&
                status != 'declined' &&
                status != 'missed';
          }).toList();

          final booked = activeItems
              .where((item) => item['appointmentTimestamp'] is! int)
              .map((item) => item['timeSlot'] as String? ?? '')
              .where((time) => time.isNotEmpty)
              .toSet();
          final bookedTs = activeItems
              .map((item) => item['appointmentTimestamp'])
              .whereType<int>()
              .toSet();

          if (mounted) {
            setState(() {
              _bookedSlots = booked;
              _bookedSlotTimestamps = bookedTs;
              _patientBusySlots = patientBusy;
              _patientBusyTimestamps = patientBusyTs;
            });
          }
        },
      );
    } on Object catch (e) {
      debugPrint('❌ Error loading booked slots: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingSlots = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _trackingService = AssessmentReferralTrackingService.maybeCreate();
    unawaited(_loadBookedSlots());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final referralContext = widget.referralContext;
      if (referralContext == null) {
        return;
      }

      unawaited(
        _trackingService.logEvent(
          context: referralContext,
          eventName: 'booking_viewed',
          stage: 'booking',
        ),
      );
    });
  }

  @override
  void dispose() {
    final referralContext = widget.referralContext;
    if (referralContext != null && !_bookingCompleted) {
      unawaited(
        _trackingService.logEvent(
          context: referralContext,
          eventName: 'referral_abandoned',
          stage: 'booking',
          status: 'abandoned',
        ),
      );
    }
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _confirmBooking() async {
    if (_selectedTimeSlot == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى اختيار وقت الموعد'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final navigator = Navigator.of(context);

    // Get current user
    final authState = ref.read(authProvider);
    final currentUser = authState.user;

    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى تسجيل الدخول أولاً'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // العملة من مستند الطبيب (المصدر الموحد) — أُلغي الاستنتاج من مقدمة الهاتف
      // لأنه كان يرسل EGP لأطباء اختبار مصريين رغم أن النظام بالريال السعودي.
      final docCurrency = CurrencyConstants.codeFor(widget.doctor.currency);

      // الويب يُرسل 'web' حتى لا يخضع لمفاتيح متاجر الجوال في initiateFawaterkPayment
      final currentPlatform = kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
      final paymentResult = await ref
          .read(appointmentsProvider.notifier)
          .initiatePayment(
            doctorId: widget.doctor.id,
            patientId: currentUser.id,
            date: DateUtils.dateOnly(_selectedDate),
            timeSlot: _selectedTimeSlot!,
            fee: widget.doctor.consultationFee ?? 0.0,
            currency: docCurrency,
            isVideoConsultation: widget.isVideoConsultation,
            notes: _notesController.text.isEmpty ? null : _notesController.text,
            bookingSource: widget.referralContext != null
                ? 'assessment_referral'
                : 'direct_booking',
            assessmentId: widget.referralContext?.assessmentId,
            resultBand: widget.referralContext?.resultBand,
            referralTargetKey: widget.referralContext?.referralTargetKey,
            platform: currentPlatform,
            appointmentTimestampMs:
                _selectedSlotTimestamp?.millisecondsSinceEpoch,
            timezone: TimeZoneHelper.detectDeviceTimezoneName(),
          );

      final appointmentId = paymentResult['appointmentId'] as String?;
      final paymentUrl = paymentResult['paymentUrl'] as String?;

      if (appointmentId == null || paymentUrl == null) {
        throw Exception('تعذر الحصول على رابط الدفع. يرجى مراجعة بيانات الاتصال أو المحاولة لاحقاً.');
      }

      if (widget.referralContext != null) {
        _bookingCompleted = true;
        await _trackingService.logEvent(
          context: widget.referralContext!,
          eventName: 'booking_completed',
          stage: 'booking',
          status: 'completed',
          metadata: {'appointmentId': appointmentId},
        );
      }

      // Schedule Local Notification (mobile only).
      // على الويب: لا جدولة محلية — تذكير الـ30 دقيقة يصل خادمياً عبر FCM
      // (checkAppointmentReminders → appointment_reminder_patient → fcmTokenWeb)
      // حتى والتبويب مغلق، عبر firebase-messaging-sw.js.
      if (!kIsWeb) {
        try {
          final timeParts = _selectedTimeSlot!.split(' ');
          final clockParts = timeParts[0].split(':');
          var hour = int.parse(clockParts[0]);
          final minute = int.parse(clockParts[1]);
          final period = timeParts[1];

          if (period == 'م' && hour != 12) hour += 12;
          if (period == 'ص' && hour == 12) hour = 0;

          final appointmentDateTime =
              _selectedSlotTimestamp?.toLocal() ??
                  DateTime(
                    _selectedDate.year,
                    _selectedDate.month,
                    _selectedDate.day,
                    hour,
                    minute,
                  );

          final reminderTime = appointmentDateTime.subtract(
            const Duration(minutes: 30),
          );

          await NotificationService().scheduleNotification(
            id: appointmentId.hashCode,
            title: 'تذكير بموعد',
            body:
                'لديك موعد مع د. ${widget.doctor.fullName} بعد 30 دقيقة في الساعة $_selectedTimeSlot',
            scheduledDate: reminderTime,
          );
        } on Exception catch (e) {
          debugPrint('Error scheduling notification: $e');
        }
      }

      if (!mounted) return;
      final isPaymentEnabled = ref.read(isPaymentEnabledProvider);
      final bypassedPayment =
          paymentResult['bypassedPayment'] == true || !isPaymentEnabled;
      String? resultUrl;

      if (!bypassedPayment) {
        // Open WebView in the app instead of launching externally
        resultUrl = await navigator.push<String>(
          MaterialPageRoute(
            builder: (context) => PaymentWebViewScreen(
              initialUrl: paymentUrl,
              appointmentId: appointmentId,
              doctorName: widget.doctor.fullName,
              fee: widget.doctor.consultationFee,
              currency: docCurrency,
              serviceTitle: widget.isVideoConsultation
                  ? 'استشارة طبية مرئية'
                  : 'استشارة طبية بالعيادة',
            ),
          ),
        );

        debugPrint(
          'ℹ️ [BookAppointment] WebView closed. resultUrl=$resultUrl mounted=$mounted',
        );

        if (!mounted) {
          debugPrint(
            '⚠️ [BookAppointment] Widget unmounted after WebView — cannot navigate to PaymentStatusScreen.',
          );
          return;
        }
      } else {
        debugPrint(
          'ℹ️ [BookAppointment] Payment bypassed (Reviewer mode / Free). Skipping WebView.',
        );
        resultUrl = 'https://elajtech-fc804.web.app/payment-success.html';
      }

      // Redirect patient to PaymentStatusScreen
      debugPrint('ℹ️ [BookAppointment] Navigating to PaymentStatusScreen...');
      await navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (context) => PaymentStatusScreen(
            appointmentId: appointmentId,
            patientId: currentUser.id,
            paymentUrl: paymentUrl,
            doctorName: widget.doctor.fullName,
            fee: bypassedPayment ? 0.0 : (widget.doctor.consultationFee ?? 0.0),
            resultUrl: resultUrl,
          ),
        ),
      );
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل بدء عملية الدفع والحجز: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }


  List<TimeSlot> _generateTimeSlots(DateTime date) {
    final doctorTimezone = TimeZoneHelper.resolveUserTimezone(
      timezone: widget.doctor.timezone,
      phoneNumber: widget.doctor.phoneNumber,
    );
    final generatedSlots = TimeZoneHelper.generateLocalSlotsForDoctorDay(
      patientSelectedDate: date,
      workingHours: widget.doctor.workingHours,
      doctorTimezone: doctorTimezone,
    );

    if (generatedSlots.isEmpty) {
      return [];
    }

    final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
        ? GetIt.I<ServerTimeService>()
        : ServerTimeService();
    final nowUtc = serverTimeService.nowUtc;

    return generatedSlots.map((generated) {
      final isPassed = generated.utcInstant.difference(nowUtc).inMinutes < 15;
      final utcMs = generated.utcInstant.millisecondsSinceEpoch;
      final isBooked = _bookedSlotTimestamps.contains(utcMs) ||
          _bookedSlots.map((e) => e.trim()).contains(generated.label.trim());
      final isPatientBusy = _patientBusyTimestamps.contains(utcMs) ||
          _patientBusySlots.contains(generated.label.trim());

      return TimeSlot(
        time: generated.label,
        isAvailable: !isPassed && !isBooked,
        isPatientBusy: isPatientBusy,
        timestamp: generated.utcInstant,
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null || !user.isActive) {
      return Scaffold(
        appBar: AppBar(title: const Text('حجز موعد')),
        body: const GuestAuthPrompt(
          title: 'تسجيل الدخول مطلوب',
          message: 'يرجى تسجيل الدخول أو إنشاء حساب لإتمام حجز الموعد',
          icon: Icons.calendar_today_outlined,
        ),
      );
    }

    final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
    return FeatureErrorBoundary(
      screenName: 'BookAppointmentScreen',
      builder: (context) {
        final timeSlots = _generateTimeSlots(_selectedDate);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final lastDay = today.add(const Duration(days: 90));
        final safeFocusedDay = _focusedDay.isBefore(today)
            ? today
            : (_focusedDay.isAfter(lastDay) ? lastDay : _focusedDay);

        return Scaffold(
      appBar: AppBar(title: const Text('حجز موعد')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Doctor Info Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppleColors.card,
                borderRadius: BorderRadius.circular(AppleRadius.card),
                border: Border.all(color: AppleColors.border),
                boxShadow: AppleShadows.card(),
              ),
              child: Row(
                children: [
                  // Doctor Image
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppleColors.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppleRadius.badge),
                    ),
                    child: widget.doctor.profileImage != null &&
                            widget.doctor.profileImage!.isNotEmpty
                        ? ClipRRect(
                            borderRadius:
                                BorderRadius.circular(AppleRadius.badge),
                            child: AppNetworkImage(
                              imageUrl: widget.doctor.profileImage!,
                              fit: BoxFit.cover,
                              width: 60,
                              height: 60,
                              placeholder: const Icon(
                                Icons.person,
                                size: 30,
                                color: AppleColors.accent,
                              ),
                              errorWidget: const Icon(
                                Icons.person,
                                size: 30,
                                color: AppleColors.accent,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.person,
                            size: 30,
                            color: AppleColors.accent,
                          ),
                  ),
                  const SizedBox(width: 16),

                  // Doctor Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.doctor.fullName,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.doctor.specializations?.join('، ') ?? 'عام',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondaryLight),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: widget.isVideoConsultation
                                ? AppleColors.skyBg
                                : AppleColors.emeraldBg,
                            borderRadius:
                                BorderRadius.circular(AppleRadius.chip),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.isVideoConsultation
                                    ? Icons.videocam
                                    : Icons.local_hospital,
                                size: 16,
                                color: widget.isVideoConsultation
                                    ? AppleColors.sky
                                    : AppleColors.emerald,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.isVideoConsultation
                                    ? 'استشارة فيديو'
                                    : 'زيارة عيادة',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: widget.isVideoConsultation
                                          ? AppleColors.sky
                                          : AppleColors.emerald,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // Select Date Section
            Text(
              'اختر التاريخ',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // Calendar
            Container(
              decoration: BoxDecoration(
                color: AppleColors.card,
                borderRadius: BorderRadius.circular(AppleRadius.card),
                border: Border.all(color: AppleColors.border),
                boxShadow: AppleShadows.card(),
              ),
              child: TableCalendar<dynamic>(
                firstDay: today,
                lastDay: lastDay,
                focusedDay: safeFocusedDay,
                enabledDayPredicate: (day) {
                  final weekDays = {
                    DateTime.sunday: 'الأحد',
                    DateTime.monday: 'الاثنين',
                    DateTime.tuesday: 'الثلاثاء',
                    DateTime.wednesday: 'الأربعاء',
                    DateTime.thursday: 'الخميس',
                    DateTime.friday: 'الجمعة',
                    DateTime.saturday: 'السبت',
                  };
                  final dayName = weekDays[day.weekday];
                  if (widget.doctor.workingHours != null) {
                    return widget.doctor.workingHours!.containsKey(dayName);
                  }
                  return false;
                },
                selectedDayPredicate: (day) => isSameDay(_selectedDate, day),
                onDaySelected: (selectedDay, focusedDay) {
                  setState(() {
                    _selectedDate = selectedDay;
                    _focusedDay = focusedDay;
                    _selectedTimeSlot = null; // Reset time slot
                    _selectedSlotTimestamp = null;
                  });
                  unawaited(_loadBookedSlots());
                },
                availableGestures: AvailableGestures.horizontalSwipe,
                startingDayOfWeek: StartingDayOfWeek.saturday,
                locale: 'ar',
                headerStyle: HeaderStyle(
                  formatButtonVisible: false,
                  titleCentered: true,
                  titleTextStyle: Theme.of(context).textTheme.titleMedium!
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                calendarStyle: CalendarStyle(
                  selectedDecoration: const BoxDecoration(
                    color: AppleColors.heroBlue,
                    shape: BoxShape.circle,
                  ),
                  todayDecoration: BoxDecoration(
                    color: AppleColors.heroBlue.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                  weekendTextStyle: const TextStyle(color: AppleColors.danger),
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Select Time Section
            Text(
              'اختر الوقت',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // Time Slots Grid
            if (_isLoadingSlots)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (timeSlots.isEmpty || timeSlots.every((slot) => !slot.isAvailable))
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'لا توجد مواعيد متاحة في هذا اليوم',
                    style: TextStyle(color: AppleColors.textSecondary),
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 2,
                ),
                itemCount: timeSlots.length,
                itemBuilder: (context, index) {
                  final slot = timeSlots[index];
                  final isSelected = _selectedTimeSlot == slot.time;
                  final isDisabled = !slot.isAvailable || slot.isPatientBusy;

                  return InkWell(
                    onTap: isDisabled
                        ? null
                        : () {
                            setState(() {
                              _selectedTimeSlot = slot.time;
                              _selectedSlotTimestamp = slot.timestamp;
                            });
                          },
                    borderRadius: BorderRadius.circular(AppleRadius.chip),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDisabled
                            ? AppleColors.scaffoldBg
                            : isSelected
                            ? AppleColors.heroBlue
                            : AppleColors.card,
                        borderRadius: BorderRadius.circular(AppleRadius.chip),
                        border: Border.all(
                          color: isDisabled
                              ? AppleColors.border
                              : isSelected
                              ? AppleColors.heroBlue
                              : AppleColors.borderSoft,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Stack(
                        children: [
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  slot.time,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: isDisabled
                                        ? AppleColors.textHint
                                        : isSelected
                                        ? Colors.white
                                        : AppleColors.textSecondary,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    decoration: isDisabled ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                if (slot.isPatientBusy) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'لديك موعد',
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: AppleColors.danger,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ] else if (!slot.isAvailable) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'غير متاح',
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: AppleColors.textHint,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

            const SizedBox(height: 32),

            // Notes Section
            Text(
              'ملاحظات (اختياري)',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'أضف أي ملاحظات أو أعراض تريد إخبار الطبيب بها',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppleRadius.chip),
                ),
              ),
            ),

            const SizedBox(height: 32),

            if (isPaymentEnabled) ...[
              // Fee Summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppleColors.card,
                  borderRadius: BorderRadius.circular(AppleRadius.card),
                  border: Border.all(color: AppleColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'إجمالي الرسوم',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${widget.doctor.consultationFee ?? 0.0} ${CurrencyConstants.labelFor(widget.doctor.currency)}',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppleColors.accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Confirm Button
            CustomButton(
              text: 'تأكيد الحجز',
              onPressed: _confirmBooking,
              height: 52,
              isLoading: _isLoading,
            ),


            const SizedBox(height: 24),
          ],
        ),
      ),
    );
      },
    );
  }
}
