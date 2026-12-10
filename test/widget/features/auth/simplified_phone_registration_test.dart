import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/register/presentation/screens/patient_register_screen.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/user_fixtures.dart';

class _TestAuthNotifier extends StateNotifier<AuthState>
    implements AuthNotifier {
  // StateNotifier constructor parameter is private (_state); forward explicitly.
  // ignore: use_super_parameters
  _TestAuthNotifier(AuthState initialState) : super(initialState);

  String? lastPhoneStarted;
  String? lastSmsCode;
  UserType? lastRequestedType;
  String? lastFullName;

  @override
  void clearPhoneError() {
    state = state.copyWith(clearPhoneError: true);
  }

  @override
  Future<void> startPhoneVerification(String phoneNumber) async {
    lastPhoneStarted = phoneNumber;
    state = state.copyWith(
      isPhoneLoading: false,
      verificationId: 'verif_123',
      clearPhoneError: true,
    );
  }

  @override
  Future<void> verifyOtp(
    String smsCode, [
    UserType? requestedType,
    String? fullName,
  ]) async {
    lastSmsCode = smsCode;
    lastRequestedType = requestedType;
    lastFullName = fullName;
    final user = UserFixtures.createPatient(
      id: 'pat_new',
      fullName: fullName ?? 'مريض جديد',
      email: '',
    );
    state = state.copyWith(
      user: user,
      isAuthenticated: true,
      isPhoneLoading: false,
      clearPhoneError: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  group('Simplified Phone Registration UI', () {
    testWidgets(
      'PatientRegisterScreen shows only Name, Phone, Terms and navigates to OTP',
      (tester) async {
        final notifier = _TestAuthNotifier(AuthState());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => notifier),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: PatientRegisterScreen(returnOnSuccess: true),
              ),
            ),
          ),
        );

        // Only Name & Phone fields exist; Email/Username/Password are removed.
        expect(find.text(AppStrings.fullName), findsOneWidget);
        expect(find.text(AppStrings.phoneNumber), findsOneWidget);
        expect(find.text(AppStrings.email), findsNothing);
        expect(find.text(AppStrings.username), findsNothing);
        expect(find.text(AppStrings.password), findsNothing);
        expect(find.text(AppStrings.confirmPassword), findsNothing);

        // Fill Name and Phone
        final textFields = find.byType(TextFormField);
        expect(textFields, findsNWidgets(2));
        await tester.enterText(textFields.at(0), 'أحمد علي');
        await tester.enterText(textFields.at(1), '+201001234567');

        // Agree to terms via CupertinoSwitch
        await tester.tap(find.byType(CupertinoSwitch));
        await tester.pump();

        // Tap primary OTP submit button
        await tester.tap(find.text('إرسال رمز التحقق (OTP)'));
        await tester.pumpAndSettle();

        expect(notifier.lastPhoneStarted, '+201001234567');
        expect(find.byType(OtpVerificationScreen), findsOneWidget);
      },
    );

    testWidgets(
      'OtpVerificationScreen forwards fullName and pops true when returnOnSuccess is true',
      (tester) async {
        final notifier = _TestAuthNotifier(
          AuthState(verificationId: 'verif_123'),
        );
        bool? poppedResult;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith((ref) => notifier),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      poppedResult = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute<bool>(
                          builder: (_) => const OtpVerificationScreen(
                            phoneNumber: '+201001234567',
                            fullName: 'سارة محمد',
                            requestedUserType: UserType.patient,
                            returnOnSuccess: true,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open OTP'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open OTP'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField), '123456');
        await tester.tap(find.text('تحقق وتسجيل الدخول'));
        await tester.pumpAndSettle();

        expect(notifier.lastSmsCode, '123456');
        expect(notifier.lastFullName, 'سارة محمد');
        expect(notifier.lastRequestedType, UserType.patient);
        expect(poppedResult, isTrue);
      },
    );
  });
}
