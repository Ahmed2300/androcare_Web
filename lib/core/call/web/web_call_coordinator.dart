import 'dart:async';

import 'package:elajtech/core/call/web/incoming_call_ring_controller.dart';
import 'package:elajtech/core/call/web/web_call_coordinator_bindings.dart';
import 'package:elajtech/core/call/web/web_call_router_factory.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// توجيه واجهة الرنين/الشاشة — مجرّد لاختبارات VM.
abstract class WebCallRouter {
  void showRing({required Map<String, dynamic> callData});
  void openCallScreen({
    required String appointmentId,
    String? initialToken,
    String? initialChannel,
    int? initialUid,
  });
  void dismissRing();
  void showCallError(String message);
}

/// يستقبل مدخلات مكالمات الويب الثلاثة (FCM أمامي، postMessage من SW،
/// رابط إقلاع ?appointment=) ويدير الرنين والقبول/الرفض.
class WebCallCoordinator {
  WebCallCoordinator({
    IncomingCallRingController? ringController,
    String? Function()? currentUserIdGetter,
  })  : _ring = ringController ?? IncomingCallRingController(),
        _currentUserIdGetter = currentUserIdGetter;

  @visibleForTesting
  WebCallCoordinator.forTest({
    required WebCallRouter router,
    IncomingCallRingController? ringController,
    String? Function()? currentUserIdGetter,
  })  : _routerOverride = router,
        _ring = ringController ?? IncomingCallRingController(),
        _currentUserIdGetter = currentUserIdGetter;

  final IncomingCallRingController _ring;
  final String? Function()? _currentUserIdGetter;
  WebCallRouter? _routerOverride;
  WebCallRouter? _productionRouter;
  String? _ringingAppointmentId;
  String? _ringingChannelName;
  String? _activeCallId;
  bool _isOutgoingCall = false;
  bool _isAccepting = false;

