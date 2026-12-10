import 'dart:async';

import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/widgets/connectivity_banner.dart';
import 'package:elajtech/core/config/agora_config.dart';
import 'package:elajtech/core/constants/guard_strings.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/consultation/presentation/providers/consultation_call_providers.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/agora_service.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/core/network/connectivity_service.dart';
import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/access_denied_widget.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:elajtech/shared/widgets/feature_error_boundary.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:elajtech/core/call/call_status_utils.dart';

/// شاشة مكالمة الفيديو باستخدام Agora
///
/// المسؤوليات:
/// - عرض فيديو المستخدم المحلي والبعيد
/// - التحكم في الصوت والفيديو (كتم، تبديل الكاميرا)
/// - إنهاء المكالمة
class AgoraVideoCallScreen extends ConsumerStatefulWidget {
  AgoraVideoCallScreen({ 
    required this.appointment,
    this.isTestCall = false,
    this.firebaseAuth, // ✅ Optional for testing
    super.key,
  }) : assert( 
         appointment.agoraToken != null &&
             appointment.agoraChannelName != null &&
             appointment.agoraUid != null,
         'Agora data (token, channelName, uid) must not be null',
       );

  final AppointmentModel appointment;
  final bool isTestCall;
  final FirebaseAuth? firebaseAuth; // ✅ Inject for testing

  @override
  ConsumerState<AgoraVideoCallScreen> createState() =>
      _AgoraVideoCallScreenState();
}

class _AgoraVideoCallScreenState extends ConsumerState<AgoraVideoCallScreen> {
  static const Duration _doctorAnswerTimeout = Duration(seconds: 120);

  late final AgoraService _agoraService;

  bool _isJoined = false;
  bool _isMuted = false;
  bool _isVideoOff = false;
  int? _remoteUid;
  dynamic _txQuality;
  dynamic _rxQuality;

  String _connectionStatus = 'جاري الاتصال...';
  bool _isEndingCall = false;
  bool _didReachInProgress = false;
  bool _isRemoteUserDisconnected = false;
  bool _canPop = false;

  // ✅ NEW: Firestore subscription for real-time call status
  StreamSubscription<DocumentSnapshot>? _appointmentSub;
  String? _currentCallStatus;

  // ✅ Reconnection overlay state
  bool _isReconnecting = false;

  // ✅ Call duration tracking
  DateTime? _callStartTime;
  Timer? _callDurationTimer;
  String _callDurationText = '00:00';

  // ✅ NEW: Role detection fields
  late final bool _isDoctor;
  late final String _otherPartyName;

  StreamSubscription<AgoraEvent>? _agoraEventSub;

  // ✅ NEW: Timeout handling fields
  Timer? _timeoutTimer;
  int _retryCount = 0;
  static const int _maxRetries = 3;

  // Reconnection grace period for network-dropped remote users
  Timer? _reconnectionTimer;

  // ✅ Disconnection dialog state fields
  bool _isDisconnectionDialogShowing = false;
  BuildContext? _disconnectionDialogContext;

  // ✅ Tracks if we have synced the active session state from the server
  bool _hasSyncedActiveSession = false;

  void _showCallMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    // Keep screen awake during the call
    unawaited(WakelockPlus.enable());

    // ✅ NEW: Determine user role
    // Use injected auth for testing or default to FirebaseAuth.instance
    final auth = widget.firebaseAuth ?? FirebaseAuth.instance;
    final currentUserId = auth.currentUser?.uid;
    _isDoctor = currentUserId == widget.appointment.doctorId;
    _otherPartyName = _isDoctor
        ? widget.appointment.patientName
        : widget.appointment.doctorName;

    // Initialize AgoraService with constructor injection
    _agoraService = AgoraService(
      callMonitoringService: getIt<CallMonitoringService>(),
    );
    // Intentionally not awaited - initialization happens in background
    unawaited(_initializeAgora());

    // For patients, dismiss any active native CallKit UI/ringing when joining the call screen
    if (!_isDoctor && getIt.isRegistered<VoIPCallService>()) {
      unawaited(
        getIt<VoIPCallService>().endAllCalls().catchError((Object e) {
          if (kDebugMode) {
            debugPrint(
              '⚠️ [AgoraVideoCallScreen] Failed to end native calls on init: $e',
            );
          }
        }),
      );
    }

