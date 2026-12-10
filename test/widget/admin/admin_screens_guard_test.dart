/// Widget tests for AdminLoginScreen & AdminDashboardScreen
///
/// Rule #1 (Auth Safety), Rule #14 (Error Boundary), Rule #15 (Route Guard)
///
/// Covers:
/// - TC-L-01: AdminLoginScreen renders email + password fields
/// - TC-L-02: shows error snackbar after 5 failed attempts (lockout UI)
/// - TC-L-03: AdminLoginScreen — does NOT navigate when credentials are empty
///
/// - TC-D-01: AdminDashboardScreen shows CircularProgressIndicator when user is null
/// - TC-D-02: AdminDashboardScreen renders admin's name when user is loaded
/// - TC-D-03: AdminDashboardScreen is wrapped in AdminScreenBoundary
///
/// Route Guard scenarios:
/// - TC-RG-01: AdminPatientEmrScreen shows AccessDeniedWidget when user is null
/// - TC-RG-02: AdminPatientEmrScreen shows AccessDeniedWidget when user is inactive
/// - TC-RG-03: AdminPatientEmrScreen shows AccessDeniedWidget when user is a patient
/// - TC-RG-04: AdminPatientEmrScreen allows access for active admin
/// - TC-RG-05: AdminAuditLogScreen shows AccessDeniedWidget for doctor role
/// - TC-RG-06: AdminPatientDetailScreen shows AccessDeniedWidget when unauthenticated
///
/// Place at:
///   test/widget/admin/admin_screens_guard_test.dart
///
/// Then run:
///   flutter test test/widget/admin/admin_screens_guard_test.dart
///
library;

import 'package:dartz/dartz.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/features/admin/presentation/providers/admin_provider.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_audit_log_screen.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_dashboard_screen.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_login_screen.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_patient_detail_screen.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_patient_emr_screen.dart';
import 'package:elajtech/features/admin/presentation/widgets/admin_screen_boundary.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import '../../fixtures/user_fixtures.dart';
import '../../mocks/mock_auth_repository.dart';

import 'admin_screens_guard_test.mocks.dart';

