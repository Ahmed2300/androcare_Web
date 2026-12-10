import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/call_end_decision_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:elajtech/core/config/agora_config.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/responsive/responsive_layout.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:web/web.dart' as web;

/// شاشة مكالمة ويب المريض — مستقلة عن شاشة الموبايل عمداً (قرار D4):
/// فيديو عبر HtmlElementView (حاويات div يشغلها Agora Web SDK).
class WebVideoCallScreen extends StatefulWidget {
  const WebVideoCallScreen({
    required this.appointmentId,
    this.engine,
    this.session,
    this.initialToken,
    this.initialChannel,
    this.initialUid,
    this.isDoctor = false,
    this.isTestCall = false,
    super.key,
  });

  final String appointmentId;
  final WebCallEngine? engine; // حقن الاختبار
  final WebCallSession? session;
  final String? initialToken;
  final String? initialChannel;
  final int? initialUid;
  final bool isDoctor;
  final bool isTestCall;

  @override
  State<WebVideoCallScreen> createState() => _WebVideoCallScreenState();
}

class _WebVideoCallScreenState extends State<WebVideoCallScreen> {
  WebCallEngine? _engineInstance;
  WebCallSession? _sessionInstance;

  WebCallEngine get _engine =>
      _engineInstance ??= widget.engine ?? createWebCallEngine();
  WebCallSession get _session =>
      _sessionInstance ??= widget.session ?? WebCallSession();
  StreamSubscription<WebCallEngineEvent>? _engineSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _apptSub;
  Timer? _durationTimer;
  String? _channelName;
  int? _uid;
  int? _remoteUid;
  final Set<int> _registeredRemoteViews = <int>{};
  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isEnding = false;
  String?
      _startError; // فشل الانضمام — حالة واضحة بدل شاشة انتظار أبدية (P1-1 جولة 2)
  bool _mediaFailure = false; // مصدر الخطأ مسارات الوسائط لا الانضمام (F3)
  bool _hasFailedInitialJoin = false;
  Duration _elapsed = Duration.zero;
  Timer? _remoteDisconnectTimer;
  int _remoteDisconnectSeconds = 0;
  web.EventListener? _beforeUnloadHandler;

  static const _localViewType = 'agora-web-local';
  static bool _localViewRegistered = false;
  static _WebVideoCallScreenState? _activeState;
  web.HTMLDivElement? _localContainerElement;
  final Map<int, web.HTMLDivElement> _remoteContainerElements = {};
  bool get _isTestInjected => widget.engine != null && widget.session != null;

  @override
  void initState() {
    super.initState();
    _activeState = this;
    // تفعيل وضع الشاشة الكاملة على الويب لكسر قيود ResponsiveWebWrapper
    ResponsiveWebWrapper.fullBleed.value = true;

    // حماية من التحديث العرضي للصفحة أو إغلاق التبويب أثناء المكالمة
    _beforeUnloadHandler = ((web.BeforeUnloadEvent e) {
      if (!_isEnding) {
        e
          ..preventDefault()
          ..returnValue = '';
      }
    }).toJS;
    web.window.addEventListener('beforeunload', _beforeUnloadHandler);

    if (getIt.isRegistered<WebCallCoordinator>()) {
      getIt<WebCallCoordinator>().setActiveCall(widget.appointmentId, isOutgoing: widget.isDoctor);
    }
    _engineInstance = widget.engine ?? createWebCallEngine();
    _sessionInstance = widget.session ??
        WebCallSession(
          expectedChannelName: widget.initialChannel,
        );
    if (!_localViewRegistered) {
      ui_web.platformViewRegistry.registerViewFactory(
        _localViewType,
        (int viewId) {
          final state = _activeState;
          final div = state?._createStyledVideoContainer(
                _localViewType,
                isLocalPip: true,
              ) ??
              _createStaticStyledVideoContainer(
                _localViewType,
                isLocalPip: true,
              );
          state?._onLocalViewCreated(div);
          return div;
        },
      );
      _localViewRegistered = true;
    }
    if (!_isTestInjected) {
      unawaited(_start());
    } else {
      _engineSub = _engine.events.listen(_onEngineEvent);
    }
  }

