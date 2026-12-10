/// Unit tests for AdminNotifier
///
/// Tests the provider-level logic for admin panel operations:
/// - createDoctor: success → state transitions → loadDoctors called
/// - updateDoctorProfile: success / failure state transitions
/// - setAccountStatus: success → both lists refreshed
/// - StateError guard: expired session shows Arabic error instead of crashing
///
/// Run with:
/// ```bash
/// flutter test test/unit/providers/admin_notifier_test.dart --reporter expanded
/// ```
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/features/admin/domain/entities/audit_log.dart';
import 'package:elajtech/features/admin/presentation/providers/admin_provider.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../mocks/mock_auth_repository.dart';
import 'admin_notifier_test.mocks.dart';

// Faking DocumentSnapshot is required to verify cursor-based pagination logic.
// ignore: subtype_of_sealed_class
class FakeDocumentSnapshot extends Fake implements DocumentSnapshot<Object?> {}

@GenerateMocks([AdminRepository])
void main() {
  // ── Fixtures ──────────────────────────────────────────────────────────────

  final adminUser = UserModel(
    id: 'admin-001',
    fullName: 'Admin User',
    email: 'admin@clinic.com',
    userType: UserType.admin,
    createdAt: DateTime(2024),
  );

  final newDoctor = UserModel(
    id: '',
    fullName: 'Dr. Sara Ali',
    email: 'sara.ali@test.com',
    userType: UserType.doctor,
    specializations: ['نساء وتوليد'],
    clinicName: 'عيادة نور',
    createdAt: DateTime(2024),
  );

  final existingDoctor = newDoctor.copyWith(id: 'doc-001');

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Builds a [ProviderContainer] with the given logged-in user (or null for
  /// no session) and a mock [AdminRepository].
  ///
  /// Uses [MockAuthRepository] (hand-written mock that returns the given user)
  /// so that [AuthNotifier] initialises correctly without GetIt / Firebase.
  ProviderContainer makeContainer({
    required MockAdminRepository mockRepo,
    UserModel? loggedInUser,
  }) {
    final container = ProviderContainer(
      overrides: [
        adminRepositoryProvider.overrideWithValue(mockRepo),
        // Override authProvider with an AuthNotifier backed by a fake repo
        // that immediately resolves to `loggedInUser` (or no-user if null).
        authProvider.overrideWith(
          (ref) => AuthNotifier(MockAuthRepository(currentUser: loggedInUser))
            ..state = AuthState(
              user: loggedInUser,
              isAuthenticated: loggedInUser != null,
            ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // StateError guard — expired / null admin session
  // ══════════════════════════════════════════════════════════════════════════

  group('AdminNotifier - StateError guard (expired session)', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test(
      'createDoctor shows Arabic error when no admin user in session',
      () async {
        final container = makeContainer(
          mockRepo: mockRepo,
        );

        await container.read(adminProvider.notifier).createDoctor(
              doctor: newDoctor,
              password: 'Test@1234',
            );

        final state = container.read(adminProvider);
        expect(state.isActionLoading, isFalse);
        expect(state.error, isNotNull);
        expect(
          state.error,
          contains('انتهت الجلسة'),
          reason: 'Should show Arabic session error, not crash',
        );
        // Repository must NOT be called
        verifyNever(
          mockRepo.createDoctor(
            doctor: anyNamed('doctor'),
            password: anyNamed('password'),
            adminId: anyNamed('adminId'),
            adminName: anyNamed('adminName'),
          ),
        );
      },
    );

    test('updateDoctorProfile shows Arabic error when no admin user', () async {
      final container = makeContainer(
        mockRepo: mockRepo,
      );

      await container.read(adminProvider.notifier).updateDoctorProfile(
            updatedDoctor: existingDoctor,
            previousDoctor: existingDoctor,
          );

      final state = container.read(adminProvider);
      expect(state.error, contains('انتهت الجلسة'));
      verifyNever(
        mockRepo.updateDoctorProfile(
          updatedDoctor: anyNamed('updatedDoctor'),
          previousDoctor: anyNamed('previousDoctor'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      );
    });

    test('setAccountStatus shows Arabic error when no admin user', () async {
      final container = makeContainer(
        mockRepo: mockRepo,
      );

      await container.read(adminProvider.notifier).setAccountStatus(
            targetUserId: 'doc-001',
            isActive: false,
          );

      final state = container.read(adminProvider);
      expect(state.error, contains('انتهت الجلسة'));
      verifyNever(
        mockRepo.setAccountStatus(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      );
    });

    test('shows session error when user is a non-admin type', () async {
      final patientUser = adminUser.copyWith(
        id: 'patient-001',
        userType: UserType.patient,
      );
      final container = makeContainer(
        mockRepo: mockRepo,
        loggedInUser: patientUser,
      );

      await container.read(adminProvider.notifier).createDoctor(
            doctor: newDoctor,
            password: 'Test@1234',
          );

      // Should show session error, not crash
      final state = container.read(adminProvider);
      expect(state.error, contains('انتهت الجلسة'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // createDoctor — with valid admin session
  // ══════════════════════════════════════════════════════════════════════════

  group('AdminNotifier - createDoctor (valid session)', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
      // Default stubs for list refresh calls
      when(mockRepo.getAllDoctors()).thenAnswer((_) async =>
          const Right(PaginatedUsersResult(users: [], hasMore: false)),);
      when(mockRepo.getAllPatients()).thenAnswer((_) async =>
          const Right(PaginatedUsersResult(users: [], hasMore: false)),);
    });

    test(
      'success: isActionLoading=false, no error, loadDoctors called',
      () async {
        when(
          mockRepo.createDoctor(
            doctor: anyNamed('doctor'),
            password: anyNamed('password'),
            adminId: anyNamed('adminId'),
            adminName: anyNamed('adminName'),
          ),
        ).thenAnswer((_) async => const Right('doc-001'));

        final container = makeContainer(
          mockRepo: mockRepo,
          loggedInUser: adminUser,
        );

        await container.read(adminProvider.notifier).createDoctor(
              doctor: newDoctor,
              password: 'Test@1234',
            );

        final state = container.read(adminProvider);
        expect(state.isActionLoading, isFalse);
        expect(state.error, isNull);

        // Verify repo was called with admin's credentials
        verify(
          mockRepo.createDoctor(
            doctor: anyNamed('doctor'),
            password: anyNamed('password'),
            adminId: adminUser.id,
            adminName: adminUser.fullName,
          ),
        ).called(1);

        // Doctor list must refresh after success
        verify(mockRepo.getAllDoctors()).called(greaterThanOrEqualTo(1));
      },
    );

    test(
      'failure: state.error contains Arabic message, isActionLoading=false',
      () async {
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

        final container = makeContainer(
          mockRepo: mockRepo,
          loggedInUser: adminUser,
        );

        await container.read(adminProvider.notifier).createDoctor(
              doctor: newDoctor,
              password: 'Test@1234',
            );

        final state = container.read(adminProvider);
        expect(state.isActionLoading, isFalse);
        expect(state.error, isNotNull);
        expect(state.error, contains('فشل'));
      },
    );
  });

  // ══════════════════════════════════════════════════════════════════════════
  // setAccountStatus — refreshes both lists
  // ══════════════════════════════════════════════════════════════════════════

  group('AdminNotifier - setAccountStatus (valid session)', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
      when(mockRepo.getAllDoctors()).thenAnswer((_) async =>
          const Right(PaginatedUsersResult(users: [], hasMore: false)),);
      when(mockRepo.getAllPatients()).thenAnswer((_) async =>
          const Right(PaginatedUsersResult(users: [], hasMore: false)),);
    });

    test('success: refreshes both doctors and patients lists', () async {
      when(
        mockRepo.setAccountStatus(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      ).thenAnswer((_) async => const Right(unit));

      final container = makeContainer(
        mockRepo: mockRepo,
        loggedInUser: adminUser,
      );

      await container.read(adminProvider.notifier).setAccountStatus(
            targetUserId: 'doc-001',
            isActive: false,
          );

      // Both lists must be refreshed so UI badge updates immediately
      verify(mockRepo.getAllDoctors()).called(greaterThanOrEqualTo(1));
      verify(mockRepo.getAllPatients()).called(greaterThanOrEqualTo(1));
    });

    test('failure: state.error is set, isActionLoading=false', () async {
      when(
        mockRepo.setAccountStatus(
          targetUserId: anyNamed('targetUserId'),
          isActive: anyNamed('isActive'),
        ),
      ).thenAnswer(
        (_) async => const Left(ServerFailure('فشل تغيير الحالة')),
      );

      final container = makeContainer(
        mockRepo: mockRepo,
        loggedInUser: adminUser,
      );

      await container.read(adminProvider.notifier).setAccountStatus(
            targetUserId: 'doc-001',
            isActive: false,
          );

      final state = container.read(adminProvider);
      expect(state.error, isNotNull);
      expect(state.isActionLoading, isFalse);
    });
  });

  group('AdminNotifier - loadDoctors', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: sets doctors list and updates loading states', () async {
      final doctorsList = [existingDoctor];
      when(mockRepo.getAllDoctors()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: doctorsList,
          hasMore: true,
        ),),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      final future = notifier.loadDoctors();
      expect(container.read(adminProvider).isLoading, isTrue);

      await future;

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.doctors, doctorsList);
      expect(state.hasMoreDoctors, isTrue);
      expect(state.error, isNull);
    });

    test('failure: sets error and sets isLoading false', () async {
      when(mockRepo.getAllDoctors()).thenAnswer(
        (_) async => const Left(ServerFailure('فشل تحميل الأطباء')),
      );

      final container = makeContainer(mockRepo: mockRepo);
      await container.read(adminProvider.notifier).loadDoctors();

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.error, 'فشل تحميل الأطباء');
    });
  });

  group('AdminNotifier - loadMoreDoctors', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: appends doctors list and updates loading state', () async {
      final initialDoctors = [existingDoctor];
      final moreDoctors = [existingDoctor.copyWith(id: 'doc-002')];

      final firstDoc = FakeDocumentSnapshot();

      when(mockRepo.getAllDoctors(
        lastDoc: anyNamed('lastDoc'),
      ),).thenAnswer((invocation) async {
        final lastDoc = invocation.namedArguments[#lastDoc];
        if (lastDoc == firstDoc) {
          return Right(PaginatedUsersResult(
            users: moreDoctors,
            hasMore: false,
          ),);
        } else {
          return Right(PaginatedUsersResult(
            users: initialDoctors,
            hasMore: true,
            lastDoc: firstDoc,
          ),);
        }
      });

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadDoctors();
      expect(container.read(adminProvider).doctors, initialDoctors);

      final future = notifier.loadMoreDoctors();
      expect(container.read(adminProvider).isLoadingMoreDoctors, isTrue);

      await future;

      final state = container.read(adminProvider);
      expect(state.isLoadingMoreDoctors, isFalse);
      expect(state.doctors, [...initialDoctors, ...moreDoctors]);
      expect(state.hasMoreDoctors, isFalse);
    });

    test('guard: does not call repo if hasMore is false', () async {
      when(mockRepo.getAllDoctors()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: [existingDoctor],
          hasMore: false,
        ),),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadDoctors();
      verify(mockRepo.getAllDoctors()).called(1);

      await notifier.loadMoreDoctors();
      verifyNever(mockRepo.getAllDoctors(lastDoc: anyNamed('lastDoc')));
    });

    test('failure: sets error and sets isLoadingMoreDoctors false', () async {
      when(mockRepo.getAllDoctors()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: [existingDoctor],
          hasMore: true,
        ),),
      );
      when(mockRepo.getAllDoctors(lastDoc: anyNamed('lastDoc'))).thenAnswer(
        (_) async => const Left(ServerFailure('حدث خطأ أثناء تحميل المزيد')),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadDoctors();
      await notifier.loadMoreDoctors();

      final state = container.read(adminProvider);
      expect(state.isLoadingMoreDoctors, isFalse);
      expect(state.error, 'حدث خطأ أثناء تحميل المزيد');
    });
  });

  group('AdminNotifier - loadPatients', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: sets patients list and updates loading states', () async {
      final patientsList = [
        adminUser.copyWith(id: 'pat-001', userType: UserType.patient),
      ];
      when(mockRepo.getAllPatients()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: patientsList,
          hasMore: true,
        ),),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      final future = notifier.loadPatients();
      expect(container.read(adminProvider).isLoading, isTrue);

      await future;

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.patients, patientsList);
      expect(state.hasMorePatients, isTrue);
      expect(state.error, isNull);
    });

    test('failure: sets error and sets isLoading false', () async {
      when(mockRepo.getAllPatients()).thenAnswer(
        (_) async => const Left(ServerFailure('فشل تحميل المرضى')),
      );

      final container = makeContainer(mockRepo: mockRepo);
      await container.read(adminProvider.notifier).loadPatients();

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.error, 'فشل تحميل المرضى');
    });
  });

  group('AdminNotifier - loadMorePatients', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: appends patients list and updates loading state', () async {
      final initialPatients = [
        adminUser.copyWith(id: 'pat-001', userType: UserType.patient),
      ];
      final morePatients = [
        adminUser.copyWith(id: 'pat-002', userType: UserType.patient),
      ];

      final firstDoc = FakeDocumentSnapshot();

      when(mockRepo.getAllPatients(
        lastDoc: anyNamed('lastDoc'),
      ),).thenAnswer((invocation) async {
        final lastDoc = invocation.namedArguments[#lastDoc];
        if (lastDoc == firstDoc) {
          return Right(PaginatedUsersResult(
            users: morePatients,
            hasMore: false,
          ),);
        } else {
          return Right(PaginatedUsersResult(
            users: initialPatients,
            hasMore: true,
            lastDoc: firstDoc,
          ),);
        }
      });

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadPatients();
      expect(container.read(adminProvider).patients, initialPatients);

      final future = notifier.loadMorePatients();
      expect(container.read(adminProvider).isLoadingMorePatients, isTrue);

      await future;

      final state = container.read(adminProvider);
      expect(state.isLoadingMorePatients, isFalse);
      expect(state.patients, [...initialPatients, ...morePatients]);
      expect(state.hasMorePatients, isFalse);
    });

    test('guard: does not call repo if hasMore is false', () async {
      when(mockRepo.getAllPatients()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: [
            adminUser.copyWith(id: 'pat-001', userType: UserType.patient),
          ],
          hasMore: false,
        ),),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadPatients();
      verify(mockRepo.getAllPatients()).called(1);

      await notifier.loadMorePatients();
      verifyNever(mockRepo.getAllPatients(lastDoc: anyNamed('lastDoc')));
    });

    test('failure: sets error and sets isLoadingMorePatients false', () async {
      when(mockRepo.getAllPatients()).thenAnswer(
        (_) async => Right(PaginatedUsersResult(
          users: [
            adminUser.copyWith(id: 'pat-001', userType: UserType.patient),
          ],
          hasMore: true,
        ),),
      );
      when(mockRepo.getAllPatients(lastDoc: anyNamed('lastDoc'))).thenAnswer(
        (_) async => const Left(ServerFailure('حدث خطأ')),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      await notifier.loadPatients();
      await notifier.loadMorePatients();

      final state = container.read(adminProvider);
      expect(state.isLoadingMorePatients, isFalse);
      expect(state.error, 'حدث خطأ');
    });
  });

  group('AdminNotifier - updateDoctorProfile (valid session)', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
      when(mockRepo.getAllDoctors()).thenAnswer((_) async =>
          const Right(PaginatedUsersResult(users: [], hasMore: false)),);
    });

    test('success: updates profile, sets success message and refreshes list',
        () async {
      when(
        mockRepo.updateDoctorProfile(
          updatedDoctor: anyNamed('updatedDoctor'),
          previousDoctor: anyNamed('previousDoctor'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      ).thenAnswer((_) async => const Right(unit));

      final container = makeContainer(
        mockRepo: mockRepo,
        loggedInUser: adminUser,
      );

      await container.read(adminProvider.notifier).updateDoctorProfile(
            updatedDoctor: existingDoctor,
            previousDoctor: existingDoctor,
          );

      final state = container.read(adminProvider);
      expect(state.isActionLoading, isFalse);
      expect(state.successMessage, 'تم تحديث ملف الطبيب بنجاح');
      expect(state.error, isNull);

      verify(
        mockRepo.updateDoctorProfile(
          updatedDoctor: existingDoctor,
          previousDoctor: existingDoctor,
          adminId: adminUser.id,
          adminName: adminUser.fullName,
        ),
      ).called(1);

      verify(mockRepo.getAllDoctors()).called(1);
    });

    test('failure: sets error and stops loading', () async {
      when(
        mockRepo.updateDoctorProfile(
          updatedDoctor: anyNamed('updatedDoctor'),
          previousDoctor: anyNamed('previousDoctor'),
          adminId: anyNamed('adminId'),
          adminName: anyNamed('adminName'),
        ),
      ).thenAnswer(
          (_) async => const Left(ServerFailure('فشل تحديث ملف الطبيب')),);

      final container = makeContainer(
        mockRepo: mockRepo,
        loggedInUser: adminUser,
      );

      await container.read(adminProvider.notifier).updateDoctorProfile(
            updatedDoctor: existingDoctor,
            previousDoctor: existingDoctor,
          );

      final state = container.read(adminProvider);
      expect(state.isActionLoading, isFalse);
      expect(state.error, 'فشل تحديث ملف الطبيب');
      expect(state.successMessage, isNull);
    });
  });

  group('AdminNotifier - loadPatientEmrHistory', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: sets EMR history list and updates loading state', () async {
      final emrData = [
        {
          'collection': 'prescriptions',
          'data': {'medication': 'Aspirin'},
        }
      ];
      when(mockRepo.getPatientEmrHistory('pat-001')).thenAnswer(
        (_) async => Right(emrData),
      );

      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      final future = notifier.loadPatientEmrHistory('pat-001');
      expect(container.read(adminProvider).isLoading, isTrue);

      await future;

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.emrHistory, emrData);
      expect(state.error, isNull);
    });

    test('failure: sets error and updates loading state', () async {
      when(mockRepo.getPatientEmrHistory('pat-001')).thenAnswer(
        (_) async => const Left(ServerFailure('فشل تحميل السجل')),
      );

      final container = makeContainer(mockRepo: mockRepo);
      await container
          .read(adminProvider.notifier)
          .loadPatientEmrHistory('pat-001');

      final state = container.read(adminProvider);
      expect(state.isLoading, isFalse);
      expect(state.error, 'فشل تحميل السجل');
      expect(state.emrHistory, isEmpty);
    });
  });

  group('AdminNotifier - helper methods', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('clearError resets the error state', () {
      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      notifier.state = notifier.state.copyWith(error: 'Some error');
      expect(container.read(adminProvider).error, 'Some error');

      notifier.clearError();
      expect(container.read(adminProvider).error, isNull);
    });

    test('clearSuccess resets the successMessage state', () {
      final container = makeContainer(mockRepo: mockRepo);
      final notifier = container.read(adminProvider.notifier);

      notifier.state = notifier.state.copyWith(successMessage: 'Some success');
      expect(container.read(adminProvider).successMessage, 'Some success');

      notifier.clearSuccess();
      expect(container.read(adminProvider).successMessage, isNull);
    });
  });

  group('AuditLogPaginationNotifier', () {
    late MockAdminRepository mockRepo;

    setUp(() {
      mockRepo = MockAdminRepository();
    });

    test('success: loads and appends logs, updates cursor and hasMore',
        () async {
      final initialLogs = [
        AuditLog(
          id: 'log-001',
          adminId: 'admin-001',
          adminName: 'Admin',
          action: 'create_doctor',
          targetId: 'doc-001',
          targetType: 'doctor',
          timestamp: DateTime(2024),
        ),
      ];

      final moreLogs = [
        AuditLog(
          id: 'log-002',
          adminId: 'admin-001',
          adminName: 'Admin',
          action: 'deactivate_account',
          targetId: 'pat-001',
          targetType: 'patient',
          timestamp: DateTime(2024),
        ),
      ];

      final firstDoc = FakeDocumentSnapshot();

      when(mockRepo.getAuditLogsPage(
        lastDoc: anyNamed('lastDoc'),
      ),).thenAnswer((invocation) async {
        final lastDoc = invocation.namedArguments[#lastDoc];
        if (lastDoc == firstDoc) {
          return Right(PaginatedAuditLogsResult(
            logs: moreLogs,
            hasMore: false,
          ),);
        } else {
          return Right(PaginatedAuditLogsResult(
            logs: initialLogs,
            hasMore: true,
            lastDoc: firstDoc,
          ),);
        }
      });

      final container = ProviderContainer(
        overrides: [
          adminRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(auditLogPaginationProvider.notifier);

      await notifier.loadMore();
      expect(container.read(auditLogPaginationProvider).olderLogs, initialLogs);

      await notifier.loadMore();
      expect(container.read(auditLogPaginationProvider).olderLogs,
          [...initialLogs, ...moreLogs],);
      expect(container.read(auditLogPaginationProvider).hasMore, isFalse);
    });

    test('guard: does not load if already loading', () async {
      when(mockRepo.getAuditLogsPage()).thenAnswer(
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return const Right(
              PaginatedAuditLogsResult(logs: [], hasMore: false),);
        },
      );

      final container = ProviderContainer(
        overrides: [
          adminRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(auditLogPaginationProvider.notifier);

      final future1 = notifier.loadMore();
      final future2 = notifier.loadMore();

      expect(container.read(auditLogPaginationProvider).isLoadingMore, isTrue);

      await Future.wait([future1, future2]);

      verify(mockRepo.getAuditLogsPage()).called(1);
    });

    test('failure: sets error and sets isLoadingMore false', () async {
      when(mockRepo.getAuditLogsPage()).thenAnswer(
        (_) async => const Left(ServerFailure('فشل تحميل سجلات التدقيق')),
      );

      final container = ProviderContainer(
        overrides: [
          adminRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(auditLogPaginationProvider.notifier);
      await notifier.loadMore();

      final state = container.read(auditLogPaginationProvider);
      expect(state.isLoadingMore, isFalse);
      expect(state.error, 'فشل تحميل سجلات التدقيق');
    });
  });
}
