import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/models/paginated_result.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:injectable/injectable.dart';

/// Fetches a paginated page of appointments for the given patient.
///
/// Wraps [AppointmentRepository.getAppointmentsForPatientPage] with cursor
/// support so callers never deal with Firestore pagination directly.
@lazySingleton
class GetPatientAppointmentsUseCase {
  const GetPatientAppointmentsUseCase(this._repository);

  final AppointmentRepository _repository;

  /// Loads [limit] appointments starting after [lastDocument] (null = first page).
  ///
  /// Returns [Right(PaginatedResult)] containing items, hasMore flag, and the
  /// Firestore cursor for the next call, or [Left(Failure)] on error.
  Future<Either<Failure, PaginatedResult<AppointmentModel>>> call({
    required String patientId,
    int limit = 20,
    DocumentSnapshot? lastDocument,
  }) =>
      _repository.getAppointmentsForPatientPage(
        patientId,
        limit: limit,
        lastDocument: lastDocument,
      );
}
