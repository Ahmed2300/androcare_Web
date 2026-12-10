/// PackagePaymentAdapterImpl — تطبيق مُحوِّل الدفع (Data Layer / Stub)
///
/// هذا التطبيق عبارة عن stub مؤقت للمرحلة الثانية.
/// التكامل الحقيقي مع بوابة الدفع مُقرَّر للمرحلة الخامسة.
///
/// **English**: Data-layer stub implementation of `PackagePaymentAdapter` (R6).
/// Phase 2 stub — throws `UnimplementedError` with a clear message so that
/// any accidental call during testing fails visibly rather than silently.
///
/// The real payment gateway integration is deferred to Phase 5.
/// Use `FakePaymentService` (in `test/helpers/`) for all test scenarios.
///
/// **Annotated**: `@LazySingleton(as: PackagePaymentAdapter)` — this is the
/// binding that tells GetIt which concrete class to use when
/// `PackagePaymentAdapter` is requested.
///
/// **Spec**: plan.md §Payment adapter layering (R6), tasks.md T003b.
library;

import 'package:dartz/dartz.dart';
import 'package:injectable/injectable.dart';
import 'package:elajtech/features/packages/domain/adapters/package_payment_adapter.dart';
import 'package:elajtech/features/packages/domain/failures/package_failures.dart';

import 'package:cloud_functions/cloud_functions.dart';

/// Phase-5 real implementation of `PackagePaymentAdapter`.
///
/// **English**
/// Calls `initiatePackageFawaterkPayment` Cloud Function.
///
/// **Arabic**
/// تطبيق التكامل الحقيقي مع بوابة الدفع عبر استدعاء الوظيفة السحابية.
@LazySingleton(as: PackagePaymentAdapter)
class PackagePaymentAdapterImpl implements PackagePaymentAdapter {
  final FirebaseFunctions _functions;

  /// Creates a `PackagePaymentAdapterImpl`.
  const PackagePaymentAdapterImpl(this._functions);

  @override
  Future<Either<PaymentFailure, PaymentSuccess>> initiatePayment({
    required String patientId,
    required String packageId,
    required double amount,
    required String currency,
    bool isTestPurchase = false,
  }) async {
    try {
      final callable = _functions.httpsCallable('initiatePackageFawaterkPayment');
      final result = await callable.call(<String, dynamic>{
        'patientId': patientId,
        'packageId': packageId,
        'isTestPurchase': isTestPurchase,
      });

      final rawData = result.data;
      if (rawData == null) throw Exception('No data received');
      final data = Map<String, dynamic>.from(rawData as Map);      
      if (data['success'] == true) {
        return Right(
          PaymentSuccess(
            transactionId: data['invoiceId'].toString(),
            amount: amount,
            currency: currency,
            invoiceUrl: data['paymentUrl'] as String?,
            patientPackageId: data['patientPackageId'] as String?,
          ),
        );
      } else {
        return const Left(PaymentFailure('فشلت عملية تهيئة الدفع من الخادم.'));
      }
    } on FirebaseFunctionsException catch (e) {
      print('FirebaseFunctionsException: ${e.code} - ${e.message} - ${e.details}');
      return Left(PaymentFailure(e.message ?? 'حدث خطأ أثناء التواصل مع الخادم.'));
    } catch (e, stack) {
      print('Unknown error in initiatePayment: $e\\n$stack');
      return const Left(PaymentFailure('حدث خطأ غير متوقع أثناء تهيئة الدفع.'));
    }
  }
}
