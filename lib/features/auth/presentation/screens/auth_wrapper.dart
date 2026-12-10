import 'dart:async';

import 'package:elajtech/app/app_providers.dart';
import 'package:elajtech/core/services/appointment_completion_service.dart';
import 'package:elajtech/features/auth/presentation/mixins/call_handler_mixin.dart';
import 'package:elajtech/features/auth/presentation/screens/login_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/auth/presentation/widgets/active_call_floating_banner.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/widgets/app_loading_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Authentication gate that chooses login, loading, or the role dashboard.
///
/// مغلف المصادقة الذي يختار شاشة الدخول أو التحميل أو لوحة الدور المناسبة.
///
/// Usage / الاستخدام:
/// ```dart
/// const AuthWrapper();
/// ```
class AuthWrapper extends ConsumerStatefulWidget {
  const AuthWrapper({super.key, this.completeAppointment});

  /// Optional appointment completion hook used by tests and doctor cleanup.
  ///
  /// دالة اختيارية لإكمال الموعد تستخدمها الاختبارات وتنظيف جلسة الطبيب.
  ///
  /// Usage / الاستخدام:
  /// ```dart
  /// AuthWrapper(completeAppointment: completeAppointment);
  /// ```
  final Future<CompletionResult> Function({
    required String appointmentId,
    required String doctorId,
  })?
  completeAppointment;

  @override
  ConsumerState<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends ConsumerState<AuthWrapper>
    with WidgetsBindingObserver, CallHandlerMixin<AuthWrapper> {
  @override
  Future<CompletionResult> Function({
    required String appointmentId,
    required String doctorId,
  })?
  get completeAppointment => widget.completeAppointment;

  @override
  Widget build(BuildContext context) {
    // مراقبة حالة المصادقة
    final authState = ref.watch(authProvider);

    // ✅ Fix: pop جميع الـ routes المدفوعة عند تسجيل الخروج
    // يحل مشكلة PatientProfileScreen التي تبقى فوق LoginScreen بعد logout
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (!mounted) return;
      final userLoggedOut =
          (previous?.isAuthenticated ?? false) &&
          !next.isAuthenticated &&
          !next.isLoading;

      if (userLoggedOut) {
        if (kDebugMode) {
          debugPrint(
            '🧹 [AuthWrapper] logout detected → clearing navigator stack',
          );
        }
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.popUntil((route) => route.isFirst);
        }
      }
    });

    if (kDebugMode) {
      debugPrint(
        '🧭 [AuthWrapper] auth snapshot'
        ' | isLoading=${authState.isLoading}'
        ' | isAuthenticated=${authState.isAuthenticated}'
        ' | hasUser=${authState.user != null}'
        ' | userType=${authState.user?.userType.name}'
        ' | isActive=${authState.user?.isActive}',
      );
    }

    // 1. انتظار فحص المكالمة المعلقة
    if (isCheckingPendingCall) {
      return const AppLoadingScreen();
    }

    // 2. انتظار فحص الجلسة عند تشغيل التطبيق لأول مرة
    if (authState.isInitialCheck) {
      if (kDebugMode) debugPrint('🧭 [AuthWrapper] waiting for initial auth check');
      return const AppLoadingScreen();
    }

    // 3. انتظار تحميل حالة المصادقة للحسابات المسجلة بالفعل
    if (authState.isLoading && authState.isAuthenticated) {
      return const AppLoadingScreen();
    }

    // 4. المستخدم غير مسجل → وضع الضيف (تصفح الخدمات والأطباء بدون تسجيل دخول)
    if (!authState.isAuthenticated) {
      if (kDebugMode) {
        debugPrint(
          '🧭 [AuthWrapper] navigation decision -> PatientDashboard (Guest)',
        );
      }
      return ref.watch(patientDashboardProvider);
    }

    // 4. حالة سباق: مسجل ولكن بيانات المستخدم لم تحمل بعد → شاشة التحميل
    if (authState.user == null) {
      if (kDebugMode) {
        debugPrint(
          '🚫 [AuthWrapper] patient redirect blocked reason=authenticated-without-user',
        );
      }
      return const AppLoadingScreen();
    }

    final authenticatedUser = authState.user;
    if (authenticatedUser == null) {
      return const AppLoadingScreen();
    }

    if (!authenticatedUser.isActive) {
      if (kDebugMode) {
        debugPrint('🚫 [AuthWrapper] blocked inactive account');
      }
      return const LoginScreen();
    }

    // 4. المستخدم مسجل + مكالمة معلقة → انضم للمكالمة
    joinPendingCallAfterBuild();


    // 5. توجيه المستخدم بناءً على نوع حسابه
    final userType = authenticatedUser.userType;
    if (kDebugMode) {
      debugPrint('🧭 [AuthWrapper] navigation decision -> ${userType.name}');
    }
    
    final dashboardWidget = switch (userType) {
      UserType.admin => ref.watch(adminDashboardProvider),
      UserType.doctor => ref.watch(doctorDashboardProvider),
      UserType.patient => ref.watch(patientDashboardProvider),
    };

    return Stack(
      children: [
        dashboardWidget,
        if (userType == UserType.patient && !kIsWeb)
          const ActiveCallFloatingBanner(),
      ],
    );
  }
}
