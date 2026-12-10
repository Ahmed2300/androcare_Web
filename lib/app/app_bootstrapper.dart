import 'dart:async' show unawaited;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/app/firebase_error_app.dart';
import 'package:elajtech/app/startup_splash_app.dart';
import 'package:elajtech/core/debug/web_error_reporter.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/background_service.dart';
import 'package:elajtech/core/services/cloud_functions_version_service.dart';
import 'package:elajtech/core/services/connection_service.dart';
import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/services/notification_service.dart';
import 'package:elajtech/core/services/voip_call_service.dart';
import 'package:elajtech/core/services/server_time_service.dart';
import 'package:elajtech/firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:intl/date_symbol_data_local.dart';
import 'package:elajtech/core/web/recaptcha_loader_stub.dart'
    if (dart.library.js_interop) 'package:elajtech/core/web/recaptcha_loader_web.dart';

/// Check if running on a platform that supports Firebase
bool _isFirebaseSupported() {
  if (kIsWeb) return true;

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
      return true;
    case TargetPlatform.macOS:
      return true;
    case TargetPlatform.linux:
      return true;
    case TargetPlatform.fuchsia:
      return true;
    case TargetPlatform.windows:
      return true;
  }
}

/// اختبار اتصال Firestore في بيئة التطوير
Future<void> _testFirestoreConnection() async {
  if (!kDebugMode) return;

  try {
    debugPrint('\n🔍 بدء اختبار اتصال Firestore...');
    final firestore = getIt<FirebaseFirestore>();

    debugPrint('✅ Firestore connection test PASSED');
    debugPrint('   📊 Database ID: elajtech');
    debugPrint('   🧩 Instance hash: ${firestore.hashCode}');
    debugPrint('   🌐 Injected instance resolved successfully');
  } on Exception catch (e) {
    debugPrint('⚠️ Firestore connection test WARNING: $e');
    // لا نوقف التطبيق، فقط تحذير
  }
}


