/// Unit tests for [AdminNotifier]
///
/// Rule #1 (Auth Safety), Rule #6 (CF Identity), Rule #15 (Route Guard)
///
/// Covers:
/// - TC-N-01: createDoctor → succeeds with valid admin session
/// - TC-N-02: createDoctor → aborts when user is null (session expired)
/// - TC-N-03: createDoctor → aborts when user is not admin
/// - TC-N-03b: createDoctor → propagates repo Failure to state.error
/// - TC-N-04: updateDoctorProfile → succeeds with valid admin session
/// - TC-N-05: updateDoctorProfile → aborts when user is null
/// - TC-N-06: setAccountStatus (activate) → succeeds
/// - TC-N-07: setAccountStatus (deactivate) → succeeds
/// - TC-N-08: setAccountStatus → aborts when user is not admin
/// - TC-N-09: loadDoctors → propagates ServerFailure to state.error
/// - TC-N-10: loadPatients → propagates ServerFailure to state.error
///
/// Place at:
///   test/unit/features/admin/providers/admin_notifier_test.dart
///
/// Then run:
///   flutter test test/unit/features/admin/providers/admin_notifier_test.dart
///
library;

import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/features/admin/domain/usecases/toggle_patient_active_status_usecase.dart';
import 'package:elajtech/features/admin/presentation/providers/admin_provider.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../../../fixtures/user_fixtures.dart';
import '../../../../mocks/mock_auth_repository.dart';

import 'admin_notifier_test.mocks.dart';

