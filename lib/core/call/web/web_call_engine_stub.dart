import 'package:elajtech/core/call/web/web_call_engine.dart' as iface;

/// بديل no-op لمنصات غير الويب (اختبارات VM فقط) — لا يُستدعى فعلياً في مسار
/// الإنتاج لأن WebCallCoordinator/WebCallEngine لا يُنشآن إلا عند kIsWeb.
class NoopWebCallEngine implements iface.WebCallEngine {
  final Stream<iface.WebCallEngineEvent> _events = const Stream.empty();

  @override
  Stream<iface.WebCallEngineEvent> get events => _events;

  @override
  String get connectionState => 'IDLE';

  @override
  Future<void> ensureSdkLoaded() => _unsupported();

  @override
  Future<void> join({
    required String appId,
    required String token,
    required String channel,
    required int uid,
  }) =>
      _unsupported();

  @override
  Future<void> publishLocalTracks({
    required String localContainerId,
    Object? localContainer,
  }) =>
      _unsupported();

  @override
  Future<void> playRemoteVideo(int uid, {Object? container}) => _unsupported();

  @override
  Future<void> playLocalVideo({Object? container}) => _unsupported();

  @override
  Future<void> setMicMuted(bool muted) => _unsupported();

  @override
  Future<void> setCameraEnabled(bool enabled) => _unsupported();

  @override
  Future<void> renewToken(String token) => _unsupported();

  @override
  Future<void> leave() => _unsupported();

  @override
  Future<void> dispose() async {}

  Future<void> _unsupported() =>
      throw UnsupportedError('WebCallEngine غير مدعوم إلا على الويب');
}

iface.WebCallEngine createWebCallEngine() => NoopWebCallEngine();
