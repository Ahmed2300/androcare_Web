import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/radiology_requests/domain/repositories/radiology_request_repository.dart';
import 'package:elajtech/shared/models/radiology_request_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class SaveRadiologyRequestUseCase {
  const SaveRadiologyRequestUseCase(this._repository);

  final RadiologyRequestRepository _repository;

  Future<Either<Failure, void>> call(RadiologyRequestModel request) =>
      _repository.saveRadiologyRequest(request);
}
