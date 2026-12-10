import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/features/patient/notifications/presentation/widgets/notification_card.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../fixtures/user_fixtures.dart';
import '../../../../mocks/mock_auth_repository.dart';

class _FakeNotificationRepository implements NotificationRepository {
  String? lastMarkedReadId;

  @override
  Future<Either<Failure, Unit>> saveNotification(
    NotificationModel notification,
  ) async => const Right(unit);

  @override
  Future<Either<Failure, List<NotificationModel>>> getNotificationsForUser(
    String userId,
  ) async => const Right([]);

  @override
  Stream<List<NotificationModel>> getNotificationsStream(String userId) =>
      const Stream.empty();

  @override
  Future<Either<Failure, Unit>> markAllNotificationsAsRead(
    String userId,
  ) async => const Right(unit);

  @override
  Future<Either<Failure, Unit>> markNotificationAsRead(
    String notificationId,
  ) async {
    lastMarkedReadId = notificationId;
    return const Right(unit);
  }
}

class _FakeAppointmentRepository extends Fake implements AppointmentRepository {
  @override
  Future<Either<Failure, List<AppointmentModel>>> getAppointmentsForPatient(
    String patientId,
  ) async => const Right([]);
}

void main() {
  late _FakeNotificationRepository fakeNotificationRepository;
  late _FakeAppointmentRepository fakeAppointmentRepository;
  late MockAuthRepository mockAuthRepository;

  setUpAll(() async {
    // Register fake/mock implementations to GetIt
    await getIt.reset();
  });

  setUp(() {
    fakeNotificationRepository = _FakeNotificationRepository();
    fakeAppointmentRepository = _FakeAppointmentRepository();
    mockAuthRepository = MockAuthRepository(
      currentUser: UserFixtures.createPatient(),
    );

    getIt
      ..registerLazySingleton<NotificationRepository>(
        () => fakeNotificationRepository,
      )
      ..registerLazySingleton<AppointmentRepository>(
        () => fakeAppointmentRepository,
      );
  });

  tearDown(() async {
    await getIt.reset();
  });

  testWidgets('NotificationCard displays info correctly and triggers markNotificationAsRead on tap', (WidgetTester tester) async {
    final notification = NotificationModel(
      id: 'notif_1',
      userId: 'user_1',
      title: 'Appointment Confirmed',
      body: 'Your appointment with Dr. Ahmed is confirmed.',
      type: NotificationType.appointment,
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    );

    final patientUser = UserFixtures.createPatient();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) {
            return AuthNotifier(mockAuthRepository)
              ..state = AuthState(
                user: patientUser,
                isAuthenticated: true,
              );
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NotificationCard(notification: notification),
          ),
        ),
      ),
    );

    // Verify notification title and body are displayed
    expect(find.text('Appointment Confirmed'), findsOneWidget);
    expect(find.text('Your appointment with Dr. Ahmed is confirmed.'), findsOneWidget);

    // Tap on the card
    await tester.tap(find.byType(NotificationCard));
    await tester.pump();

    // Verify it called markNotificationAsRead
    expect(fakeNotificationRepository.lastMarkedReadId, equals('notif_1'));
  });
}
