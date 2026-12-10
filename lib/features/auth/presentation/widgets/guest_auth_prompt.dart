import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Prompt widget displayed to guest users on restricted screens or tabs
/// (such as Appointments, Medical Records, or guarded booking routes).
///
/// واجهة تُعرض للزائر عند فتح شاشات أو تبويبات تتطلب تسجيل الدخول مثل
/// المواعيد أو السجل الطبي أو صفحة الحجز المباشر.
///
/// Usage / الاستخدام:
/// ```dart
/// const GuestAuthPrompt(
///   title: 'مواعيدي',
///   message: 'سجّل دخولك لعرض وإدارة مواعيدك الطبية',
///   icon: Icons.calendar_today_outlined,
/// );
/// ```
class GuestAuthPrompt extends ConsumerWidget {
  const GuestAuthPrompt({
    required this.title,
    required this.message,
    required this.icon,
    super.key,
  });

  /// Title shown above the prompt description.
  final String title;

  /// Descriptive Arabic explanation telling the guest why sign-in is required.
  final String message;

  /// Leading icon displayed inside the prompt badge.
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 40,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                CustomButton(
                  text: 'تسجيل الدخول / حساب جديد',
                  icon: Icons.login_rounded,
                  height: 52,
                  onPressed: () async {
                    await ensureAuthenticated(
                      context,
                      ref,
                      reasonMessage: message,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
