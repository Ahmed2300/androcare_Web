import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

/// Pure CallKit/platform UI layer — thin wrappers around [FlutterCallkitIncoming].
///
/// Business logic (state management, event routing, params building) stays in
/// VoIPCallService. This class centralises platform API call sites so they can
/// be stubbed in tests without platform-channel setup.
class VoIPPlatformHandler {
  VoIPPlatformHandler._();

  /// Show the native incoming call UI using [params].
  static Future<void> showIncomingCall({
    required CallKitParams params,
  }) async {
    if (kIsWeb) return;
    await FlutterCallkitIncoming.showCallkitIncoming(params);
  }

  /// End all active calls in CallKit/ConnectionService.
  static Future<void> endAllCalls() async {
    if (kIsWeb) return;
    await FlutterCallkitIncoming.endAllCalls();
  }
}
