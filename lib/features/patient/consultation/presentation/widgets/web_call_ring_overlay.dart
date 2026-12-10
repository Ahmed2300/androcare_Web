import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:flutter/material.dart';

/// غطاء رنين المكالمة الواردة الويبي — مقفل حتى قرار المستخدم أو حالة نهائية.
/// حكم البقاء عبر isTerminalCallStatus فقط (T5): 'ringing' — التي يكتبها جهاز
/// الموبايل بمجرد ظهور CallKit (fcm_service.dart:139/:596) — لا تُخفي الغطاء
/// وإلا اختفى الرنين الويبي فوراً لأي مريض يملك التطبيق والمتصفح معاً (P0-1 جولة 2).
class WebCallRingOverlay extends StatefulWidget {
  const WebCallRingOverlay({
    required this.callData,
    required this.coordinator,
    super.key,
  });

  final Map<String, dynamic> callData;
  final WebCallCoordinator coordinator;

  @override
  State<WebCallRingOverlay> createState() => _WebCallRingOverlayState();
}

class _WebCallRingOverlayState extends State<WebCallRingOverlay>
    with SingleTickerProviderStateMixin {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  AnimationController? _pulse;
  Timer? _ringTimeoutTimer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    unawaited(pulse.repeat(reverse: true));
    _pulse = pulse;

    _ringTimeoutTimer = Timer(const Duration(seconds: 60), () {
      if (mounted) widget.coordinator.hideRing();
    });

    final appointmentId = widget.callData['appointmentId'] as String?;
    if (appointmentId == null || appointmentId.isEmpty) return;
    // أخطاء المستمع (كصلاحيات ما قبل حسم المصادقة) لا تُخفي الغطاء —
    // إشعار missed_call من الخادم هو الصمام الأخير.
    _sub = getIt<FirebaseFirestore>()
        .collection('appointments')
        .doc(appointmentId)
        .snapshots()
        .listen(
      (snap) {
        if (snap.metadata.isFromCache) return;
        final data = snap.data();
        if (data != null) {
          final callStatus = data['callStatus'] as String?;
          final status = data['status'] as String?;
          final callSessionActive = data['callSessionActive'] as bool?;
          // 1. إذا تم قبول المكالمة من جهاز آخر
          final isAnsweredElsewhere = callStatus == 'patient_answered' ||
              callStatus == 'in_progress' ||
              status == 'in_progress';

          // 2. إذا انتهت المكالمة أو أُلغيت صراحة على الخادم
          final isExplicitlyTerminated = isTerminalCallStatus(callStatus) ||
              isTerminalCallStatus(status) ||
              status == 'cancelled' ||
              status == 'completed';

          // 3. إذا تم إغلاق الجلسة ولم تعد في حالة رنين أو اتصال
          final isSessionDeactivated = callSessionActive == false &&
              status != 'calling' &&
              callStatus != 'calling' &&
              callStatus != 'ringing';

          if (isAnsweredElsewhere || isExplicitlyTerminated || isSessionDeactivated) {
            widget.coordinator.hideRing();
          }
        }
      },
      onError: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final caller = widget.callData['callerName'] as String? ?? 'طبيبك';
    return Material(
      color: Colors.black.withValues(alpha: 0.92),
      child: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FadeTransition(
                opacity: _pulse != null
                    ? Tween<double>(begin: 0.6, end: 1).animate(_pulse!)
                    : const AlwaysStoppedAnimation(1),
                child: CircleAvatar(
                  radius: 56,
                  child: Text(
                    caller.isNotEmpty ? caller.substring(0, 1) : 'د',
                    style: const TextStyle(fontSize: 40),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'مكالمة واردة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                caller,
                style: const TextStyle(color: Colors.white70, fontSize: 18),
              ),
              const SizedBox(height: 48),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    key: const Key('web-ring-decline'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade700,
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            // حرس دخول متزامن: البناء لا يتغير بين نقرتين سريعتين
                            // فتبقى الـonPressed القديمة حية (مراجعة F2)
                            if (_busy) return;
                            setState(() => _busy = true);
                            await widget.coordinator
                                .declineCall(widget.callData);
                          },
                    icon: const Icon(Icons.call_end),
                    label: const Text('رفض'),
                  ),
                  const SizedBox(width: 40),
                  ElevatedButton.icon(
                    key: const Key('web-ring-accept'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                    ),
                    onPressed: _busy
                        ? null
                        : () async {
                            if (_busy) return;
                            setState(() => _busy = true);
                            try {
                              await widget.coordinator
                                  .acceptCall(widget.callData);
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    icon: const Icon(Icons.videocam),
                    label: const Text('قبول'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ringTimeoutTimer?.cancel();
    unawaited(_sub?.cancel());
    _pulse?.dispose();
    super.dispose();
  }
}