  String? get _currentUserId {
    if (_currentUserIdGetter != null) {
      return _currentUserIdGetter!();
    }
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } on Object catch (_) {
      return null;
    }
  }

  /// معرف الموعد النشط حالياً في شاشة المكالمة (إن وجد).
  String? get activeCallId => _activeCallId;

  /// هل المستخدم متواجد حالياً داخل شاشة مكالمة نشطة على الويب؟
  bool get isCallActive => _activeCallId != null;

  /// هل المكالمة النشطة الحالية هي مكالمة صادرة من المستخدم (مثل طبيب متصل)؟
  bool get isOutgoingCall => _isOutgoingCall;

  /// هل تجري حالياً عملية قبول مكالمة جارية لمنع تداخل الرنين؟
  bool get isAccepting => _isAccepting;

  /// تسجيل مكالمة نشطة وإخفاء أي رنين فوراً (مثلاً عند الانضمام المباشر أو بدء مكالمة).
  void setActiveCall(String appointmentId, {bool isOutgoing = false}) {
    _activeCallId = appointmentId;
    _isOutgoingCall = isOutgoing;
    hideRing();
  }

  /// إخلاء المكالمة النشطة بعد إغلاق شاشة المكالمة.
  void clearActiveCall([String? appointmentId]) {
    if (appointmentId == null || _activeCallId == appointmentId) {
      _activeCallId = null;
      _isOutgoingCall = false;
    }
    reset();
  }

  final StreamController<Map<String, dynamic>> _callEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get callEvents => _callEvents.stream;

  WebCallRouter get router => _router;

  WebCallRouter get _router {
    if (_routerOverride != null) return _routerOverride!;
    return _productionRouter ??= createProductionRouter(
      navigatorKey: getIt<GlobalKey<NavigatorState>>(),
      coordinator: this,
    );
  }

  /// فتح شاشة المكالمة مباشرة (تُستخدم لإعادة الانضمام بعد التحديث أو الدخول المباشر).
  void openCallScreen({
    required String appointmentId,
    String? initialToken,
    String? initialChannel,
    int? initialUid,
  }) {
    setActiveCall(appointmentId);
    _router.openCallScreen(
      appointmentId: appointmentId,
      initialToken: initialToken,
      initialChannel: initialChannel,
      initialUid: initialUid,
    );
  }

  /// يُستدعى مرة من CallHandlerMixin.initState عند kIsWeb.
  Future<void> start() async {
    // الراوتر الإنتاجي عبر تصدير مشروط (web_call_router_factory.dart) —
    // تنفيذه الويبي يستورد شاشة الويب (dart:ui_web) فلا يُصرَّف على VM/الجوال.
    _productionRouter ??= createProductionRouter(
      navigatorKey: getIt<GlobalKey<NavigatorState>>(),
      coordinator: this,
    );
    _routerOverride = null;
    // مدخل 3: رابط الإقلاع ?appointment=<id> (نقر إشعار الرنين/الخلفية) —
    // غطاء الرنين يتحقق من مستند الموعد نفسه قبل استمرار الرنين.
    final appt = Uri.base.queryParameters['appointment'];
    if (appt != null && appt.isNotEmpty) {
      cleanUrlAppointmentParam();
      _onIncoming(
        {'type': 'incoming_call', 'appointmentId': appt, 'fromLink': 'true'},
      );
    }
    // مدخل 2: postMessage من SW (رنين/مسح أثناء خلفية التبويب) — عبر تصدير
    // مشروط بـ dart.library.js_interop (لا يمس ترجمة الجوال/اختبارات VM).
    listenForWebCallSwMessages(handleSwMessage);
  }

  /// مدخل 1: رسالة FCM أمامية (يستدعيها FCMService فرع الويب).
  void handleFcmData(Map<String, dynamic> data) {
    try {
      switch (data['type']) {
        case 'incoming_call':
          _onIncoming(data);
        case 'call_ended':
        case 'cancel_call':
          _onDismiss(data);
        default:
          break; // missed_call وغيرها: SW يتكفل
      }
    } on Object catch (e) {
      debugPrint('⚠️ [WebCallCoordinator] handleFcmData error: $e');
    }
  }

  /// من postMessage: الشكل {kind:'call_event', data:{...}}
  void handleSwMessage(Map<String, dynamic> message) {
    final data = message['data'];
    if (data is! Map) return;
    handleFcmData(Map<String, dynamic>.from(data));
  }

  void _onIncoming(Map<String, dynamic> data) {
    final appointmentId = data['appointmentId'] as String?;
    if (appointmentId == null || appointmentId.isEmpty) return;
    if (_isAccepting) {
      debugPrint('ℹ️ [WebCallCoordinator] Suppressed incoming call $appointmentId (currently accepting)');
      return;
    }

    final incomingChannel =
        data['channelName'] as String? ?? data['agoraChannelName'] as String?;

    // الحرس 1: الطبيب أو المتصل لا يجب أبداً أن يستقبل رنيناً لمكالمته الصادرة
    final currentUserId = _currentUserId;
    final doctorId = data['doctorId'] as String?;
    final callerId = data['callerId'] as String?;
    if (currentUserId != null && (currentUserId == doctorId || currentUserId == callerId)) {
      debugPrint('ℹ️ [WebCallCoordinator] Suppressed incoming call $appointmentId: current user is the caller/doctor');
      return;
    }

    final isNewChannel = incomingChannel != null &&
        _ringingChannelName != null &&
        incomingChannel != _ringingChannelName;

    // إذا كان الموعد نفسه يرن بالفعل
    if (_ringingAppointmentId == appointmentId) {
      if (isNewChannel) {
        debugPrint(
          '🔄 [WebCallCoordinator] New channel ($incomingChannel) for appointment $appointmentId — refreshing ring',
        );
        _ringingChannelName = incomingChannel;
        unawaited(_ring.start());
        _router.showRing(callData: data);
        return;
      }
      debugPrint(
        'ℹ️ [WebCallCoordinator] Suppressed duplicate incoming call for appointment $appointmentId',
      );
      return;
    }

    // إذا كان هناك موعد آخر مختلف يرن
    if (_ringingAppointmentId != null && _ringingAppointmentId != appointmentId) {
      debugPrint(
        'ℹ️ [WebCallCoordinator] Suppressed incoming call $appointmentId (another appointment ringing: $_ringingAppointmentId)',
      );
      return;
    }

    // إذا كان المستخدم في مكالمة نشطة لموعد آخر مختلف
    if (_activeCallId != null && _activeCallId != appointmentId) {
      debugPrint(
        'ℹ️ [WebCallCoordinator] Suppressed incoming call $appointmentId (activeCall: $_activeCallId)',
      );
      return;
    }

    // الحرس 2: إذا كان المستخدم متواجداً في مكالمة صادرة نشطة لنفس الموعد لا نشغل الرنين الوارد
    if (_activeCallId == appointmentId && _isOutgoingCall) {
      debugPrint(
        'ℹ️ [WebCallCoordinator] Suppressed incoming call $appointmentId: user is the caller currently waiting in outgoing call',
      );
      return;
    }

    // إذا كانت المكالمة النشطة السابقة لنفس الموعد (لمريض)، فالطرف الآخر يعاود الاتصال (Redial)
    if (_activeCallId == appointmentId) {
      debugPrint(
        '🔄 [WebCallCoordinator] Redial for same appointment $appointmentId — resetting prior active call state',
      );
      _activeCallId = null;
    }

    _ringingAppointmentId = appointmentId;
    _ringingChannelName = incomingChannel;
    unawaited(_ring.start());
    _router.showRing(callData: data);
  }

  void _onDismiss(Map<String, dynamic> data) {
    final incomingChannel =
        data['channelName'] as String? ?? data['agoraChannelName'] as String?;
    if (incomingChannel != null &&
        _ringingChannelName != null &&
        incomingChannel != _ringingChannelName) {
      debugPrint(
        '📴 [WebCallCoordinator] Ignoring dismiss for channel $incomingChannel because active ringing channel is $_ringingChannelName',
      );
      return;
    }
    if (_ringingAppointmentId != null) {
      _ringingAppointmentId = null;
      _ringingChannelName = null;
      unawaited(_ring.stop());
      _router.dismissRing();
    }
    _callEvents.add(data);
  }

  /// من غطاء الرنين: القبول — callables موجودة، ثم فتح شاشة المكالمة.
  /// الشاشة تجلب AgoraCallData بنفسها (استدعاء ثانٍ مقصود وآمن — تحقق جولة 2
  /// Part C: functions/index.js:2315-2356 يعيد توكناً/uid جديدين ولا حارس يرفض الثاني).
  Future<void> acceptCall(Map<String, dynamic> callData) async {
    final appointmentId = callData['appointmentId'] as String?;
    if (appointmentId == null) return;
    if (_isAccepting) return;
    _isAccepting = true;
    try {
      final patientId = await _waitForAuthUid();
      if (patientId == null) {
        // المسار البارد انتهت مهلة المصادقة فيه — فشل واضح بدل no-op صامت (P0-2 جولة 2)
        hideRing();
        _router
            .showCallError('تعذر تأكيد هويتك — أعد المحاولة من إشعار المكالمة');
        return;
      }
      _ringingAppointmentId = null;
      _ringingChannelName = null;
      unawaited(_ring.stop());
      AgoraCallData? joinData;
      try {
        final service = getIt<VideoConsultationService>();
        try {
          await service.notifyPatientAnswered(appointmentId: appointmentId);
        } on Object catch (e) {
          debugPrint(
            '⚠️ [WebCallCoordinator] notifyPatientAnswered non-blocking error: $e',
          );
        }
        joinData = await service.patientJoinCall(
          appointmentId: appointmentId,
          patientId: patientId,
        );
      } on Exception catch (e) {
        // الأكثر شيوعاً: failed-precondition — المكالمة انتهت خلال مهلة القبول (40s)
        reset();
        hideRing();
        _router.showCallError('انتهت المكالمة قبل القبول');
        _callEvents.add({
          'type': 'call_ended',
          'appointmentId': appointmentId,
          'reason': 'accept_failed',
          'error': '$e',
        });
        return;
      }
      _activeCallId = appointmentId;
      _router.openCallScreen(
        appointmentId: appointmentId,
        initialToken: joinData.agoraToken,
        initialChannel: joinData.channelName,
        initialUid: joinData.uid,
      );
      _callEvents
          .add({'type': 'patient_join_ready', 'appointmentId': appointmentId});
    } finally {
      _isAccepting = false;
    }
  }

  /// انتظار الجاهزية: نقر إشعار الخلفية يقلع التطبيق بارداً وقد يسبق حسم
  /// Firebase Auth — نفس السباق الذي يعالجه الموبايل في
  /// call_handler_mixin.dart:333-342 و:413-424.
  Future<String?> _waitForAuthUid() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current != null) return current.uid;
    try {
      final user = await FirebaseAuth.instance
          .authStateChanges()
          .firstWhere((u) => u != null)
          .timeout(const Duration(seconds: 5));
      return user!.uid;
    } on TimeoutException {
      return null;
    }
  }

  /// يخفي الغطاء (يستدعيه الغطاء نفسه عند حالة نهائية من مستند الموعد).
  void hideRing() {
    if (_ringingAppointmentId != null) {
      _ringingAppointmentId = null;
      _ringingChannelName = null;
      unawaited(_ring.stop());
    }
    _router.dismissRing();
  }

  /// من غطاء الرنين: الرفض.
  Future<void> declineCall(Map<String, dynamic> callData) async {
    final appointmentId = callData['appointmentId'] as String?;
    _ringingAppointmentId = null;
    unawaited(_ring.stop());
    _router.dismissRing();
    if (appointmentId != null) {
      try {
        await getIt<VideoConsultationService>()
            .handleCallDeclined(appointmentId: appointmentId);
      } on Object catch (e) {
        debugPrint(
          '⚠️ [WebCallCoordinator] handleCallDeclined error (suppressed): $e',
        );
      }
    }
  }

  /// انتهت الشاشة — تصفير كامل.
  void reset() {
    _ringingAppointmentId = null;
    _ringingChannelName = null;
    _isAccepting = false;
    unawaited(_ring.stop());
    _router.dismissRing();
  }
}
