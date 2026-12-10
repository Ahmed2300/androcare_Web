import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/prescriptions/domain/repositories/prescription_repository.dart';
import 'package:elajtech/shared/models/prescription_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class GetPatientPrescriptionsUseCase {
  const GetPatientPrescriptionsUseCase(this._repository);

  final PrescriptionRepository _repository;

  Future<Either<Failure, List<PrescriptionModel>>> call(String patientId) =>
      _repository.getPrescriptionsForPatient(patientId);
}