@GenerateMocks([AdminRepository, TogglePatientActiveStatusUseCase])
void main() {
  late MockAdminRepository mockRepo;
  late MockTogglePatientActiveStatusUseCase mockToggleUseCase;

  // ─────────────── helpers ───────────────────────────────────────────────────

  ProviderContainer makeContainer({UserModel? currentUser}) {
    final mockAuthRepo = MockAuthRepository(currentUser: currentUser);
    return ProviderContainer(
      overrides: [
        adminRepositoryProvider.overrideWithValue(mockRepo),
        togglePatientActiveStatusUseCaseProvider
            .overrideWithValue(mockToggleUseCase),
        authProvider.overrideWith(
          (ref) => AuthNotifier(mockAuthRepo)
            ..state = AuthState(
              user: currentUser,
              isAuthenticated: currentUser != null,
            ),
        ),
      ],
    );
  }

  final adminUser = UserFixtures.createAdmin();
  final sampleDoctor = UserFixtures.createDoctor();

  // ─────────────── setUp ────────────────────────────────────────────────────

  setUp(() {
    mockRepo = MockAdminRepository();
    mockToggleUseCase = MockTogglePatientActiveStatusUseCase();

    // Default stubs
    when(
      mockRepo.getAllDoctors(
        lastDoc: anyNamed('lastDoc'),
        pageSize: anyNamed('pageSize'),
      ),
    ).thenAnswer(
      (_) async => const Right(PaginatedUsersResult(users: [], hasMore: false)),
    );
    when(
      mockRepo.getAllPatients(
        lastDoc: anyNamed('lastDoc'),
        pageSize: anyNamed('pageSize'),
      ),
    ).thenAnswer(
      (_) async => const Right(PaginatedUsersResult(users: [], hasMore: false)),
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  // createDoctor
  // ─────────────────────────────────────────────────────────────────────────

  group('createDoctor', () {
    test('TC-N-01: succeeds and returns UID for authenticated admin', () async {
      const newUid = 'new_doctor_uid_123';

      when(
        mockRepo.createDoctor(
          doctor: anyNamed('doctor'),
          password: anyNamed('password'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      ).thenAnswer((_) async => const Right(newUid));

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      final uid = await container.read(adminProvider.notifier).createDoctor(
        doctor: sampleDoctor,
        password: 'SecurePass1',
      );

      expect(uid, equals(newUid));
      expect(container.read(adminProvider).error, isNull);
      expect(container.read(adminProvider).successMessage, isNotNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
    });

    test('TC-N-02: aborts with error when user session is null', () async {
      final container = makeContainer();
      addTearDown(container.dispose);

      final uid = await container.read(adminProvider.notifier).createDoctor(
        doctor: sampleDoctor,
        password: 'SecurePass1',
      );

      expect(uid, isNull);
      expect(container.read(adminProvider).error, isNotNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
      verifyNever(
        mockRepo.createDoctor(
          doctor: anyNamed('doctor'),
          password: anyNamed('password'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      );
    });

    test('TC-N-03: aborts with error when user is a doctor (not admin)',
        () async {
      final container = makeContainer(
        currentUser: UserFixtures.createDoctor(),
      );
      addTearDown(container.dispose);

      final uid = await container.read(adminProvider.notifier).createDoctor(
        doctor: sampleDoctor,
        password: 'SecurePass1',
      );

      expect(uid, isNull);
      expect(container.read(adminProvider).error, isNotNull);
      verifyNever(
        mockRepo.createDoctor(
          doctor: anyNamed('doctor'),
          password: anyNamed('password'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      );
    });

    test('TC-N-03b: aborts with error when user is a patient (not admin)',
        () async {
      final container = makeContainer(
        currentUser: UserFixtures.createPatient(),
      );
      addTearDown(container.dispose);

      final uid = await container.read(adminProvider.notifier).createDoctor(
        doctor: sampleDoctor,
        password: 'SecurePass1',
      );

      expect(uid, isNull);
      expect(container.read(adminProvider).error, isNotNull);
    });

    test('TC-N-03c: propagates repository Failure to state.error', () async {
      when(
        mockRepo.createDoctor(
          doctor: anyNamed('doctor'),
          password: anyNamed('password'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      ).thenAnswer(
        (_) async => const Left(ServerFailure('فشل إنشاء حساب الطبيب')),
      );

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      final uid = await container.read(adminProvider.notifier).createDoctor(
        doctor: sampleDoctor,
        password: 'SecurePass1',
      );

      expect(uid, isNull);
      expect(container.read(adminProvider).error, contains('فشل'));
      expect(container.read(adminProvider).isActionLoading, isFalse);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // updateDoctorProfile
  // ─────────────────────────────────────────────────────────────────────────

  group('updateDoctorProfile', () {
    test('TC-N-04: succeeds and sets successMessage for authenticated admin',
        () async {
      when(
        mockRepo.updateDoctorProfile(
          updatedDoctor: anyNamed('updatedDoctor'),
          previousDoctor: anyNamed('previousDoctor'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      ).thenAnswer((_) async => const Right(unit));

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).updateDoctorProfile(
        updatedDoctor: sampleDoctor.copyWith(fullName: 'Updated Name'),
        previousDoctor: sampleDoctor,
      );

      expect(container.read(adminProvider).error, isNull);
      expect(container.read(adminProvider).successMessage, isNotNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
    });

    test('TC-N-05: aborts with error when user session is null', () async {
      final container = makeContainer();
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).updateDoctorProfile(
        updatedDoctor: sampleDoctor,
        previousDoctor: sampleDoctor,
      );

      expect(container.read(adminProvider).error, isNotNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
      verifyNever(
        mockRepo.updateDoctorProfile(
          updatedDoctor: anyNamed('updatedDoctor'),
          previousDoctor: anyNamed('previousDoctor'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setAccountStatus
  // ─────────────────────────────────────────────────────────────────────────

  group('setAccountStatus', () {
    test('TC-N-06: activates account and sets success for authenticated admin',
        () async {
      when(
        mockToggleUseCase(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      ).thenAnswer((_) async => const Right(unit));

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).setAccountStatus(
        targetUserId: 'patient_abc',
        isActive: true,
      );

      expect(container.read(adminProvider).error, isNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
      expect(
        container.read(adminProvider).successMessage,
        contains('تفعيل'),
      );
    });

    test('TC-N-07: deactivates account and sets success for authenticated admin',
        () async {
      when(
        mockToggleUseCase(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      ).thenAnswer((_) async => const Right(unit));

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).setAccountStatus(
        targetUserId: 'patient_abc',
        isActive: false,
      );

      expect(container.read(adminProvider).error, isNull);
      expect(
        container.read(adminProvider).successMessage,
        contains('تعطيل'),
      );
    });

    test('TC-N-08: aborts with error when user is not admin', () async {
      final container = makeContainer(
        currentUser: UserFixtures.createPatient(),
      );
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).setAccountStatus(
        targetUserId: 'some_user',
        isActive: true,
      );

      expect(container.read(adminProvider).error, isNotNull);
      expect(container.read(adminProvider).isActionLoading, isFalse);
      verifyNever(
        mockToggleUseCase(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      );
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // loadDoctors / loadPatients
  // ─────────────────────────────────────────────────────────────────────────

  group('loadDoctors / loadPatients — Failure propagation', () {
    test('TC-N-09: loadDoctors propagates ServerFailure to state.error',
        () async {
      when(
        mockRepo.getAllDoctors(
          lastDoc: anyNamed('lastDoc'),
          pageSize: anyNamed('pageSize'),
        ),
      ).thenAnswer(
        (_) async => const Left(ServerFailure('خطأ في الخادم')),
      );

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).loadDoctors();

      expect(container.read(adminProvider).error, contains('خطأ'));
      expect(container.read(adminProvider).isLoading, isFalse);
      expect(container.read(adminProvider).doctors, isEmpty);
    });

    test('TC-N-10: loadPatients propagates ServerFailure to state.error',
        () async {
      when(
        mockRepo.getAllPatients(
          lastDoc: anyNamed('lastDoc'),
          pageSize: anyNamed('pageSize'),
        ),
      ).thenAnswer(
        (_) async => const Left(ServerFailure('خطأ في قاعدة البيانات')),
      );

      final container = makeContainer(currentUser: adminUser);
      addTearDown(container.dispose);

      await container.read(adminProvider.notifier).loadPatients();

      expect(container.read(adminProvider).error, isNotNull);
      expect(container.read(adminProvider).isLoading, isFalse);
      expect(container.read(adminProvider).patients, isEmpty);
    });
  });
}
