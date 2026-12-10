/// واجهة محرك مكالمات الويب (Agora Web SDK عبر js_interop) — التصدير المشروط
/// بـ dart.library.js_interop (نمط ring_tone_player.dart) يسمح لأنواع الأحداث
/// النقية هنا (WebCallEngineEvent/WebCallEngineEventType) بالبقاء قابلة للاستيراد
/// من اختبارات VM (WebCallSession) رغم أن التنفيذ الفعلي ويبي بالكامل.
library;

export 'web_call_engine_stub.dart'
    if (dart.library.js_interop) 'web_call_engine_web.dart'
    show createWebCallEngine;

/// إصدار Agora Web SDK مثبّت عمداً — لترقيته تحقق من release notes وحدّث هنا فقط.
const String kAgoraWebSdkUrl =
    'https://download.agora.io/sdk/release/AgoraRTC_N-4.24.8.js';

enum WebCallEngineEventType {
  joined,
  remoteUserPublished,
  remoteUserLeft,
  connectionStateChanged,
  tokenPrivilegeWillExpire,
  error,
}

class WebCallEngineEvent {
  const WebCallEngineEvent({
    required this.type,
    this.remoteUid,
    this.connectionState,
    this.mediaType,
    this.error,
  });

  final WebCallEngineEventType type;
  final int? remoteUid;
  final String? connectionState;
  final String? mediaType;
  final Object? error;
}

abstract class WebCallEngine {
  Stream<WebCallEngineEvent> get events;
  String get connectionState;
  Future<void> ensureSdkLoaded();
  Future<void> join({
    required String appId,
    required String token,
    required String channel,
    required int uid,
  });
  Future<void> publishLocalTracks({
    required String localContainerId,
    Object? localContainer,
  });

  /// تشغيل فيديو الطرف البعيد في حاويته — يُستدعى من الشاشة بعد أن يُبنى
  /// عنصر الـDOM فعلاً أو بتمرير الحاوية مباشرة.
  Future<void> playRemoteVideo(int uid, {Object? container});

  /// تشغيل فيديو الكاميرا المحلية في حاويتها — يُستدعى عند بناء عنصر الـDOM
  /// أو بعد إنشاء المسارات لضمان ظهور الكاميرا في نافذة الـ PIP بدون شاشة سوداء.
  Future<void> playLocalVideo({Object? container});

  // التوقيع موثّق في واجهة T4 المُستهلَكة حرفياً من T7 — لا تحويله لباراميتر مسمى.
  // ignore: avoid_positional_boolean_parameters
  Future<void> setMicMuted(bool muted);

  // التوقيع موثّق في واجهة T4 المُستهلَكة حرفياً من T7 — لا تحويله لباراميتر مسمى.
  // ignore: avoid_positional_boolean_parameters
  Future<void> setCameraEnabled(bool enabled);
  Future<void> renewToken(String token);
  Future<void> leave();
  Future<void> dispose();
}
