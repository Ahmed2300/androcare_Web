import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Back on Appointments tab returns to Home first, then second Back shows exit confirmation dialog',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          patientMainTabProvider.overrideWith((ref) => 2), // Start on المواعيد
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: PatientMainScreen(
              screensOverride: [
                Center(child: Text('TAB_HOME')),
                Center(child: Text('TAB_DOCTORS')),
                Center(child: Text('TAB_APPOINTMENTS')),
                Center(child: Text('TAB_RECORDS')),
              ],
            ),
          ),
        ),
      );

      expect(container.read(patientMainTabProvider), 2);

      // 1st Back press: should switch from المواعيد (2) -> الرئيسية (0)
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(container.read(patientMainTabProvider), 0);
      expect(find.text('هل تريد الخروج من البرنامج؟'), findsNothing);

      // 2nd Back press (now on الرئيسية): should show exit confirmation dialog
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('هل تريد الخروج من البرنامج؟'), findsOneWidget);

      // Tapping إلغاء dismisses dialog and stays on Home
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      expect(find.text('هل تريد الخروج من البرنامج؟'), findsNothing);
      expect(container.read(patientMainTabProvider), 0);
    },
  );
}
