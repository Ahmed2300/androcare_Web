import 'dart:async';

import 'package:elajtech/features/patient/appointments/presentation/screens/payment_status_screen.dart';
import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/providers/appointments_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'PaymentStatusScreen does not throw Cannot use ref after widget was disposed when popped immediately on free/paid booking',
    (tester) async {
      final paidAppointment = AppointmentModel(
        id: 'apt-free-1',
        patientId: 'patient-1',
        patientName: 'Test Patient',
        patientPhone: '+201000000000',
        doctorId: 'doc-1',
        doctorName: 'عبد الرحمن محمد',
        specialization: 'الذكورة و العقم و البروستات',
        appointmentDate: DateTime(2026, 11, 25),
        timeSlot: '09:00 م',
        type: AppointmentType.video,
        status: AppointmentStatus.pending,
        paymentStatus: 'paid',
        paymentInvoiceId: 'FREE_CONSULTATION',
        fee: 0,
        createdAt: DateTime.utc(2026, 11, 25, 18, 29),
        appointmentTimestamp: DateTime.utc(2026, 11, 25, 19, 0),
      );

      final container = ProviderContainer(
        overrides: [
          patientAppointmentsStreamProvider('patient-1').overrideWith(
            (ref) => Stream.value([paidAppointment]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const PaymentStatusScreen(
                            appointmentId: 'apt-free-1',
                            patientId: 'patient-1',
                            paymentUrl:
                                'https://elajtech-fc804.web.app/payment-success.html',
                            doctorName: 'عبد الرحمن محمد',
                            fee: 0,
                            resultUrl:
                                'https://elajtech-fc804.web.app/payment-success.html',
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Status'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Status'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));

      // Success dialog should appear immediately for paid free consultation
      expect(find.text('عرض مواعيدي'), findsOneWidget);

      // Tap "عرض مواعيدي" to switch tab to 2 and pop PaymentStatusScreen
      await tester.tap(find.text('عرض مواعيدي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(container.read(patientMainTabProvider), 2);
      expect(tester.takeException(), isNull);
    },
  );
}
