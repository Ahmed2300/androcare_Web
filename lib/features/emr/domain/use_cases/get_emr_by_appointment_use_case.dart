import 'package:dartz/dartz.dart';
import 'package:elajtech/core/errors/failures.dart';
import 'package:elajtech/features/emr/domain/repositories/emr_repository.dart';
import 'package:elajtech/shared/models/emr_model.dart';
import 'package:injectable/injectable.dart';

/// Fetches the generic EMR record linked to an appointment.
///
/// Returns [Right(EMRModel)] if a record exists, [Right(null)] if none was
/// created for the appointment yet, or [Left(Failure)] on error.
@lazySingleton
class GetEMRByAppointmentUseCase {
  const GetEMRByAppointmentUseCase(this._repository);

  final EMRRepository _repository;

  /// Executes the fetch for [appointmentId].
  Future<Either<Failure, EMRModel?>> call(String appointmentId) =>
      _repository.getEMRByAppointmentId(appointmentId);
}
