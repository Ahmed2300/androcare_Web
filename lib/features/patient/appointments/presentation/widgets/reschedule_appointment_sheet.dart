import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:get_it/get_it.dart';
import 'package:elajtech/core/services/server_time_service.dart';

/// Bottom sheet for rescheduling a pending or confirmed appointment.
///
/// Shows a date picker (today → today + 90 days) and then a grid of available
/// time slots for the same doctor on the selected date. On confirm:
/// 1. Validates no conflict via appointmentsProvider.checkAppointmentConflict.
/// 2. Calls appointmentsProvider.rescheduleAppointment.
/// 3. Invokes [onRescheduled] with the new [DateTime] and closes.
///
/// Logs [CallMonitoringService.logRescheduleSubmitted] with outcome
/// `"confirmed"` / `"conflict"` / `"failed"` before returning.
class RescheduleAppointmentSheet extends ConsumerStatefulWidget {
  const RescheduleAppointmentSheet({
    required this.appointment,
    required this.onRescheduled,
    this.doctorWorkingHours,
    super.key,
  });

  final AppointmentModel appointment;
  final void Function(DateTime newDateTime) onRescheduled;
  final Map<String, List<String>>? doctorWorkingHours;

  @override
  ConsumerState<RescheduleAppointmentSheet> createState() =>
      _RescheduleAppointmentSheetState();
}

