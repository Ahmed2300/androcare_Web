/// حالة الاستخدام للتحقق من وجود رمز FCM صالح للمريض قبل بدء المكالمة
/// Use case that validates a patient's FCM token before call initiation.
library;

import 'package:dartz/dartz.dart';
import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/features/user/domain/repositories/user_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

/// حالة الاستخدام للتحقق من وجود رمز إشعار صالح للمريض
/// Validates that a patient has a reachable FCM token before a doctor
/// initiates a video call.
///
/// Returns [Right(unit)] if the token exists and is non-empty.
/// Returns [Left(FcmTokenMissingFailure)] if the token is null, empty, or
///   whitespace-only (patient device is unreachable).
/// Returns [Left(NetworkConnectionFailure)] or [Left(ServerFailure)] if the
///   Firestore lookup itself fails.
///
/// Usage:
/// ```dart
/// final result = await getIt<ValidatePatientFcmTokenUseCase>()(patientId);
/// result.fold(
///   (failure) => _showError(failure.message),
///   (_) => proceedWithCall(),
/// );
/// ```
@lazySingleton
class ValidatePatientFcmTokenUseCase {
  /// Creates the use case with an injected [UserRepository].
  const ValidatePatientFcmTokenUseCase(this._userRepository);

  final UserRepository _userRepository;

  /// يتحقق من صلاحية رمز FCM للمريض قبل بدء المكالمة.
  /// Validates the patient's FCM token and returns [Right(unit)] on success.
  ///
  /// Blocks the call with [Left(FcmTokenMissingFailure)] when the token is
  /// absent or blank; propagates repository failures unchanged.
  Future<Either<Failure, Unit>> call(String patientId) async {
    final result = await _userRepository.getPatientFcmToken(patientId);
    return result.fold(
      Left.new,
      (token) {
        if (token == null || token.trim().isEmpty) {
          if (kDebugMode) {
            debugPrint(
              '[FCM_GUARD] blocked but BYPASSED in debug mode | pid:${patientId.length > 6 ? '${patientId.substring(0, 6)}...' : patientId}',
            );
            return const Right(unit);
          }
          return const Left(FcmTokenMissingFailure('المريض غير متاح حالياً (لم يتم تسجيل جهاز المريض)'));
        }
        return const Right(unit);
      },
    );
  }
}
