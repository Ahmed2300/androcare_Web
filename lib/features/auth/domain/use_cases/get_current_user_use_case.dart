import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:injectable/injectable.dart';

/// Retrieves the currently authenticated user from local storage or Firestore.
///
/// Delegates to [AuthRepository.getCurrentUser]. Returns [Right(UserModel)]
/// when a session exists or [Left(Failure)] when no user is signed in or
/// the fetch fails.
@lazySingleton
class GetCurrentUserUseCase {
  const GetCurrentUserUseCase(this._repository);

  final AuthRepository _repository;

  /// Executes the fetch.
  Future<Either<Failure, UserModel>> call() => _repository.getCurrentUser();
}