class _RescheduleAppointmentSheetState
    extends ConsumerState<RescheduleAppointmentSheet> {
  late DateTime _selectedDate;
  String? _selectedSlot;
  bool _isConfirming = false;
  bool _isLoadingSlots = true;
  String? _conflictError;
  String? _loadError;
  List<TimeSlot> _availableSlots = const [];
  /// Doctor's working hours resolved from Firestore or passed-in data.
  /// Used by the calendar to disable non-working days.
  Map<String, List<String>>? _resolvedWorkingHours;

  static const _maxDaysAhead = 90;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = widget.appointment.localDate;
    if (_selectedDate.isBefore(DateTime(now.year, now.month, now.day))) {
      // date-only: نفس عقد شاشة الحجز — لا وقت-اليوم يتسرب إلى حقول التاريخ
      _selectedDate = DateUtils.dateOnly(now);
    }
    unawaited(_loadSlots());
  }

  bool _isOriginalDay(DateTime date) {
    final orig = widget.appointment.localDate;
    return date.year == orig.year && date.month == orig.month && date.day == orig.day;
  }

  Future<void> _loadSlots() async {
    setState(() {
      _isLoadingSlots = true;
      _loadError = null;
      _selectedSlot = null;
      _conflictError = null;
    });

    try {
      Map<String, List<String>>? workingHours = widget.doctorWorkingHours;
      if (workingHours == null) {
        if (Firebase.apps.isNotEmpty) {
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
          } catch (e) {
            debugPrint('⚠️ Failed to load doctor working hours: $e');
          }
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
      
      List<TimeSlot> finalSlots = List.from(slots);
      String? defaultSlot;

      if (_isOriginalDay(_selectedDate)) {
        final origSlot = widget.appointment.localTimeSlot;
        defaultSlot = origSlot;
        // Check if the original slot is already in the list
        final idx = finalSlots.indexWhere((s) => s.time == origSlot);
        if (idx >= 0) {
          // Ensure it's marked as available so the user can select it or see it's selected
          finalSlots[idx] = TimeSlot(
            time: origSlot,
            isAvailable: true,
            timestamp: widget.appointment.appointmentTimestamp ?? finalSlots[idx].timestamp,
          );
        } else {
          // Add it to the list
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
        _availableSlots = finalSlots;
        _selectedSlot = defaultSlot;
        _isLoadingSlots = false;
      });
    } on Object catch (e, stackTrace) {
      debugPrint('⚠️ [RescheduleAppointmentSheet] Failed to load slots: $e\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _availableSlots = const [];
        _isLoadingSlots = false;
        _loadError = 'تعذر تحميل المواعيد المتاحة، حاول مرة أخرى';
      });
    }
  }

  Future<void> _confirm() async {
    final slot = _selectedSlot;
    if (slot == null) return;

    final user = ref.read(authProvider).user;
    final originalDt = widget.appointment.fullDateTime;
    final selectedTimeSlotObj = _availableSlots.cast<TimeSlot?>().firstWhere(
      (s) => s?.time == slot,
      orElse: () => null,
    );
    final newDt = selectedTimeSlotObj?.timestamp?.toLocal() ??
        AppointmentModel(
          id: widget.appointment.id,
          patientId: widget.appointment.patientId,
          patientName: widget.appointment.patientName,
          patientPhone: widget.appointment.patientPhone,
          doctorId: widget.appointment.doctorId,
          doctorName: widget.appointment.doctorName,
          specialization: widget.appointment.specialization,
          appointmentDate: _selectedDate,
          timeSlot: slot,
          type: widget.appointment.type,
          status: widget.appointment.status,
          fee: widget.appointment.fee,
          createdAt: widget.appointment.createdAt,
        ).fullDateTime;
    final newUtcTimestamp =
        selectedTimeSlotObj?.timestamp?.toUtc() ?? newDt.toUtc();

    final serverTimeService = GetIt.I.isRegistered<ServerTimeService>()
        ? GetIt.I<ServerTimeService>()
        : ServerTimeService();
    if (!newDt.isAfter(serverTimeService.now)) {
      setState(() => _conflictError = 'لا يمكن اختيار موعد في الماضي');
      return;
    }

    final originalInstant = widget.appointment.appointmentTimestamp ?? originalDt;
    if (newUtcTimestamp.isAtSameMomentAs(originalInstant)) {
      setState(() => _conflictError = 'يرجى اختيار موعد مختلف عن الموعد الحالي');
      return;
    }

    setState(() {
      _isConfirming = true;
      _conflictError = null;
    });

    try {
      var rescheduled = widget.appointment.copyWith(
        appointmentDate: DateUtils.dateOnly(newDt),
        timeSlot: slot,
        appointmentTimestamp: newUtcTimestamp,
      );

      // If a missed (or expired) appointment is being rescheduled, reset it to 'scheduled'
      // and clear any previous call session data so it acts as a fresh appointment.
      if (widget.appointment.status == AppointmentStatus.missed || widget.appointment.isExpired) {
        rescheduled = rescheduled.clearCallSession().copyWith(
          status: AppointmentStatus.scheduled,
        );
      }

      var hasConflict = false;
      if (user != null) {
        hasConflict = await ref
            .read(appointmentsProvider.notifier)
            .checkAppointmentConflict(user.id, rescheduled);
      }

      if (hasConflict) {
        if (!mounted) return;
        await _loadSlots();
        if (!mounted) return;
        setState(() => _conflictError = 'هذا الموعد محجوز، اختر وقتاً آخر');
        unawaited(
          getIt<CallMonitoringService>().logRescheduleSubmitted(
            appointmentId: widget.appointment.id,
            userId: user?.id ?? '',
            originalDateTime: originalDt,
            newDateTime: newDt,
            outcome: 'conflict',
          ),
        );
        return;
      }

      await ref
          .read(appointmentsProvider.notifier)
          .rescheduleAppointment(
            rescheduled,
            previousTimestamp: widget.appointment.appointmentTimestamp,
          );

      unawaited(
        getIt<CallMonitoringService>().logRescheduleSubmitted(
          appointmentId: widget.appointment.id,
          userId: user?.id ?? '',
          originalDateTime: originalDt,
          newDateTime: newDt,
          outcome: 'confirmed',
        ),
      );

      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onRescheduled(newDt);
    } on Object catch (e, stackTrace) {
      debugPrint('⚠️ [RescheduleAppointmentSheet] Confirm error: $e\n$stackTrace');
      if (!mounted) return;
      final user2 = ref.read(authProvider).user;
      unawaited(
        getIt<CallMonitoringService>().logRescheduleSubmitted(
          appointmentId: widget.appointment.id,
          userId: user2?.id ?? '',
          originalDateTime: originalDt,
          newDateTime: newDt,
          outcome: 'failed',
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر تغيير الموعد، يرجى المحاولة لاحقاً'),
          backgroundColor: AppColors.error,
        ),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final lastSelectableDate = today.add(const Duration(days: _maxDaysAhead));
    final slots = _availableSlots;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            // ── Drag handle ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // ── Title ────────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'تغيير الموعد',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'الطبيب: ${widget.appointment.doctorName}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),

            const Divider(height: 24),

            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  // ── Calendar ───────────────────────────────────────────────
                  CalendarDatePicker(
                    initialDate: _selectedDate,
                    firstDate: today,
                    lastDate: lastSelectableDate,
                    onDateChanged: (date) {
                      setState(() => _selectedDate = date);
                      unawaited(_loadSlots());
                    },
                    // Only allow selecting days the doctor actually works
                    selectableDayPredicate: _resolvedWorkingHours != null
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
                  ),

                  const SizedBox(height: 16),
                  Text(
                    'اختر وقتاً',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),

                  // ── Slot grid ──────────────────────────────────────────────
                  if (_isLoadingSlots)
                    const Center(child: CircularProgressIndicator())
                  else if (_loadError != null)
                    Center(
                      child: Column(
                        children: [
                          Text(_loadError!),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () => unawaited(_loadSlots()),
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    )
                  else if (slots.where((slot) => slot.isAvailable).isEmpty)
                    const Center(
                      child: Text('لا توجد مواعيد متاحة لهذا الطبيب حالياً'),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 2.5,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: slots.length,
                      itemBuilder: (_, index) {
                        final slot = slots[index];
                        final isSelected = _selectedSlot == slot.time;
                        return GestureDetector(
                          onTap: slot.isAvailable
                              ? () => setState(() {
                                  _selectedSlot = slot.time;
                                  _conflictError = null;
                                })
                              : null,
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: !slot.isAvailable
                                  ? Colors.grey.shade100
                                  : isSelected
                                  ? AppColors.primary
                                  : AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              slot.time,
                              style: TextStyle(
                                fontSize: 12,
                                color: !slot.isAvailable
                                    ? Colors.grey.shade400
                                    : isSelected
                                    ? Colors.white
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                  // ── Conflict error ─────────────────────────────────────────
                  if (_conflictError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _conflictError!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // ── Confirm button ─────────────────────────────────────────
                  Semantics(
                    button: true,
                    label: 'تأكيد تغيير الموعد',
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: (_selectedSlot == null || 
                                    _isConfirming || 
                                    (_selectedSlot == widget.appointment.timeSlot && _isOriginalDay(_selectedDate)))
                            ? null
                            : _confirm,
                        child: _isConfirming
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('تأكيد تغيير الموعد'),
                      ),
                    ),
                  ),

                  // Bottom safe-area spacing so the button is never hidden
                  // behind the system navigation bar or keyboard.
                  SizedBox(
                    height: 24 +
                        MediaQuery.of(context).padding.bottom,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
