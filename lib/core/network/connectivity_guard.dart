import 'package:elajtech/core/error/failures.dart';
import 'package:elajtech/core/network/connectivity_service.dart';

/// حارس الاتصال للمستودعات
/// Repository connectivity guard — synchronous, zero I/O.
///
/// يجب استدعاء هذه الدالة في بداية كل عملية كتابة في المستودعات
/// قبل أي استدعاء لـ Firestore أو Cloud Functions.
///
/// Call this at the top of every repository write method before any
/// Firestore or Cloud Function call.
///
/// Returns `null` when online (proceed normally).
/// Returns [NetworkFailure] when offline (return it immediately as `Left`).
///
/// Usage:
/// ```dart
/// final guard = connectivityGuard(_connectivity);
/// if (guard != null) return Left(guard);
/// ```
NetworkFailure? connectivityGuard(ConnectivityService connectivity) {
  if (connectivity.isOnline) return null;
  return const NetworkFailure();
}
