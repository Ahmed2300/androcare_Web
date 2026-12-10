import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:elajtech/shared/widgets/notification_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

class _FakeNotificationRepository implements NotificationRepository {
  final _controller = StreamController<List<NotificationModel>>.broadcast();

  void emit(List<NotificationModel> notifications) {
    _controller.add(notifications);
  }

  @override
  Stream<List<NotificationModel>> getNotificationsStream(String userId) =>
      _controller.stream;

  @override
  Future<Either<Failure, List<NotificationModel>>> getNotificationsForUser(
    String userId,
  ) async => const Right([]);

  @override
  Future<Either<Failure, Unit>> markAllNotificationsAsRead(
    String userId,
  ) async => const Right(unit);

  @override
  Future<Either<Failure, Unit>> markNotificationAsRead(
    String notificationId,
  ) async => const Right(unit);

  @override
  Future<Either<Failure, Unit>> saveNotification(
    NotificationModel notification,
  ) async => const Right(unit);
}

void main() {
  late _FakeNotificationRepository fakeRepo;

  setUp(() {
    fakeRepo = _FakeNotificationRepository();
    if (GetIt.I.isRegistered<NotificationRepository>()) {
      GetIt.I.unregister<NotificationRepository>();
    }
    GetIt.I.registerSingleton<NotificationRepository>(fakeRepo);
  });

  tearDown(() {
    if (GetIt.I.isRegistered<NotificationRepository>()) {
      GetIt.I.unregister<NotificationRepository>();
    }
  });

  testWidgets('renders bell icon without badge when unreadCount is 0', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(56),
              child: NotificationIcon(userId: 'user_1'),
            ),
          ),
        ),
      ),
    );

    // Initial state before stream emission: 0 unread
    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('renders badge with count when unread notifications are emitted', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(56),
              child: NotificationIcon(userId: 'user_1'),
            ),
          ),
        ),
      ),
    );

    // Emit 3 unread notifications
    fakeRepo.emit([
      NotificationModel(
        id: '1',
        userId: 'user_1',
        title: 'Title 1',
        body: 'Body 1',
        type: NotificationType.appointment,
        createdAt: DateTime.now(),
        isRead: false,
      ),
      NotificationModel(
        id: '2',
        userId: 'user_1',
        title: 'Title 2',
        body: 'Body 2',
        type: NotificationType.consultation,
        createdAt: DateTime.now(),
        isRead: false,
      ),
      NotificationModel(
        id: '3',
        userId: 'user_1',
        title: 'Title 3',
        body: 'Body 3',
        type: NotificationType.prescription,
        createdAt: DateTime.now(),
        isRead: true, // read, should not count
      ),
    ]);

    await tester.pump();

    // Should show 2 unread
    expect(find.text('2'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
  });
}
