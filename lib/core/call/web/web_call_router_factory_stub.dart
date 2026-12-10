import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:flutter/material.dart';

/// بديل no-op للجوال/VM — لا يُبنى الراوتر الإنتاجي خارج المتصفح
/// (المنسق لا يُقلع إلا عند kIsWeb من CallHandlerMixin).
class _NoopProductionRouter implements WebCallRouter {
  @override
  void showRing({required Map<String, dynamic> callData}) {}

  @override
  void openCallScreen({
    required String appointmentId,
    String? initialToken,
    String? initialChannel,
    int? initialUid,
  }) {}

  @override
  void dismissRing() {}

  @override
  void showCallError(String message) {}
}

WebCallRouter createProductionRouter({
  required GlobalKey<NavigatorState> navigatorKey,
  required WebCallCoordinator coordinator,
}) =>
    _NoopProductionRouter();
