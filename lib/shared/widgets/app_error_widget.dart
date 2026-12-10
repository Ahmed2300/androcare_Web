import 'package:elajtech/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// واجهة الخطأ الموحدة — تُعرض عند اعتراض FeatureErrorBoundary لخطأ في الرسم
/// Unified error fallback widget displayed when FeatureErrorBoundary catches a render error.
///
/// Usage: `AppErrorWidget(onRetry: _retry, showContactSupport: false)`
class AppErrorWidget extends StatelessWidget {
  /// ينشئ واجهة الخطأ الموحدة.
  /// Creates the unified error fallback widget.
  const AppErrorWidget({
    super.key,
    this.onRetry,
    this.showContactSupport = false,
    this.message,
  });

  /// يُستدعى عند الضغط على زر "إعادة المحاولة". إذا كان null فلا يُعرض الزر.
  /// Called when the Retry button is tapped. Null means no retry button is shown.
  final VoidCallback? onRetry;

  /// عندما تكون true تُعرض رسالة "يرجى التواصل مع الدعم الفني" بدلاً من زر الإعادة.
  /// When true, shows contact-support text instead of the Retry button.
  final bool showContactSupport;

  /// رسالة الخطأ المخصصة. إذا كانت null يُستخدم النص الافتراضي.
  /// Optional override for the error message. Defaults to the standard Arabic message when null.
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                const SizedBox(height: 16),
                Text(
                  message ?? 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'An unexpected error occurred. Please try again.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                if (showContactSupport)
                  const Text(
                    'يرجى التواصل مع الدعم الفني\nPlease contact support',
                    textAlign: TextAlign.center,
                  )
                else if (onRetry != null)
                  ElevatedButton(
                    onPressed: onRetry,
                    child: const Text('إعادة المحاولة / Retry'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
