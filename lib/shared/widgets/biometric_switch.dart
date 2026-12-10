import 'dart:async';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BiometricSwitch extends ConsumerStatefulWidget {
  const BiometricSwitch({super.key});

  @override
  ConsumerState<BiometricSwitch> createState() => _BiometricSwitchState();
}

class _BiometricSwitchState extends ConsumerState<BiometricSwitch> {
  bool _isLoading = true;
  bool _isEnabled = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadState());
  }

  Future<void> _loadState() async {
    final enabled = await ref.read(authProvider.notifier).isBiometricEnabled();
    if (mounted) {
      setState(() {
        _isEnabled = enabled;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggle(bool value) async {
    final notifier = ref.read(authProvider.notifier);

    if (value) {
      // 1. Check if device supports biometrics
      final isSupported = await notifier.isBiometricSupported();
      if (!isSupported) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('الجهاز لا يدعم المصادقة بالبصمة'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }

      // 2. Check if credentials exist in secure storage
      final hasCreds = await notifier.hasSavedCredentials();
      if (!hasCreds) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('يرجى تسجيل الدخول بالبريد الإلكتروني وكلمة المرور أولاً لتفعيل الدخول بالبصمة.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }

      // 3. Confirm biometric scan
      final didVerify = await notifier.verifyBiometric('يرجى مسح البصمة لتأكيد تفعيل الخدمة');
      if (!didVerify) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('فشلت عملية التحقق من البصمة. تم إلغاء التفعيل.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }
    }

    // Update state & settings
    if (mounted) {
      setState(() {
        _isEnabled = value;
      });
    }

    await notifier.setBiometricEnabled(enabled: value);

    if (mounted && value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تفعيل الدخول بالبصمة بنجاح!'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        width: 40,
        height: 24,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return Switch(
      value: _isEnabled,
      onChanged: (val) {
        unawaited(_toggle(val));
      },
    );
  }
}

/// A settings tile that automatically hides itself if the device does not support biometric authentication.
///
/// عنصر إعدادات يخفي نفسه تلقائياً إذا كان الجهاز لا يدعم المصادقة البيومترية.
class BiometricSettingsTile extends ConsumerStatefulWidget {
  const BiometricSettingsTile({super.key});

  @override
  ConsumerState<BiometricSettingsTile> createState() => _BiometricSettingsTileState();
}

class _BiometricSettingsTileState extends ConsumerState<BiometricSettingsTile> {
  bool? _isSupported;

  @override
  void initState() {
    super.initState();
    unawaited(_checkSupport());
  }

  Future<void> _checkSupport() async {
    final supported = await ref.read(authProvider.notifier).isBiometricSupported();
    if (mounted) {
      setState(() {
        _isSupported = supported;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isSupported == null || !_isSupported!) {
      return const SizedBox.shrink();
    }

    return ListTile(
      leading: const Icon(Icons.fingerprint, color: AppColors.textPrimaryLight),
      title: const Text(
        'تفعيل الدخول بالبصمة',
        style: TextStyle(
          color: AppColors.textPrimaryLight,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: const BiometricSwitch(),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
