import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:elajtech/features/admin/presentation/providers/admin_provider.dart';
import 'package:elajtech/features/admin/presentation/screens/admin_dashboard_screen.dart';
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdminRepository implements AdminRepository {
  @override
  Future<Either<Failure, PaginatedUsersResult>> getAllDoctors({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  }) async =>
      const Right(PaginatedUsersResult(users: [], hasMore: false));

  @override
  Future<Either<Failure, PaginatedUsersResult>> getAllPatients({
    DocumentSnapshot<Object?>? lastDoc,
    int pageSize = 20,
  }) async =>
      const Right(PaginatedUsersResult(users: [], hasMore: false));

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

  Widget createSubject({UserModel? adminUser}) {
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
        home: const AdminDashboardScreen(),
      ),
    );
  }

  Widget createUnauthenticatedSubject() {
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
        home: const AdminDashboardScreen(),
      ),
    );
  }

  group('AdminDashboardScreen Widget Tests', () {
    testWidgets('shows loading indicator when admin is null', (tester) async {
      await tester.pumpWidget(createUnauthenticatedSubject());
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('renders dashboard greeting when admin is authenticated', (
      tester,
    ) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.text('لوحة التحكم'), findsOneWidget);
      expect(find.text('مرحباً، Admin User'), findsOneWidget);
    });

    testWidgets('shows navigation cards for all admin sections', (
      tester,
    ) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.text('مراجعة طلبات الأطباء'), findsOneWidget);
      expect(find.text('إدارة الأطباء'), findsOneWidget);
      expect(find.text('إدارة المرضى'), findsOneWidget);
      expect(find.text('سجل المراجعة'), findsOneWidget);
      expect(find.text('إدارة الباقات'), findsOneWidget);
      expect(find.text('إحصائيات الأطباء'), findsOneWidget);
    });

    testWidgets('shows sign-out button in app bar', (tester) async {
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.logout_outlined), findsOneWidget);
    });
  });
}
