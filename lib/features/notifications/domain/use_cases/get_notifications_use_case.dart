import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/notifications/domain/repositories/notification_repository.dart';
import 'package:elajtech/shared/models/notification_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class GetNotificationsUseCase {
  const GetNotificationsUseCase(this._repository);

  final NotificationRepository _repository;

  Future<Either<Failure, List<NotificationModel>>> call(String userId) =>
      _repository.getNotificationsForUser(userId);
}
