import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:injectable/injectable.dart';

/// Checks whether a proposed appointment conflicts with an existing one.
///
/// Returns [Right(true)] if a conflict exists, [Right(false)] if the slot is
/// free, or [Left(Failure)] on error.
@lazySingleton
class CheckConflictUseCase {
  const CheckConflictUseCase(this._repository);

  final AppointmentRepository _repository;

  /// Executes the conflict check.
  Future<Either<Failure, bool>> call({
    required String patientId,
    required AppointmentModel newAppointment,
  }) =>
      _repository.checkAppointmentConflict(
        patientId: patientId,
        newAppointment: newAppointment,
      );
}
