import 'package:agora_rtc_engine/agora_rtc_engine.dart';

/// Agora data models
///
/// Shared event types used by AgoraService and its callers.

/// Agora event types
///
/// Defines all possible event types that can be emitted by AgoraService.
/// These events are broadcast through AgoraService.eventStream for UI consumption.
enum AgoraEventType {
  /// Successfully joined a channel
  joinedChannel,

  /// Successfully left a channel
  leftChannel,

  /// A remote user joined the channel
  userJoined,

  /// A remote user left the channel
  userLeft,

  /// Local audio mute state changed
  localAudioMuteChanged,

  /// Local video mute state changed
  localVideoMuteChanged,

  /// Camera was switched (front/rear)
  cameraSwitched,

  /// Connection state changed
  connectionStateChanged,

  /// An error occurred
  error,

  /// Agora token expired mid-call (error code 109)
  /// The UI should request a fresh token and call renewToken()
  tokenExpired,

  /// Token is about to expire proactively (e.g. in 30 seconds)
  tokenPrivilegeWillExpire,

  /// Network quality update
  networkQuality,
}

/// Agora event data
///
/// Contains event-specific data for Agora events.
/// Different event types use different fields:
/// - `joinedChannel`/`leftChannel`: uses `channelId` and `uid`
/// - `userJoined`/`userLeft`: uses `channelId` and `uid`
/// - `localAudioMuteChanged`/`localVideoMuteChanged`: uses `isMuted`
/// - `connectionStateChanged`: uses `connectionState`
/// - `error`: uses `error`
class AgoraEvent {
  /// Creates an Agora event
  ///
  /// Parameters:
  /// - [type]: Event type (required)
  /// - [channelId]: Channel ID for channel-related events
  /// - [uid]: User ID for user-related events
  /// - [isMuted]: Mute state for mute-related events
  /// - [connectionState]: Connection state for connection events
  /// - [error]: Error message for error events
  AgoraEvent({
    required this.type,
    this.channelId,
    this.uid,
    this.isMuted,
    this.connectionState,
    this.error,
    this.isDropped,
    this.txQuality,
    this.rxQuality,
  });

  /// Event type
  final AgoraEventType type;

  /// Channel ID (for channel-related events)
  final String? channelId;

  /// User ID (for user-related events)
  final int? uid;

  /// Mute state (for mute-related events)
  final bool? isMuted;

  /// Connection state (for connection events)
  final ConnectionStateType? connectionState;

  /// Error message (for error events)
  final String? error;

  /// Whether the remote user was dropped due to network loss (true) or left
  /// intentionally (false/null). Only set for [AgoraEventType.userLeft].
  final bool? isDropped;

  /// Transmit network quality
  final dynamic txQuality;

  /// Receive network quality
  final dynamic rxQuality;
}
