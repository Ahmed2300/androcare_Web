// This file is initialized via DI and startup wiring in `main.dart`, which
// triggers false positives for `unreachable_from_main` on public members.
// ignore_for_file: unreachable_from_main

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode, kIsWeb;
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/call_monitoring_service.dart';
import 'package:elajtech/core/services/notification_service.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:elajtech/features/patient_profile_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:elajtech/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:elajtech/core/constants/notification_type.dart';
import 'package:elajtech/core/services/voip_platform_handler.dart';
import 'package:flutter/material.dart';
import 'package:injectable/injectable.dart';

/// Background Message Handler - معالج الرسائل في الخلفية
///
/// Top-level function that handles FCM messages when the app is in the background
/// or completely terminated. This handler is invoked by the Firebase Messaging
/// plugin and must be a top-level function (not a class method).
///
/// دالة على مستوى أعلى تتعامل مع رسائل FCM عندما يكون التطبيق في الخلفية
/// أو مغلقاً تماماً. يتم استدعاء هذا المعالج بواسطة إضافة Firebase Messaging
/// ويجب أن يكون دالة على مستوى أعلى (وليس طريقة في فئة).
///
/// **Important Requirements:**
/// - Must be a top-level function (not inside a class)
/// - Must be annotated with @pragma('vm:entry-point')
/// - Must initialize Firebase before accessing any Firebase services
/// - Runs in a separate isolate from the main app
///
/// **Handles:**
/// - Incoming VoIP call notifications
/// - Displays incoming call UI via VoIPCallService
/// - Extracts Agora call parameters from message data
///
/// Parameters:
/// - [message]: The FCM remote message received in background
///
/// **Message Data Structure for Calls:**
/// ```dart
/// {
///   'type': 'incoming_call',
///   'callerName': 'Dr. Ahmed',
///   'callerAvatar': 'https://...',
///   'appointmentId': 'appt123',
///   'agoraToken': 'token...',
///   'channelName': 'channel123',
///   'agoraUid': '12345'
/// }
/// ```
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kDebugMode) {
    debugPrint(
      '[CALLDBG] firebaseMessagingBackgroundHandler ENTER | msgId=${message.messageId} | type=${message.data["type"]}',
    );
  }
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  if (kDebugMode) {
    debugPrint('📨 Background message received: ${message.messageId}');
    debugPrint('📨 Message keys: ${message.data.keys.toList()}');
  }

  // التحقق من نوع الرسالة - هل هي مكالمة واردة أم إنهاء مكالمة؟
  final messageType = message.data['type'] as String?;
  final action = message.data['action'] as String?;

  // ✅ NEW: Log FCM notification receipt
  if (kDebugMode) {
    debugPrint('📱 FCM notification received: type=$messageType, action=$action');
  }

  // ✅ Handle end call / cancel call notification in background
  if (messageType == 'call_ended' || action == 'end_call' || messageType == 'cancel_call') {
    if (kDebugMode) {
      debugPrint('📴 Call ended notification received in background! Dismissing CallKit/ringing...');
    }
    try {
      if (getIt.isRegistered<VoIPCallService>()) {
        await getIt<VoIPCallService>().endAllCalls();
      } else {
        await VoIPPlatformHandler.endAllCalls();
      }
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('⚠️ Error ending call in background handler: $e');
    }
    return;
  }

  if (messageType == 'incoming_call') {
    if (kDebugMode) {
      debugPrint('📞 Incoming call detected in background!');
    }

    // استخراج بيانات المكالمة
    // ✅ اقرأ 'doctorName' أولاً (الاسم الذي يُرسَله Cloud Function)
    // ثم 'callerName' كـ fallback للتوافق مع الإصدارات القديمة
    final callerName =
        message.data['doctorName'] as String? ??
        message.data['callerName'] as String? ??
        'طبيب';
    final callerAvatar = message.data['callerAvatar'] as String? ?? '';
    final appointmentId = message.data['appointmentId'] as String? ?? '';

    // ✅ Log incoming call notification received
    if (kDebugMode) {
      debugPrint(
        '📱 Incoming call notification received for appointment: $appointmentId',
      );
    }

    // بيانات Agora للمكالمة
    final agoraToken = message.data['agoraToken'] as String?;
    final agoraChannelName =
        message.data['channelName'] as String? ??
        message.data['agoraChannelName'] as String?;
    final agoraUid = message.data['agoraUid'] != null
        ? int.tryParse(message.data['agoraUid'].toString())
        : null;

    // عرض شاشة المكالمة الواردة
    // Construct the object graph directly — GetIt is not available in a
    // background isolate (it was never initialized here).
    final bgFirestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: 'elajtech',
    );
    
    // Update callStatus to ringing in Firestore so doctor knows patient device received the call
    if (appointmentId.isNotEmpty) {
      try {
        await bgFirestore.collection('appointments').doc(appointmentId).update({
          'callStatus': 'ringing',
        });
        if (kDebugMode) {
          debugPrint('📱 [BGHandler] Updated callStatus to ringing for appointment: $appointmentId');
        }
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ [BGHandler] Failed to update callStatus to ringing: $e');
        }
      }
    }

    final bgCallMonitoring = CallMonitoringService(bgFirestore);
    final bgVoipService = VoIPCallService(bgCallMonitoring, bgFirestore, VideoConsultationService());
    try {
      await bgVoipService.showIncomingCall(
        callerName: callerName,
        callerAvatar: callerAvatar,
        appointmentId: appointmentId,
        agoraToken: agoraToken,
        agoraChannelName: agoraChannelName,
        agoraUid: agoraUid,
      );
    } on Object catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ [BGHandler] showIncomingCall failed: $e');
        debugPrint('❌ [BGHandler] Stack: $stackTrace');
      }
    }
  }
}