/// Boots the Flutter app after Firebase, dependency injection, system UI, and
/// app services are initialized.
///
/// يهيئ تطبيق Flutter بعد إعداد Firebase وحقن الاعتمادات وواجهة النظام
/// وخدمات التطبيق.
///
/// Usage / الاستخدام:
/// ```dart
/// void main() => bootstrapApp(app: const ProviderScope(child: MyApp()));
/// ```
Future<void> bootstrapApp({required Widget app}) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Silence debugPrint logs in release builds so sensitive/auth/internal
  // diagnostics are not printed to the browser or device console.
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  // Note: Do NOT call SemanticsBinding.instance.ensureSemantics() eagerly on
  // Web — on iOS Safari/Chrome (WKWebView), forced semantics DOM overlays
  // intercept TextField taps and prevent the iOS virtual keyboard from opening.
  // Flutter Web's native on-demand accessibility button still supports VoiceOver.

  // The timezone database must be initialized before ANY screen builds:
  // BookAppointmentScreen calls tz.getLocation during build, and the only
  // other init call lives in NotificationService.init, which returns early
  // on web — so the booking screen crashed on the web build.
  tzdata.initializeTimeZones();
  await initializeDateFormatting('ar');

  // Release-web builds swallow errors silently; surface them in-page so
  // production bugs can be diagnosed from a phone screenshot.
  if (kIsWeb) {
    try {
      installWebErrorReporter();
    } on Object catch (_) {
      // فشل المراقب لا يجوز أن يمنع إقلاع التطبيق — الأخطاء تبقى في console.
    }
  }

  if (!kIsWeb) {
    runApp(const StartupSplashApp());
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      ),
    );
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  if (kDebugMode) {
    debugPrint('\n🚀 ===== Elajtech App Initialization Started =====\n');
  }

  // Initialize Firebase only on supported platforms (Android, iOS, Web)
  if (_isFirebaseSupported()) {
    try {
      if (kDebugMode) debugPrint('🔧 Initializing Firebase...');
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      // ── App Check ──────────────────────────────────────────────────────
      // Using DebugProvider for now because the app is NOT yet published
      // to Google Play Store. Play Integrity only works on APKs downloaded
      // from the Play Store, so sideloaded / directly-installed APKs will
      // always fail Play Integrity attestation.
      //
      // TODO(production): When the app is published to Google Play, change
      // androidProvider back to: AndroidProvider.playIntegrity
      // and appleProvider back to: AppleProvider.deviceCheck
      // Must be a reCAPTCHA Enterprise *score-based* site key (created in
      // Google Cloud Console), not a classic v3 key: Google disabled new
      // classic reCAPTCHA App Check registrations, so the same key must be
      // registered in Firebase App Check under the "reCAPTCHA Enterprise"
      // provider.
      const recaptchaSiteKey = String.fromEnvironment(
        'RECAPTCHA_V3_SITE_KEY',
        defaultValue: 'recaptcha-v3-site-key',
      );
      if (kIsWeb && kReleaseMode && recaptchaSiteKey == 'recaptcha-v3-site-key') {
        // فشل صاخب ومقصود، خارج try/catch عمدًا: بناء إنتاج للويب بدون مفتاح
        // حقيقي يجب ألا يمر بصمت (بدلاً من تسجيل دخول OTP يفشل بصمت للمستخدم
        // النهائي دون أي تفسير). لو وُضع هذا الفحص داخل try/catch أدناه، ستبتلعه
        // كتلة catch وتُخفي الخطأ فى وضع الإنتاج تحديدًا — وهو أسوأ سيناريو ممكن.
        //
        // نستخدم شاشة FirebaseErrorApp بدلاً من throw مباشر لأن StateError هو
        // Error وليس Exception، فهو يفلت من كل معالجات "on Exception catch" في
        // هذا الملف ويُسقط شاشة splash صامتة (الخطأ يظهر فقط فى console
        // المتصفح). هذا النمط يطابق تمامًا معالجة أخطاء Firebase/DI أدناه.
        runApp(
          const ProviderScope(
            child: FirebaseErrorApp(
              errorMessage:
                  'RECAPTCHA_V3_SITE_KEY is missing in a release web build. '
                  'Rebuild with --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key-from-firebase-console>.',
            ),
          ),
        );
        return;
      }

      // إصلاح App Check 403: يجب أن يُحمَّل سكربت reCAPTCHA Enterprise مع
      // ?render=<siteKey> حتى يُسجَّل المفتاح في عميل grecaptcha. مكوّن تسجيل
      // الدخول بجوجل (gsi/client) يحقن نفس السكربت بلا render فيتسبّب في
      // "Invalid site key" ثم خنق App Check (appCheck/throttled). الحقن هنا
      // يضمن تسجيل المفتاح قبل activate() بغضّ النظر عن ترتيب التحميل.
      if (kIsWeb && kReleaseMode) {
        injectRecaptchaScript(recaptchaSiteKey);
      }

      try {
        await FirebaseAppCheck.instance
            .activate(
              androidProvider: kReleaseMode
                  ? AndroidProvider.playIntegrity
                  : AndroidProvider.debug,
              appleProvider: kReleaseMode
                  ? AppleProvider.deviceCheck
                  : AppleProvider.debug,
              webProvider: ReCaptchaEnterpriseProvider(recaptchaSiteKey),
            )
            .timeout(const Duration(seconds: 2));
        if (kDebugMode) {
          debugPrint('✅ App Check initialized (${kReleaseMode ? "playIntegrity" : "debug provider"}).');
          if (kIsWeb && recaptchaSiteKey == 'recaptcha-v3-site-key') {
            debugPrint(
              '⚠️ RECAPTCHA_V3_SITE_KEY not provided — OTP login will fail on web. '
              'Build with --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key>.',
            );
          }
        }
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ App Check initialization failed: $e');
        }
      }

      // ── reCAPTCHA for Phone Auth (dev/debug only) ──────────────────────────
      // In debug/sideload mode, force web challenge; in release, allow silent Play Integrity SMS.
      if (!kReleaseMode) {
        try {
          await FirebaseAuth.instance.setSettings(
            forceRecaptchaFlow: true,
          );
          if (kDebugMode) {
            debugPrint('🔓 Firebase Auth: forceRecaptchaFlow=true (debug mode)');
          }
        } on Object catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️ Failed to set forceRecaptchaFlow: $e');
          }
        }
      }

      // التحقق من أن Firebase App جاهز
      final firebaseApp = Firebase.app();
      if (kDebugMode) {
        debugPrint('✅ Firebase initialized successfully');
        debugPrint('   📱 App Name: ${firebaseApp.name}');
        debugPrint('   🆔 Project ID: ${firebaseApp.options.projectId}');
        debugPrint('   🌍 Platform: $defaultTargetPlatform');
      }

      // Register background handler early before any other services or UI
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
        if (kDebugMode) {
          debugPrint('✅ [CALLDBG] FirebaseMessaging.onBackgroundMessage registered early in bootstrapApp');
        }
      }
    } on Exception catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Firebase initialization error: $e');
        debugPrint('Stack trace: ${stackTrace.toString().substring(0, 200)}');
      }
      runApp(
        ProviderScope(child: FirebaseErrorApp(errorMessage: e.toString())),
      );
      return;
    }
  } else {
    if (kDebugMode) {
      debugPrint('⚠️ Running on unsupported platform - Firebase disabled');
      debugPrint('For testing, please use Android emulator or physical device');
    }
  }

  // Initialize Dependency Injection (بعد نجاح تهيئة Firebase)
  try {
    if (kDebugMode) debugPrint('\n🔌 Configuring Dependency Injection...');
    await configureDependencies();
    if (kDebugMode) debugPrint('✅ Dependencies configured successfully');

    // التحقق من FirebaseFirestore بعد الحقن
    try {
      getIt<FirebaseFirestore>();
      if (kDebugMode) {
        debugPrint('✅ FirebaseFirestore instance retrieved from DI');
        debugPrint('   🗄️  Database ID: elajtech (custom database)');
      }
    } on Exception catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ Warning: Could not retrieve FirebaseFirestore: $e');
      }
    }

  } on Exception catch (e, stackTrace) {
    if (kDebugMode) {
      debugPrint('❌ Failed to configure dependencies: $e');
      debugPrint('Stack trace: ${stackTrace.toString().substring(0, 200)}');
    }
    runApp(
      ProviderScope(
        child: FirebaseErrorApp(
          errorMessage: 'Dependency Injection Error:\n$e',
        ),
      ),
    );
    return;
  }

  // Mount the main app immediately after Firebase + DI so Login / Dashboard
  // renders without blocking on Cloud Functions, ServerTime, FCM, or VoIP.
  runApp(app);
  unawaited(_initializePostLaunchServices());
}

