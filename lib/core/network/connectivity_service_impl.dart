import 'package:elajtech/core/network/connectivity_service.dart';
import 'package:elajtech/core/services/connection_service.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

/// تنفيذ خدمة الاتصال بالإنترنت — يُفوّض إلى ConnectionService الموجود
/// ConnectivityService implementation — delegates to the existing static ConnectionService.
///
/// يستخدم هذا التنفيذ [ConnectionService] الذي يُهيَّأ عند بدء التطبيق
/// في app_bootstrapper.dart، لتجنب تهيئة مزدوجة لـ connectivity_plus.
///
/// This implementation wraps [ConnectionService] (already initialised at
/// startup in `app_bootstrapper.dart`) to avoid a duplicate
/// `connectivity_plus` initialisation.
///
/// - [isOnline]: proxies `ConnectionService.isConnected` (synchronous)
/// - [isConnected]: wraps `ConnectionService.onConnectionChange` with
///   `.distinct()` deduplication and debug-mode state-transition logging.
///   Logs connectivity state changes without any PHI/PII.
///
/// Usage:
/// ```dart
/// final connectivity = getIt<ConnectivityService>();
/// if (!connectivity.isOnline) return Left(const NetworkFailure());
/// ```
@LazySingleton(as: ConnectivityService)
class ConnectivityServiceImpl implements ConnectivityService {
  @override
  bool get isOnline => ConnectionService.isConnected;

  @override
  Stream<bool> get isConnected =>
      ConnectionService.onConnectionChange.distinct().map((online) {
        if (kDebugMode) {
          debugPrint('[CONNECTIVITY] state→${online ? "online" : "offline"}');
        }
        return online;
      });
}