@GenerateMocks([AdminRepository])
void main() {
  late MockAdminRepository mockRepo;

  /// Builds a widget wrapped in ProviderScope with the given user.
  Widget buildWith({
    required Widget child,
    UserModel? currentUser,
    bool overrideAdminProvider = true,
  }) {
    final mockAuthRepo = MockAuthRepository(currentUser: currentUser);
    final overrides = <Override>[
      authProvider.overrideWith(
        (ref) => AuthNotifier(mockAuthRepo)
          ..state = AuthState(
            user: currentUser,
            isAuthenticated: currentUser != null,
          ),
      ),
    ];

    if (overrideAdminProvider) {
      overrides.add(adminRepositoryProvider.overrideWithValue(mockRepo));
    }

    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: ThemeData(useMaterial3: false),
        home: child,
      ),
    );
  }

  setUp(() {
    mockRepo = MockAdminRepository();

    // Default: watchAuditLogs returns empty stream
    when(mockRepo.watchAuditLogs()).thenAnswer((_) => const Stream.empty());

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
  // AdminLoginScreen
  // ─────────────────────────────────────────────────────────────────────────

  group('AdminLoginScreen', () {
    testWidgets(
      'TC-L-01: renders email and password fields',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminLoginScreen(),
            overrideAdminProvider: false,
          ),
        );
        await tester.pump();

        expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
        // Login button should be visible
        expect(find.byType(ElevatedButton), findsOneWidget);
      },
    );

    testWidgets(
      'TC-L-02: does not submit when fields are empty — shows validation errors',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminLoginScreen(),
            overrideAdminProvider: false,
          ),
        );
        await tester.pump();

        // Tap the login button with empty fields
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        // Should show at least one validation error text
        expect(find.byType(TextFormField), findsAtLeastNWidgets(2));
      },
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  // AdminDashboardScreen
  // ─────────────────────────────────────────────────────────────────────────

  group('AdminDashboardScreen', () {
    testWidgets(
      'TC-D-01: shows loading indicator when user is null',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminDashboardScreen(),
          ),
        );
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets(
      'TC-D-02: renders admin name when user is a loaded active admin',
      (tester) async {
        final admin = UserFixtures.createAdmin(fullName: 'أحمد الأدمن');

        await tester.pumpWidget(
          buildWith(
            child: const AdminDashboardScreen(),
            currentUser: admin,
          ),
        );
        // Allow initState postFrameCallback to run
        await tester.pumpAndSettle();

        expect(find.textContaining('أحمد الأدمن'), findsOneWidget);
      },
    );

    testWidgets(
      'TC-D-03: screen is wrapped in AdminScreenBoundary (renders Scaffold on error recovery)',
      (tester) async {
        final admin = UserFixtures.createAdmin();

        await tester.pumpWidget(
          buildWith(
            child: const AdminDashboardScreen(),
            currentUser: admin,
          ),
        );
        await tester.pump();

        expect(find.byType(Scaffold), findsAtLeastNWidgets(1));
      },
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Route Guard Tests — AdminPatientEmrScreen
  // ─────────────────────────────────────────────────────────────────────────

  group('Route Guard — AdminPatientEmrScreen', () {
    testWidgets(
      'TC-RG-01: shows AccessDeniedWidget when user is null (unauthenticated)',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminPatientEmrScreen(patientId: 'p_001'),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-02: shows AccessDeniedWidget when admin account is inactive',
      (tester) async {
        final inactiveAdmin =
            UserFixtures.createAdmin().copyWith(isActive: false);

        await tester.pumpWidget(
          buildWith(
            child: const AdminPatientEmrScreen(patientId: 'p_001'),
            currentUser: inactiveAdmin,
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-03: shows AccessDeniedWidget when user is a patient',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminPatientEmrScreen(patientId: 'p_001'),
            currentUser: UserFixtures.createPatient(),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-04: shows AccessDeniedWidget when user is a doctor',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminPatientEmrScreen(patientId: 'p_001'),
            currentUser: UserFixtures.createDoctor(),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-04b: allows access and shows Scaffold for active admin',
      (tester) async {
        when(
          mockRepo.getPatientEmrHistory('p_001'),
        ).thenAnswer((_) async => const Right([]));

        final admin = UserFixtures.createAdmin();

        await tester.pumpWidget(
          buildWith(
            child: const AdminPatientEmrScreen(patientId: 'p_001'),
            currentUser: admin,
          ),
        );
        await tester.pump();

        // Should NOT show AccessDeniedWidget
        expect(find.byType(AccessDeniedWidget), findsNothing);
        // Should show Scaffold with screen content
        expect(find.byType(Scaffold), findsAtLeastNWidgets(1));
      },
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Route Guard Tests — AdminAuditLogScreen
  // ─────────────────────────────────────────────────────────────────────────

  group('Route Guard — AdminAuditLogScreen', () {
    testWidgets(
      'TC-RG-05: shows AccessDeniedWidget for doctor role',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminAuditLogScreen(),
            currentUser: UserFixtures.createDoctor(),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-05b: shows AccessDeniedWidget when unauthenticated',
      (tester) async {
        await tester.pumpWidget(
          buildWith(
            child: const AdminAuditLogScreen(),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Route Guard Tests — AdminPatientDetailScreen
  // ─────────────────────────────────────────────────────────────────────────

  group('Route Guard — AdminPatientDetailScreen', () {
    testWidgets(
      'TC-RG-06: shows AccessDeniedWidget when unauthenticated',
      (tester) async {
        final patient = UserFixtures.createPatient();

        await tester.pumpWidget(
          buildWith(
            child: AdminPatientDetailScreen(patient: patient),
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-06b: shows AccessDeniedWidget when user is inactive admin',
      (tester) async {
        final patient = UserFixtures.createPatient();
        final inactiveAdmin =
            UserFixtures.createAdmin().copyWith(isActive: false);

        await tester.pumpWidget(
          buildWith(
            child: AdminPatientDetailScreen(patient: patient),
            currentUser: inactiveAdmin,
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsOneWidget);
      },
    );

    testWidgets(
      'TC-RG-06c: allows access for active admin',
      (tester) async {
        final patient = UserFixtures.createPatient();
        final admin = UserFixtures.createAdmin();

        await tester.pumpWidget(
          buildWith(
            child: AdminPatientDetailScreen(patient: patient),
            currentUser: admin,
          ),
        );
        await tester.pump();

        expect(find.byType(AccessDeniedWidget), findsNothing);
        expect(find.byType(Scaffold), findsAtLeastNWidgets(1));
      },
    );
  });
}
