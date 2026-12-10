import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppointmentModel.isExpiredAt - Grace Period & Consultation Window Tests', () {
    final scheduledDate = DateTime(2026, 11, 10);
    // Scheduled for 10:00 AM
    final fullDateTime = DateTime(2026, 11, 10, 10);

    AppointmentModel buildVideoAppointment({
      AppointmentStatus status = AppointmentStatus.confirmed,
      bool callSessionActive = false,
      DateTime? callStartedAt,
    }) {
      return AppointmentModel(
        id: 'apt_test_001',
        patientId: 'patient_001',
        patientName: 'Test Patient',
        patientPhone: '+966500000001',
        doctorId: 'doctor_001',
        doctorName: 'Dr. Test Doctor',
        specialization: 'Nutrition',
        appointmentDate: scheduledDate,
        timeSlot: '10:00 AM',
        type: AppointmentType.video,
        status: status,
        callSessionActive: callSessionActive,
        callStartedAt: callStartedAt,
        fee: 150,
        createdAt: DateTime(2026, 11),
      );
    }

    test('Video appointment at 10:00 AM does NOT expire at 10:00:01 AM (Fix for premature expiration)', () {
      final apt = buildVideoAppointment();

      // Exactly 1 second after appointment start
      final atStartPlus1Sec = fullDateTime.add(const Duration(seconds: 1));
      expect(
        apt.isExpiredAt(atStartPlus1Sec),
        isFalse,
        reason: 'Appointment at 10:00 AM must NOT expire at 10:00:01 AM while consultation window is active',
      );
    });

    test('Video appointment remains active throughout the 30-min slot and 15-min grace period (45 mins total)', () {
      final apt = buildVideoAppointment();

      // At 10:00:00 AM
      expect(apt.isExpiredAt(fullDateTime), isFalse);

      // At 10:15:00 AM (mid-consultation)
      expect(apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 15))), isFalse);

      // At 10:30:00 AM (end of scheduled slot)
      expect(apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 30))), isFalse);

      // At 10:44:59 AM (inside 15-minute grace period)
      expect(apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 44, seconds: 59))), isFalse);

      // At 10:45:01 AM (after 45 minutes total) -> Expired!
      expect(
        apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 45, seconds: 1))),
        isTrue,
        reason: 'Appointment must expire once the 45-minute window has passed without consultation',
      );
    });

    test('Works consistently across scheduled, confirmed, pending, and missed statuses within 45 mins', () {
      for (final status in [
        AppointmentStatus.scheduled,
        AppointmentStatus.confirmed,
        AppointmentStatus.pending,
        AppointmentStatus.missed,
      ]) {
        final apt = buildVideoAppointment(status: status);

        // At 10:10 AM: not expired
        expect(
          apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 10))),
          isFalse,
          reason: 'Status $status should be active within consultation window',
        );

        // At 10:50 AM: expired
        expect(
          apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 50))),
          isTrue,
          reason: 'Status $status should be expired after 45 minutes',
        );
      }
    });

    test('Active or reconnecting video call uses callStartedAt window', () {
      // Call started at 10:20 AM
      final startedAt = fullDateTime.add(const Duration(minutes: 20));
      final apt = buildVideoAppointment(
        status: AppointmentStatus.inProgress,
        callStartedAt: startedAt,
        callSessionActive: true,
      );

      // At 10:45 AM (past fullDateTime + 45m, but only 25 mins into call): NOT expired
      expect(apt.isExpiredAt(fullDateTime.add(const Duration(minutes: 45))), isFalse);

      // At 11:04 AM (44 mins after startedAt): NOT expired
      expect(apt.isExpiredAt(startedAt.add(const Duration(minutes: 44))), isFalse);

      // At 11:06 AM (> 45 mins after startedAt): Expired
      expect(apt.isExpiredAt(startedAt.add(const Duration(minutes: 46))), isTrue);
    });

    test('Clinic appointments always retain 2-hour window', () {
      final clinicApt = AppointmentModel(
        id: 'apt_clinic_001',
        patientId: 'patient_001',
        patientName: 'Test Patient',
        patientPhone: '+966500000001',
        doctorId: 'doctor_001',
        doctorName: 'Dr. Test Doctor',
        specialization: 'Nutrition',
        appointmentDate: scheduledDate,
        timeSlot: '10:00 AM',
        type: AppointmentType.clinic,
        status: AppointmentStatus.confirmed,
        fee: 150,
        createdAt: DateTime(2026, 11),
      );

      // At 11:30 AM (1.5 hours in): NOT expired
      expect(clinicApt.isExpiredAt(fullDateTime.add(const Duration(hours: 1, minutes: 30))), isFalse);

      // At 12:01 PM (> 2 hours in): Expired
      expect(clinicApt.isExpiredAt(fullDateTime.add(const Duration(hours: 2, minutes: 1))), isTrue);
    });

    test('Completed and Cancelled appointments are always expired immediately', () {
      for (final status in [AppointmentStatus.completed, AppointmentStatus.cancelled]) {
        final apt = buildVideoAppointment(status: status);

        // Even 10 minutes before start time
        expect(apt.isExpiredAt(fullDateTime.subtract(const Duration(minutes: 10))), isTrue);
        // At start time
        expect(apt.isExpiredAt(fullDateTime), isTrue);
      }
    });
  });
}
