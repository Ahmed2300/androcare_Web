import 'dart:async';

import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/web_video_call_screen.dart';
import 'package:elajtech/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart';
import 'package:flutter/material.dart';

/// راوتر الإنتاج الويبي — يُبنى فقط على المتصفح (تصدير مشروط):
/// يعرض غطاء الرنين كـ OverlayEntry ويدفع WebVideoCallScreen.
class ProductionWebCallRouter implements WebCallRouter {
  ProductionWebCallRouter({
    required this.navigatorKey,
    required this.coordinator,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final WebCallCoordinator coordinator;
  OverlayEntry? _ringEntry;
  Map<String, dynamic>? _pendingRingData;

  @override
  void showRing({required Map<String, dynamic> callData}) {
    if (_ringEntry != null && _ringEntry!.mounted) {
      _pendingRingData = callData;
      return;
    }
    dismissRing();
    _pendingRingData = callData;
    _tryInsertRing();
  }

  /// المسار البارد (فتح رابط إشعار) يقلع المنسق من initState قبل بناء
  /// الـNavigator — إعادة محاولة نصف-ثانية حتى 20 ثانية: بعدها إشعار SW
  /// هو الصمام الأخير.
  ///
  /// ⚠️ البحث عن الـOverlay عبر Overlay.of(navigatorContext) يرمي حتماً:
  /// الـOverlay الجذري ابن الـNavigator وليس سلفه (أثبتته الجولة الحية
  /// 2026-09-21 بأثر Stack غير مصغّر) — الإدخال عبر navigator.overlay مباشرة.
  void _tryInsertRing({int attempt = 0}) {
    final data = _pendingRingData;
    if (data == null) return;
    final navigator = navigatorKey.currentState;
    final overlay = navigator?.overlay;
    if (navigator == null || overlay == null) {
      if (attempt < 40 && _ringEntry == null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (_pendingRingData != null && _ringEntry == null) {
            _tryInsertRing(attempt: attempt + 1);
          }
        });
      }
      return;
    }
    _ringEntry = OverlayEntry(
      builder: (_) =>
          WebCallRingOverlay(callData: data, coordinator: coordinator),
    );
    overlay.insert(_ringEntry!);
  }

  @override
  void openCallScreen({
    required String appointmentId,
    String? initialToken,
    String? initialChannel,
    int? initialUid,
  }) {
    dismissRing();
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => WebVideoCallScreen(
            appointmentId: appointmentId,
            initialToken: initialToken,
            initialChannel: initialChannel,
            initialUid: initialUid,
          ),
        ),
      ),
    );
  }

  @override
  void dismissRing() {
    _pendingRingData = null; // يوقف حلقة إعادة المحاولة فوراً
    try {
      if (_ringEntry != null && _ringEntry!.mounted) {
        _ringEntry!.remove();
      }
    } on Object catch (_) {}
    _ringEntry = null;
  }

  @override
  void showCallError(String message) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }
}

WebCallRouter createProductionRouter({
  required GlobalKey<NavigatorState> navigatorKey,
  required WebCallCoordinator coordinator,
}) =>
    ProductionWebCallRouter(navigatorKey: navigatorKey, coordinator: coordinator);
