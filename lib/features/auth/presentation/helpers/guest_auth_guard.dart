import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/presentation/screens/login_screen.dart';
import 'package:elajtech/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/register/presentation/screens/patient_register_screen.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _GuestAuthChoice {
  registerPhone,
  loginPhone,
  loginEmail,
}

/// Ensures the current user is authenticated and active before continuing a
/// protected action such as booking an appointment or purchasing a package.
///
/// يتحقق من تسجيل دخول المستخدم ونشاط حسابه قبل متابعة إجراء محمي مثل حجز موعد
/// أو شراء باقة علاجية، ويعرض للزائر نافذة تسجيل دخول أو إنشاء حساب سريع.
///
/// Usage / الاستخدام:
/// ```dart
/// final allowed = await ensureAuthenticated(
///   context,
///   ref,
///   reasonMessage: 'يرجى تسجيل الدخول لإتمام الحجز',
/// );
/// if (!allowed || !context.mounted) return;
/// ```
Future<bool> ensureAuthenticated(
  BuildContext context,
  WidgetRef ref, {
  String? reasonMessage,
}) async {
  final current = ref.read(authProvider);
  if (current.isAuthenticated &&
      current.user != null &&
      current.user!.isActive) {
    return true;
  }

  final choice = await showModalBottomSheet<_GuestAuthChoice>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_person_outlined,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'تسجيل الدخول أو إنشاء حساب',
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                reasonMessage ??
                    'يرجى تسجيل الدخول أو إنشاء حساب سريع بالاسم ورقم الموبايل للمتابعة.',
                style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              CustomButton(
                text: 'إنشاء حساب جديد (الاسم والموبايل)',
                icon: Icons.person_add_alt_1_outlined,
                height: 52,
                onPressed: () => Navigator.of(
                  sheetContext,
                ).pop(_GuestAuthChoice.registerPhone),
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'تسجيل الدخول برقم الموبايل',
                icon: Icons.phone_android_outlined,
                isOutlined: true,
                height: 52,
                onPressed: () => Navigator.of(
                  sheetContext,
                ).pop(_GuestAuthChoice.loginPhone),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(
                  sheetContext,
                ).pop(_GuestAuthChoice.loginEmail),
                child: const Text(
                  'دخول الأطباء أو بالبريد الإلكتروني',
                  style: TextStyle(color: AppColors.textSecondaryLight),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  if (choice == null || !context.mounted) {
    return false;
  }

  final Widget destination = switch (choice) {
    _GuestAuthChoice.registerPhone =>
      const PatientRegisterScreen(returnOnSuccess: true),
    _GuestAuthChoice.loginPhone =>
      const PhoneLoginScreen(returnOnSuccess: true),
    _GuestAuthChoice.loginEmail =>
      const LoginScreen(returnOnSuccess: true),
  };

  await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(builder: (_) => destination),
  );

  final updated = ref.read(authProvider);
  return updated.isAuthenticated &&
      updated.user != null &&
      updated.user!.isActive;
}
