import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';

/// Shared loading screen used during startup, authentication, and call restore.
///
/// شاشة تحميل مشتركة تستخدم أثناء التشغيل والمصادقة واستعادة المكالمات.
///
/// Usage / الاستخدام:
/// ```dart
/// return const AppLoadingScreen();
/// ```
class AppLoadingScreen extends StatelessWidget {
  const AppLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppleColors.scaffoldBg,
    body: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppleColors.scaffoldBg,
            AppleColors.accent.withValues(alpha: 0.08),
          ],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppleColors.accent),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'جاري التحميل...',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondaryLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
