import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class UpdatePrescriptionUseCase {
  final PrescriptionRepository _repository;

  const UpdatePrescriptionUseCase(this._repository);

  Future<Either<Failure, Unit>> call(PrescriptionModel prescription) {
    return _repository.updatePrescription(prescription);
  }
}
