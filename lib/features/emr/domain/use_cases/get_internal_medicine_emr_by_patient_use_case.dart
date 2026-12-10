import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/emr/domain/repositories/internal_medicine_emr_repository.dart';
import 'package:elajtech/shared/models/internal_medicine_emr_model.dart';
import 'package:injectable/injectable.dart';

/// Fetches all internal-medicine EMR records for a patient.
///
/// Returns [Right(List<InternalMedicineEMRModel>)] (possibly empty) or
/// [Left(Failure)] on error.
@lazySingleton
class GetInternalMedicineEMRByPatientUseCase {
  const GetInternalMedicineEMRByPatientUseCase(this._repository);

  final InternalMedicineEMRRepository _repository;

  /// Executes the fetch for [patientId].
  Future<Either<Failure, List<InternalMedicineEMRModel>>> call(
    String patientId,
  ) =>
      _repository.getEMRByPatientId(patientId);
}
