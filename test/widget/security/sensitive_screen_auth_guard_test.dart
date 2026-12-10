import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart';
import 'package:elajtech/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart';
import 'package:elajtech/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthNotifier extends StateNotifier<AuthState>
    implements AuthNotifier {
  // Keep the public test-double parameter readable instead of mirroring
  // StateNotifier's private constructor parameter name.
  // ignore: use_super_parameters
  _FakeAuthNotifier(AuthState initialState) : super(initialState);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

UserModel _user({
  required UserType userType,
  bool isActive = true,
}) =>
    UserModel(
      id: '${userType.name}-${isActive ? 'active' : 'inactive'}',
      email: '${userType.name}@example.test',
      fullName: 'Test User',
      userType: userType,
      isActive: isActive,
      isApproved: true,
      createdAt: DateTime(2026),
    );

Future<void> _pumpGuardedScreen(
  WidgetTester tester,
  Widget child,
  AuthState authState,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _FakeAuthNotifier(authState)),
      ],
      child: MaterialApp(home: child),
    ),
  );
  await tester.pump();
}

void main() {
  final screenFactories = <String, Widget Function()>{
    'EMR': () => const AddEMRScreen(
      patientId: 'patient-1',
      patientName: 'Patient One',
      appointmentId: 'appointment-1',
    ),
    'Internal Medicine EMR': () => const AddInternalMedicineEMRScreen(
      patientId: 'patient-1',
      patientName: 'Patient One',
      appointmentId: 'appointment-1',
    ),
    'Medical Request': () => const AddMedicalRequestScreen(
      requestType: MedicalRequestType.lab,
      patientId: 'patient-1',
      patientName: 'Patient One',
      appointmentId: 'appointment-1',
    ),
    'Prescription': () => const AddPrescriptionScreen(
      patientId: 'patient-1',
      patientName: 'Patient One',
      appointmentId: 'appointment-1',
    ),
  };

  group('sensitive medical screen auth guards', () {
    for (final entry in screenFactories.entries) {
      testWidgets('${entry.key} denies unauthenticated access', (tester) async {
        await _pumpGuardedScreen(tester, entry.value(), AuthState());

        expect(find.text('غير مصرح لك بالوصول إلى هذه الصفحة.'), findsOneWidget);
      });

      testWidgets('${entry.key} denies inactive doctors', (tester) async {
        await _pumpGuardedScreen(
          tester,
          entry.value(),
          AuthState(
            isAuthenticated: true,
            user: _user(userType: UserType.doctor, isActive: false),
          ),
        );

        if (entry.key == 'Prescription') {
          expect(find.text('$kAccountDisabledAr\n$kAccountDisabledEn'), findsOneWidget);
        } else {
          expect(find.text('غير مصرح لك بالوصول إلى هذه الصفحة.'), findsOneWidget);
        }
      });

      testWidgets('${entry.key} denies wrong-role users', (tester) async {
        await _pumpGuardedScreen(
          tester,
          entry.value(),
          AuthState(
            isAuthenticated: true,
            user: _user(userType: UserType.patient),
          ),
        );

        expect(find.text('غير مصرح لك بالوصول إلى هذه الصفحة.'), findsOneWidget);
      });

      testWidgets('${entry.key} allows active doctors', (tester) async {
        await _pumpGuardedScreen(
          tester,
          entry.value(),
          AuthState(
            isAuthenticated: true,
            user: _user(userType: UserType.doctor),
          ),
        );

        expect(find.text('غير مصرح لك بالوصول إلى هذه الصفحة.'), findsNothing);
      });
    }
  });
}
