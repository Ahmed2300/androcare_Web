import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/auth/presentation/widgets/guest_auth_prompt.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/home/presentation/screens/doctor_details_screen.dart';
import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart';
import 'package:elajtech/shared/providers/registered_doctors_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../fixtures/user_fixtures.dart';

class _GuestTestAuthNotifier extends StateNotifier<AuthState>
    implements AuthNotifier {
  // StateNotifier constructor parameter is private (_state); forward explicitly.
  // ignore: use_super_parameters
  _GuestTestAuthNotifier(AuthState initialState) : super(initialState);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Guest Browsing & Auth Gate', () {
    testWidgets(
      'PatientMainScreen allows guest on Home & Doctors tabs and prompts on Appointments & Medical Records tabs',
      (tester) async {
        final notifier = _GuestTestAuthNotifier(AuthState());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => notifier),
              doctorsListProvider.overrideWithValue(
                AsyncValue.data([UserFixtures.createDoctor(id: 'doc_1')]),
              ),
            ],
            child: const MaterialApp(
              home: PatientMainScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Guest sees welcome greeting and login button on Home tab
        expect(find.text('أهلاً بك في أندروكير 👋'), findsOneWidget);
        expect(find.text('تسجيل الدخول'), findsOneWidget);

        // Switch to Doctors tab (index 1) -> visible for guest
        await tester.tap(find.text(AppStrings.doctors).last);
        await tester.pumpAndSettle();
        expect(find.byType(GuestAuthPrompt), findsNothing);

        // Switch to Appointments tab (index 2) -> shows GuestAuthPrompt
        await tester.tap(find.text(AppStrings.appointments).last);
        await tester.pumpAndSettle();
        expect(
          find.text('سجّل دخولك لعرض وإدارة مواعيدك الطبية'),
          findsOneWidget,
        );

        // Switch to Medical Records tab (index 3) -> shows GuestAuthPrompt
        await tester.tap(find.text(AppStrings.medicalRecords).last);
        await tester.pumpAndSettle();
        expect(
          find.text('سجّل دخولك للاطلاع على سجلك الطبي والوصفات'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'DoctorDetailsScreen opens booking auth gate sheet for guest user',
      (tester) async {
        final notifier = _GuestTestAuthNotifier(AuthState());
        final doctor = UserFixtures.createDoctor(
          id: 'doc_1',
        ).copyWith(consultationTypes: ['video']);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => notifier),
            ],
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: DoctorDetailsScreen(doctor: doctor),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final bookBtn = find.text('حجز موعد');
        await tester.scrollUntilVisible(
          bookBtn,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(bookBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('يرجى تسجيل الدخول أو إنشاء حساب لإتمام حجز الموعد'),
          findsOneWidget,
        );
        expect(
          find.text('إنشاء حساب جديد (الاسم والموبايل)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'ensureAuthenticated returns true immediately when user is active and authenticated',
      (tester) async {
        final patient = UserFixtures.createPatient(id: 'pat_1');
        final notifier = _GuestTestAuthNotifier(
          AuthState(isAuthenticated: true, user: patient),
        );
        bool? guardResult;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => notifier),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => ElevatedButton(
                    onPressed: () async {
                      guardResult = await ensureAuthenticated(context, ref);
                    },
                    child: const Text('Check Auth'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Check Auth'));
        await tester.pumpAndSettle();

        expect(guardResult, isTrue);
        expect(
          find.text('إنشاء حساب جديد (الاسم والموبايل)'),
          findsNothing,
        );
      },
    );
  });
}
