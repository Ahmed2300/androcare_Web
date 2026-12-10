import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:injectable/injectable.dart';

/// Signs the current user out.
///
/// Delegates to [AuthRepository.signOut]. Returns [Right(unit)] on success or
/// [Left(Failure)] if the sign-out operation fails.
@lazySingleton
class LogoutUseCase {
  const LogoutUseCase(this._repository);

  final AuthRepository _repository;

  /// Executes sign-out.
  Future<Either<Failure, Unit>> call() => _repository.signOut();
}
