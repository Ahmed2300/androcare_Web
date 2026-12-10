import 'dart:async';

import 'package:elajtech/shared/widgets/app_error_widget.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// حاجز الأخطاء لشاشات التطبيق — يعترض أخطاء الرسم المتزامنة ويعرض AppErrorWidget
/// Screen-level error boundary — intercepts synchronous render errors and shows AppErrorWidget.
///
/// يدعم إعادة المحاولة بحد أقصى 3 مرات قبل عرض رسالة "تواصل مع الدعم".
/// Supports up to 3 retry attempts before showing a contact-support message.
///
/// Usage:
/// ```dart
/// return FeatureErrorBoundary(
///   screenName: 'AppointmentScreen',
///   builder: (_) => AppointmentScreenContent(),
/// );
/// ```
class FeatureErrorBoundary extends StatefulWidget {
  /// ينشئ حاجز أخطاء لشاشة محددة.
  /// Creates an error boundary for a specific named screen.
  const FeatureErrorBoundary({
    required this.builder,
    required this.screenName,
    this.fallbackMessage,
    super.key,
  });

  /// منشئ الواجهة المحمية — يُستدعى داخل try-catch.
  /// The protected widget builder — called inside a try-catch block.
  final WidgetBuilder builder;

  /// معرّف الشاشة الآمن لـ Crashlytics — يجب ألا يحتوي على PHI أو بيانات شخصية.
  /// Safe screen identifier for Crashlytics — must not contain PHI or personal data.
  final String screenName;

  /// رسالة خطأ مخصصة اختيارية تُعرض بدلاً من الرسالة الافتراضية.
  /// Optional custom error message shown instead of the default Arabic message.
  final String? fallbackMessage;

  @override
  State<FeatureErrorBoundary> createState() => _FeatureErrorBoundaryState();
}

class _FeatureErrorBoundaryState extends State<FeatureErrorBoundary> {
  bool _hasError = false;
  int _retryCount = 0;
  String? _lastErrorType;

  void _retry() {
    setState(() {
      _hasError = false;
    });
  }

  void _reportError(Object error) {
    _lastErrorType = error.runtimeType.toString();
    if (kDebugMode || kIsWeb) {
      debugPrint(
        '[FeatureErrorBoundary] screen:${widget.screenName} | errorType:$_lastErrorType',
      );
    } else {
      try {
        unawaited(
          FirebaseCrashlytics.instance.recordError(
            error,
            null,
            information: [
              'screen: ${widget.screenName}',
              'errorType: $_lastErrorType',
            ],
          ),
        );
      } on Object catch (_) {
        // Crashlytics unavailable in this environment — error is already handled
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return AppErrorWidget(
        message: widget.fallbackMessage,
        onRetry: _retryCount < 3 ? _retry : null,
        showContactSupport: _retryCount >= 3,
      );
    }
    try {
      final child = widget.builder(context);
      _retryCount = 0;
      return child;
    } on Object catch (error) {
      _hasError = true;
      _retryCount++;
      _reportError(error);
      return AppErrorWidget(
        message: widget.fallbackMessage,
        onRetry: _retryCount < 3 ? _retry : null,
        showContactSupport: _retryCount >= 3,
      );
    }
  }
}