    // ✅ Sync call status and handle auto-exit for all roles
    _listenToAppointmentStatus();
    if (_isDoctor) {
      _startTimeoutTimer();
    }
  }

  /// ✅ Listen to appointment document for real-time status updates and auto-exit
  void _listenToAppointmentStatus() {
    final firestore = getIt.isRegistered<FirebaseFirestore>()
        ? getIt<FirebaseFirestore>()
        : FirebaseFirestore.instanceFor(
            app: Firebase.app(),
            databaseId: 'elajtech',
          );
    _appointmentSub = firestore
        .collection('appointments')
        .doc(widget.appointment.id)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
          // عزل القنوات: إذا كانت لقطة المستند تنتمي لقناة قديمة مختلفة عن قناة الجلسة الحالية، يتم تجاهلها
          final docChannel = data['agoraChannelName'] as String? ?? data['channelName'] as String?;
          final currentChannel = widget.appointment.agoraChannelName;
          if (currentChannel != null && docChannel != null && docChannel != currentChannel) {
            if (kDebugMode) {
              debugPrint('📞 [AgoraVideoCallScreen] Ignoring snapshot for stale channel: $docChannel (expected: $currentChannel)');
            }
            return;
          }

          final isSessionActive = data['callSessionActive'] as bool? ?? false;
          final appointmentStatusStr = data['status'] as String?;
          final callStatus = data['callStatus'] as String?;

          // Mark active session as synced when we see active flags from the server
          var isServerUpdate = true;
          try {
            isServerUpdate = !snapshot.metadata.isFromCache;
          } on Object catch (_) {
            isServerUpdate = true;
          }
          if (isServerUpdate) {
            if (isSessionActive) {
              _hasSyncedActiveSession = true;
            }
          }

          // التحقق النسبي الزمني بين البدء والانتهاء لتجنب لقطات الكاش القديمة
          final rawStarted = data['callStartedAt'];
          final rawEnded = data['callEndedAt'];
          final startedAt = parseCallTimestamp(rawStarted);
          final endedAt = parseCallTimestamp(rawEnded);
          final isNewerStartThanEnd = startedAt != null && endedAt != null && startedAt.isAfter(endedAt);

          // Auto-exit check
          final isDeclined = appointmentStatusStr == 'declined' || callStatus == 'declined';
          final isCancelled = appointmentStatusStr == 'cancelled' || callStatus == 'cancelled';
          final isMissed = appointmentStatusStr == 'missed' || callStatus == 'missed';
          final isTerminalStatus = appointmentStatusStr == 'completed' || 
              isCancelled ||
              isMissed ||
              isDeclined ||
              callStatus == 'ended';

          // Pop if:
          // 1. صراحة تم رفضها أو إلغاؤها أو فواتها
          // 2. أو الجلسة تمت مزامنتها مسبقاً وأصبحت الآن غير نشطة (وليس هناك بدء أحدث من الانتهاء)
          // 3. أو وصلنا تحديث خادم بحالة نهائية (مع استبعاد حالة وجود بدء جديد أحدث من الانتهاء)
          final shouldExit = isDeclined ||
              isCancelled ||
              isMissed ||
              (_hasSyncedActiveSession && !isSessionActive && !isNewerStartThanEnd) ||
              (isServerUpdate && isTerminalStatus && !isNewerStartThanEnd && !isSessionActive);

          if (shouldExit) {
            if (!_isEndingCall) {
              if (kDebugMode) {
                debugPrint('📞 [AgoraVideoCallScreen] Auto-exiting call screen. Session active: $isSessionActive, Status: $appointmentStatusStr, callStatus: $callStatus');
              }
              // Cleanly pop the call screen
              _isEndingCall = true;
              _stopCallDurationTimer();
              unawaited(_agoraService.leaveChannel());
              if (getIt.isRegistered<VoIPCallService>()) {
                unawaited(getIt<VoIPCallService>().endAllCalls());
              }
              if (mounted) {
                if (isDeclined) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _isDoctor
                            ? 'اعتذر المريض عن استقبال المكالمة حالياً. يمكنك إعادة الاتصال به خلال وقت الموعد.'
                            : 'تم إنهاء المكالمة من الطبيب.',
                      ),
                      backgroundColor: AppColors.error,
                      duration: const Duration(seconds: 5),
                    ),
                  );
                }
                setState(() => _canPop = true);
                Navigator.pop(context);
              }
            }
            return;
          }

          // Update connection status in real-time based on callStatus
          if (callStatus != null && _currentCallStatus != callStatus) {
            setState(() {
              _currentCallStatus = callStatus;
              if (_currentCallStatus == 'calling') {
                _connectionStatus = _isDoctor ? 'جاري الاتصال بالمريض...' : 'جاري الاتصال بالطبيب...';
              } else if (_currentCallStatus == 'ringing') {
                _connectionStatus = _isDoctor ? 'يرن الآن...' : 'جاري الاتصال بالطبيب...';
              } else if (_currentCallStatus == 'patient_answered') {
                _connectionStatus = 'تم الرد، جاري الاتصال...';
              }
            });
          }
        }
      }
    }, onError: (Object e) {
      if (kDebugMode) {
        debugPrint('⚠️ [AgoraVideoCallScreen] Firestore snapshot listener error: $e');
      }
    },);
  }

  /// تهيئة Agora والانضمام للقناة
  Future<void> _initializeAgora() async {
    try {
      // Initialize Agora
      await _agoraService.initialize(AgoraConfig.appId);

      // Listen to events — subscription stored for cancellation in dispose()
      _agoraEventSub = _agoraService.eventStream.listen(_handleAgoraEvent);

      // Get Agora data with null safety
      final token = widget.appointment.agoraToken;
      final channelName = widget.appointment.agoraChannelName;
      final uid = widget.appointment.agoraUid;

      // Validate data before joining
      if (token == null || channelName == null || uid == null) {
        throw Exception(
          'بيانات Agora غير مكتملة. Token: ${token != null}, Channel: ${channelName != null}, UID: ${uid != null}',
        );
      }

      // Join channel with validated data
      await _agoraService.joinChannel(
        token: token,
        channelName: channelName,
        uid: uid,
      );
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('[Agora] Init failed: ${e.runtimeType}');
      if (mounted) {
        ref.read(consultationCallControllerProvider.notifier).markJoinFailed();
        _showCallMessage('Unable to connect to the call. Please try again.');
        setState(() => _canPop = true);
        Navigator.pop(context);
      }
    }
  }

  /// معالجة أحداث Agora
  void _handleAgoraEvent(AgoraEvent event) {
    if (!mounted) return;

    switch (event.type) {
      case AgoraEventType.joinedChannel:
        ref
            .read(consultationCallControllerProvider.notifier)
            .markJoinSucceeded();
        setState(() {
          _isJoined = true;
          if (_currentCallStatus == null) {
            _connectionStatus = 'جاري الاتصال بالطرف الآخر...';
          }
          if (widget.isTestCall) {
            _didReachInProgress = true;
          }
        });
        if (kDebugMode) debugPrint('[Agora] Joined channel successfully');

      case AgoraEventType.userJoined:
        setState(() {
          _remoteUid = event.uid;
          _connectionStatus = 'متصل';
          _isReconnecting = false;
          _isRemoteUserDisconnected = false;
        });
        if (kDebugMode) debugPrint('[Agora] Remote user joined: uid=${event.uid}');
        // Cancel timeout timer when remote user joins
        _cancelTimeoutTimer();
        // Cancel reconnection timer if doctor rejoined after a network drop
        _reconnectionTimer?.cancel();
        _reconnectionTimer = null;
        // Dismiss disconnection dialog if visible
        _dismissDisconnectionDialog();
        // ✅ Start call duration timer
        _startCallDurationTimer();
        if (!_didReachInProgress) {
          _didReachInProgress = true;
          unawaited(_markCallInProgress());
        }

      case AgoraEventType.userLeft:
        if (_remoteUid == event.uid) {
          setState(() {
            _remoteUid = null;
            _isReconnecting = true;
            _isRemoteUserDisconnected = true;
            _connectionStatus = (event.isDropped ?? false)
                ? 'انقطع الاتصال. ننتظر عودة الطرف الآخر...'
                : 'المستخدم البعيد غادر الغرفة. في الانتظار...';
          });
          // Do not call _endCall() automatically anymore.
          // The session remains active until manually completed or ended.
          
          if (_isDoctor && _didReachInProgress) {
            unawaited(_showDisconnectionDialog());
          }
        }
        if (kDebugMode) {
          debugPrint('[Agora] Remote user left: uid=${event.uid} dropped=${event.isDropped}');
        }

      case AgoraEventType.leftChannel:
        if (kDebugMode) debugPrint('[Agora] Left channel');

      case AgoraEventType.localAudioMuteChanged:
        setState(() => _isMuted = event.isMuted ?? false);

      case AgoraEventType.localVideoMuteChanged:
        setState(() => _isVideoOff = event.isMuted ?? false);

      case AgoraEventType.connectionStateChanged:
        if (kDebugMode) debugPrint('[Agora] Connection state: ${event.connectionState}');
        // ✅ Reconnection overlay logic
        if (event.connectionState ==
            ConnectionStateType.connectionStateReconnecting) {
          setState(() {
            _isReconnecting = true;
            _connectionStatus = 'جاري إعادة الاتصال...';
          });
        } else if (event.connectionState ==
            ConnectionStateType.connectionStateConnected) {
          setState(() {
            _isReconnecting = false;
            _connectionStatus = _remoteUid != null ? 'متصل' : 'جاري الاتصال بالطرف الآخر...';
          });
        } else if (event.connectionState ==
            ConnectionStateType.connectionStateFailed) {
          setState(() => _isReconnecting = false);
          ref
              .read(consultationCallControllerProvider.notifier)
              .markJoinFailed();
          setState(() => _connectionStatus = 'فشل الاتصال');
          _showCallMessage('Unable to connect to the call. Please try again.');
        }

      case AgoraEventType.error:
        if (kDebugMode) debugPrint('[Agora] Error: ${event.error?.runtimeType}');
        ref.read(consultationCallControllerProvider.notifier).markJoinFailed();
        setState(() => _connectionStatus = 'خطأ في الاتصال');
        _showCallMessage('Unable to connect to the call. Please try again.');

      case AgoraEventType.cameraSwitched:
        if (kDebugMode) debugPrint('[Agora] Camera switched');

      case AgoraEventType.tokenExpired:
        // ✅ Token expired mid-call — attempt renewal before giving up
        if (kDebugMode) debugPrint('[Agora] Token expired mid-call. Attempting renewal...');
        _showCallMessage('انتهت صلاحية الجلسة. سيتم إعادة الاتصال...');
        unawaited(_renewToken());

      case AgoraEventType.tokenPrivilegeWillExpire:
        if (kDebugMode) debugPrint('[Agora] Token expiring soon. Renewing proactively...');
        unawaited(_renewToken());

      case AgoraEventType.networkQuality:
        if (mounted) {
          setState(() {
            _txQuality = event.txQuality;
            _rxQuality = event.rxQuality;
          });
        }
    }
  }

  /// تجديد التوكن عند اقتراب انتهائه
  Future<void> _renewToken() async {
    try {
      final user = ref.read(authProvider).user;
      if (user == null) return;
      
      final token = await getIt<VideoConsultationService>().renewAgoraToken(
        appointmentId: widget.appointment.id,
        channelName: widget.appointment.agoraChannelName ?? widget.appointment.callSessionId ?? '',
        currentUid: widget.appointment.agoraUid ?? 0,
      );
      
      if (token.isNotEmpty) {
        await _agoraService.renewToken(token);
      }
    } on Object catch (e) {
      if (kDebugMode) debugPrint('[Agora] Exception during token renewal: $e');
    }
  }

  /// تبديل كتم الصوت
  Future<void> _toggleMute() async {
    await _agoraService.toggleMicrophone();
  }

  /// تبديل الفيديو
  Future<void> _toggleVideo() async {
    await _agoraService.toggleCamera();
  }

  /// تبديل الكاميرا
  Future<void> _switchCamera() async {
    await _agoraService.switchCamera();
  }

  /// إعادة الاتصال / رجوع للغرفة
  Future<void> _rejoinCall() async {
    final isOnline = getIt<ConnectivityService>().isOnline;
    if (!isOnline) {
      _showCallMessage('لا يوجد اتصال بالإنترنت. يرجى التحقق من الشبكة والمحاولة مرة أخرى.');
      return;
    }

    setState(() {
      _isReconnecting = true;
      _connectionStatus = _isDoctor ? 'جاري إعادة الاتصال بالمريض...' : 'جاري إعادة الاتصال...';
    });

    try {
      await _agoraService.leaveChannel();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      _isJoined = false;

      if (_isDoctor) {
        if (kDebugMode) debugPrint('[_rejoinCall] Doctor redialing patient via startVideoCall...');
        final result = await getIt<VideoConsultationService>().startVideoCall(
          appointmentId: widget.appointment.id,
          doctorId: widget.appointment.doctorId,
          patientId: widget.appointment.patientId,
        );

        if (!result.success ||
            result.agoraToken == null ||
            result.agoraChannelName == null ||
            result.agoraUid == null) {
          throw Exception(
            result.error ?? 'تعذر إعادة الاتصال. تأكد من اتصال الإنترنت.',
          );
        }

        await _agoraService.joinChannel(
          token: result.agoraToken!,
          channelName: result.agoraChannelName!,
          uid: result.agoraUid!,
          appointmentId: widget.appointment.id,
          userId: widget.appointment.doctorId,
        );
      } else {
        if (kDebugMode) debugPrint('[_rejoinCall] Patient rejoining call...');
        try {
          final callData = await getIt<VideoConsultationService>().patientJoinCall(
            appointmentId: widget.appointment.id,
            patientId: widget.appointment.patientId,
          );
          await _agoraService.joinChannel(
            token: callData.agoraToken,
            channelName: callData.channelName,
            uid: callData.uid,
            appointmentId: widget.appointment.id,
            userId: widget.appointment.patientId,
          );
        } on Object catch (_) {
          await _initializeAgora();
        }
      }
    } on Object catch (e) {
      if (kDebugMode) debugPrint('[Agora] Error rejoining: $e');
      if (mounted) {
        setState(() {
          _isReconnecting = false;
          _connectionStatus = 'فشل إعادة الاتصال';
        });
        _showCallMessage('فشل إعادة الاتصال: ${e.toString().replaceAll('Exception: ', '')}');
      }
    }
  }

  /// إنهاء المكالمة
  Future<void> _endCall() async {
    if (_isEndingCall) return;
    _isEndingCall = true;
    var shouldShowError = false;
    String? errorMessage;

    // ✅ Capture call duration before cleanup
    final callDuration = _callStartTime != null
        ? DateTime.now().difference(_callStartTime!)
        : Duration.zero;
    _stopCallDurationTimer();

    try {
      ref.read(consultationCallControllerProvider.notifier).markCallEnded();
      await getIt<VideoConsultationService>().endVideoCall(
        appointmentId: widget.appointment.id,
      );
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('[Agora] Error ending call: ${e.runtimeType}');
      shouldShowError = true;
      errorMessage = 'تعذر إنهاء المكالمة: $e';
    } finally {
      try {
        await _agoraService.leaveChannel();
      } on Exception catch (e) {
        if (kDebugMode) debugPrint('[Agora] Error leaving channel: ${e.runtimeType}');
      }

      // Dismiss CallKit/ConnectionService notification from notification bar
      if (getIt.isRegistered<VoIPCallService>()) {
        try {
          await getIt<VoIPCallService>().endAllCalls();
        } on Exception catch (e) {
          if (kDebugMode) {
            debugPrint(
              '⚠️ [AgoraVideoCallScreen] Error dismissing CallKit notification: $e',
            );
          }
        }
      }

      if (mounted && shouldShowError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage ?? 'تعذر إنهاء المكالمة'),
            backgroundColor: AppColors.error,
          ),
        );
      }

      // ✅ Show call summary screen instead of immediate pop
      if (mounted && _didReachInProgress) {
        await _showCallSummaryDialog(callDuration);
      }

      if (mounted) {
        setState(() => _canPop = true);
        Navigator.pop<Map<String, dynamic>>(context, {
          'showCompletionDialog': _isDoctor && _didReachInProgress,
          'appointmentId': widget.appointment.id,
          'doctorId': widget.appointment.doctorId,
        });
      }

      _isEndingCall = false;
    }
  }

  Future<void> _markCallInProgress() async {
    try {
      await getIt<VideoConsultationService>().markCallInProgress(
        appointmentId: widget.appointment.id,
      );
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('[Agora] Error marking call in progress: ${e.runtimeType}');
    }
  }

  /// Start doctor-side unanswered timeout timer.
  void _startTimeoutTimer() {
    _timeoutTimer = Timer(_doctorAnswerTimeout, () {
      if (_remoteUid == null && mounted) {
        unawaited(_onTimeout());
      }
    });
  }

  /// ✅ NEW: Cancel timeout timer
  void _cancelTimeoutTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  /// ✅ NEW: Show disconnection dialog for the doctor
  Future<void> _showDisconnectionDialog() async {
    if (!mounted || _isDisconnectionDialogShowing) return;

    _isDisconnectionDialogShowing = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) {
        _disconnectionDialogContext = ctx;
        return AlertDialog(
          title: const Text(
            'انقطع الاتصال',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'لقد انقطع الاتصال مع المريض $_otherPartyName. هل تريد محاولة إعادة الاتصال أم إنهاء الجلسة؟',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () {
                _isDisconnectionDialogShowing = false;
                _disconnectionDialogContext = null;
                Navigator.of(ctx).pop();
                unawaited(_rejoinCall());
              },
              child: const Text(
                'إعادة الاتصال',
                style: TextStyle(fontSize: 16, color: AppColors.primary),
              ),
            ),
            TextButton(
              onPressed: () {
                _isDisconnectionDialogShowing = false;
                _disconnectionDialogContext = null;
                Navigator.of(ctx).pop();
                unawaited(_endCall());
              },
              child: const Text(
                'إنهاء الجلسة',
                style: TextStyle(
                  fontSize: 16,
                  color: AppColors.error,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// ✅ NEW: Automatically dismiss the disconnection dialog when patient joins/reconnects
  void _dismissDisconnectionDialog() {
    final ctx = _disconnectionDialogContext;
    if (_isDisconnectionDialogShowing && ctx != null) {
      if (Navigator.of(ctx).canPop()) {
        Navigator.of(ctx).pop();
      }
      _isDisconnectionDialogShowing = false;
      _disconnectionDialogContext = null;
    }
  }

  /// ✅ NEW: Handle timeout event
  Future<void> _onTimeout() async {
    if (kDebugMode) {
      debugPrint('[Agora] Timeout: no answer after ${_doctorAnswerTimeout.inSeconds}s');
    }
    ref.read(consultationCallControllerProvider.notifier).markJoinFailed();

    // Log timeout event to call_logs
    unawaited(_logTimeoutEvent());

    // Show timeout dialog
    if (mounted) {
      await _showTimeoutDialog();
    }
  }

  /// Log call timeout to Firestore via CallMonitoringService.
  ///
  /// Uses [CallMonitoringService.logStructuredEvent] with eventType
  /// `'call_timeout'` so timeout incidents are queryable in `call_logs`.
  Future<void> _logTimeoutEvent() async {
    try {
      if (!getIt.isRegistered<CallMonitoringService>()) return;
      final auth = widget.firebaseAuth ?? FirebaseAuth.instance;
      final userId = auth.currentUser?.uid;
      if (userId == null) return;

      await getIt<CallMonitoringService>().logStructuredEvent(
        appointmentId: widget.appointment.id,
        userId: userId,
        eventType: 'call_timeout',
        metadata: {
          'timeoutSeconds': _doctorAnswerTimeout.inSeconds,
          'retryCount': _retryCount,
          'channelName': widget.appointment.agoraChannelName,
        },
      );

      if (kDebugMode) {
        debugPrint(
          '✅ [AgoraVideoCallScreen] call_timeout logged for appointment=${widget.appointment.id}',
        );
      }
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('[AgoraVideoCallScreen] Error logging timeout: ${e.runtimeType}');
    }
  }

  /// ✅ NEW: Show timeout dialog with retry and cancel options
  Future<void> _showTimeoutDialog() async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(
          'لم يرد المريض على المكالمة',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          _retryCount >= _maxRetries
              ? 'تم الوصول للحد الأقصى من المحاولات ($_maxRetries)'
              : 'لم يتم الرد على المكالمة خلال ${_doctorAnswerTimeout.inSeconds} ثانية',
          textAlign: TextAlign.center,
        ),
        actions: [
          if (_retryCount < _maxRetries)
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(_retryCall());
              },
              child: const Text(
                'إعادة المحاولة',
                style: TextStyle(fontSize: 16),
              ),
            ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              unawaited(_endCall());
            },
            child: Text(
              'إلغاء',
              style: TextStyle(
                fontSize: 16,
                color: _retryCount >= _maxRetries
                    ? AppColors.primary
                    : AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// ✅ Retry call with exponential backoff and fresh token from Cloud Functions.
  ///
  /// On each retry:
  /// 1. Applies exponential backoff delay (2s → 4s → 8s).
  /// 2. Leaves the current Agora channel cleanly.
  /// 3. Calls [VideoConsultationService.startVideoCall] to get a fresh channel
  ///    name and token from the server — avoids reusing a stale/expired token.
  /// 4. Rejoins the new channel and restarts the answer-timeout timer.
  Future<void> _retryCall() async {
    _retryCount++;
    if (kDebugMode) debugPrint('[Agora] Retry attempt $_retryCount of $_maxRetries');

    // ── Exponential backoff: 2 s, 4 s, 8 s ───────────────────────────────
    final delaySeconds = 2 << (_retryCount - 1); // 2^retryCount
    final delay = Duration(seconds: delaySeconds);
    if (kDebugMode) debugPrint('[Agora] Waiting ${delay.inSeconds}s before retry');

    if (mounted) {
      setState(() {
        _connectionStatus = 'إعادة المحاولة خلال ${delay.inSeconds} ثانية...';
      });
    }
    await Future<void>.delayed(delay);

    // ── Leave the current (stale) channel ────────────────────────────────
    await _agoraService.leaveChannel();

    // ── Request fresh token + channel from Cloud Function ─────────────────
    if (kDebugMode) debugPrint('[_retryCall] Requesting fresh Agora credentials...');

    if (mounted) {
      setState(() => _connectionStatus = 'جاري إعادة الاتصال...');
    }

    try {
      final result = await getIt<VideoConsultationService>().startVideoCall(
        appointmentId: widget.appointment.id,
        doctorId: widget.appointment.doctorId,
        patientId: widget.appointment.patientId,
      );

      if (!result.success ||
          result.agoraToken == null ||
          result.agoraChannelName == null ||
          result.agoraUid == null) {
        throw Exception(
          'startVideoCall retry failed: ${result.error ?? "empty credentials"}',
        );
      }

      if (kDebugMode) debugPrint('[_retryCall] Fresh credentials received');

      // ── Join new channel with fresh credentials ────────────────────────
      await _agoraService.joinChannel(
        token: result.agoraToken!,
        channelName: result.agoraChannelName!,
        uid: result.agoraUid!,
        appointmentId: widget.appointment.id,
        userId: widget.appointment.doctorId,
      );

      // ── Restart answer-timeout timer ───────────────────────────────────
      _startTimeoutTimer();
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('[_retryCall] Failed to get fresh credentials: ${e.runtimeType}');
      ref.read(consultationCallControllerProvider.notifier).markJoinFailed();
      if (mounted) {
        _showCallMessage('تعذرت إعادة الاتصال. يرجى المحاولة لاحقاً.');
        setState(() => _canPop = true);
        Navigator.pop(context);
      }
    }
  }

  /// ✅ Start tracking call duration
  void _startCallDurationTimer() {
    if (_callStartTime != null) return; // Already started
    _callStartTime = DateTime.now();
    _callDurationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final elapsed = DateTime.now().difference(_callStartTime!);
      final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
      final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
      setState(() => _callDurationText = '$minutes:$seconds');
    });
  }

  /// ✅ Stop the call duration timer
  void _stopCallDurationTimer() {
    _callDurationTimer?.cancel();
    _callDurationTimer = null;
  }

  /// ✅ Show a professional call summary dialog after the call ends
  Future<void> _showCallSummaryDialog(Duration duration) async {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder: (BuildContext ctx) => Dialog(
        backgroundColor: Colors.grey[900],
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ✅ Success checkmark
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 40,
                ),
              ),
              const SizedBox(height: 20),

              // ✅ Title
              const Text(
                'تم إنهاء الاستشارة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              Text(
                'Consultation Completed',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // ✅ Duration card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      color: Colors.white.withValues(alpha: 0.7),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'مدة المكالمة: $minutes:$seconds',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ✅ Subtitle for doctor
              if (_isDoctor)
                Text(
                  'يمكنك الآن إكمال ملاحظات المريض والوصفة الطبية',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),

              if (!_isDoctor)
                Text(
                  'طبيبك يقوم الآن بإنهاء الوصفة الطبية والملاحظات',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),

              const SizedBox(height: 28),

              // ✅ Close button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'حسناً',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_appointmentSub?.cancel() ?? Future<void>.value());
    unawaited(_agoraEventSub?.cancel() ?? Future<void>.value());
    // Cancel timeout, reconnection, and duration timers
    _cancelTimeoutTimer();
    _reconnectionTimer?.cancel();
    _stopCallDurationTimer();
    _dismissDisconnectionDialog();
    // Intentionally not awaited - cleanup happens in background
    unawaited(_agoraService.dispose());
    // Dismiss native VoIP notification even if _endCall() was not reached
    // (e.g. OS back gesture, exception path, or screen pop without end button)
    if (getIt.isRegistered<VoIPCallService>()) {
      unawaited(getIt<VoIPCallService>().endAllCalls());
    }
    // Release screen awake lock
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    if (authState.isLoading) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.loading.name}');
      }
      return const AppLoadingScreen();
    }

    final user = authState.user;

    if (user == null) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.unauthenticated.name}');
      }
      return const AccessDeniedWidget();
    }

    if (!user.isActive) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.inactive.name}');
      }
      return const AccessDeniedWidget(
        message: '$kAccountDisabledAr\n$kAccountDisabledEn',
      );
    }

    if (user.userType == UserType.admin) {
      if (kDebugMode) {
        debugPrint('[GUARD] decision: ${GuardDecision.wrongRole.name}');
      }
      return const AccessDeniedWidget();
    }

    return FeatureErrorBoundary(
      screenName: 'AgoraVideoCallScreen',
      builder: (_) => PopScope(
        canPop: _canPop,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          if (_isEndingCall) return;
          
          await _endCall();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Column(
            children: [
              const ConnectivityBanner(),
            Expanded(
              child: Stack(
                children: [
                  // Remote video (full screen)
                  _remoteVideo(),

                  // ✅ Reconnection overlay (placed behind controls)
                  if (_isReconnecting)
                    _reconnectionOverlay(),

                  // Local video (small preview)
                  Positioned(
                    top: 40,
                    right: 16,
                    child: _localVideoPreview(),
                  ),

                  // Connection status + duration
                  if (_remoteUid != null)
                    Positioned(
                      top: 40,
                      left: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _connectionStatusWidget(),
                          const SizedBox(height: 8),
                          _callDurationWidget(),
                        ],
                      ),
                    ),

                  // Appointment info
                  if (_remoteUid != null)
                    Positioned(
                      top: 100,
                      left: 16,
                      right: 100,
                      child: _appointmentInfo(),
                    ),

                  // Controls at bottom
                  Positioned(
                    bottom: 40,
                    left: 0,
                    right: 0,
                    child: _controlButtons(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  /// ✅ Reconnection overlay — displayed when the connection drops temporarily
  Widget _reconnectionOverlay() => ColoredBox(
    color: Colors.black.withValues(alpha: 0.75),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Pulsing spinner
          const SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              color: AppColors.warning,
              strokeWidth: 4,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'جاري إعادة الاتصال...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'يرجى البقاء على الخط',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Reconnecting... please stay on the line',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 13,
            ),
          ),
        ],
      ),
    ),
  );

  /// ✅ Call duration display widget
  Widget _callDurationWidget() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.fiber_manual_record, color: Colors.red, size: 10),
        const SizedBox(width: 6),
        Text(
          _callDurationText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );

  /// فيديو المستخدم البعيد (ملء الشاشة)
  Widget _remoteVideo() {
    if (_remoteUid == null) {
      // ✅ Premium WhatsApp-like Waiting Room UI with pulse animation
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF0F2027),
                Color(0xFF203A43),
                Color(0xFF2C5364),
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                // Top Header info like WhatsApp
                Positioned(
                  top: 40,
                  left: 24,
                  right: 24,
                  child: Column(
                    children: [
                      Icon(
                        Icons.security,
                        color: Colors.white.withValues(alpha: 0.4),
                        size: 18,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'اتصال استشارة آمن ومفرط التشفير',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        _otherPartyName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _getWaitingMessage(),
                        style: TextStyle(
                          color: _currentCallStatus == 'ringing'
                              ? Colors.greenAccent
                              : Colors.white.withValues(alpha: 0.7),
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),

                // Center Pulsing Avatar
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 80),
                      _PulsingAvatar(
                        name: _otherPartyName,
                      ),
                    ],
                  ),
                ),

                // Bottom description
                Positioned(
                  bottom: 120,
                  left: 32,
                  right: 32,
                  child: Text(
                    _isDoctor
                        ? 'في انتظار قبول $_otherPartyName للمكالمة للانضمام للاستشارة...'
                        : 'يرجى الانتظار حتى يقوم الطبيب ببدء الجلسة الطبية...',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Safe check for engine
    final engine = _agoraService.engine;
    if (engine == null) {
      return const Center(
        child: Text(
          'جاري تهيئة المحرك...',
          style: TextStyle(color: Colors.white),
        ),
      );
    }

    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: _remoteUid),
        connection: RtcConnection(
          channelId: widget.appointment.agoraChannelName ?? '',
        ),
      ),
    );
  }

  /// معاينة الفيديو المحلي (صغيرة)
  Widget _localVideoPreview() {
    final engine = _agoraService.engine;

    return Container(
      width: 120,
      height: 160,
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: _isVideoOff || engine == null
            ? const Center(
                child: Icon(
                  Icons.videocam_off,
                  color: Colors.white,
                  size: 40,
                ),
              )
            : AgoraVideoView(
                controller: VideoViewController(
                  rtcEngine: engine,
                  canvas: const VideoCanvas(uid: 0),
                ),
              ),
      ),
    );
  }

  /// حالة الاتصال
  Widget _connectionStatusWidget() {
    // ✅ Determine the best quality indicator (use the worse of tx/rx)
    final effectiveQuality = _getEffectiveNetworkQuality();
    final statusColor = _isReconnecting
        ? AppColors.warning
        : _isJoined
            ? (effectiveQuality != null && effectiveQuality >= 4
                ? AppColors.error
                : effectiveQuality != null && effectiveQuality == 3
                    ? AppColors.warning
                    : AppColors.success)
            : AppColors.warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: statusColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (effectiveQuality != null && effectiveQuality != 0) ...[
            _buildNetworkBars(effectiveQuality),
            const SizedBox(width: 8),
          ] else ...[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            _connectionStatus,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// ✅ Compute the effective network quality from tx and rx
  /// Returns the worst (highest number) of the two, or null if both are absent.
  int? _getEffectiveNetworkQuality() {
    final tx = (_txQuality is int) ? _txQuality as int : null;
    final rx = (_rxQuality is int) ? _rxQuality as int : null;
    if (tx == null && rx == null) return null;
    if (tx == null) return rx;
    if (rx == null) return tx;
    return tx > rx ? tx : rx;
  }

  /// ✅ Get waiting message based on real-time `callStatus` and user role
  String _getWaitingMessage() {
    if (_isDoctor) {
      if (_currentCallStatus == 'calling') {
        return 'جاري الاتصال بالمريض...';
      } else if (_currentCallStatus == 'ringing') {
        return 'يرن الآن...';
      } else if (_currentCallStatus == 'patient_answered') {
        return 'تم الرد، جاري الاتصال...';
      }
      return 'جاري الاتصال بالمريض...';
    } else {
      if (_currentCallStatus == 'calling') {
        return 'جاري الاتصال بالطبيب...';
      } else if (_currentCallStatus == 'ringing') {
        return 'يرن الهاتف...';
      } else if (_currentCallStatus == 'patient_answered') {
        return 'جاري الاتصال...';
      }
      return 'جاري الاتصال بالطبيب...';
    }
  }

  /// واجهة بناء أشرطة جودة الشبكة
  Widget _buildNetworkBars(int quality) {
    var activeBars = 4;
    var barColor = Colors.green;

    // Agora quality: 1=Excellent, 2=Good, 3=Poor, 4=Bad, 5=VBad, 6=Down
    if (quality <= 2) {
      activeBars = 4;
      barColor = Colors.green;
    } else if (quality == 3) {
      activeBars = 3;
      barColor = Colors.orange;
    } else if (quality == 4) {
      activeBars = 2;
      barColor = Colors.deepOrange;
    } else {
      activeBars = 1;
      barColor = Colors.red;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (index) {
        return Container(
          margin: const EdgeInsets.only(right: 2),
          width: 3,
          height: 6.0 + (index * 2),
          decoration: BoxDecoration(
            color: index < activeBars ? barColor : Colors.white.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(1),
          ),
        );
      }),
    );
  }

  /// معلومات الموعد — يعرض الطرف الآخر في المكالمة بحسب دور المستخدم.
  ///
  /// الطبيب يرى: "المريض: [اسم المريض]"
  /// المريض يرى: "الطبيب: [اسم الطبيب]"
  Widget _appointmentInfo() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _isDoctor ? 'المريض' : 'الطبيب',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _otherPartyName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.appointment.specialization,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );

  /// أزرار التحكم
  Widget _controlButtons() {
    if (_isRemoteUserDisconnected && _remoteUid == null) {
      return _buildDisconnectedControls();
    }

    return Container(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // Mute button
        _controlButton(
          icon: _isMuted ? Icons.mic_off : Icons.mic,
          label: _isMuted ? 'إلغاء الكتم' : 'كتم',
          color: _isMuted ? AppColors.error : Colors.white,
          onPressed: () => unawaited(_toggleMute()),
        ),

        // Video button
        _controlButton(
          icon: _isVideoOff ? Icons.videocam_off : Icons.videocam,
          label: _isVideoOff ? 'تشغيل الفيديو' : 'إيقاف الفيديو',
          color: _isVideoOff ? AppColors.error : Colors.white,
          onPressed: () => unawaited(_toggleVideo()),
        ),

        // Switch camera button
        _controlButton(
          icon: Icons.flip_camera_ios,
          label: 'تبديل الكاميرا',
          color: Colors.white,
          onPressed: () => unawaited(_switchCamera()),
        ),

        // End call button
        _controlButton(
          icon: Icons.call_end,
          label: 'إنهاء',
          color: AppColors.error,
          backgroundColor: Colors.white,
          onPressed: () => unawaited(_endCall()),
        ),
      ],
    ),
  );
  }

  Widget _buildPersistentStateBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: const EdgeInsets.only(bottom: 16, left: 16, right: 16),
      decoration: BoxDecoration(
        color: Colors.orange.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade300),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isDoctor
                  ? 'انقطع الاتصال بالمريض. يرجى البقاء أو إعادة الاتصال.'
                  : 'في انتظار الطبيب... يرجى البقاء في الغرفة.',
              style: const TextStyle(
                color: Colors.deepOrange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisconnectedControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildPersistentStateBanner(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: _rejoinCall,
              icon: const Icon(Icons.refresh),
              label: Text(_isDoctor ? 'إعادة الاتصال' : 'رجوع للغرفة'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
            const SizedBox(width: 16),
            if (_isDoctor)
              ElevatedButton.icon(
                onPressed: () => unawaited(_endCall()),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('إنهاء الجلسة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              )
            else
              IconButton(
                onPressed: () => unawaited(_endCall()),
                icon: const Icon(Icons.call_end, color: Colors.white),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.error,
                  padding: const EdgeInsets.all(12),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// زر تحكم واحد
  Widget _controlButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
    Color? backgroundColor,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          // Migrated from withOpacity() to withValues(alpha:) - Flutter 3.27+ API
          color: backgroundColor ?? Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        child: IconButton(
          icon: Icon(icon, color: color),
          onPressed: onPressed,
          iconSize: 28,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
        ),
      ),
    ],
  );
}

/// ✅ Pulsing avatar widget for the waiting room
///
/// Displays the other party's initials inside a circle
/// with a smooth pulsing scale animation to indicate "ringing".
class _PulsingAvatar extends StatefulWidget {
  const _PulsingAvatar({required this.name});

  final String name;

  @override
  State<_PulsingAvatar> createState() => _PulsingAvatarState();
}

class _PulsingAvatarState extends State<_PulsingAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    unawaited(_controller.repeat(reverse: true));

    _scaleAnimation = Tween<double>(begin: 1, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    _opacityAnimation = Tween<double>(begin: 0.3, end: 0.08).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0].isNotEmpty ? parts[0][0] : '?';
    return '${parts[0][0]}${parts[1][0]}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            // Outer pulsing ring
            Transform.scale(
              scale: _scaleAnimation.value * 1.4,
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(
                    alpha: _opacityAnimation.value,
                  ),
                ),
              ),
            ),
            // Inner pulsing ring
            Transform.scale(
              scale: _scaleAnimation.value * 1.15,
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(
                    alpha: _opacityAnimation.value * 1.5,
                  ),
                ),
              ),
            ),
            // Avatar
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.15),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: Center(
                child: Text(
                  _getInitials(widget.name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
