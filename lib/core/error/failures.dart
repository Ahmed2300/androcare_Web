import 'package:equatable/equatable.dart';

/// Abstract Failure Class
abstract class Failure extends Equatable {
  const Failure(this.message);
  final String message;

  @override
  List<Object> get props => [message];
}

/// Server Failure
class ServerFailure extends Failure {
  const ServerFailure(super.message);
}

/// Network connection failure.
class NetworkConnectionFailure extends Failure {
  const NetworkConnectionFailure(super.message);
}

/// Cache Failure
class CacheFailure extends Failure {
  const CacheFailure(super.message);
}

/// Auth Failure
class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

/// فشل الاتصال بالشبكة
/// Network connectivity failure
///
/// يُعاد هذا الفشل عندما يكون الجهاز غير متصل بالإنترنت قبل أي عملية كتابة.
/// Returned when the device is offline before a write operation.
///
/// Usage: `return Left(const NetworkFailure());`
class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'لا يوجد اتصال بالإنترنت']);
}

/// فشل ناتج عن غياب رمز FCM للمريض أو بطلانه.
/// Failure caused by a missing or invalid patient FCM token.
///
/// Returned when the patient's FCM token is null, empty, or whitespace-only,
/// preventing call initiation. The doctor sees a localized warning.
class FcmTokenMissingFailure extends Failure {
  const FcmTokenMissingFailure(super.message);
}
