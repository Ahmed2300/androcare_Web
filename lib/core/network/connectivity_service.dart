/// واجهة خدمة الاتصال بالإنترنت — Pure Dart
/// Abstract connectivity service interface — no Flutter/platform imports
///
/// توفر هذه الواجهة طريقتين للتحقق من حالة الاتصال:
/// - [isOnline]: فحص متزامن فوري (للمستودعات)
/// - [isConnected]: تيار تفاعلي للتغييرات (للواجهات)
///
/// This interface exposes two connectivity primitives:
/// - [isOnline]: synchronous instant check (for repositories)
/// - [isConnected]: reactive stream of changes (for UI widgets)
///
/// Usage in repository:
/// ```dart
/// final guard = connectivityGuard(_connectivity);
/// if (guard != null) return Left(guard);
/// ```
abstract class ConnectivityService {
  /// تيار حالة الاتصال — يُصدر `true` عند الاتصال، `false` عند الانقطاع
  /// Stream emitting `true` when online, `false` when offline.
  Stream<bool> get isConnected;

  /// الحالة الحالية للاتصال — متزامن، بدون انتظار
  /// Current online status — synchronous, no I/O.
  bool get isOnline;
}