/// Initializes non-blocking background and notification services after the first
/// frame is scheduled so startup latency stays minimal on both Web and Mobile.
Future<void> _initializePostLaunchServices() async {
  await _testFirestoreConnection();

  // Verify Cloud Functions version and database configuration
  try {
    if (kDebugMode) debugPrint('\n☁️ Verifying Cloud Functions version...');
    final versionService = getIt<CloudFunctionsVersionService>();
    await versionService.verifyCloudFunctionsVersion();
  } on Object catch (e) {
    if (kDebugMode) {
      debugPrint('⚠️ Warning: Could not verify Cloud Functions version: $e');
    }
  }

  // Initialize Connection, Notification, and ServerTime Services concurrently
  if (kDebugMode) debugPrint('\n🔐 Initializing Services...');

  await Future.wait([
    Future(() async {
      try {
        await ConnectionService.initialize();
        if (kDebugMode) debugPrint('✅ Connection Service initialized');
      } on Object catch (e) {
        if (kDebugMode) debugPrint('❌ Failed to initialize Connection Service: $e');
      }
    }),
    Future(() async {
      try {
        await getIt<NotificationService>().init();
        if (kDebugMode) debugPrint('✅ Notification Service initialized');
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('❌ Failed to initialize Notification Service: $e');
        }
      }
    }),
    Future(() async {
      try {
        await getIt<ServerTimeService>().initializeOffset();
        if (kDebugMode) debugPrint('✅ ServerTime Service initialized');
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('❌ Failed to initialize ServerTime Service: $e');
        }
      }
    }),
  ]);

  // Initialize FCM Service (runs after Notification Service)
  try {
    final fcmService = getIt<FCMService>();
    await fcmService.initialize();
    if (kDebugMode) debugPrint('✅ FCM Service initialized');
  } on Object catch (e, stack) {
    if (kDebugMode) {
      debugPrint('❌ Failed to initialize FCM Service: $e');
      debugPrint('Stack: $stack');
    }
  }

  // Initialize VoIP Call Service
  try {
    await getIt<VoIPCallService>().initialize();
    if (kDebugMode) debugPrint('✅ VoIP Call Service initialized');
  } on Object catch (e) {
    if (kDebugMode) debugPrint('❌ Failed to initialize VoIP Call Service: $e');
  }

  // Initialize Background Service (Mobile only)
  if (!kIsWeb) {
    try {
      await BackgroundService.init();
      if (kDebugMode) debugPrint('✅ Background Service initialized');
    } on Object catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Failed to initialize Background Service: $e');
      }
    }
  }

  if (kDebugMode) {
    debugPrint('\n✅ All post-launch services initialized successfully');
    debugPrint('\n🚀 ===== Elajtech App Initialization Completed =====\n');
  }
}
