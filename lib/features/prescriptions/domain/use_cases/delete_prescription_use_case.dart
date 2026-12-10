import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class DeletePrescriptionUseCase {
  final PrescriptionRepository _repository;

  const DeletePrescriptionUseCase(this._repository);

  Future<Either<Failure, Unit>> call(String id) {
    return _repository.deletePrescription(id);
  }
}
