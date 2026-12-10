// @dart=3.3
import 'dart:js_interop';

@JS('AgoraRTC')
external AgoraRTC get agoraRTC;

extension type AgoraRTC._(JSObject _) implements JSObject {
  // AgoraRTC.createClient() is synchronous in Agora Web SDK v4 (returns AgoraClient, not a Promise).
  external AgoraClient createClient(JSObject config);
  external JSPromise<JSArray<JSAny?>> createMicrophoneAndCameraTracks([
    JSObject? micConfig,
    JSObject? camConfig,
  ]);
  external JSPromise<AgoraTrack> createMicrophoneAudioTrack([JSObject? config]);
  external JSPromise<AgoraTrack> createCameraVideoTrack([JSObject? config]);
}

extension type AgoraClient._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> join(
    String appid,
    String channel,
    String token,
    JSAny? uid,
  );
  external JSPromise<JSAny?> leave();
  external JSPromise<JSAny?> publish(JSArray<JSAny?> tracks);
  external JSPromise<JSAny?> subscribe(JSObject user, String mediaType);
  external JSPromise<JSAny?> renewToken(String token);
  external void on(String event, JSFunction handler);
  external String get connectionState;
}

extension type AgoraTrack._(JSObject _) implements JSObject {
  external void play([JSAny? element, JSObject? config]);
  external void stop();
  external void close();
  // ترتيب المعامل الموضعي إلزامي لمطابقة توقيع دالة JS الفعلية (لا معاملات مسماة في JS).
  // ignore: avoid_positional_boolean_parameters
  external JSPromise<JSAny?> setMuted(bool muted);
  // ترتيب المعامل الموضعي إلزامي لمطابقة توقيع دالة JS الفعلية (لا معاملات مسماة في JS).
  // ignore: avoid_positional_boolean_parameters
  external JSPromise<JSAny?> setEnabled(bool enabled);
}

extension type AgoraUser._(JSObject _) implements JSObject {
  external JSAny? get uid;
  external bool get hasAudio;
  external bool get hasVideo;
  external AgoraTrack? get audioTrack;
  external AgoraTrack? get videoTrack;
}
