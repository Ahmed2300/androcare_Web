/// VoIP call data models
///
/// Shared data types used by VoIPCallService and its callers.
library;

/// Pending call data (for use when answering)
class PendingCallData {
  /// Creates pending call data
  ///
  /// Parameters:
  /// - [callId]: Unique call identifier (required)
  /// - [appointmentId]: Appointment ID for tracking (required)
  /// - [callerName]: Name of the caller (required)
  /// - [agoraToken]: Agora token for joining channel (optional)
  /// - [agoraChannelName]: Agora channel name (optional)
  /// - [agoraUid]: Agora user ID (optional)
  PendingCallData({
    required this.callId,
    required this.appointmentId,
    required this.callerName,
    this.agoraToken,
    this.agoraChannelName,
    this.agoraUid,
    this.acceptedFromCallKit = false,
  });

  /// Unique call identifier
  final String callId;

  /// Appointment ID for tracking
  final String appointmentId;

  /// Name of the caller
  final String callerName;

  /// Agora token for joining channel
  final String? agoraToken;

  /// Agora channel name
  final String? agoraChannelName;

  /// Agora user ID
  final int? agoraUid;

  /// Indicates the patient accepted from native CallKit/ConnectionService.
  final bool acceptedFromCallKit;
}

/// VoIP call event types
///
/// Defines all possible call event types that can be emitted by VoIPCallService.
/// These events are broadcast through VoIPCallService.callEventStream.
enum VoIPCallEventType {
  /// Incoming call received
  incoming,

  /// Call was accepted by user
  accepted,

  /// Call was declined by user
  declined,

  /// Call ended
  ended,

  /// Call was missed (timeout)
  missed,
}

/// VoIP call event data
///
/// Contains event-specific data for VoIP call events.
/// Different event types use different fields:
/// - [VoIPCallEventType.incoming]: uses [callId] and [callerName]
/// - [VoIPCallEventType.accepted]: uses [callId] and [data] (with Agora credentials)
/// - [VoIPCallEventType.declined]/[VoIPCallEventType.ended]/[VoIPCallEventType.missed]: uses [callId]
class VoIPCallEvent {
  /// Creates a VoIP call event
  ///
  /// Parameters:
  /// - [type]: Event type (required)
  /// - [callId]: Unique call identifier (required)
  /// - [callerName]: Name of the caller (optional)
  /// - [data]: Pending call data with Agora credentials (optional)
  VoIPCallEvent({
    required this.type,
    required this.callId,
    this.callerName,
    this.data,
  });

  /// Event type
  final VoIPCallEventType type;

  /// Unique call identifier
  final String callId;

  /// Name of the caller (for incoming events)
  final String? callerName;

  /// Pending call data with Agora credentials (for accepted events)
  final PendingCallData? data;
}
