import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/lab_requests/domain/repositories/lab_request_repository.dart';
import 'package:elajtech/shared/models/lab_request_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class SaveLabRequestUseCase {
  const SaveLabRequestUseCase(this._repository);

  final LabRequestRepository _repository;

  Future<Either<Failure, void>> call(LabRequestModel request) =>
      _repository.saveLabRequest(request);
}
