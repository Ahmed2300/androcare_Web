import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/appointment_fixtures.dart';

void main() {
  group('AppointmentModel.fromFirestore', () {
    test('throws when document does not exist', () async {
      final firestore = FakeFirebaseFirestore();
      final snapshot = await firestore
          .collection('appointments')
          .doc('missing')
          .get();

      expect(
        () => AppointmentModel.fromFirestore(snapshot),
        throwsA(isA<StateError>()),
      );
    });

    test('parses valid document and uses document id fallback', () async {
      final firestore = FakeFirebaseFirestore();
      final appointment = AppointmentFixtures.createPendingAppointment(
        id: 'from-data-id',
      );
      final data = appointment.toJson()..remove('id');

      await firestore.collection('appointments').doc('doc-id').set(data);
      final snapshot = await firestore
          .collection('appointments')
          .doc('doc-id')
          .get();

      final parsed = AppointmentModel.fromFirestore(snapshot);

      expect(parsed.id, 'doc-id');
      expect(parsed.patientId, appointment.patientId);
      expect(parsed.doctorId, appointment.doctorId);
    });

    test('rethrows malformed documents instead of silently parsing', () async {
      final firestore = FakeFirebaseFirestore();
      final data = AppointmentFixtures.createPendingAppointment().toJson()
        ..['patientId'] = 123;

      await firestore.collection('appointments').doc('bad').set(data);
      final snapshot = await firestore
          .collection('appointments')
          .doc('bad')
          .get();

      expect(
        () => AppointmentModel.fromFirestore(snapshot),
        throwsA(isA<TypeError>()),
      );
    });
  });

  group('AppointmentModel.toJson appointmentDate', () {
    test('يكتب appointmentDate بلا وقت-اليوم مهما كان المصدر (منع تكرار خلل +24h)', () {
      final apt = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime(2026, 9, 30, 21, 49),
      );
      final json = apt.toJson();
      expect(json['appointmentDate'], '2026-09-30T00:00:00.000');
      // جولة كاملة: القراءة تعيد نفس اليوم date-only
      expect(
        AppointmentModel.fromJson(json).appointmentDate,
        DateTime(2026, 9, 30),
      );
    });
  });

  group('AppointmentModel.fullDateTime parsing', () {
    test('correctly parses timeSlot with standard English digits and English period', () {
      final appointment = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime(2026, 6, 28),
      ).copyWith(timeSlot: '08:30 PM');

      expect(appointment.fullDateTime, DateTime(2026, 6, 28, 20, 30));
    });

    test('correctly parses timeSlot with standard English digits and Arabic period', () {
      final appointment = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime(2026, 6, 28),
      ).copyWith(timeSlot: '08:30 م');

      expect(appointment.fullDateTime, DateTime(2026, 6, 28, 20, 30));
    });

    test('correctly parses timeSlot with Arabic-Indic Eastern digits and Arabic period', () {
      final appointment = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime(2026, 6, 28),
      ).copyWith(timeSlot: '٠٨:٠٠ م');

      expect(appointment.fullDateTime, DateTime(2026, 6, 28, 20));
    });

    test('correctly parses timeSlot with Persian/Urdu digits and Arabic period', () {
      final appointment = AppointmentFixtures.createPendingAppointment(
        appointmentDate: DateTime(2026, 6, 28),
      ).copyWith(timeSlot: '۰۸:۳۰ م');

      expect(appointment.fullDateTime, DateTime(2026, 6, 28, 20, 30));
    });
  });
}
