import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/appointment_completion_service.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/services/permission_service.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/consultation/presentation/providers/consultation_call_providers.dart';
import 'package:elajtech/core/call/call_navigator.dart';
import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/features/patient/navigation/presentation/helpers/patient_appointments_launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Adds existing VoIP and consultation call handling to an auth wrapper state.
///
/// يضيف منطق التعامل الحالي مع مكالمات VoIP والاستشارات إلى حالة مغلف المصادقة.
///
/// Usage / الاستخدام:
/// ```dart
/// class _AuthWrapperState extends ConsumerState<AuthWrapper>
///     with WidgetsBindingObserver, CallHandlerMixin<AuthWrapper> {}
/// ```
mixin CallHandlerMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T>, WidgetsBindingObserver {
  bool _isCheckingPendingCall = true;
  bool _hasPendingCall = false;
  StreamSubscription<VoIPCallEvent>? _callEventSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _appointmentStatusSubscription;
  StreamSubscription<User?>? _webAuthSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _webIncomingCallsSubscription;

  /// Optional callback used to complete an appointment after doctor confirmation.
  ///
  /// دالة اختيارية لإكمال الموعد بعد تأكيد الطبيب انتهاء الجلسة.
  ///
  /// Usage / الاستخدام:
  /// ```dart
  /// completeAppointment?.call(appointmentId: id, doctorId: doctorId);
  /// ```
  Future<CompletionResult> Function({
    required String appointmentId,
    required String doctorId,
  })?
  get completeAppointment;

  /// Whether the wrapper is still restoring pending call data before routing.
  ///
  /// يوضح ما إذا كان مغلف المصادقة لا يزال يستعيد بيانات مكالمة معلقة قبل التوجيه.
  ///
  /// Usage / الاستخدام:
  /// ```dart
  /// if (isCheckingPendingCall) return const AppLoadingScreen();
  /// ```
  bool get isCheckingPendingCall => _isCheckingPendingCall;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkPendingCall());

    if (kIsWeb) {
      unawaited(getIt<WebCallCoordinator>().start());
      _listenToAuthForWebCalls();
    } else {
      // Subscribe to warm-start call acceptance events.
      // When the user accepts from the native CallKit/ConnectionService screen
      // while the app is backgrounded, _joinPendingCall() handles navigation.
      _callEventSubscription = getIt<VoIPCallService>().callEventStream.listen(
        _onVoIPCallEvent,
      );

      // If a call is already ringing on startup, subscribe to status updates.
      if (getIt<VoIPCallService>().isIncomingCallRinging) {
        _subscribeToAppointmentStatus();
      }

      // 🛡️ التحقق من أذونات المكالمات عند تشغيل التطبيق
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(PermissionsService.checkAndRequestPermissions(context));
      });
    }
  }

  void _listenToAuthForWebCalls() {
    if (!kIsWeb) return;
    final current = FirebaseAuth.instance.currentUser;
    if (current != null) {
      _initWebIncomingCallListener(current.uid);
    }
    _webAuthSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _initWebIncomingCallListener(user.uid);
      } else {
        unawaited(_webIncomingCallsSubscription?.cancel());
        _webIncomingCallsSubscription = null;
      }
    });
  }

  void _initWebIncomingCallListener(String patientId) {
    if (!kIsWeb) return;
    unawaited(_webIncomingCallsSubscription?.cancel());
    _webIncomingCallsSubscription = getIt<FirebaseFirestore>()
        .collection('appointments')
        .where('patientId', isEqualTo: patientId)
        .where('callSessionActive', isEqualTo: true)
        .snapshots()
        .listen(
      (snapshot) {
        if (snapshot.metadata.isFromCache) return;
        final coordinator = getIt<WebCallCoordinator>();
        if (coordinator.isCallActive || coordinator.isAccepting) {
          return;
        }

        for (final doc in snapshot.docs) {
          final data = doc.data();
          final status = data['status'] as String?;
          final callStatus = data['callStatus'] as String?;
          final callSessionActive = data['callSessionActive'] as bool?;
          final rawStarted = data['callStartedAt'];
          final rawEnded = data['callEndedAt'];

          if (isLiveIncomingCall(
            status: status,
            callStatus: callStatus,
            callSessionActive: callSessionActive,
            rawCallStartedAt: rawStarted,
            rawCallEndedAt: rawEnded,
          )) {
            coordinator.handleFcmData({
              'type': 'incoming_call',
              'appointmentId': doc.id,
              'callerName': data['doctorName'] ?? 'طبيبك',
              'channelName': data['agoraChannelName'],
            });
            break;
          } else if (isOngoingActiveCall(
            status: status,
            callStatus: callStatus,
            callSessionActive: callSessionActive,
            rawCallStartedAt: rawStarted,
            rawCallEndedAt: rawEnded,
          )) {
            // استعادة المكالمة الجارية تلقائياً عند إعادة تحميل الصفحة أو تسجيل الدخول
            debugPrint(
              '🔄 [CallHandlerMixin] Ongoing active call detected for appt ${doc.id} on web reload — auto-rejoining...',
            );
            coordinator.openCallScreen(appointmentId: doc.id);
            break;
          }
        }
      },
      onError: (Object e) {
        debugPrint('⚠️ [CallHandlerMixin] Web Firestore call listener error: $e');
      },
    );
  }

  void _onVoIPCallEvent(VoIPCallEvent event) {
    if (event.type == VoIPCallEventType.accepted &&
        mounted &&
        !_hasPendingCall) {
      unawaited(_handleCallAccepted());
    } else if (event.type == VoIPCallEventType.incoming && mounted) {
      _subscribeToAppointmentStatus();
    } else if (event.type == VoIPCallEventType.declined ||
        event.type == VoIPCallEventType.ended ||
        event.type == VoIPCallEventType.missed) {
      _unsubscribeFromAppointmentStatus();
    }
  }

  void _subscribeToAppointmentStatus() {
    _unsubscribeFromAppointmentStatus();

    final pendingCall = getIt<VoIPCallService>().pendingCallData;
    if (pendingCall == null || pendingCall.appointmentId.isEmpty) return;

    final appointmentId = pendingCall.appointmentId;
    debugPrint('📞 [CallHandlerMixin] Subscribing to appointment status: $appointmentId');

    _appointmentStatusSubscription = getIt<FirebaseFirestore>()
        .collection('appointments')
        .doc(appointmentId)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      if (!snapshot.exists) return;

      // 🛑 CRITICAL (WhatsApp Call Engine standard):
      // Ignore initial cached snapshots! Local cache contains the PREVIOUS call status
      // (e.g. 'ended_pending_confirmation' or 'in_progress') which triggers a false dismissal.
      if (snapshot.metadata.isFromCache) {
        debugPrint('⏳ [CallHandlerMixin] Skipping cached appointment snapshot for incoming call $appointmentId');
        return;
      }

      final data = snapshot.data();
      if (data == null) return;

      final statusStr = data['status'] as String?;
      final callStatusStr = data['callStatus'] as String?;
      final channelName = data['agoraChannelName'] as String? ?? data['callSessionId'] as String?;

      // Correlate with current pending call channel if available
      final currentPending = getIt<VoIPCallService>().pendingCallData;
      if (currentPending != null && currentPending.agoraChannelName != null && channelName != null) {
        if (currentPending.agoraChannelName != channelName) {
          debugPrint('⏳ [CallHandlerMixin] Ignoring snapshot from different channel ($channelName vs ${currentPending.agoraChannelName})');
          return;
        }
      }

      // Do not dismiss if call is in calling, ringing, or active state!
      final isStillLiveOrAnswered = statusStr == 'calling' ||
          callStatusStr == 'calling' ||
          callStatusStr == 'ringing' ||
          callStatusStr == 'patient_answered' ||
          statusStr == 'in_progress' ||
          callStatusStr == 'in_progress';

      if (!isStillLiveOrAnswered) {
        final isExplicitlyTerminated = isTerminalCallStatus(callStatusStr) ||
            isTerminalCallStatus(statusStr) ||
            statusStr == 'cancelled' ||
            statusStr == 'completed';

        if (isExplicitlyTerminated) {
          debugPrint('📞 [CallHandlerMixin] Call explicitly terminated on server ($statusStr / $callStatusStr). Ending call locally.');
          unawaited(getIt<VoIPCallService>().endCallLocally());
          _unsubscribeFromAppointmentStatus();
        }
      }
    }, onError: (Object e) {
      debugPrint('⚠️ [CallHandlerMixin] Appointment status listener error: $e');
    },);
  }

  void _unsubscribeFromAppointmentStatus() {
    unawaited(_appointmentStatusSubscription?.cancel());
    _appointmentStatusSubscription = null;
  }

  /// Syncs the Riverpod provider state before navigating.
  ///
  /// `showIncomingCall()` only updates `VoIPCallService._pendingCallData` directly.
  /// The `consultationCallControllerProvider` is NOT notified, so its state is
  /// stale (null) on warm-start paths. Refreshing here ensures `_joinPendingCall`
  /// sees the correct data when the user accepts from the native ring screen.
  Future<void> _handleCallAccepted() async {
    await ref
        .read(consultationCallControllerProvider.notifier)
        .refreshPendingCall();
    if (mounted) unawaited(_joinPendingCall());
  }

  @override
  void dispose() {
    unawaited(_webAuthSubscription?.cancel());
    unawaited(_webIncomingCallsSubscription?.cancel());
    _unsubscribeFromAppointmentStatus();
    unawaited(_callEventSubscription?.cancel());
    _callEventSubscription = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkAndCleanupCalls());
    }
  }

  /// Joins a restored pending call after the current widget build completes.
  ///
  /// ينضم إلى المكالمة المعلقة المستعادة بعد انتهاء عملية بناء الواجهة الحالية.
  ///
  /// Usage / الاستخدام:
  /// ```dart
  /// joinPendingCallAfterBuild();
  /// ```
  void joinPendingCallAfterBuild() {
    if (!_hasPendingCall) return;

    // تنفيذ بعد البناء لتجنب setState أثناء build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_joinPendingCall());
      setState(() => _hasPendingCall = false);
    });
  }

  /// فحص وتنظيف المكالمات عند العودة للتطبيق
  Future<void> _checkAndCleanupCalls() async {
    // 1. تنظيف المكالمات والإشعارات
    final appointmentId = await ref
        .read(consultationCallControllerProvider.notifier)
        .cleanupOnResume();

    // Reset deduplication so a doctor retry to the same appointment is not dropped
    getIt<FCMService>().resetCallDeduplication();

    if (appointmentId != null && appointmentId.isNotEmpty && mounted) {
      final user = ref.read(authProvider).user;
      if (user == null) return;

      if (user.userType == UserType.doctor) {
        // 🛑 للطبيب: طلب تأكيد إنهاء الجلسة
        await _showDoctorSessionEndDialog(appointmentId);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تم إنهاء المكالمة. يبقى الموعد بانتظار تحديث الطبيب.',
              ),
              backgroundColor: AppColors.primary,
            ),
          );
        }
      }
    }
  }

  /// نافذة تأكيد انتهاء الجلسة للطبيب
  Future<void> _showDoctorSessionEndDialog(String appointmentId) async {
    final messenger = ScaffoldMessenger.of(context);
    final user = ref.read(authProvider).user;
    if (user == null) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var isLoading = false;
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            return AlertDialog(
              title: const Text('انتهاء الجلسة الطبية'),
              content: isLoading
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('جاري تسجيل الجلسة...'),
                      ],
                    )
                  : const Text(
                      'هل اكتملت الجلسة الطبية مع المريض؟\n\n'
                      '• نعم: سيتم تحديث حالة الموعد إلى "مكتمل".\n'
                      '• لا: سيتم إبقاء الموعد نشطاً (يمكنك العودة للمكالمة لاحقاً).',
                    ),
              actions: isLoading
                  ? []
                  : [
                      TextButton(
                        onPressed: () {
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext); // إغلاق النافذة
                          }
                        },
                        child: const Text('لا، لم تكتمل'),
                      ),
                      TextButton(
                        onPressed: () async {
                          setState(() => isLoading = true);

                          final completionAction = completeAppointment ??
                              getIt<AppointmentCompletionService>()
                                  .completeAppointment;
                          final result = await completionAction(
                            appointmentId: appointmentId,
                            doctorId: user.id,
                          );

                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(); // إغلاق النافذة بعد الانتهاء
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  result.success
                                      ? (result.message ?? 'تم تسجيل الجلسة كمكتملة')
                                      : (result.error ?? 'تعذر إكمال الموعد'),
                                ),
                                backgroundColor: result.success
                                    ? AppColors.success
                                    : AppColors.error,
                              ),
                            );
                          }
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                        ),
                        child: const Text('نعم، اكتملت'),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  /// فحص المكالمات المعلقة عند بدء التطبيق
  Future<void> _checkPendingCall() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() => _isCheckingPendingCall = false);
      }
      return;
    }

    try {
      // فحص إذا كان التطبيق فُتح من الرد على مكالمة
      await ref
          .read(consultationCallControllerProvider.notifier)
          .refreshPendingCall();
      final pendingCallData = ref
          .read(consultationCallControllerProvider)
          .pendingCallData;

      if (pendingCallData != null && pendingCallData.agoraChannelName != null) {
        debugPrint(
          '📞 [AuthWrapper] pending call restored'
          ' | appointmentId=${pendingCallData.appointmentId}'
          ' | channelName=${pendingCallData.agoraChannelName}'
          ' | hasToken=${pendingCallData.agoraToken != null}'
          ' | hasUid=${pendingCallData.agoraUid != null}',
        );
        _hasPendingCall = true;
      }
    } on Exception catch (e) {
      debugPrint('❌ Error checking pending call: $e');
    }

    if (mounted) {
      setState(() => _isCheckingPendingCall = false);
    }
  }

  /// الانضمام للمكالمة المعلقة (Agora)
  Future<void> _joinPendingCall() async {
    if (kIsWeb) return;

    // 1. Wait for auth state to finish loading.
    var authState = ref.read(authProvider);
    var waitCount = 0;
    while (authState.isLoading && waitCount < 25) {
      debugPrint('⏳ [AuthWrapper] Waiting for auth state to finish loading... ($waitCount)');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      authState = ref.read(authProvider);
      waitCount++;
    }

    // 2. Abort if user is not logged in.
    if (!authState.isAuthenticated || authState.user == null) {
      debugPrint('⚠️ [AuthWrapper] _joinPendingCall aborted: user is not authenticated or null');
      return;
    }

    // 3. Ensure we have the latest pending call data (syncing the acceptedFromCallKit flag from the background handler).
    await ref
        .read(consultationCallControllerProvider.notifier)
        .refreshPendingCall();

    final pendingCallData = ref
        .read(consultationCallControllerProvider)
        .pendingCallData;
    if (pendingCallData == null) {
      debugPrint(
        '⚠️ [AuthWrapper] _joinPendingCall aborted: no pendingCallData',
      );
      return;
    }

    debugPrint(
      '📞 [AuthWrapper] _joinPendingCall:start'
      ' | appointmentId=${pendingCallData.appointmentId}'
      ' | channelName=${pendingCallData.agoraChannelName}'
      ' | hasToken=${pendingCallData.agoraToken != null}'
      ' | hasUid=${pendingCallData.agoraUid != null}',
    );

    // agoraToken and agoraUid are intentionally not checked here: on cold start
    // they are null (removed from CallKit extra for security). The patientJoinCall()
    // fallback below fetches a fresh token and uid from the server.
    if (pendingCallData.agoraChannelName == null ||
        pendingCallData.appointmentId.isEmpty) {
      debugPrint(
        '⚠️ [AuthWrapper] _joinPendingCall aborted: pending call data incomplete'
        ' | appointmentId=${pendingCallData.appointmentId}'
        ' | channelName=${pendingCallData.agoraChannelName}'
        ' | token=${pendingCallData.agoraToken != null}'
        ' | uid=${pendingCallData.agoraUid != null}',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر استعادة المكالمة الواردة. حاول انتظار إعادة الاتصال.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    try {
      ref.read(consultationCallControllerProvider.notifier).markJoinStarted();
      debugPrint('🎥 Navigating to Agora call screen');
      debugPrint('   Channel: ${pendingCallData.agoraChannelName}');
      debugPrint('   Appointment: ${pendingCallData.appointmentId}');

      var restoredToken = pendingCallData.agoraToken;
      var restoredChannelName = pendingCallData.agoraChannelName;
      var restoredUid = pendingCallData.agoraUid;
      var hasFreshJoinAuthorization = false;
      final hasActiveNativeCall = await getIt<VoIPCallService>()
          .hasActiveCalls();
      final hasAcceptedFromCallKit = pendingCallData.acceptedFromCallKit;

      final firebaseAuth = getIt<FirebaseAuth>();
      var firebaseUser = firebaseAuth.currentUser;
      if (firebaseUser == null) {
        debugPrint('⏳ [AuthWrapper] Waiting for Firebase Auth to initialize...');
        try {
          firebaseUser = await firebaseAuth
              .authStateChanges()
              .firstWhere((user) => user != null)
              .timeout(const Duration(seconds: 5));
        } on Exception catch (e) {
          debugPrint('⚠️ [AuthWrapper] Timeout waiting for Firebase Auth: $e');
        }
      }

      final appointmentSnapshot = await getIt<FirebaseFirestore>()
          .collection('appointments')
          .doc(pendingCallData.appointmentId)
          .get();

      if (!appointmentSnapshot.exists || appointmentSnapshot.data() == null) {
        throw StateError('Appointment not found for pending call');
      }

      final appointmentData = <String, dynamic>{
        ...appointmentSnapshot.data()!,
        'id': appointmentSnapshot.id,
      };

      final statusStr = appointmentData['status'] as String?;
      final callStatusStr = appointmentData['callStatus'] as String?;
      final rawStarted = appointmentData['callStartedAt'];
      final rawEnded = appointmentData['callEndedAt'];
      final startedAt = parseCallTimestamp(rawStarted);
      final endedAt = parseCallTimestamp(rawEnded);
      final isNewerStartThanEnd = startedAt != null && (endedAt == null || startedAt.isAfter(endedAt));
      final isSessionActive = appointmentData['callSessionActive'] == true;

      final isCallTerminal = (statusStr == 'declined' ||
          statusStr == 'completed' ||
          statusStr == 'cancelled' ||
          statusStr == 'missed' ||
          callStatusStr == 'declined' ||
          callStatusStr == 'ended' ||
          callStatusStr == 'cancelled') && !isSessionActive && !isNewerStartThanEnd;

      if (isCallTerminal) {
        debugPrint('⚠️ [AuthWrapper] _joinPendingCall aborted: Call is already terminal ($statusStr / $callStatusStr).');
        if (getIt.isRegistered<VoIPCallService>()) {
          await getIt<VoIPCallService>().endAllCalls();
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                statusStr == 'declined' || callStatusStr == 'declined'
                    ? 'تم رفض المكالمة مسبقاً.'
                    : 'المكالمة انتهت مسبقاً.',
              ),
              backgroundColor: AppColors.warning,
            ),
          );
        }
        return;
      }

      final isDoctor = firebaseUser != null && firebaseUser.uid == appointmentData['doctorId'];
      final isPatient = firebaseUser != null && !isDoctor;
      
      debugPrint(
        '📞 [AuthWrapper] _joinPendingCall user snapshot'
        ' | userId=${firebaseUser?.uid}'
        ' | isPatient=$isPatient',
      );

      if (isPatient) {
        try {
          debugPrint(
            '📞 [AuthWrapper] _joinPendingCall -> notifyPatientAnswered:start'
            ' | appointmentId=${pendingCallData.appointmentId}',
          );
          await getIt<VideoConsultationService>().notifyPatientAnswered(
            appointmentId: pendingCallData.appointmentId,
          );
          debugPrint(
            '✅ [AuthWrapper] _joinPendingCall -> notifyPatientAnswered:success'
            ' | appointmentId=${pendingCallData.appointmentId}',
          );
        } on Exception catch (e) {
          debugPrint(
            '⚠️ [AuthWrapper] _joinPendingCall -> notifyPatientAnswered failed (non-blocking)'
            ' | appointmentId=${pendingCallData.appointmentId}'
            ' | error=$e',
          );
        }

        try {
          debugPrint(
            '📞 [AuthWrapper] _joinPendingCall -> patientJoinCall:start'
            ' | appointmentId=${pendingCallData.appointmentId}'
            ' | patientId=${firebaseUser.uid}',
          );
          final refreshedJoinData = await getIt<VideoConsultationService>()
              .patientJoinCall(
                appointmentId: pendingCallData.appointmentId,
                patientId: firebaseUser.uid,
              );
          restoredToken = refreshedJoinData.agoraToken;
          restoredChannelName = refreshedJoinData.channelName;
          restoredUid = refreshedJoinData.uid;
          hasFreshJoinAuthorization = true;
          debugPrint(
            '✅ [AuthWrapper] _joinPendingCall -> patientJoinCall:success'
            ' | appointmentId=${pendingCallData.appointmentId}'
            ' | channelName=$restoredChannelName'
            ' | uid=$restoredUid',
          );
        } on Exception catch (e) {
          debugPrint(
            '⚠️ [AuthWrapper] _joinPendingCall -> patientJoinCall failed, using pending payload'
            ' | appointmentId=${pendingCallData.appointmentId}'
            ' | error=$e',
          );
        }
      }

      final appointment = AppointmentModel.fromJson(appointmentData).copyWith(
        status: hasFreshJoinAuthorization ? AppointmentStatus.inProgress : null,
        agoraToken: restoredToken,
        agoraChannelName: restoredChannelName,
        agoraUid: restoredUid,
      );

      debugPrint(
        '📞 [AuthWrapper] _joinPendingCall appointment snapshot'
        ' | appointmentStatus=${appointment.status.name}'
        ' | hasFreshJoinAuthorization=$hasFreshJoinAuthorization'
        ' | hasAcceptedFromCallKit=$hasAcceptedFromCallKit'
        ' | hasActiveNativeCall=$hasActiveNativeCall'
        ' | channelName=${appointment.agoraChannelName}'
        ' | uid=${appointment.agoraUid}',
      );

      if (isPatient &&
          !shouldRestoreIncomingCall(
            appointment.status,
            hasFreshJoinAuthorization: hasFreshJoinAuthorization,
            hasAcceptedFromCallKit: hasAcceptedFromCallKit,
            hasActiveNativeCall: hasActiveNativeCall,
          )) {
        debugPrint(
          '⚠️ [AuthWrapper] _joinPendingCall navigation blocked by shouldRestoreIncomingCall'
          ' | appointmentStatus=${appointment.status.name}'
          ' | hasFreshJoinAuthorization=$hasFreshJoinAuthorization',
        );
        if (!mounted) {
          return;
        }

        await openPatientAppointmentsDeferred(context);
        return;
      }

      await getIt<CallMonitoringService>().logStructuredEvent(
        appointmentId: pendingCallData.appointmentId,
        userId: firebaseUser?.uid ?? 'system',
        eventType: 'active_call_restored',
        metadata: {
          'restoreSource': 'pending_call_payload',
          'channelName': restoredChannelName,
        },
      );

      if (!mounted) {
        return;
      }

      debugPrint(
        '🚀 [AuthWrapper] _joinPendingCall -> AgoraVideoCallScreen'
        ' | appointmentId=${appointment.id}'
        ' | channelName=${appointment.agoraChannelName}'
        ' | uid=${appointment.agoraUid}',
      );

      if (restoredToken == null || restoredChannelName == null || restoredUid == null) {
        debugPrint('⛔ [AuthWrapper] _joinPendingCall aborted: Agora credentials are null after fallback!');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تعذر الانضمام للمكالمة، يرجى المحاولة مرة أخرى لاحقاً أو التأكد من صلاحية الموعد.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }

      await navigateToCallScreen(
        context,
        appointment: appointment,
        agoraToken: restoredToken,
        agoraChannelName: restoredChannelName,
        agoraUid: restoredUid,
        firebaseAuth: getIt<FirebaseAuth>(),
      );
    } on Exception catch (e) {
      debugPrint('❌ [AuthWrapper] _joinPendingCall failed: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The call has ended.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }
}
