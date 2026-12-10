import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/user/domain/repositories/user_repository.dart';
import 'package:elajtech/features/user/domain/usecases/validate_patient_fcm_token_usecase.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUserRepository implements UserRepository {
  Either<Failure, String?>? getPatientFcmTokenResult;
  String? lastPatientIdCalled;

  @override
  Future<Either<Failure, String?>> getPatientFcmToken(String patientId) async {
    lastPatientIdCalled = patientId;
    return getPatientFcmTokenResult ?? const Right(null);
  }

  @override
  Future<Either<Failure, UserModel>> getUser(String userId) {
    throw UnimplementedError();
  }

  @override
  Future<Either<Failure, List<UserModel>>> getAllPatients() {
    throw UnimplementedError();
  }
}

void main() {
  late ValidatePatientFcmTokenUseCase useCase;
  late _FakeUserRepository fakeUserRepository;

  setUp(() {
    fakeUserRepository = _FakeUserRepository();
    useCase = ValidatePatientFcmTokenUseCase(fakeUserRepository);
  });

  group('ValidatePatientFcmTokenUseCase', () {
    const testPatientId = 'patient_123';

    test('should return Right(unit) when token is present and valid', () async {
      fakeUserRepository.getPatientFcmTokenResult = const Right('valid_token_xyz');

      final result = await useCase(testPatientId);

      expect(result.isRight(), true);
      expect(fakeUserRepository.lastPatientIdCalled, testPatientId);
    });

    test('should propagate repository failure unchanged', () async {
      fakeUserRepository.getPatientFcmTokenResult = const Left(ServerFailure('Database error'));

      final result = await useCase(testPatientId);

      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<ServerFailure>());
          expect(failure.message, 'Database error');
        },
        (_) => fail('Should not succeed'),
      );
    });

    test('should propagate NetworkConnectionFailure unchanged', () async {
      fakeUserRepository.getPatientFcmTokenResult =
          const Left(NetworkConnectionFailure('Connection timeout'));

      final result = await useCase(testPatientId);

      expect(result.isLeft(), true);
      result.fold(
        (failure) {
          expect(failure, isA<NetworkConnectionFailure>());
          expect(failure.message, 'Connection timeout');
        },
        (_) => fail('Should not succeed'),
      );
    });
  });
}
