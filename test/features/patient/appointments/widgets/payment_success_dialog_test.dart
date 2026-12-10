import 'package:elajtech/features/patient/appointments/presentation/widgets/payment_success_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaymentSuccessDialog Tests', () {
    testWidgets('renders all details and buttons without overflow on standard size', (
      tester,
    ) async {
      var goToAppointmentsCalled = false;
      var goToHomeCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaymentSuccessDialog(
              doctorName: 'عصام محمد',
              fee: 100,
              invoiceId: '1108396',
              currency: 'SAR',
              onGoToAppointments: () => goToAppointmentsCalled = true,
              onGoToHome: () => goToHomeCalled = true,
            ),
          ),
        ),
      );

      expect(find.text('تم تأكيد الحجز بنجاح!'), findsOneWidget);
      expect(find.text('د. عصام محمد'), findsOneWidget);
      expect(find.text('1108396'), findsOneWidget);
      expect(find.text('عرض مواعيدي'), findsOneWidget);
      expect(find.text('العودة للرئيسية'), findsOneWidget);

      await tester.tap(find.text('عرض مواعيدي'));
      expect(goToAppointmentsCalled, isTrue);

      await tester.tap(find.text('العودة للرئيسية'));
      expect(goToHomeCalled, isTrue);
    });

    testWidgets('does not overflow on constrained height viewport (e.g. 480px height)', (
      tester,
    ) async {
      // Set constrained viewport size that caused the original 52px overflow
      tester.view.physicalSize = const Size(400, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaymentSuccessDialog(
              doctorName: 'عصام محمد',
              fee: 100,
              invoiceId: '1108396',
              currency: 'SAR',
              onGoToAppointments: () {},
              onGoToHome: () {},
            ),
          ),
        ),
      );

      // Verify no FlutterError was dispatched and content is scrollable
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });
  });
}
