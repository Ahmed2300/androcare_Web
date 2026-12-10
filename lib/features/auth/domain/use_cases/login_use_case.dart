import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/auth/domain/repositories/auth_repository.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:injectable/injectable.dart';

/// Signs the user in with email and password.
///
/// Delegates to [AuthRepository.signIn]. Returns [Right(UserModel)] on
/// success or [Left(Failure)] when credentials are invalid / network fails.
@lazySingleton
class LoginUseCase {
  const LoginUseCase(this._repository);

  final AuthRepository _repository;

  /// Executes sign-in.
  Future<Either<Failure, UserModel>> call({
    required String email,
    required String password,
  }) =>
      _repository.signIn(email: email, password: password);
}
