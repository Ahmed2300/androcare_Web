import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/admin/domain/repositories/admin_repository.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class TogglePatientActiveStatusUseCase {
  TogglePatientActiveStatusUseCase(this._repository);

  final AdminRepository _repository;

  Future<Either<Failure, Unit>> call({
    required String targetUserId,
    required bool isActive,
  }) async {
    return _repository.setAccountStatus(
      targetUserId: targetUserId,
      isActive: isActive,
    );
  }
}
