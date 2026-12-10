import 'package:elajtech/core/utils/timezone_helper.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(TimeZoneHelper.ensureInitialized);

  test(
    'marks 03:30 PM and 04:00 PM Riyadh slots as passed when current time is 03:05 PM Cairo (04:05 PM Riyadh)',
    () {
      // 2026-11-14 13:05 UTC = 15:05 Cairo (03:05 PM) = 16:05 Riyadh (04:05 PM)
      final nowUtc = DateTime.utc(2026, 11, 14, 13, 5);

      final rawSlots = TimeZoneHelper.generateSlotsForDoctorInTargetZone(
        targetDate: DateTime(2026, 11, 14),
        workingHours: const {
          'السبت': ['15:00', '18:00'],
        },
        doctorTimezone: 'Asia/Riyadh',
        targetTimezone: 'Africa/Cairo',
      );

      final availability = {
        for (final s in rawSlots)
          s.label: s.utcInstant.difference(nowUtc).inMinutes >= 15,
      };

      expect(availability['02:00 م'], isFalse);
      expect(availability['02:30 م'], isFalse);
      expect(availability['03:00 م'], isFalse);
      expect(availability['03:30 م'], isTrue);
    },
  );

  test(
    'Screenshot 1 regression: at 7:11 PM Cairo (8:11 PM Riyadh), first available slot is 07:30 م Cairo (not 08:30 م)',
    () {
      // 2026-11-25 17:11 UTC = 19:11 Cairo (07:11 PM) = 20:11 Riyadh (08:11 PM)
      final nowUtc = DateTime.utc(2026, 11, 25, 17, 11);

      final rawSlots = TimeZoneHelper.generateSlotsForDoctorInTargetZone(
        targetDate: DateTime(2026, 11, 25),
        workingHours: const {
          'الأربعاء': ['01:00', '23:50'],
        },
        doctorTimezone: 'Asia/Riyadh',
        targetTimezone: 'Africa/Cairo',
      );

      final available = rawSlots
          .where((s) => s.utcInstant.difference(nowUtc).inMinutes >= 15)
          .toList();

      expect(available, isNotEmpty);
      expect(available.first.label, '07:30 م');
      expect(available.first.utcInstant, DateTime.utc(2026, 11, 25, 17, 30));
    },
  );

  test(
    'Screenshot 5 -> 3 regression: booking 09:00 م Cairo stores 19:00 UTC and formats back as 09:00 م in Cairo',
    () {
      final bookedUtc = DateTime.utc(2026, 11, 25, 19, 0);
      final apt = AppointmentModel(
        id: 'apt-tz-1',
        patientId: 'p1',
        patientName: 'Patient',
        patientPhone: '+201000000000',
        doctorId: 'd1',
        doctorName: 'د. عبد الرحمن محمد',
        specialization: 'الذكورة و العقم و البروستات',
        appointmentDate: DateTime(2026, 11, 25),
        timeSlot: '09:00 م',
        type: AppointmentType.video,
        status: AppointmentStatus.pending,
        fee: 0,
        createdAt: DateTime.utc(2026, 11, 25, 18, 29),
        appointmentTimestamp: bookedUtc,
      );

      expect(apt.fullDateTime.toUtc(), bookedUtc);
      expect(
        apt.localTimeSlot,
        TimeZoneHelper.formatArabicTimeSlot(bookedUtc.toLocal()),
      );
    },
  );

  test(
    'Cross-timezone non-collision: Riyadh 09:00 م (18:00 UTC) only blocks 08:00 م Cairo, leaving 09:00 م Cairo free',
    () {
      final rawSlots = TimeZoneHelper.generateSlotsForDoctorInTargetZone(
        targetDate: DateTime(2026, 11, 25),
        workingHours: const {
          'الأربعاء': ['20:00', '23:00'],
        },
        doctorTimezone: 'Asia/Riyadh',
        targetTimezone: 'Africa/Cairo',
      );

      // Patient in Riyadh booked 21:00 Riyadh = 18:00 UTC (timeSlot stored as '09:00 م')
      final bookedTimestampMs = {
        DateTime.utc(2026, 11, 25, 18, 0).millisecondsSinceEpoch,
      };
      // Legacy string fallback MUST remain empty when appointmentTimestamp is present
      const legacyBookedStrings = <String>{};

      final bookedByLabel = {
        for (final s in rawSlots)
          s.label: bookedTimestampMs.contains(s.utcInstant.millisecondsSinceEpoch) ||
              legacyBookedStrings.contains(s.label.trim()),
      };

      expect(bookedByLabel['08:00 م'], isTrue);
      expect(bookedByLabel['09:00 م'], isFalse);
    },
  );

  test(
    'formatWorkingHoursForViewer converts Riyadh 24h range into localized Cairo 12h Arabic range',
    () {
      final formatted = TimeZoneHelper.formatWorkingHoursForViewer(
        workingHours: const {
          'الخميس': ['01:00', '23:55'],
        },
        doctorTimezone: 'Asia/Riyadh',
        targetTimezone: 'Africa/Cairo',
        referenceDate: DateTime(2026, 11, 26),
      );

      expect(formatted['الخميس'], 'من 12:00 ص إلى 10:55 م');
    },
  );
}