/// FCM Service - خدمة Firebase Cloud Messaging
///
/// Manages Firebase Cloud Messaging for push notifications and incoming call alerts
/// in the elajtech application. Handles message reception in foreground, background,
/// and terminated states with special support for VoIP call notifications.
///
/// تدير Firebase Cloud Messaging للإشعارات الفورية وتنبيهات المكالمات الواردة
/// في تطبيق elajtech. تتعامل مع استقبال الرسائل في المقدمة والخلفية والحالة
/// المغلقة مع دعم خاص لإشعارات مكالمات VoIP.
///
/// **Key Features:**
/// - Push notification permission management
/// - Foreground message handling with local notifications
/// - Background message handling via top-level handler
/// - VoIP incoming call detection and display
/// - FCM token management and Firestore persistence
/// - Topic subscription for group notifications
/// - Message opened app handling for deep linking
///
/// **Message Types Supported:**
/// - `incoming_call`: VoIP call notifications with Agora parameters
/// - `chat_message`: Chat message notifications
/// - `appointment_reminder`: Appointment reminder notifications
/// - Generic notifications with title and body
///
/// **Integration Points:**
/// - Initialized in main.dart during app startup
/// - Used in auth_repository_impl.dart for FCM token management
/// - Integrates with VoIPCallService for incoming call UI
/// - Integrates with NotificationService for local notifications
///
/// **Dependency Injection:**
/// Registered as @LazySingleton with injectable package.
/// FirebaseFirestore instance is injected via constructor to ensure
/// correct database targeting (elajtech database).
///
/// **CRITICAL DATABASE RULES:**
/// - Must use injected FirebaseFirestore instance (configured for elajtech database)
/// - Never use FirebaseFirestore.instance directly
/// - All FCM token updates target the elajtech database
///
/// **Important:** Must call `initialize()` once during app startup before any
/// push notifications can be received.
///
/// Example usage:
/// ```dart
/// // In main.dart (via dependency injection)
/// final fcmService = getIt<FCMService>();
/// await fcmService.initialize();
///
/// // Get FCM token for user registration
/// final token = await fcmService.getToken();
///
/// // Subscribe to topic
/// await fcmService.subscribeToTopic('doctors');
///
/// // Listen to incoming calls
/// fcmService.incomingCallStream.listen((callData) {
///   print('Incoming call from: ${callData.callerName}');
/// });
/// ```
@LazySingleton()
class FCMService with WidgetsBindingObserver {
  /// Constructor with dependency injection
  ///
  /// Accepts FirebaseFirestore instance configured for elajtech database.
  /// This ensures all FCM token updates target the correct database.
  FCMService(
    this._firestore,
    this._auth,
    this._callMonitoring,
    this._voipCallService,
  );

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final CallMonitoringService _callMonitoring;
  final VoIPCallService _voipCallService;
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  // Subscriptions stored for idempotent initialize() and proper disposal.
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;
  StreamSubscription<VoIPCallEvent>? _callEventSub;

  // Duplicate-call deduplication: tracks the last processed call key
  // to drop repeated push deliveries for the same active call attempt.
  String? _lastProcessedCallKey;

  /// Timestamp of last FCM token refresh, used to avoid excessive refreshes.
  DateTime? _lastTokenRefreshTime;

  /// Stream controller for incoming call events
  final StreamController<IncomingCallData> _incomingCallController =
      StreamController<IncomingCallData>.broadcast();

  /// Stream for listening to incoming calls
  Stream<IncomingCallData> get incomingCallStream =>
      _incomingCallController.stream;

