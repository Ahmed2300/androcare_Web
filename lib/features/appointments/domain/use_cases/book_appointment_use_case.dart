import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/appointments/domain/repositories/appointment_repository.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:injectable/injectable.dart';

/// Books an appointment atomically via Firestore transaction.
///
/// Delegates to [AppointmentRepository.bookAppointment] which uses a
/// transaction to guarantee no slot conflict exists at write time.
@lazySingleton
class BookAppointmentUseCase {
  const BookAppointmentUseCase(this._repository);

  final AppointmentRepository _repository;

  /// Executes the booking.
  ///
  /// Returns [Right(unit)] on success or [Left(Failure)] on conflict / error.
  Future<Either<Failure, Unit>> call(AppointmentModel appointment) =>
      _repository.bookAppointment(appointment);
}
