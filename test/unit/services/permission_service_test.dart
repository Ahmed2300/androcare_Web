import 'package:flutter_test/flutter_test.dart';
import 'package:elajtech/core/services/permission_service.dart';
import 'package:elajtech/shared/models/appointment_model.dart';

void main() {
  group('PermissionsService.canEditRecord', () {
    const doctorId = 'doc_123';
    const patientId = 'pat_456';
    final now = DateTime.now();

    AppointmentModel createTestAppointment({
      required String doctorId,
      required AppointmentStatus status,
      DateTime? completedAt,
      DateTime? appointmentDate,
    }) {
      return AppointmentModel(
        id: 'apt_test_001',
        patientId: patientId,
        patientName: 'Test Patient',
        patientPhone: '+1234567890',
        doctorId: doctorId,
        doctorName: 'Test Doctor',
        specialization: 'General',
        appointmentDate: appointmentDate ?? now,
        timeSlot: '10:00 AM',
        type: AppointmentType.video,
        status: status,
        fee: 100,
        createdAt: now.subtract(const Duration(days: 1)),
        completedAt: completedAt,
      );
    }

    test('should allow editing when doctor matches, status is completed, and completedAt is today', () {
      final appointment = createTestAppointment(
        doctorId: doctorId,
        status: AppointmentStatus.completed,
        completedAt: now,
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isTrue);
    });

    test('should deny editing when doctor does not match', () {
      final appointment = createTestAppointment(
        doctorId: 'other_doc',
        status: AppointmentStatus.completed,
        completedAt: now,
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isFalse);
    });

    test('should deny editing when status is not completed', () {
      final appointment = createTestAppointment(
        doctorId: doctorId,
        status: AppointmentStatus.confirmed,
        completedAt: null,
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isFalse);
    });

    test('should deny editing when completedAt is yesterday', () {
      final appointment = createTestAppointment(
        doctorId: doctorId,
        status: AppointmentStatus.completed,
        completedAt: now.subtract(const Duration(days: 1)),
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isFalse);
    });

    test('should allow editing when completedAt is null but appointmentDate is today', () {
      final appointment = createTestAppointment(
        doctorId: doctorId,
        status: AppointmentStatus.completed,
        completedAt: null,
        appointmentDate: now,
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isTrue);
    });

    test('should deny editing when completedAt is null and appointmentDate is yesterday', () {
      final appointment = createTestAppointment(
        doctorId: doctorId,
        status: AppointmentStatus.completed,
        completedAt: null,
        appointmentDate: now.subtract(const Duration(days: 1)),
      );

      final result = PermissionsService.canEditRecord(appointment, doctorId);

      expect(result, isFalse);
    });
  });
}