  static web.HTMLDivElement _createStaticStyledVideoContainer(
    String id, {
    bool isLocalPip = false,
  }) {
    final div = web.HTMLDivElement()
      ..id = id
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.position = 'absolute'
      ..style.top = '0'
      ..style.left = '0'
      ..style.right = '0'
      ..style.bottom = '0'
      ..style.overflow = 'hidden'
      ..style.backgroundColor = isLocalPip ? '#1A1A1A' : '#000000'
      ..style.direction = 'ltr';

    if (isLocalPip) {
      div
        ..style.borderRadius = '12px'
        ..style.border = '1.5px solid rgba(255, 255, 255, 0.24)'
        ..style.boxShadow = '0 6px 20px rgba(0, 0, 0, 0.5)';
    } else {
      final style = web.HTMLStyleElement()
        ..textContent = '''
          #$id video, #$id div video, .agora_video_player video {
            object-fit: contain !important;
            background-color: #000000 !important;
          }
        ''';
      div.appendChild(style);
    }
    return div;
  }

  web.HTMLDivElement _createStyledVideoContainer(
    String id, {
    int? uid,
    bool isLocalPip = false,
  }) {
    final div = _createStaticStyledVideoContainer(id, isLocalPip: isLocalPip);
    if (uid != null) {
      _remoteContainerElements[uid] = div;
    } else {
      _localContainerElement = div;
    }
    return div;
  }

  void _onLocalViewCreated(web.HTMLDivElement div) {
    _localContainerElement = div;
    unawaited(_engine.playLocalVideo(container: div));
  }

