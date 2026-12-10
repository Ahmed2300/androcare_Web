import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart';
import 'package:elajtech/shared/models/lab_request_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class GetPatientLabRequestsUseCase {
  const GetPatientLabRequestsUseCase(this._repository);

  final LabRequestRepository _repository;

  Future<Either<Failure, List<LabRequestModel>>> call(String patientId) =>
      _repository.getLabRequestsForPatient(patientId);
}
