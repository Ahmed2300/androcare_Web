import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/emr/domain/repositories/emr_repository.dart';
import 'package:elajtech/shared/models/emr_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class SaveEMRUseCase {
  const SaveEMRUseCase(this._repository);

  final EMRRepository _repository;

  Future<Either<Failure, Unit>> call(EMRModel emr) =>
      _repository.saveEMR(emr);
}
