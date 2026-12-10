import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/shared/models/user_model.dart';

abstract class UserRepository {
  Future<Either<Failure, UserModel>> getUser(String userId);
  Future<Either<Failure, List<UserModel>>> getAllPatients();

  /// جلب رمز FCM الخاص بالمريض من قاعدة البيانات
  /// Fetches the patient's FCM token from Firestore for pre-call validation.
  ///
  /// Returns [Right(String?)] — token value, or null if the field is absent.
  /// Returns [Left(Failure)] on network timeout or Firestore error.
  ///
  /// Usage:
  /// ```dart
  /// final result = await userRepository.getPatientFcmToken(patientId);
  /// result.fold(
  ///   (failure) => showError(failure.message),
  ///   (token) => validateAndProceed(token),
  /// );
  /// ```
  Future<Either<Failure, String?>> getPatientFcmToken(String patientId);
}
