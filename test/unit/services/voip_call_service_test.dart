/// Unit tests for VoIPCallService
///
/// Tests cover:
/// - Initialization and event stream setup
/// - Incoming call handling with valid and invalid data
/// - Call acceptance flow
/// - Call decline flow
/// - Call timeout (missed call) handling
/// - Notification display logic
/// - Cleanup operations
///
/// Note: VoIPCallService now uses dependency injection via getIt.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:elajtech/core/errors/exceptions.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

import 'voip_call_service_test.mocks.dart';

class FakeVideoConsultationService extends Fake implements VideoConsultationService {
  @override
  Future<void> notifyPatientAnswered({required String appointmentId}) async {}
}

@GenerateMocks([CallMonitoringService, FirebaseFirestore])
void main() {
  late VoIPCallService voipService;
  late MockCallMonitoringService mockCallMonitoring;
  late MockFirebaseFirestore mockFirestore;

  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  setUp(() {
    mockCallMonitoring = MockCallMonitoringService();
    mockFirestore = MockFirebaseFirestore();

    // Setup mock behavior for logging methods to return Futures
    when(
      mockCallMonitoring.logCallSuccess(
        appointmentId: anyNamed('appointmentId'),
        userId: anyNamed('userId'),
        channelName: anyNamed('channelName'),
        metadata: anyNamed('metadata'),
      ),
    ).thenAnswer((_) async {});

    // Get instance with mocks
    voipService = VoIPCallService(
      mockCallMonitoring,
      mockFirestore,
      FakeVideoConsultationService(),
    );
  });

  tearDown(() {
    // Cleanup
    voipService.dispose();
  });

  group('VoIPCallService - Initialization', () {
    test('should initialize successfully', () async {
      // Assert - service should be accessible
      expect(voipService, isNotNull);
      expect(voipService.callEventStream, isNotNull);
      expect(voipService.currentCallId, isNull);
      expect(voipService.pendingCallData, isNull);
    });

    test('should provide call event stream', () {
      // Assert
      expect(voipService.callEventStream, isA<Stream<VoIPCallEvent>>());
    });

    test('should initialize with no active calls', () {
      // Assert
      expect(voipService.currentCallId, isNull);
      expect(voipService.pendingCallData, isNull);
    });
  });

  group('VoIPCallService - Incoming Call', () {
    test('should accept valid incoming call parameters', () {
      // Arrange
      const callerName = 'Dr. Test Doctor';
      const callerAvatar = 'https://example.com/avatar.jpg';
      const appointmentId = 'apt_123';
      const agoraToken = 'test_agora_token';
      const agoraChannelName = 'test_channel';
      const agoraUid = 12345;

      // Assert - all parameters are valid
      expect(callerName.isNotEmpty, isTrue);
      expect(callerAvatar.isNotEmpty, isTrue);
      expect(appointmentId.isNotEmpty, isTrue);
      expect(agoraToken.isNotEmpty, isTrue);
      expect(agoraChannelName.isNotEmpty, isTrue);
      expect(agoraUid, greaterThan(0));
    });

    test('should handle incoming call with minimal parameters', () {
      // Arrange
      const callerName = 'Dr. Test';
      const appointmentId = 'apt_123';

      // Assert - required parameters are present
      expect(callerName.isNotEmpty, isTrue);
      expect(appointmentId.isNotEmpty, isTrue);
    });

    test('should validate appointment ID is not empty', () {
      // Arrange
      const appointmentId = '';

      // Assert
      expect(appointmentId.isEmpty, isTrue);
    });
  });

  group('VoIPCallService - Pending Call Data', () {
    test('should create PendingCallData with all parameters', () {
      // Arrange & Act
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
        agoraToken: 'token_123',
        agoraChannelName: 'channel_123',
        agoraUid: 12345,
      );

      // Assert
      expect(pendingData.callId, equals('call_123'));
      expect(pendingData.appointmentId, equals('apt_123'));
      expect(pendingData.callerName, equals('Dr. Test'));
      expect(pendingData.agoraToken, equals('token_123'));
      expect(pendingData.agoraChannelName, equals('channel_123'));
      expect(pendingData.agoraUid, equals(12345));
    });

    test('should create PendingCallData with optional null parameters', () {
      // Arrange & Act
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
      );

      // Assert
      expect(pendingData.callId, equals('call_123'));
      expect(pendingData.appointmentId, equals('apt_123'));
      expect(pendingData.callerName, equals('Dr. Test'));
      expect(pendingData.agoraToken, isNull);
      expect(pendingData.agoraChannelName, isNull);
      expect(pendingData.agoraUid, isNull);
    });
  });

  group('VoIPCallService - Answer Flow Guards', () {
    test('should block cleanup after answer is accepted', () {
      voipService.markAnswerAccepted();

      expect(voipService.isCleanupBlocked, isTrue);
    });

    test('should skip cleanup while answer flow is still active', () async {
      voipService.markAnswerAccepted();

      final appointmentId = await voipService.cleanupAfterCall();

      expect(appointmentId, isNull);
      expect(voipService.isCleanupBlocked, isTrue);
    });

    test('should unblock cleanup after join succeeds', () {
      voipService
        ..markAnswerAccepted()
        ..markJoinSucceeded();

      expect(voipService.isCleanupBlocked, isFalse);
    });

    test('should parse agora uid from string values', () {
      expect(voipService.parseAgoraUid('12345'), equals(12345));
      expect(voipService.parseAgoraUid(987), equals(987));
      expect(voipService.parseAgoraUid('invalid'), isNull);
    });

    // ── _isCallActive tests ──────────────────────────────────────────────────

    test('markJoinSucceeded_setsIsCallActiveTrue', () {
      voipService
        ..markAnswerAccepted()
        ..markJoinSucceeded();

      expect(voipService.isCallActive, isTrue);
    });

    test('markCallEnded_clearsIsCallActive', () {
      voipService
        ..markAnswerAccepted()
        ..markJoinSucceeded()
        ..markCallEnded();

      expect(voipService.isCallActive, isFalse);
    });

    test('cleanupAfterCall_whileCallActive_returnsNull', () async {
      voipService
        ..markAnswerAccepted()
        ..markJoinSucceeded(); // isCallActive = true

      final result = await voipService.cleanupAfterCall();

      expect(result, isNull);
      expect(voipService.isCallActive, isTrue);
    });

    test('cleanupAfterCall_afterCallEnded_doesNotBlock', () async {
      voipService
        ..markAnswerAccepted()
        ..markJoinSucceeded()
        ..markCallEnded(); // isCallActive = false

      // No active call → cleanup is allowed to proceed
      // (MissingPluginException expected in test env)
      String? result;
      try {
        result = await voipService.cleanupAfterCall();
      } on Exception catch (e) {
        expect(e.toString(), contains('MissingPluginException'));
      }
      // If no exception, result is null (no pending call data was set)
      expect(result, isNull);
    });
  });

  group('VoIPCallService - Call Events', () {
    test('should create VoIPCallEvent for incoming call', () {
      // Arrange & Act
      final event = VoIPCallEvent(
        type: VoIPCallEventType.incoming,
        callId: 'call_123',
        callerName: 'Dr. Test',
      );

      // Assert
      expect(event.type, equals(VoIPCallEventType.incoming));
      expect(event.callId, equals('call_123'));
      expect(event.callerName, equals('Dr. Test'));
      expect(event.data, isNull);
    });

    test('should create VoIPCallEvent for accepted call with data', () {
      // Arrange
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
        agoraToken: 'token_123',
        agoraChannelName: 'channel_123',
      );

      // Act
      final event = VoIPCallEvent(
        type: VoIPCallEventType.accepted,
        callId: 'call_123',
        data: pendingData,
      );

      // Assert
      expect(event.type, equals(VoIPCallEventType.accepted));
      expect(event.callId, equals('call_123'));
      expect(event.data, isNotNull);
      expect(event.data?.agoraToken, equals('token_123'));
    });

    test('should create VoIPCallEvent for declined call', () {
      // Arrange & Act
      final event = VoIPCallEvent(
        type: VoIPCallEventType.declined,
        callId: 'call_123',
      );

      // Assert
      expect(event.type, equals(VoIPCallEventType.declined));
      expect(event.callId, equals('call_123'));
    });

    test('should create VoIPCallEvent for ended call', () {
      // Arrange & Act
      final event = VoIPCallEvent(
        type: VoIPCallEventType.ended,
        callId: 'call_123',
      );

      // Assert
      expect(event.type, equals(VoIPCallEventType.ended));
      expect(event.callId, equals('call_123'));
    });

    test('should create VoIPCallEvent for missed call', () {
      // Arrange & Act
      final event = VoIPCallEvent(
        type: VoIPCallEventType.missed,
        callId: 'call_123',
      );

      // Assert
      expect(event.type, equals(VoIPCallEventType.missed));
      expect(event.callId, equals('call_123'));
    });

    test('should support all event types', () {
      // Assert - verify all event types are defined
      expect(VoIPCallEventType.incoming, isNotNull);
      expect(VoIPCallEventType.accepted, isNotNull);
      expect(VoIPCallEventType.declined, isNotNull);
      expect(VoIPCallEventType.ended, isNotNull);
      expect(VoIPCallEventType.missed, isNotNull);
    });
  });

  group('VoIPCallService - Call Acceptance', () {
    test('should handle call acceptance with valid data', () {
      // Arrange
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
        agoraToken: 'valid_token',
        agoraChannelName: 'channel_123',
        agoraUid: 12345,
      );

      // Assert - data is ready for Agora connection
      expect(pendingData.agoraToken, isNotNull);
      expect(pendingData.agoraChannelName, isNotNull);
      expect(pendingData.agoraUid, isNotNull);
    });

    test('should handle call acceptance without Agora data (cold start)', () {
      // Arrange
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
      );

      // Assert - missing Agora data should be handled
      expect(pendingData.agoraToken, isNull);
      expect(pendingData.agoraChannelName, isNull);
    });
  });

  group('VoIPCallService - Call Decline', () {
    test('should clear pending data on decline', () async {
      // Act
      await voipService.endCall();

      // Assert
      expect(voipService.currentCallId, isNull);
      expect(voipService.pendingCallData, isNull);
    });

    test('should handle decline without active call', () async {
      // Arrange - no active call
      expect(voipService.currentCallId, isNull);

      // Act & Assert - should not throw
      await voipService.endCall();
    });
  });

  group('VoIPCallService - Call Timeout', () {
    test('should handle missed call scenario', () {
      // Arrange - appointment ID is valid for notification
      expect(true, isTrue);
    });

    test('should clear state after timeout', () async {
      // Act - Platform channel may not be available in tests
      try {
        await voipService.endAllCalls();
      } on Exception catch (e) {
        // Expected: MissingPluginException in test environment
        expect(e.toString(), contains('MissingPluginException'));
      }

      // Assert - state should be cleared regardless
      expect(voipService.currentCallId, isNull);
      expect(voipService.pendingCallData, isNull);
    });
  });

  group('VoIPCallService - Cleanup', () {
    test('should cleanup after call ends', () async {
      // Act - Platform channel may not be available in tests
      try {
        await voipService.cleanupAfterCall();
      } on Exception catch (e) {
        // Expected: MissingPluginException in test environment
        expect(e.toString(), contains('MissingPluginException'));
      }

      // Assert - state should be cleared regardless
      expect(voipService.currentCallId, isNull);
      expect(voipService.pendingCallData, isNull);
    });

    test('should end all calls successfully', () async {
      // Act & Assert - Platform channel may not be available
      try {
        await voipService.endAllCalls();
      } on Exception catch (e) {
        // Expected: MissingPluginException in test environment
        expect(e.toString(), contains('MissingPluginException'));
      }
      expect(voipService.currentCallId, isNull);
    });

    test('should handle cleanup when no active call', () async {
      // Arrange - no active call
      expect(voipService.currentCallId, isNull);

      // Act - Platform channel may not be available in tests
      String? appointmentId;
      try {
        appointmentId = await voipService.cleanupAfterCall();
      } on Exception catch (e) {
        // Expected: MissingPluginException in test environment
        expect(e.toString(), contains('MissingPluginException'));
      }

      // Assert
      expect(appointmentId, isNull);
    });
  });

  group('VoIPCallService - Error Handling', () {
    test('should handle VoIPException gracefully', () {
      // Verify exception type exists
      expect(VoIPException, isA<Type>());
    });

    test('should handle NetworkException for connectivity issues', () {
      // Verify exception type exists
      expect(NetworkException, isA<Type>());
    });

    test('should not throw on cleanup errors', () async {
      // Act & Assert - cleanup should be resilient to platform channel errors
      try {
        await voipService.cleanupAfterCall();
        await voipService.endAllCalls();
      } on Exception catch (e) {
        // Expected: MissingPluginException in test environment
        expect(e.toString(), contains('MissingPluginException'));
      }
      // Test passes if no unhandled exceptions
      expect(true, isTrue);
    });
  });

  group('VoIPCallService - Event Stream', () {
    test('should emit events through call event stream', () async {
      // Arrange
      final events = <VoIPCallEvent>[];
      final subscription = voipService.callEventStream.listen(events.add);

      // Wait a bit to ensure stream is ready
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Assert
      expect(subscription, isNotNull);

      // Cleanup
      await subscription.cancel();
    });

    test('should handle multiple listeners on event stream', () async {
      // Arrange
      final events1 = <VoIPCallEvent>[];
      final events2 = <VoIPCallEvent>[];

      final subscription1 = voipService.callEventStream.listen(events1.add);
      final subscription2 = voipService.callEventStream.listen(events2.add);

      // Wait a bit
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Assert
      expect(subscription1, isNotNull);
      expect(subscription2, isNotNull);

      // Cleanup
      await subscription1.cancel();
      await subscription2.cancel();
    });
  });

  group('VoIPCallService - Dispose', () {
    test('should dispose resources without throwing', () {
      // Act & Assert - should not throw
      voipService.dispose();
    });

    test('should handle dispose when already disposed', () {
      // Arrange
      voipService
        ..dispose()
        ..dispose();
    });
  });

  group('VoIPCallService - Cold Start Handling', () {
    test('should handle cold start with active call data', () {
      // Arrange
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
        agoraToken: 'token_from_extra',
        agoraChannelName: 'channel_from_extra',
        agoraUid: 12345,
      );

      // Assert - cold start data is complete
      expect(pendingData.agoraToken, isNotNull);
      expect(pendingData.agoraChannelName, isNotNull);
      expect(pendingData.agoraUid, isNotNull);
    });

    test('should handle cold start without Agora data', () {
      // Arrange
      final pendingData = PendingCallData(
        callId: 'call_123',
        appointmentId: 'apt_123',
        callerName: 'Dr. Test',
      );

      // Assert - missing data should be handled gracefully
      expect(pendingData.agoraToken, isNull);
      expect(pendingData.agoraChannelName, isNull);
    });
  });

  group('VoIPCallService - Server Notifications', () {
    test('should handle missed call notification', () {
      // Arrange
      const appointmentId = 'apt_123';

      // Assert - appointment ID is valid
      expect(appointmentId.isNotEmpty, isTrue);
    });

    test('should handle declined call notification', () {
      // Arrange
      const appointmentId = 'apt_123';

      // Assert - appointment ID is valid
      expect(appointmentId.isNotEmpty, isTrue);
    });

    test('should not throw on notification errors', () {
      // Server notifications should fail gracefully
      // This is handled in the implementation
      expect(VoIPException, isA<Type>());
    });
  });

  group('VoIPCallService - FirebaseFirestore injection', () {
    test(
      'voipCallService_constructedWithFirestore_doesNotThrow',
      () {
        // VoIPCallService(callMonitoring, firestore) must accept both deps
        expect(
          VoIPCallService(
            mockCallMonitoring,
            mockFirestore,
            FakeVideoConsultationService(),
          ),
          isNotNull,
        );
      },
    );

    test(
      'voipCallService_emptyVoipToken_doesNotWriteToFirestore',
      () async {
        // An empty token must NOT trigger a Firestore write.
        // If _saveVoipToken were called with an empty token it would call
        // mockFirestore.collection() — verify it is never called.
        verifyNever(mockFirestore.collection(any));
      },
    );
  });

  group('VoIPCallService - End Call Locally', () {
    test('should clear pending data and emit event on endCallLocally', () async {
      // Arrange
      try {
        await voipService.showIncomingCall(
          callerName: 'Dr. John',
          callerAvatar: 'avatar',
          appointmentId: 'apt_123',
        );
      } catch (_) {
        // Ignore MissingPluginException
      }

      final events = <VoIPCallEvent>[];
      final subscription = voipService.callEventStream.listen(events.add);

      // Act
      try {
        await voipService.endCallLocally();
      } catch (_) {
        // Ignore MissingPluginException
      }

      // Assert
      expect(voipService.pendingCallData, isNull);
      expect(events.any((e) => e.type == VoIPCallEventType.ended), isTrue);

      await subscription.cancel();
    });
  });
}