  Future<void> _start() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) unawaited(Navigator.of(context).maybePop());
      return;
    }
    // الاشتراك بأحداث المحرك قبل الانضمام حتى لا يضيع نشر بعيد مبكر
    _engineSub ??= _engine.events.listen(_onEngineEvent);
    try {
      if (widget.initialToken != null &&
          widget.initialChannel != null &&
          widget.initialUid != null &&
          !_hasFailedInitialJoin) {
        // الطبيب أو مريض لديه بيانات الاعتماد مسبقاً
        _channelName = widget.initialChannel;
        _session.expectedChannelName ??= _channelName;
        _uid = widget.initialUid;
        await _engine.join(
          appId: AgoraConfig.appId,
          token: widget.initialToken!,
          channel: widget.initialChannel!,
          uid: widget.initialUid!,
        );
      } else {
        // patientJoinCall استُدعي مرة في غطاء الرنين (T6) ويُستدعى هنا ثانية —
        // مقصود وآمن: الخادم يولّد توكناً وuid جديدين كل استدعاء (:2315-2356).
        final join = await getIt<VideoConsultationService>().patientJoinCall(
          appointmentId: widget.appointmentId,
          patientId: user.uid,
        );
        _channelName = join.channelName;
        _session.expectedChannelName ??= _channelName;
        _uid = join.uid;
        await _engine.join(
          appId: AgoraConfig.appId,
          token: join.agoraToken,
          channel: join.channelName,
          uid: join.uid,
        );
      }
    } on Object catch (e) {
      _hasFailedInitialJoin = true;
      debugPrint('❌ [WebVideoCallScreen] start failed: $e');
      web.console.error('❌ [WebVideoCallScreen] start failed: $e'.toJS);
      getIt<WebCallCoordinator>().reset();
      if (mounted) {
        final errStr = e.toString().toLowerCase();
        final isPermission = errStr.contains('permission') ||
            errStr.contains('notallowed') ||
            errStr.contains('denied') ||
            errStr.contains('notreadable') ||
            errStr.contains('devicenotfound');
        final isNotStarted = errStr.contains('failed-precondition') ||
            errStr.contains('not_found') ||
            errStr.contains('not-found') ||
            errStr.contains('لم يبدأ') ||
            errStr.contains('لا توجد جلسة') ||
            errStr.contains('no active session') ||
            errStr.contains('no longer available') ||
            errStr.contains('unavailable');
        setState(() {
          _startError = isPermission
              ? 'يرجى السماح بالوصول للكاميرا والميكروفون في المتصفح للمتابعة'
              : isNotStarted
                  ? 'لم يبدأ الطبيب المكالمة بعد — يرجى انتظار اتصال الطبيب ثم الضغط على "إعادة المحاولة"'
                  : 'تعذر الانضمام للمكالمة — يرجى الضغط على "إعادة المحاولة" بعد لحظات';
          _mediaFailure = isPermission;
        });
      }
      return;
    }
    await _enableLocalMedia();
  }

  Future<void> _playLocalWhenBuilt() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final container = _localContainerElement;
    await _engine.playLocalVideo(container: container);
  }

  /// مسارات الوسائط في catch منفصل عن الانضمام (مراجعة F3): رفض المتصفح
  /// للكاميرا/الميكروفون ليس "انتهاء للمكالمة" — رسالة صحيحة تسمح بإعادة
  /// المحاولة بعد منح الإذن.
  Future<void> _enableLocalMedia() async {
    try {
      await WidgetsBinding.instance.endOfFrame;
      await _engine.publishLocalTracks(
        localContainerId: _localViewType,
        localContainer: _localContainerElement,
      );
      await _playLocalWhenBuilt();
    } on Object catch (e) {
      debugPrint('❌ [WebVideoCallScreen] local media failed: $e');
      if (mounted) {
        setState(() {
          _startError =
              'تعذر تشغيل الكاميرا/الميكروفون — امنح المتصفح الإذن ثم أعد المحاولة';
          _mediaFailure = true;
        });
      }
      return;
    }
    unawaited(WakelockPlus.enable());
    _apptSub ??= getIt<FirebaseFirestore>()
        .collection('appointments')
        .doc(widget.appointmentId)
        .snapshots()
        .listen((snap) {
          final data = snap.data();
          if (data != null) {
            final ch = data['agoraChannelName'] as String? ?? data['channelName'] as String?;
            final activeChannel = _channelName ?? widget.initialChannel;
            if (activeChannel != null && ch != activeChannel) {
              return;
            }
          }
          _session.onAppointmentData(data);
          if (_session.phase == WebCallPhase.ended) {
            unawaited(_finish());
          }
        });
    _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
    if (mounted) {
      setState(() {
        _startError = null;
        _mediaFailure = false;
      });
    }
  }

  /// التعافي من حالة الخطأ (مراجعة D1: لم يكن هناك مسار إعادة محاولة).
  Future<void> _retryStart() async {
    if (_mediaFailure) {
      await _enableLocalMedia();
      return;
    }
    if (mounted) setState(() => _startError = null);
    _hasFailedInitialJoin = true; // تنشيط جلب بيانات اعتماد جديدة من الخادم عند الإعادة
    await _engine.leave(); // تنظيف عميل انضمام فاشل جزئياً قبل الإعادة
    await _start();
  }

  void _onEngineEvent(WebCallEngineEvent e) {
    _session.onEngineEvent(e);
    // تسجيل حاوية الفيديو البعيد يجب أن يسبق بناء HtmlElementView — هنا بالضبط.
    if (e.type == WebCallEngineEventType.remoteUserPublished &&
        e.mediaType == 'video' &&
        e.remoteUid != null) {
      final uid = e.remoteUid!;
      _remoteDisconnectTimer?.cancel();
      _remoteDisconnectSeconds = 0;
      if (_registeredRemoteViews.add(uid)) {
        ui_web.platformViewRegistry.registerViewFactory(
          'agora-remote-$uid',
          (int viewId) {
            final div =
                _createStyledVideoContainer('agora-remote-$uid', uid: uid);
            unawaited(_engine.playRemoteVideo(uid, container: div));
            return div;
          },
        );
      }
      unawaited(_playRemoteWhenBuilt(uid));
    }
    if (!mounted) return;
    setState(() {
      if (e.type == WebCallEngineEventType.remoteUserPublished &&
          e.mediaType == 'video') {
        _remoteUid = e.remoteUid;
        _remoteDisconnectSeconds = 0;
      }
      if (e.type == WebCallEngineEventType.remoteUserLeft &&
          e.remoteUid == _remoteUid) {
        _remoteUid = null;
        if (_elapsed.inSeconds > 0 && !_isEnding) {
          _startRemoteDisconnectCountdown();
        }
      }
    });
    if (e.type == WebCallEngineEventType.tokenPrivilegeWillExpire) {
      unawaited(_renewToken());
    }
    if (_session.phase == WebCallPhase.ended) unawaited(_finish());
  }

  void _startRemoteDisconnectCountdown() {
    _remoteDisconnectTimer?.cancel();
    _remoteDisconnectSeconds = 20;
    _remoteDisconnectTimer =
        Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _remoteDisconnectSeconds--;
      });
      if (_remoteDisconnectSeconds <= 0) {
        timer.cancel();
        unawaited(_finish());
      }
    });
  }

  /// play قبل وجود div الحاوية يرمي CAN_NOT_GET_ELEMENT_BY_ID ويُبتلع فيبقى
  /// الفيديو البعيد أسود أبداً (مراجعة D2) — ننتظر نهاية الإطار الذي بنى
  /// HtmlElementView (setState بالأعلى جدولَه) ونمرر الحاوية مباشرة للمحرك.
  Future<void> _playRemoteWhenBuilt(int uid) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final container = _remoteContainerElements[uid];
    await _engine.playRemoteVideo(uid, container: container);
  }

  Future<void> _renewToken() async {
    final channel = _channelName;
    final uid = _uid;
    if (channel == null || uid == null) return;
    try {
      // التوقيع الفعلي: ({appointmentId, channelName, currentUid}) → Future<String> (:436)
      final token = await getIt<VideoConsultationService>().renewAgoraToken(
        appointmentId: widget.appointmentId,
        channelName: channel,
        currentUid: uid,
      );
      await _engine.renewToken(token);
    } on Object catch (e) {
      debugPrint('⚠️ [WebVideoCallScreen] token renew failed: $e');
    }
  }

  Future<void> _finish() async {
    if (_isEnding) return;
    _isEnding = true;
    if (_beforeUnloadHandler != null) {
      web.window.removeEventListener('beforeunload', _beforeUnloadHandler);
    }
    ResponsiveWebWrapper.fullBleed.value = false;
    _durationTimer?.cancel();
    _remoteDisconnectTimer?.cancel();
    await _apptSub?.cancel();
    await _engineSub?.cancel();
    await _engine.leave();
    unawaited(WakelockPlus.disable());
    if (getIt.isRegistered<WebCallCoordinator>()) {
      getIt<WebCallCoordinator>().hideRing();
      getIt<WebCallCoordinator>().clearActiveCall(widget.appointmentId);
    }
    if (!mounted) return;

    final decision = resolveCallEndState(
      firestoreEndReason: _session.endReason,
      firestoreEndedBy: _session.endedBy,
      isCurrentUserDoctor: widget.isDoctor,
      callDuration: _elapsed,
    );

    if (widget.isDoctor) {
      if (_elapsed.inSeconds > 0) {
        Navigator.of(context).pop<Map<String, dynamic>>({
          'showCompletionDialog': true,
          'appointmentId': widget.appointmentId,
          'endReason': _session.endReason,
        });
        return;
      }

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(decision.title.isNotEmpty ? decision.title : 'انتهت المكالمة'),
          content: Text(decision.message.isNotEmpty ? decision.message : 'تم إنهاء الجلسة.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop<Map<String, dynamic>>({
                  'showCompletionDialog': false,
                  'appointmentId': widget.appointmentId,
                  'endReason': _session.endReason,
                });
              },
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
      return;
    }

    final dialogTitle = decision.title.isNotEmpty ? decision.title : 'انتهت المكالمة';
    var dialogContent = decision.message.isNotEmpty ? decision.message : 'تم إنهاء الجلسة.';
    if (_elapsed.inSeconds > 0 && decision.reason == CallEndReason.endedByUser) {
      dialogContent = '$dialogContent\nمدة المكالمة: ${_format(_elapsed)}';
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(dialogTitle),
        content: Text(dialogContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }

  String _format(Duration d) =>
      '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    if (_activeState == this) {
      _activeState = null;
    }
    ResponsiveWebWrapper.fullBleed.value = false;
    if (_beforeUnloadHandler != null) {
      web.window.removeEventListener('beforeunload', _beforeUnloadHandler);
    }
    _durationTimer?.cancel();
    _remoteDisconnectTimer?.cancel();
    unawaited(_apptSub?.cancel());
    unawaited(_engineSub?.cancel());
    if (getIt.isRegistered<WebCallCoordinator>()) {
      getIt<WebCallCoordinator>().hideRing();
      getIt<WebCallCoordinator>().clearActiveCall(widget.appointmentId);
    }
    final engine = _engineInstance;
    if (engine != null) {
      unawaited(engine.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_startError != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _startError!,
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () => unawaited(_retryStart()),
                      child: const Text('إعادة المحاولة'),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('رجوع'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    final phase = _session.phase;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // الفيديو البعيد أو انتظار
            if (_remoteUid != null)
              Positioned.fill(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: HtmlElementView(viewType: 'agora-remote-$_remoteUid'),
                ),
              )
            else
              Center(
                child: Text(
                  widget.isDoctor ? 'بانتظار المريض…' : 'بانتظار الطبيب…',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            // PIP محلي
            Positioned(
              top: 24,
              left: 16,
              child: SizedBox(
                width: 120,
                height: 160,
                child: _isCameraOff
                    ? Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white24,
                            width: 1.5,
                          ),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.videocam_off_rounded,
                            color: Colors.white54,
                            size: 32,
                          ),
                        ),
                      )
                    : const Directionality(
                        textDirection: TextDirection.ltr,
                        child: HtmlElementView(viewType: _localViewType),
                      ),
              ),
            ),
            // شريط الحالة
            Positioned(
              top: 12,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_phaseLabel(phase)} • ${_format(_elapsed)}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
            // غطاء إعادة الاتصال
            if (phase == WebCallPhase.reconnecting)
              const Positioned.fill(
                child: ColoredBox(
                  color: Colors.black54,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 12),
                        Text(
                          'جارٍ إعادة الاتصال… ابقَ على المكالمة',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // تنبيه انقطاع اتصال الطرف الآخر
            if (_remoteDisconnectSeconds > 0)
              Positioned(
                top: 56,
                left: 16,
                right: 16,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade900.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'انقطع اتصال الطرف الآخر... سيتم إنهاء المكالمة خلال $_remoteDisconnectSeconds ثانية',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            // التحكم
            Positioned(
              bottom: 32,
              left: 0,
              right: 0,
              child: Row(
                key: const Key('web-call-controls'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    key: const Key('web-call-mic'),
                    onPressed: () async {
                      final next = !_isMuted;
                      await _engine.setMicMuted(next);
                      if (mounted) setState(() => _isMuted = next);
                    },
                    icon: Icon(_isMuted ? Icons.mic_off : Icons.mic),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filledTonal(
                    key: const Key('web-call-cam'),
                    onPressed: () async {
                      final next = !_isCameraOff;
                      await _engine.setCameraEnabled(!next);
                      if (mounted) setState(() => _isCameraOff = next);
                    },
                    icon: Icon(
                      _isCameraOff ? Icons.videocam_off : Icons.videocam,
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filled(
                    key: const Key('web-call-end'),
                    style: IconButton.styleFrom(backgroundColor: Colors.red),
                    onPressed: () async {
                      final currentRole = widget.isDoctor ? 'doctor' : 'patient';
                      _session.setExplicitEnd(
                        endedBy: currentRole,
                        endReason: 'ended_by_user',
                      );
                      if (!_isTestInjected) {
                        await getIt<VideoConsultationService>().recordCallEndReason(
                          appointmentId: widget.appointmentId,
                          endedBy: currentRole,
                          endReason: 'ended_by_user',
                        );
                        await getIt<VideoConsultationService>().endVideoCall(
                          appointmentId: widget.appointmentId,
                          endedBy: currentRole,
                          endReason: 'ended_by_user',
                        );
                      }
                      unawaited(_finish());
                    },
                    icon: const Icon(Icons.call_end, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _phaseLabel(WebCallPhase p) => switch (p) {
        WebCallPhase.connecting => 'جارٍ الاتصال',
        WebCallPhase.joined => 'متصل',
        WebCallPhase.reconnecting => 'إعادة اتصال',
        _ => '...',
      };
}
