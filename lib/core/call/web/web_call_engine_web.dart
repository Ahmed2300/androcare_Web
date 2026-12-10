// @dart=3.3
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:elajtech/core/call/web/agora_web_sdk_bindings.dart';
import 'package:elajtech/core/call/web/web_call_engine.dart' as iface;
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class AgoraWebCallEngine implements iface.WebCallEngine {
  final StreamController<iface.WebCallEngineEvent> _events =
      StreamController<iface.WebCallEngineEvent>.broadcast();
  AgoraClient? _client;
  AgoraTrack? _micTrack;
  AgoraTrack? _camTrack;
  final Map<int, AgoraUser> _remoteUsers = {};

  @override
  Stream<iface.WebCallEngineEvent> get events => _events.stream;
  @override
  String get connectionState => _client?.connectionState ?? 'IDLE';

  /// يحقن سكريبت CDN مرة واحدة (لن يثقل إقلاع PWA إلا عند أول مكالمة).
  @override
  Future<void> ensureSdkLoaded() async {
    if (globalContext.hasProperty('AgoraRTC'.toJS).toDart) return;
    if (web.document.querySelector('script#agora-rtc-sdk') != null) {
      for (var i = 0; i < 50; i++) {
        if (globalContext.hasProperty('AgoraRTC'.toJS).toDart) return;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return;
    }
    final completer = Completer<void>();
    final script =
        (web.document.createElement('script') as web.HTMLScriptElement)
          ..id = 'agora-rtc-sdk'
          ..src = iface.kAgoraWebSdkUrl
          ..addEventListener(
            'load',
            ((web.Event _) {
              if (!completer.isCompleted) completer.complete();
            }).toJS,
          )
          ..addEventListener(
            'error',
            ((web.Event _) {
              if (!completer.isCompleted) {
                completer.completeError(StateError('فشل تحميل Agora Web SDK'));
              }
            }).toJS,
          );
    web.document.head!.appendChild(script);
    await completer.future;
  }

  @override
  Future<void> join({
    required String appId,
    required String token,
    required String channel,
    required int uid,
  }) async {
    await ensureSdkLoaded();
    final config = JSObject()
      ..setProperty('mode'.toJS, 'rtc'.toJS)
      ..setProperty('codec'.toJS, 'h264'.toJS);
    final client = agoraRTC.createClient(config);
    _client = client;

    client
      ..on(
        'user-published',
        ((JSObject user, JSString mediaType) {
          unawaited(
            _onUserPublished(client, user as AgoraUser, mediaType.toDart),
          );
        }).toJS,
      )
      ..on(
        'user-unpublished',
        ((JSObject user) {
          _onUserUnpublished(user as AgoraUser);
        }).toJS,
      )
      ..on(
        'user-left',
        ((JSObject user) {
          final u = user as AgoraUser;
          final id = _extractUid(u);
          _remoteUsers.remove(id);
          _events.add(
            iface.WebCallEngineEvent(
              type: iface.WebCallEngineEventType.remoteUserLeft,
              remoteUid: id,
            ),
          );
        }).toJS,
      )
      ..on(
        'connection-state-change',
        ((JSString current, JSString previous) {
          _events.add(
            iface.WebCallEngineEvent(
              type: iface.WebCallEngineEventType.connectionStateChanged,
              connectionState: current.toDart,
            ),
          );
        }).toJS,
      )
      ..on(
        'token-privilege-will-expire',
        ((JSAny? _) {
          _events.add(
            const iface.WebCallEngineEvent(
              type: iface.WebCallEngineEventType.tokenPrivilegeWillExpire,
            ),
          );
        }).toJS,
      );

    await client.join(appId, channel, token, uid.toJS).toDart;
    _events.add(
      const iface.WebCallEngineEvent(type: iface.WebCallEngineEventType.joined),
    );
  }

  int _extractUid(AgoraUser user) {
    final raw = user.uid;
    if (raw == null) return 0;
    if (raw.isA<JSNumber>()) {
      return (raw as JSNumber).toDartInt;
    }
    return int.tryParse(raw.toString()) ?? 0;
  }

  Future<void> _onUserPublished(
    AgoraClient client,
    AgoraUser user,
    String mediaType,
  ) async {
    try {
      await client.subscribe(user, mediaType).toDart;
      final uid = _extractUid(user);
      _remoteUsers[uid] = user;
      if (mediaType == 'video') {
        // لا play هنا (D2): حاوية 'agora-remote-$uid' لا تُبنى إلا مع إطار
        // الويدجت بعد وصول الحدث — الشاشة تستدعي playRemoteVideo بعدها.
      } else {
        final track = user.audioTrack;
        // الصوت البعيد لا يحتاج حاوية DOM (توقيع Agora: play([elementId?]))
        track?.play();
      }
      _events.add(
        iface.WebCallEngineEvent(
          type: iface.WebCallEngineEventType.remoteUserPublished,
          remoteUid: uid,
          mediaType: mediaType,
        ),
      );
    } on Object catch (e) {
      _events.add(
        iface.WebCallEngineEvent(
          type: iface.WebCallEngineEventType.error,
          error: e,
        ),
      );
    }
  }

  void _onUserUnpublished(AgoraUser user) {
    final uid = _extractUid(user);
    final known = _remoteUsers[uid];
    if (known != null && !user.hasVideo && !user.hasAudio) {
      _remoteUsers.remove(uid);
      _events.add(
        iface.WebCallEngineEvent(
          type: iface.WebCallEngineEventType.remoteUserLeft,
          remoteUid: uid,
        ),
      );
    }
  }

  web.Element? _resolveContainerElement(String id) {
    final docEl = web.document.getElementById(id);
    if (docEl != null) return docEl;

    final flutterView = web.document.querySelector('flutter-view');
    if (flutterView != null) {
      final shadow = flutterView.shadowRoot;
      if (shadow != null) {
        final shadowEl = shadow.querySelector('#$id');
        if (shadowEl != null) return shadowEl;
      }
    }
    return web.document.querySelector('#$id');
  }

  /// ينشئ مساري الميكروفون والكاميرا (يطالب المتصفح بالأذونات) وينشرهما،
  /// ثم يشغّل الفيديو المحلي في الحاوية المعطاة. يُستدعى من لفتة مستخدم (قبول).
  @override
  Future<void> publishLocalTracks({
    required String localContainerId,
    Object? localContainer,
  }) async {
    final client = _requireClient();
    try {
      final tracks = await agoraRTC.createMicrophoneAndCameraTracks().toDart;
      final trackList = tracks.toDart; // JSArray → List قبل أي فهرسة
      _micTrack = trackList.isNotEmpty ? trackList[0] as AgoraTrack? : null;
      _camTrack = trackList.length > 1 ? trackList[1] as AgoraTrack? : null;
    } on Object catch (e) {
      debugPrint('⚠️ [WebCallEngine] createMicrophoneAndCameraTracks failed: $e. Falling back to mic only...');
      try {
        _micTrack = await agoraRTC.createMicrophoneAudioTrack().toDart;
      } on Object catch (audioErr) {
        debugPrint('❌ [WebCallEngine] createMicrophoneAudioTrack also failed: $audioErr');
        rethrow;
      }
    }

    final localTracks = <JSAny?>[
      if (_micTrack != null) _micTrack! as JSAny?,
      if (_camTrack != null) _camTrack! as JSAny?,
    ];
    if (localTracks.isNotEmpty) {
      await client.publish(localTracks.toJS).toDart;
    }

    if (_camTrack != null) {
      await playLocalVideo(container: localContainer);
    }
  }

  @override
  Future<void> playLocalVideo({Object? container}) async {
    final track = _camTrack;
    if (track == null) {
      debugPrint('ℹ️ [WebCallEngine] playLocalVideo called but _camTrack is not available yet');
      return;
    }

    const elementId = 'agora-web-local';
    final localConfig = JSObject()
      ..setProperty('fit'.toJS, 'cover'.toJS)
      ..setProperty('mirror'.toJS, true.toJS);

    // 1. إذا مررت الشاشة الحاوية مباشرة كـ HTMLElement
    if (container != null) {
      try {
        track.play(container as JSAny, localConfig);
        debugPrint('✅ [WebCallEngine] local cam track played directly on container with fit:cover & mirror:true');
        return;
      } on Object catch (e) {
        debugPrint('⚠️ [WebCallEngine] direct local cam play failed: $e. Falling back to element ID lookup...');
      }
    }

    // 2. حلقة محاولات متتالية للبحث عن العنصر في Document أو ShadowRoot
    for (var attempt = 1; attempt <= 30; attempt++) {
      final el = _resolveContainerElement(elementId);
      if (el != null) {
        try {
          track.play(el as JSAny, localConfig);
          debugPrint('✅ [WebCallEngine] local cam track played on attempt $attempt via resolved element');
          return;
        } on Object catch (e) {
          debugPrint('⚠️ [WebCallEngine] local cam track attempt $attempt failed: $e');
        }
      }

      try {
        track.play(elementId.toJS, localConfig);
        debugPrint('✅ [WebCallEngine] local cam track played on attempt $attempt via elementId string');
        return;
      } on Object {
        // متوقع حتى يتم تركيب العنصر في الـ DOM
      }

      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    debugPrint('❌ [WebCallEngine] local cam track play timed out after 30 attempts');
  }

  @override
  Future<void> playRemoteVideo(int uid, {Object? container}) async {
    final user = _remoteUsers[uid];
    final track = user?.videoTrack;
    if (user == null || track == null) return; // انصرف أو لم يُنشر فيديو بعد

    final elementId = 'agora-remote-$uid';
    final playerConfig = JSObject()
      ..setProperty('fit'.toJS, 'cover'.toJS)
      ..setProperty('mirror'.toJS, false.toJS);

    // 1. إذا مررت الشاشة الحاوية مباشرة كـ HTMLElement
    if (container != null) {
      try {
        track.play(container as JSAny, playerConfig);
        debugPrint('✅ [WebCallEngine] remote video play($uid) succeeded directly on container with fit:cover');
        return;
      } on Object catch (e) {
        debugPrint('⚠️ [WebCallEngine] direct play($uid) failed: $e, falling back to lookup...');
      }
    }

    // 2. حلقة محاولات متتالية للبحث عن العنصر في Document أو ShadowRoot
    for (var attempt = 1; attempt <= 30; attempt++) {
      final el = _resolveContainerElement(elementId);
      if (el != null) {
        try {
          track.play(el as JSAny, playerConfig);
          debugPrint('✅ [WebCallEngine] remote video play($uid) succeeded on attempt $attempt via resolved element');
          return;
        } on Object catch (e) {
          debugPrint('⚠️ [WebCallEngine] remote video play($uid) attempt $attempt failed: $e');
        }
      }

      try {
        track.play(elementId.toJS, playerConfig);
        debugPrint('✅ [WebCallEngine] remote video play($uid) succeeded on attempt $attempt via elementId');
        return;
      } on Object {
        // متوقع حتى يتم تركيب العنصر في الـ DOM
      }

      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    debugPrint('❌ [WebCallEngine] remote video play($uid) timed out after 30 attempts');
    _events.add(
      iface.WebCallEngineEvent(
        type: iface.WebCallEngineEventType.error,
        remoteUid: uid,
        error: 'Container element #$elementId not found after 30 attempts',
      ),
    );
  }

  @override
  Future<void> setMicMuted(bool muted) async {
    final t = _micTrack;
    if (t != null) await t.setMuted(muted).toDart;
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    final t = _camTrack;
    if (t != null) await t.setEnabled(enabled).toDart;
  }

  @override
  Future<void> renewToken(String token) async {
    await _requireClient().renewToken(token).toDart;
  }

  @override
  Future<void> leave() async {
    try {
      _micTrack?.close();
      _camTrack?.close();
      await _client?.leave().toDart;
    } on Object catch (e) {
      debugPrint('⚠️ [WebCallEngine] leave error: $e');
    } finally {
      _micTrack = null;
      _camTrack = null;
      _client = null;
      _remoteUsers.clear();
    }
  }

  @override
  Future<void> dispose() async {
    await leave();
    await _events.close();
  }

  AgoraClient _requireClient() {
    final c = _client;
    if (c == null) {
      throw StateError('تعذر بدء الاتصال بالجلسة، يرجى المحاولة مرة أخرى.');
    }
    return c;
  }
}

iface.WebCallEngine createWebCallEngine() => AgoraWebCallEngine();
