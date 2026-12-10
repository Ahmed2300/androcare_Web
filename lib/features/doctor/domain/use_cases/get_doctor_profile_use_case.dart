import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/doctor/domain/repositories/doctor_repository.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class GetDoctorProfileUseCase {
  const GetDoctorProfileUseCase(this._repository);

  final DoctorRepository _repository;

  Future<Either<Failure, UserModel>> call(String doctorId) =>
      _repository.getDoctorById(doctorId);
}