  /// تهيئة خدمة FCM
  ///
  /// Initializes Firebase Cloud Messaging service with the following steps:
  /// 1. Requests notification permissions (including critical alerts for calls)
  /// 2. Registers background message handler
  /// 3. Sets up foreground message listener
  /// 4. Configures message opened app handler
  /// 5. Checks for initial message (app opened from notification)
  /// 6. Retrieves and saves FCM token to Firestore
  /// 7. Sets up token refresh listener
  ///
  /// Called from main.dart during app initialization.
  /// Required for receiving push notifications and incoming call alerts.
  Future<void> initialize() async {
    if (kIsWeb) {
      await _initializeWeb();
      return;
    }

    // 1. طلب صلاحيات الإشعارات
    final settings = await _messaging.requestPermission(
      criticalAlert: true, // مهم للمكالمات
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      if (kDebugMode) debugPrint('✅ User granted notification permission');
    } else if (settings.authorizationStatus ==
        AuthorizationStatus.provisional) {
      if (kDebugMode) debugPrint('⚠️ User granted provisional permission');
    } else {
      if (kDebugMode) debugPrint('❌ User declined or has not accepted permission');
      return;
    }

    // Ensure iOS displays FCM notification banners/badges/sound while app is in foreground
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // Guard: prevent duplicate listener registration on repeated initialize() calls
    if (_onMessageSub != null) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ [FCMService] Already initialized — skipping listener registration',
        );
      }
      return;
    }

    // 2. تسجيل معالج الخلفية
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // 3. معالج المقدمة (التطبيق مفتوح)
    _onMessageSub = FirebaseMessaging.onMessage.listen(
      _handleForegroundMessage,
    );

    // 4. معالج فتح التطبيق من الإشعار
    _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleMessageOpenedApp,
    );

    // 5. Reset dedup key when a call ends/declines/times out so the next retry
    //    from the same appointment is not silently dropped.
    _callEventSub = _voipCallService.callEventStream.listen((event) {
      if (event.type == VoIPCallEventType.declined ||
          event.type == VoIPCallEventType.ended ||
          event.type == VoIPCallEventType.missed) {
        resetCallDeduplication();
      }
    });

    // 5. التحقق من وجود رسالة أولية (التطبيق فُتح من إشعار)
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      if (kDebugMode) {
        debugPrint('📨 App opened from terminated state via notification');
      }
      _handleMessageOpenedApp(initialMessage);
    }

    // 6. ✅ NEW: Get and save FCM token
    final token = await _messaging.getToken();
    if (token != null) {
      if (kDebugMode) {
        debugPrint('✅ FCM Token received: ${token.substring(0, 20)}...');
      }
      // Non-blocking save: do not await the database update during critical startup.
      // Firebase will queue the write internally and retry when online.
      _saveFCMToken(token).ignore();
    } else {
      if (kDebugMode) debugPrint('❌ FCM Token is null');
    }

    // 7. ✅ NEW: Listen for token refresh
    _messaging.onTokenRefresh.listen((newToken) {
      if (kDebugMode) debugPrint('🔄 FCM Token refreshed');
      _saveFCMToken(newToken).ignore();
    });

    // 8. ✅ NEW: Sync token when user session restores or changes
    _auth.authStateChanges().listen((user) async {
      if (user != null) {
        final token = await _messaging.getToken();
        if (token != null) {
          _saveFCMToken(token).ignore();
        }
      }
    });

    if (kDebugMode) {
      debugPrint('✅ FCM Service initialized with VoIP support');
    }

    // 9. Register lifecycle observer for token refresh on app resume
    WidgetsBinding.instance.addObserver(this);
  }

  /// Manually trigger FCM token sync for a user
  Future<void> syncTokenForUser([String? targetUserId]) async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await _saveFCMToken(token, explicitUserId: targetUserId);
      }
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [FCMService] syncTokenForUser error: $e');
      }
    }
  }

  /// ✅ NEW: Save FCM token to Firestore
  ///
  /// Saves the FCM token to the user's document in the users collection.
  /// Disassociates the token from any other user documents to prevent push notification leakage across account switches.
  /// Uses the injected FirebaseFirestore instance configured for elajtech database.
  ///
  /// Requirements: 3.2, 3.3, 3.6, 3.9
  Future<void> _saveFCMToken(String token, {String? explicitUserId}) async {
    try {
      // We rely on Firestore's built-in offline queuing to sync the token
      // when the device comes back online. Do not return early here.

      final userId = explicitUserId ?? _auth.currentUser?.uid;
      if (userId == null) {
        if (kDebugMode) debugPrint('❌ Cannot save FCM token: User not signed in');
        return;
      }

      // ✅ Disassociate this FCM token from any other user in Firestore
      // This prevents notification leakage when switching accounts on the same device.
      try {
        final existingTokenDocs = await _firestore
            .collection('users')
            .where('fcmToken', isEqualTo: token)
            .get();

        for (final doc in existingTokenDocs.docs) {
          if (doc.id != userId) {
            await doc.reference.update({
              'fcmToken': FieldValue.delete(),
              'fcmTokenUpdatedAt': FieldValue.delete(),
            });
            if (kDebugMode) {
              debugPrint(
                '🧹 Disassociated FCM token from previous user document: ${doc.id}',
              );
            }
          }
        }
      } on Exception catch (cleanupError) {
        if (kDebugMode) {
          debugPrint(
            '⚠️ [FCMService] Disassociate previous user token warning: $cleanupError',
          );
        }
      }

      // ✅ Use set with merge: true to avoid not-found errors on new/initializing docs
      await _firestore.collection('users').doc(userId).set(
        {
          'fcmToken': token,
          'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      if (kDebugMode) {
        debugPrint(
          '✅ FCM token saved to Firestore for user: ${userId.length > 6 ? '${userId.substring(0, 6)}...' : userId}',
        );
      }
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('❌ Error saving FCM token: $e');
    }
  }

  /// معالجة الرسائل في المقدمة
  void _handleForegroundMessage(RemoteMessage message) {
    if (kDebugMode) {
      debugPrint(
        '[CALLDBG] _handleForegroundMessage ENTER | msgId=${message.messageId} | type=${message.data["type"]}',
      );
      debugPrint('📨 Foreground message received!');
      debugPrint('📨 Message keys: ${message.data.keys.toList()}');
    }

    final messageType = message.data['type'] as String?;
    final action = message.data['action'] as String?;

    // ✅ NEW: Log FCM notification receipt
    if (kDebugMode) {
      debugPrint('📱 FCM notification received: type=$messageType, action=$action');
    }

    // ✅ Handle end call / cancel call notification in foreground
    if (messageType == 'call_ended' || action == 'end_call' || messageType == 'cancel_call') {
      if (kDebugMode) {
        debugPrint('📴 Call ended notification received in foreground! Dismissing CallKit/ringing...');
      }
      unawaited(_voipCallService.endAllCalls());
      return;
    }

    // معالجة المكالمات الواردة
    if (messageType == 'incoming_call') {
      if (kDebugMode) {
        debugPrint('📞 Incoming call detected in foreground!');
      }

      // Extract appointmentId for logging
      final appointmentId = message.data['appointmentId'] as String? ?? '';
      if (kDebugMode) {
        debugPrint(
          '📱 Incoming call notification received for appointment: $appointmentId',
        );
      }

      // ✅ NEW: Log notification receipt to Firestore
      final userId = _auth.currentUser?.uid;
      if (userId != null && appointmentId.isNotEmpty) {
        // Intentionally not awaited - logging happens in background
        unawaited(
          _callMonitoring.logStructuredEvent(
            appointmentId: appointmentId,
            userId: userId,
            eventType: 'incoming_call_received',
            metadata: {
              'messageType': messageType,
              'appState': 'foreground',
              'callerName': message.data['callerName'],
              'channelName':
                  message.data['channelName'] ??
                  message.data['agoraChannelName'],
            },
          ),
        );
      }

      // Intentionally not awaited - call handling happens in background
      unawaited(_handleIncomingCall(message));
      return;
    }

    // معالجة الإشعارات العادية
    // On iOS, setForegroundNotificationPresentationOptions(alert: true) already
    // displays FCM notifications natively in foreground — only show a local
    // notification on Android to prevent duplicates on iOS.
    if (message.notification != null &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      if (kDebugMode) {
        debugPrint(
          '📨 Notification: ${message.notification?.title}',
        );
      }

      // عرض إشعار محلي
      unawaited(
        NotificationService().showNotification(
          id: message.hashCode,
          title: message.notification?.title ?? 'إشعار جديد',
          body: message.notification?.body ?? '',
        ),
      );
    }
  }
  
  /// معالجة المكالمة الواردة
  Future<void> _handleIncomingCall(RemoteMessage message) async {
    // ✅ اقرأ 'doctorName' أولاً (الاسم الذي يُرسَله Cloud Function)
    // ثم 'callerName' كـ fallback للتوافق مع الإصدارات القديمة
    final callerName =
        message.data['doctorName'] as String? ??
        message.data['callerName'] as String? ??
        'طبيب';
    final callerAvatar = message.data['callerAvatar'] as String? ?? '';
    final appointmentId = message.data['appointmentId'] as String? ?? '';
    final channelName =
        message.data['channelName'] as String? ??
        message.data['agoraChannelName'] as String? ??
        '';
    final callKey = '$appointmentId::$channelName';

    // Duplicate-call guard: drop repeated pushes for the same active call
    if (appointmentId.isNotEmpty &&
        channelName.isNotEmpty &&
        callKey == _lastProcessedCallKey) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ [FCMService] Duplicate incoming_call push dropped'
          ' | appointmentId=$appointmentId | channelName=$channelName',
        );
      }
      return;
    }
    if (appointmentId.isNotEmpty && channelName.isNotEmpty) {
      _lastProcessedCallKey = callKey;
    }

    // بيانات Agora للمكالمة
    final agoraToken = message.data['agoraToken'] as String?;
    final agoraChannelName =
        message.data['channelName'] as String? ??
        message.data['agoraChannelName'] as String?;
    final agoraUid = message.data['agoraUid'] != null
        ? int.tryParse(message.data['agoraUid'].toString())
        : null;

    if (kDebugMode) {
      debugPrint('📞 Showing incoming call from: $callerName');
    }

    // Update callStatus to ringing in Firestore so doctor knows patient device received the call
    if (appointmentId.isNotEmpty) {
      try {
        await _firestore.collection('appointments').doc(appointmentId).update({
          'callStatus': 'ringing',
        });
        if (kDebugMode) {
          debugPrint('📱 [FCMService] Updated callStatus to ringing for appointment: $appointmentId');
        }
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ [FCMService] Failed to update callStatus to ringing: $e');
        }
      }
    }

    // عرض شاشة المكالمة الواردة
    await _voipCallService.showIncomingCall(
      callerName: callerName,
      callerAvatar: callerAvatar,
      appointmentId: appointmentId,
      agoraToken: agoraToken,
      agoraChannelName: agoraChannelName,
      agoraUid: agoraUid,
    );

    // إرسال الحدث للمستمعين
    _incomingCallController.add(
      IncomingCallData(
        callerName: callerName,
        appointmentId: appointmentId,
        agoraChannelName: agoraChannelName,
      ),
    );
  }

  /// معالجة فتح التطبيق من الإشعار
  void _handleMessageOpenedApp(RemoteMessage message) {
    if (kDebugMode) {
      debugPrint('📨 App opened from notification');
      debugPrint('📨 Message type: ${message.data['type']}');
    }

    final type = NotificationType.fromString(message.data['type'] as String?);

    if (type == NotificationType.incomingCall) {
      // المستخدم ضغط على إشعار المكالمة — إعادة تعيين مفتاح إزالة التكرار
      // حتى لا يُحجب إظهار واجهة المكالمة مجددًا
      if (kDebugMode) {
        debugPrint('📞 User tapped on call notification — resetting dedup key');
      }
      // Reset dedup so the duplicate guard does not block re-showing the ring UI
      _lastProcessedCallKey = null;
      // Intentionally not awaited - call handling happens in background
      unawaited(_handleIncomingCall(message));
    } else if (type == NotificationType.missedCall) {
      final appointmentId = message.data['appointmentId'] as String?;
      if (kDebugMode) {
        debugPrint('📞 User tapped on missed call notification: ${appointmentId != null && appointmentId.length > 6 ? '${appointmentId.substring(0, 6)}...' : appointmentId}');
      }
      _navigateToAppointments();
    } else if (type == NotificationType.chatMessage) {
      // المستخدم ضغط على إشعار رسالة
      final chatId = message.data['chatId'] as String?;
      if (kDebugMode) {
        debugPrint('💬 User tapped on chat notification: $chatId');
      }
      // يمكن إضافة منطق التنقل هنا
    } else if (type == NotificationType.appointmentBookedDoctor ||
        type == NotificationType.appointmentReminderDoctor ||
        type == NotificationType.appointmentReminderPatient ||
        type == NotificationType.appointmentRescheduled) {
      // المستخدم ضغط على تذكير موعد أو إشعار حجز أو تأجيل موعد
      final appointmentId = message.data['appointmentId'] as String?;
      if (kDebugMode) {
        debugPrint(
          '📅 User tapped on appointment notification ($type): $appointmentId',
        );
      }

      if (appointmentId != null && appointmentId.isNotEmpty) {
        // التنقل لتفاصيل الموعد
        _navigateToAppointmentDetails(appointmentId);
      }
    }
  }

  void _navigateToAppointments() {
    final navigatorKey = getIt<GlobalKey<NavigatorState>>();
    final navigatorState = navigatorKey.currentState;
    if (navigatorState == null) {
      if (kDebugMode) {
        debugPrint('⚠️ Navigator state is null, cannot navigate to appointments');
      }
      return;
    }

    // Push is @awaitNotRequired — navigation proceeds without awaiting.
    unawaited(
      navigatorState.push(
        MaterialPageRoute<void>(
        builder: (_) => const AppointmentsManagementScreen(),
        ),
      ),
    );
  }

  /// التنقل لتفاصيل الموعد
  ///
  /// Navigates to [AppointmentsManagementScreen] and highlights [appointmentId].
  /// A dedicated AppointmentDetailsScreen does not exist yet; the appointments
  /// list is the correct landing page for appointment deep links.
  void _navigateToAppointmentDetails(String appointmentId) {
    final navigatorKey = getIt<GlobalKey<NavigatorState>>();
    final navigatorState = navigatorKey.currentState;
    if (navigatorState == null) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ Navigator state is null, cannot deep link to appointment $appointmentId',
        );
      }
      return;
    }

    if (kDebugMode) {
      debugPrint('🚀 Deep linking to appointment: $appointmentId');
    }
    // Push is @awaitNotRequired — navigation proceeds without awaiting.
    unawaited(
      navigatorState.push(
        MaterialPageRoute<void>(
        builder: (_) => const AppointmentsManagementScreen(),
        ),
      ),
    );
  }
  
  /// الحصول على FCM Token
  ///
  /// Retrieves the Firebase Cloud Messaging token for this device.
  /// This token is used to send push notifications to the specific device.
  ///
  /// Called from:
  /// - auth_repository_impl.dart during user signup
  /// - auth_repository_impl.dart during user login (to update token)
  ///
  /// Returns the FCM token string, or null if unavailable.
  Future<String?> getToken() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        if (kDebugMode) {
          debugPrint('📱 FCM Token: ${token.substring(0, 20)}...');
        }
        return token;
      }
      // If token is null, this might be an emulator without Play Services.
      if (kDebugMode) {
        debugPrint('⚠️ FCM Token is null. Returning mock token for emulator testing.');
        return 'emulator_mock_token_for_testing_purposes_only';
      }
      return null;
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ FCM Token fetch failed: $e. Returning mock token for emulator testing.');
        return 'emulator_mock_token_for_testing_purposes_only';
      }
      return null;
    }
  }

  /// الاشتراك في موضوع معين
  ///
  /// Subscribes this device to a specific FCM topic for targeted notifications.
  /// Topics allow sending notifications to groups of devices.
  ///
  /// Example topics: 'doctors', 'patients', 'appointments'
  Future<void> subscribeToTopic(String topic) async {
    await _messaging.subscribeToTopic(topic);
    if (kDebugMode) debugPrint('📢 Subscribed to topic: $topic');
  }

  /// إلغاء الاشتراك من موضوع
  ///
  /// Unsubscribes this device from a specific FCM topic.
  Future<void> unsubscribeFromTopic(String topic) async {
    await _messaging.unsubscribeFromTopic(topic);
    if (kDebugMode) debugPrint('📢 Unsubscribed from topic: $topic');
  }

  /// Reset the duplicate-call deduplication state.
  ///
  /// Call this after a call ends so a new call to the same appointment
  /// (e.g. doctor retries) is not silently dropped.
  void resetCallDeduplication() {
    _lastProcessedCallKey = null;
  }

  /// Clears the FCM token association in Firestore and deletes it from Firebase Messaging.
  ///
  /// Accepts an optional [explicitUserId] parameter to target the logged-out user document
  /// even if `_auth.currentUser` is cleared before execution.
  ///
  /// This prevents notifications for this user from being sent to this device
  /// after they have signed out.
  Future<void> clearFCMTokenOnLogout({String? explicitUserId}) async {
    if (kIsWeb) {
      try {
        final userId = explicitUserId ?? _auth.currentUser?.uid;
        if (userId != null) {
          await _firestore.collection('users').doc(userId).update({
            'fcmTokenWeb': FieldValue.delete(),
            'fcmTokenWebUpdatedAt': FieldValue.delete(),
          });
        }
        await _messaging.deleteToken();
        if (kDebugMode) debugPrint('✅ Web FCM token cleared on logout');
      } on Exception catch (e) {
        if (kDebugMode) debugPrint('❌ Error clearing web FCM token: $e');
      }
      return;
    }
    try {
      final userId = explicitUserId ?? _auth.currentUser?.uid;
      if (userId != null) {
        // 1. Clear the FCM token association in Firestore
        await _firestore.collection('users').doc(userId).update({
          'fcmToken': FieldValue.delete(),
          'fcmTokenUpdatedAt': FieldValue.delete(),
        });
        if (kDebugMode) {
          debugPrint('✅ FCM token cleared from Firestore for logged-out user: $userId');
        }
      }

      // 2. Delete the token from Firebase Messaging to prevent APNs/FCM delivery
      await _messaging.deleteToken();
      if (kDebugMode) {
        debugPrint('✅ FCM token deleted from Firebase Messaging on device');
      }
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('❌ Error clearing FCM token on logout: $e');
    }
  }

  /// التخلص من الموارد
  ///
  /// Disposes of resources used by FCMService.
  /// Lifecycle observer - refreshes FCM token when app resumes from background.
  /// مراقب دورة الحياة - يجدد توكن FCM عند عودة التطبيق من الخلفية.
  ///
  /// This is critical for ensuring call delivery after extended idle periods.
  /// Android Doze mode or OEM battery managers may invalidate the FCM socket
  /// connection; re-fetching the token forces the SDK to re-establish it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;

    final now = DateTime.now();
    if (!FCMService.shouldRefreshOnResume(_lastTokenRefreshTime, now)) return;
    _lastTokenRefreshTime = now;

    if (kIsWeb) {
      // توكن الويب يموت بصمت (إغلاق المتصفح/مسح بيانات الموقع) — محاولة تجديد
      // آلية عند عودة التبويب، خنقها 5 دقائق خارجياً ودقيقة داخل
      // _fetchAndSaveWebToken (المسار الذي يبدأه المستخدم يمرر force: true)
      unawaited(
        _fetchAndSaveWebToken().catchError((Object e) {
          if (kDebugMode) {
            debugPrint('⚠️ [FCMService] Web token refresh on resume failed: $e');
          }
          return false; // catchError على Future<bool> يجب أن يرجع bool
        }),
      );
      return;
    }

    if (kDebugMode) {
      debugPrint('🔄 [FCMService] App resumed — refreshing FCM token...');
    }

    // Fire-and-forget: do not block UI thread
    unawaited(
      _messaging.getToken().then((token) {
        if (token != null) {
          if (kDebugMode) {
            debugPrint(
              '✅ [FCMService] FCM token refreshed on resume: ${token.substring(0, 20)}...',
            );
          }
          _saveFCMToken(token).ignore();
        }
      }).catchError((Object e) {
        if (kDebugMode) {
          debugPrint('⚠️ [FCMService] Token refresh on resume failed: $e');
        }
      }),
    );
  }

  // ==================== Web (PWA) path — المرحلة 2 ====================

  bool _webListenersRegistered = false;
  DateTime? _lastWebTokenSave;

  /// أنواع المكالمات لا تُعرض على الويب إطلاقاً — فلترة مزدوجة مع الـ SW والخادم
  static bool isCallRelatedMessage(Map<String, Object?> data) {
    if (data['action'] == 'end_call') return true;
    final type = data['type'];
    if (type is! String) return false;
    const callTypes = <String>{
      'incoming_call',
      'call_ended',
      'cancel_call',
      'missed_call',
      'call_declined',
    };
    return callTypes.contains(type);
  }

  /// قرار خناق تجديد التوكن عند عودة التطبيق/التبويب — نقية لقابلية الاختبار.
  static bool shouldRefreshOnResume(DateTime? last, DateTime now) {
    return last == null || now.difference(last).inMinutes >= 5;
  }

  /// هل يدعم المتصفح الحالي إشعارات الويب من Firebase Messaging؟
  /// على Safari لنظام iOS بدون تثبيت PWA تكون Notification غير معرّفة،
  /// وهذه الدالة تمنع حدوث TypeError / Null check operator عند الإقلاع.
  Future<bool> isSupported() async {
    if (!kIsWeb) return true;
    try {
      return await _messaging.isSupported();
    } on Object catch (e) {
      if (kDebugMode) debugPrint('⚠️ [FCMService] isSupported failed: $e');
      return false;
    }
  }

  /// حالة صلاحية إشعارات الويب الحالية (لبطاقة الإعدادات في شاشة الإشعارات)
  Future<AuthorizationStatus> getWebNotificationStatus() async {
    try {
      final supported = await isSupported();
      if (!supported) {
        return AuthorizationStatus.notDetermined;
      }
      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus;
    } on Object catch (e) {
      if (kDebugMode) debugPrint('⚠️ [FCMService] getWebNotificationStatus failed: $e');
      return AuthorizationStatus.notDetermined;
    }
  }

  /// هل توكن الويب مسجَّل فعلاً في users/{uid}؟ الصلاحية وحدها لا تكفي —
  /// التوكن قد يكون مات وحُذف تنظيفاً خادمياً فتصمت كل الإشعارات (تشخيص 2026-09-26).
  /// `null` = غير معروف (لا مستخدم بعد — جلسة المصادقة قد تكون قيد الاستعادة).
  Future<bool?> isWebTokenRegistered() async {
    try {
      final supported = await isSupported();
      if (!supported) return false;
      final userId = _auth.currentUser?.uid;
      if (userId == null) return null;
      final snap = await _firestore.collection('users').doc(userId).get();
      final data = snap.data();
      final token = data?['fcmTokenWeb'];
      if (token is String && token.isNotEmpty) return true;
      return false;
    } on Object catch (e) {
      if (kDebugMode) debugPrint('⚠️ [FCMService] isWebTokenRegistered failed: $e');
      return null;
    }
  }

  /// تفعيل إشعارات الويب من إجراء المستخدم (بانر الرئيسية / بطاقة الإعدادات).
  /// يطلب الصلاحية، ثم يسجل المستمعين ويجلب التوكن ويحفظه في users/{uid}.fcmTokenWeb.
  /// Returns: هل مُنحت الصلاحية وحُفظ التوكن.
  Future<bool> enableWebNotifications() async {
    try {
      final supported = await isSupported();
      if (!supported) {
        if (kDebugMode) debugPrint('⚠️ [FCMService] Web notifications not supported on this browser');
        return false;
      }
      final settings = await _messaging.requestPermission();
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!granted) {
        if (kDebugMode) debugPrint('❌ [FCMService] Web notification permission denied');
        return false;
      }

      _registerWebListeners();
      // force: المستخدم بدأ التفعيل بنفسه — خناق الدقيقة قد يتركه بلا توكن
      // إن جرى حفظ عند الإقلاع قبل ثوانٍ (ضروري لإثبات إعادة التفعيل في E2E)
      return _fetchAndSaveWebToken(force: true);
    } on Object catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] enableWebNotifications failed: $e');
      return false;
    }
  }

  /// المسار الويبي عند الإقلاع: يفعّل فقط إذا كانت الصلاحية ممنوحة سابقاً —
  /// لا مطالبة تلقائية أبداً (المطالبة من البانر/الإعدادات فقط).
  Future<void> _initializeWeb() async {
    try {
      final supported = await isSupported();
      if (!supported) {
        if (kDebugMode) {
          debugPrint('ℹ️ [FCMService] Web notifications not supported on this browser (e.g. iOS Safari)');
        }
        return;
      }
      final status = await getWebNotificationStatus();
      if (status != AuthorizationStatus.authorized &&
          status != AuthorizationStatus.provisional) {
        if (kDebugMode) {
          debugPrint('ℹ️ [FCMService] Web notifications not granted yet ($status) — بانر التفعيل يتولى الطلب');
        }
        return;
      }
      _registerWebListeners();
      await _fetchAndSaveWebToken();
      final initial = await _messaging.getInitialMessage();
      if (initial != null) {
        _handleWebMessageOpenedApp(initial);
      }
      if (kDebugMode) debugPrint('✅ FCM Service initialized (web)');
    } on Object catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Web init failed: $e');
    }
  }

  void _registerWebListeners() {
    if (_webListenersRegistered) return;
    _webListenersRegistered = true;
    _onMessageSub = FirebaseMessaging.onMessage.listen(_handleWebForegroundMessage);
    _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleWebMessageOpenedApp,
    );
    _messaging.onTokenRefresh.listen((newToken) {
      _saveWebFCMToken(newToken).ignore();
    });
    // الاشتراك غير محفوظ عمداً — FCMService @LazySingleton يعيش عمر التطبيق
    // (نفس نمط المسار الجوال أعلاه؛ لا حاجة للإلغاء في dispose)
    _auth.authStateChanges().listen((user) {
      if (user != null) {
        _fetchAndSaveWebToken().ignore();
      }
    });
    // مراقب دورة الحياة يعمل على الويب (Flutter 3.13+) — يقود الشفاء الذاتي.
    // التسجيل هنا (المشترك بين الإقلاع والتفعيل) لا في _initializeWeb، حتى
    // يحصل عليه مَن يفعّل من البانر في نفس الجلسة قبل أي إعادة تحميل
    WidgetsBinding.instance.addObserver(this);
  }

  Future<bool> _fetchAndSaveWebToken({bool force = false}) async {
    // Throttle: لا تجلب التوكن أكثر من مرة كل دقيقة (استدعاءات متتالية من
    // بانر + auth) — إلا في المسار الذي يبدأه المستخدم صراحة (force)
    final now = DateTime.now();
    if (!force &&
        _lastWebTokenSave != null &&
        now.difference(_lastWebTokenSave!).inMinutes < 1) {
      return true;
    }
    try {
      const vapidKey = String.fromEnvironment('VAPID_PUBLIC_KEY');
      if (vapidKey.isEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️ [FCMService] VAPID_PUBLIC_KEY مفقود — إشعارات الويب معطلة');
        }
        return false;
      }
      final token = await _messaging.getToken(vapidKey: vapidKey);
      if (token == null) return false;
      _lastWebTokenSave = now;
      await _saveWebFCMToken(token);
      return true;
    } on Object catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Web getToken failed: $e');
      return false;
    }
  }

  /// حفظ توكن الويب في users/{uid}.fcmTokenWeb — مع فك ارتباطه من أي مستند
  /// مستخدم آخر (نفس منطق _saveFCMToken للجوال) لمنع تسرب الإشعارات بين الحسابات.
  Future<void> _saveWebFCMToken(String token) async {
    try {
      final userId = _auth.currentUser?.uid;
      if (userId == null) {
        if (kDebugMode) debugPrint('❌ [FCMService] Cannot save web token: not signed in');
        return;
      }

      try {
        final existing = await _firestore
            .collection('users')
            .where('fcmTokenWeb', isEqualTo: token)
            .get();
        for (final doc in existing.docs) {
          if (doc.id != userId) {
            await doc.reference.update({
              'fcmTokenWeb': FieldValue.delete(),
              'fcmTokenWebUpdatedAt': FieldValue.delete(),
            });
            if (kDebugMode) {
              debugPrint('🧹 Disassociated web token from previous user: ${doc.id}');
            }
          }
        }
      } on Exception catch (e) {
        if (kDebugMode) debugPrint('⚠️ [FCMService] Web token disassociate warning: $e');
      }

      await _firestore.collection('users').doc(userId).set(
        {
          'fcmTokenWeb': token,
          'fcmTokenWebUpdatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      if (kDebugMode) debugPrint('✅ Web FCM token saved for user: $userId');
    } on Object catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Error saving web token: $e');
    }
  }

  /// رسالة أثناء فتح التبويب: المكالمات توجه لمنسق الويب، والباقي بانر داخلي
  void _handleWebForegroundMessage(RemoteMessage message) {
    if (isCallRelatedMessage(message.data)) {
      getIt<WebCallCoordinator>().handleFcmData(message.data);
      return;
    }
    _showWebForegroundBanner(message);
  }

  void _showWebForegroundBanner(RemoteMessage message) {
    final navigatorKey = getIt<GlobalKey<NavigatorState>>();
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final title =
        message.notification?.title ??
        message.data['title'] as String? ??
        'إشعار جديد';
    final body =
        message.notification?.body ?? message.data['body'] as String? ?? '';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(title == body || body.isEmpty ? title : '$title\n$body'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'عرض',
          onPressed: () => _handleWebMessageOpenedApp(message),
        ),
      ),
    );
  }

  /// فتح التطبيق من إشعار على الويب — نفس توجيه الجوال عدا مسارات المكالمات/VoIP
  void _handleWebMessageOpenedApp(RemoteMessage message) {
    if (kDebugMode) {
      debugPrint('📨 [Web] Notification opened: ${message.data['type']}');
    }
    if (isCallRelatedMessage(message.data)) return;

    final type = NotificationType.fromString(message.data['type'] as String?);
    if (type == NotificationType.appointmentBookedDoctor ||
        type == NotificationType.appointmentReminderDoctor ||
        type == NotificationType.appointmentReminderPatient ||
        type == NotificationType.appointmentRescheduled ||
        type == NotificationType.appointmentCompleted ||
        type == NotificationType.appointmentNotCompleted ||
        type == NotificationType.confirmationExpired ||
        type == NotificationType.missedCall) {
      final appointmentId = message.data['appointmentId'] as String?;
      if (appointmentId != null && appointmentId.isNotEmpty) {
        _navigateToAppointmentDetails(appointmentId);
      }
    }
  }

  /// Cancels message subscriptions and closes the incoming call stream controller.
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_onMessageSub?.cancel());
    unawaited(_onMessageOpenedAppSub?.cancel());
    unawaited(_callEventSub?.cancel());
    _webListenersRegistered = false;
    _onMessageSub = null;
    _onMessageOpenedAppSub = null;
    _callEventSub = null;
    // Intentionally not awaited - cleanup happens in background
    unawaited(_incomingCallController.close());
  }
}

/// بيانات المكالمة الواردة
///
/// Data class containing information about an incoming call.
/// Used by FCMService to notify listeners about incoming calls.
///
/// Properties:
/// - callerName: Name of the person calling
/// - appointmentId: ID of the appointment associated with the call
/// - agoraChannelName: Agora channel name for the video call
class IncomingCallData {
  IncomingCallData({
    required this.callerName,
    required this.appointmentId,
    this.agoraChannelName,
  });

  final String callerName;
  final String appointmentId;
  final String? agoraChannelName;
}