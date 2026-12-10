import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppointmentModel dynamic timezone getters', () {
    test(
      'uses appointmentTimestamp.toLocal() for fullDateTime, localDate, and localTimeSlot when present',
      () {
        final utcInstant = DateTime.utc(2026, 11, 14, 13, 30);
        final expectedLocal = utcInstant.toLocal();

        final model = AppointmentModel(
          id: 'apt_1',
          patientId: 'p1',
          patientName: 'Patient',
          patientPhone: '+201000000000',
          doctorId: 'd1',
          doctorName: 'Doctor',
          specialization: 'General',
          appointmentDate: DateTime(2026, 11, 14),
          timeSlot: '04:30 م',
          appointmentTimestamp: utcInstant,
          type: AppointmentType.video,
          status: AppointmentStatus.confirmed,
          fee: 100,
          createdAt: DateTime.utc(2026, 11, 14, 10, 0),
        );

        expect(model.fullDateTime, expectedLocal);
        expect(
          model.localDate,
          DateTime(expectedLocal.year, expectedLocal.month, expectedLocal.day),
        );
        final expectedHour12 = expectedLocal.hour > 12
            ? expectedLocal.hour - 12
            : (expectedLocal.hour == 0 ? 12 : expectedLocal.hour);
        final expectedPeriod = expectedLocal.hour >= 12 ? 'م' : 'ص';
        expect(
          model.localTimeSlot,
          '${expectedHour12.toString().padLeft(2, '0')}:30 $expectedPeriod',
        );
      },
    );

    test(
      'falls back to appointmentDate + timeSlot when appointmentTimestamp is null',
      () {
        final model = AppointmentModel(
          id: 'apt_legacy',
          patientId: 'p1',
          patientName: 'Patient',
          patientPhone: '+966500000000',
          doctorId: 'd1',
          doctorName: 'Doctor',
          specialization: 'General',
          appointmentDate: DateTime(2026, 11, 14),
          timeSlot: '04:30 م',
          type: AppointmentType.video,
          status: AppointmentStatus.confirmed,
          fee: 100,
          createdAt: DateTime(2026, 11, 14, 10, 0),
        );

        expect(model.fullDateTime, DateTime(2026, 11, 14, 16, 30));
        expect(model.localTimeSlot, '04:30 م');
      },
    );
  });
}
