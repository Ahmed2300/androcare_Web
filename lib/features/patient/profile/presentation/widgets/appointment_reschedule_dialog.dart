import 'dart:async';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';

/// Reschedule Dialog — تأجيل الموعد
///
/// Returns `{'date': DateTime, 'timeSlot': String}` on confirm, null on cancel.
///
/// Loads **real** available time slots from the backend via
/// [AppointmentsNotifier.getAvailableSlotsForDoctor] instead of using
/// hard-coded mock data, so the time slots shown here are identical to
/// those on the booking screen for the same doctor on the same day.
class AppointmentRescheduleDialog extends ConsumerStatefulWidget {
  const AppointmentRescheduleDialog({
    required this.appointment,
    this.doctorWorkingHours,
    super.key,
  });

  final AppointmentModel appointment;

  /// Doctor's working hours map (e.g. `{'الأحد': ['09:00', '17:00']}`).
  /// When provided, only slots within the doctor's real schedule are shown.
  final Map<String, List<String>>? doctorWorkingHours;

  @override
  ConsumerState<AppointmentRescheduleDialog> createState() =>
      _AppointmentRescheduleDialogState();
}

class _AppointmentRescheduleDialogState
    extends ConsumerState<AppointmentRescheduleDialog> {
  late DateTime _selectedDate;
  late DateTime _focusedDay;
  String? _selectedTimeSlot;
  DateTime? _selectedSlotTimestamp;
  bool _isLoadingSlots = true;
  String? _loadError;
  List<TimeSlot> _slots = const [];
  /// Doctor's working hours resolved from Firestore or passed-in data.
  /// Used by the calendar to disable non-working days.
  Map<String, List<String>>? _resolvedWorkingHours;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    _selectedDate = widget.appointment.localDate;
    if (_selectedDate.isBefore(today)) {
      _selectedDate = today;
    }
    _focusedDay = _selectedDate.isBefore(today) ? today : _selectedDate;
    _selectedTimeSlot = _isOriginalDay(_selectedDate)
        ? widget.appointment.localTimeSlot
        : null;
    _selectedSlotTimestamp = _isOriginalDay(_selectedDate)
        ? widget.appointment.appointmentTimestamp
        : null;
    unawaited(_loadSlots());
  }

  bool _isOriginalDay(DateTime date) {
    if (widget.appointment.isExpired) return false;
    final orig = widget.appointment.localDate;
    return date.year == orig.year &&
        date.month == orig.month &&
        date.day == orig.day;
  }

  Future<void> _loadSlots() async {
    setState(() {
      _isLoadingSlots = true;
      _loadError = null;
      _selectedTimeSlot = null;
    });

    try {
      var workingHours = widget.doctorWorkingHours;
      if (workingHours == null) {
        try {
          final doc = await FirebaseFirestore.instanceFor(
            app: Firebase.app(),
            databaseId: 'elajtech',
          ).collection('users').doc(widget.appointment.doctorId).get();
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            if (data['workingHours'] != null) {
              workingHours = (data['workingHours'] as Map<dynamic, dynamic>).map(
                (key, val) => MapEntry(
                  key.toString(),
                  (val as List<dynamic>).map((e) => e.toString()).toList(),
                ),
              );
            }
          }
        } on Object catch (e) {
          debugPrint('⚠️ Failed to load doctor working hours: $e');
        }
      }

      // Persist for calendar day filtering
      if (workingHours != null && workingHours.isNotEmpty && _resolvedWorkingHours == null) {
        setState(() => _resolvedWorkingHours = workingHours);
      }

      final slots = await ref
          .read(appointmentsProvider.notifier)
          .getAvailableSlotsForDoctor(
            appointment: widget.appointment,
            date: _selectedDate,
            doctorWorkingHours: workingHours,
          );

      if (!mounted) return;

      final finalSlots = List<TimeSlot>.from(slots);
      String? defaultSlot;

      // On the original day, ensure the current slot appears selectable
      if (_isOriginalDay(_selectedDate)) {
        final origSlot = widget.appointment.localTimeSlot;
        defaultSlot = origSlot;
        final idx = finalSlots.indexWhere((s) => s.time == origSlot);
        if (idx >= 0) {
          finalSlots[idx] = TimeSlot(
            time: origSlot,
            isAvailable: true,
            timestamp: widget.appointment.appointmentTimestamp ?? finalSlots[idx].timestamp,
          );
        } else {
          finalSlots.add(
            TimeSlot(
              time: origSlot,
              isAvailable: true,
              timestamp: widget.appointment.appointmentTimestamp,
            ),
          );
        }
      }

      setState(() {
        _slots = finalSlots;
        _selectedTimeSlot = defaultSlot;
        _selectedSlotTimestamp = defaultSlot != null
            ? widget.appointment.appointmentTimestamp
            : null;
        _isLoadingSlots = false;
      });
    } on Object catch (e, stackTrace) {
      debugPrint('⚠️ [AppointmentRescheduleDialog] Failed to load slots: $e\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _slots = const [];
        _isLoadingSlots = false;
        _loadError = 'تعذر تحميل المواعيد المتاحة، حاول مرة أخرى';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    // Time slot styling
    const slotSelectedBgColor = AppColors.primary;
    const slotSelectedTextColor = Colors.white;
    const slotSelectedBorderColor = AppColors.primary;

    final slotAvailableBgColor = isDark ? AppColors.surfaceDark : Colors.white;
    final slotAvailableTextColor = textPrimary;
    final slotAvailableBorderColor =
        isDark ? AppColors.borderDark : AppColors.borderLight;

    final slotUnavailableBgColor = isDark
        ? AppColors.surfaceDark.withValues(alpha: 0.4)
        : AppColors.surfaceLight;
    final slotUnavailableTextColor =
        isDark ? AppColors.textHintDark : AppColors.textSecondaryLight;
    final slotUnavailableBorderColor = isDark
        ? AppColors.borderDark.withValues(alpha: 0.5)
        : AppColors.borderLight.withValues(alpha: 0.5);

    final canConfirm = _selectedTimeSlot != null &&
        !_isLoadingSlots &&
        !(isSameDay(_selectedDate, widget.appointment.localDate) &&
            _selectedTimeSlot == widget.appointment.localTimeSlot);

    return Dialog(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تغيير الموعد',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 24),

                // ── Calendar ─────────────────────────────────────────────────
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TableCalendar<dynamic>(
                    firstDay: DateTime.now(),
                    lastDay: DateTime.now().add(const Duration(days: 90)),
                    focusedDay: _focusedDay,
                    selectedDayPredicate: (day) =>
                        isSameDay(_selectedDate, day),
                    // Only allow selecting days the doctor actually works
                    enabledDayPredicate: _resolvedWorkingHours != null
                        ? (day) {
                            const weekDays = {
                              DateTime.sunday: 'الأحد',
                              DateTime.monday: 'الاثنين',
                              DateTime.tuesday: 'الثلاثاء',
                              DateTime.wednesday: 'الأربعاء',
                              DateTime.thursday: 'الخميس',
                              DateTime.friday: 'الجمعة',
                              DateTime.saturday: 'السبت',
                            };
                            final dayName = weekDays[day.weekday];
                            return _resolvedWorkingHours!.containsKey(dayName);
                          }
                        : null,
                    onDaySelected: (selectedDay, focusedDay) {
                      if (!isSameDay(_selectedDate, selectedDay)) {
                        setState(() {
                          _selectedDate = selectedDay;
                          _focusedDay = focusedDay;
                        });
                        unawaited(_loadSlots());
                      }
                    },
                    startingDayOfWeek: StartingDayOfWeek.saturday,
                    locale: 'ar',
                    headerStyle: HeaderStyle(
                      formatButtonVisible: false,
                      titleCentered: true,
                      titleTextStyle: Theme.of(context)
                          .textTheme
                          .titleMedium!
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    daysOfWeekStyle: DaysOfWeekStyle(
                      weekdayStyle: TextStyle(
                        color: textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      weekendStyle: const TextStyle(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      dowTextFormatter: (date, locale) {
                        switch (date.weekday) {
                          case DateTime.saturday:
                            return 'س';
                          case DateTime.sunday:
                            return 'أ';
                          case DateTime.monday:
                            return 'ن';
                          case DateTime.tuesday:
                            return 'ث';
                          case DateTime.wednesday:
                            return 'ر';
                          case DateTime.thursday:
                            return 'خ';
                          case DateTime.friday:
                            return 'ج';
                          default:
                            return '';
                        }
                      },
                    ),
                    calendarStyle: CalendarStyle(
                      selectedDecoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      todayDecoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        shape: BoxShape.circle,
                      ),
                      defaultTextStyle: TextStyle(color: textPrimary),
                      weekendTextStyle:
                          const TextStyle(color: AppColors.error),
                      outsideDaysVisible: false,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // ── Time slots title ─────────────────────────────────────────
                Text(
                  'اختر الوقت',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),

                // ── Time slots grid ──────────────────────────────────────────
                if (_isLoadingSlots)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_loadError != null)
                  Center(
                    child: Column(
                      children: [
                        Text(
                          _loadError!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => unawaited(_loadSlots()),
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  )
                else if (_slots.where((s) => s.isAvailable).isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('لا توجد مواعيد متاحة لهذا اليوم'),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 2.2,
                    ),
                    itemCount: _slots.length,
                    itemBuilder: (context, index) {
                      final slot = _slots[index];
                      final isSelected = _selectedTimeSlot == slot.time;
                      return InkWell(
                        onTap: slot.isAvailable
                            ? () => setState(() {
                                  _selectedTimeSlot = slot.time;
                                  _selectedSlotTimestamp = slot.timestamp;
                                })
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: !slot.isAvailable
                                ? slotUnavailableBgColor
                                : isSelected
                                    ? slotSelectedBgColor
                                    : slotAvailableBgColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: !slot.isAvailable
                                  ? slotUnavailableBorderColor
                                  : isSelected
                                      ? slotSelectedBorderColor
                                      : slotAvailableBorderColor,
                            ),
                          ),
                          child: Text(
                            slot.time,
                            style: TextStyle(
                              color: !slot.isAvailable
                                  ? slotUnavailableTextColor
                                  : isSelected
                                      ? slotSelectedTextColor
                                      : slotAvailableTextColor,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : (slot.isAvailable
                                      ? FontWeight.w500
                                      : FontWeight.normal),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 24),

                // ── Actions ──────────────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: canConfirm
                            ? () {
                                Navigator.pop(context, {
                                  'date': _selectedDate,
                                  'timeSlot': _selectedTimeSlot,
                                  'timestamp': _selectedSlotTimestamp,
                                });
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text('تأكيد'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
