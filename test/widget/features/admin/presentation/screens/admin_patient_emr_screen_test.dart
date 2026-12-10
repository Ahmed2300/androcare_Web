import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/features/admin/presentation/providers/admin_provider.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_patient_emr_screen.dart';
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdminRepository implements AdminRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.user);

  final UserModel? user;

  @override
  Future<Either<Failure, UserModel>> getCurrentUser() async {
    final currentUser = user;
    if (currentUser == null) {
      return const Left(AuthFailure('No user logged in'));
    }
    return Right(currentUser);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  UserModel createAdminUser({bool isActive = true}) => UserModel(
    id: 'admin_1',
    fullName: 'Admin User',
    email: 'admin@test.com',
    userType: UserType.admin,
    isActive: isActive,
    createdAt: DateTime(2025),
  );

  Widget createSubject({
    required String patientId,
    UserModel? adminUser,
  }) {
    final effectiveAdmin = adminUser ?? createAdminUser();

    return ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(_FakeAdminRepository()),
        authProvider.overrideWith(
          (ref) => AuthNotifier(_FakeAuthRepository(effectiveAdmin)),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: false),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar')],
        locale: const Locale('ar'),
        home: AdminPatientEmrScreen(patientId: patientId),
      ),
    );
  }

  Widget createUnauthenticatedSubject({required String patientId}) {
    return ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(_FakeAdminRepository()),
        authProvider.overrideWith(
          (ref) => AuthNotifier(_FakeAuthRepository(null)),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: false),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar')],
        locale: const Locale('ar'),
        home: AdminPatientEmrScreen(patientId: patientId),
      ),
    );
  }

  group('AdminPatientEmrScreen Widget Tests', () {
    testWidgets('denies access when no admin user is authenticated', (
      tester,
    ) async {
      await tester.pumpWidget(
        createUnauthenticatedSubject(patientId: 'patient-001'),
      );
      await tester.pumpAndSettle();

      expect(find.text('غير مصرح بالوصول'), findsOneWidget);
      expect(find.text('السجل الطبي'), findsNothing);
    });

    testWidgets('denies access when admin account is inactive', (
      tester,
    ) async {
      await tester.pumpWidget(
        createSubject(
          patientId: 'patient-001',
          adminUser: createAdminUser(isActive: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('غير مصرح بالوصول'), findsOneWidget);
      expect(find.text('السجل الطبي'), findsNothing);
    });

    testWidgets('renders empty state when no EMR records exist', (
      tester,
    ) async {
      await tester.pumpWidget(
        createSubject(patientId: 'patient-001'),
      );
      await tester.pumpAndSettle();

      expect(find.text('السجل الطبي'), findsOneWidget);
      expect(find.text('لا توجد بيانات'), findsWidgets);
    });
  });
}
