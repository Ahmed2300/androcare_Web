import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/features/patient/navigation/presentation/screens/patient_main_screen.dart';
import 'package:elajtech/features/register/presentation/screens/patient_register_screen.dart'
    show PatientRegisterScreen;
import 'package:elajtech/shared/utils/toast_utils.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinput/pinput.dart';

/// شاشة إدخال رمز OTP لإتمام تسجيل المريض الجديد.
///
/// ⚠️ Patient sign-up only.
///
/// تُعرَض هذه الشاشة بعد [PatientRegisterScreen] فور إرسال رمز OTP.
/// عند نجاح التحقق، يتم ربط الهاتف بالحساب وإنشاء وثيقة Firestore،
/// ثم الانتقال إلى [PatientMainScreen].
class SignUpOtpScreen extends ConsumerStatefulWidget {
  const SignUpOtpScreen({super.key});

  @override
  ConsumerState<SignUpOtpScreen> createState() => _SignUpOtpScreenState();
}

class _SignUpOtpScreenState extends ConsumerState<SignUpOtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _otpController = TextEditingController();
  Timer? _timer;
  int _secondsRemaining = 60;
  bool _canResend = false;
  bool _isConfirming = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _secondsRemaining = 60;
      _canResend = false;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        setState(() {
          _canResend = true;
          timer.cancel();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  /// Clears the provider error before each attempt.
  void _clearError() {
    ref.read(authProvider.notifier).clearSignUpError();
  }

  /// Shows an error toast with [message].
  void _showError(String message) {
    if (mounted) {
      ToastUtils.showError(
        context,
        message,
        actionLabel: _canResend ? 'العودة والمحاولة' : null,
        onAction: _canResend ? _resendOtp : null,
      );
    }
  }

  /// تأكيد رمز OTP وإتمام تسجيل المريض.
  Future<void> _confirmOtp() async {
    if (_isConfirming) return;
    if (ref.read(authProvider).signUpLoading) return;

    if (!_formKey.currentState!.validate()) return;

    final smsCode = _otpController.text;
    if (smsCode.length != 6) return;

    _clearError();
    setState(() {
      _isConfirming = true;
    });

    FocusScope.of(context).unfocus();

    await ref.read(authProvider.notifier).confirmSignUpOtp(smsCode: smsCode);

    if (!mounted) return;

    setState(() {
      _isConfirming = false;
    });

    final authState = ref.read(authProvider);

    if (authState.isAuthenticated &&
        authState.user?.userType == UserType.patient) {
      // تسجيل ناجح للمريض — انتقل لشاشة المريض الرئيسية وامسح سجل التنقل
      await Navigator.pushAndRemoveUntil<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const PatientMainScreen(),
        ),
        (_) => false,
      );
    } else if (authState.user != null &&
        authState.user?.userType == UserType.doctor) {
      // تسجيل ناجح للطبيب — الحساب قيد المراجعة
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال طلب التسجيل بنجاح. سيتم تفعيل الحساب بعد مراجعة الإدارة.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (authState.signUpError != null) {
      // Show the error inline
      _showError(authState.signUpError!);
    }
  }

  /// إعادة إرسال رمز OTP.
  Future<void> _resendOtp() async {
    if (!_canResend) return;
    _clearError();

    // Navigate back to the registration screen to restart the flow
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final isLoading = authState.signUpLoading || _isConfirming;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تأكيد رقم الهاتف'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 32),

                // Icon
                const Icon(
                  Icons.phone_android,
                  size: 72,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 24),

                // Title
                Text(
                  'أدخل رمز التحقق',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                // Subtitle
                Text(
                  'تم إرسال رمز مكوّن من 6 أرقام إلى رقم هاتفك.\n'
                  'يرجى إدخاله في الحقل أدناه لإتمام التسجيل.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),

                // OTP Input
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Pinput(
                    controller: _otpController,
                    length: 6,
                    onCompleted: (pin) {
                      // _confirmOtp returns a Future; fire-and-forget is
                      // intentional inside the non-async onCompleted callback.
                      _confirmOtp().ignore();
                    },
                    defaultPinTheme: PinTheme(
                      width: 56,
                      height: 56,
                      textStyle: const TextStyle(
                        fontSize: 22,
                        color: AppColors.textPrimaryLight,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade400),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    focusedPinTheme: PinTheme(
                      width: 56,
                      height: 56,
                      textStyle: const TextStyle(
                        fontSize: 22,
                        color: AppColors.textPrimaryLight,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.primary, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    errorPinTheme: PinTheme(
                      width: 56,
                      height: 56,
                      textStyle: const TextStyle(
                        fontSize: 22,
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.error, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (String? value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال رمز التحقق';
                      }
                      if (value.trim().length != 6) {
                        return 'رمز التحقق يجب أن يكون 6 أرقام';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(height: 32),

                // Confirm Button
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : _confirmOtp,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: isLoading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'تأكيد وإتمام التسجيل',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 24),

                // Resend / Timer Section
                Center(
                  child: _canResend
                      ? TextButton.icon(
                          onPressed: _resendOtp,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text(
                            'العودة وإعادة إرسال الرمز',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 16,
                              color: AppColors.textSecondaryLight,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'إعادة الإرسال بعد $_secondsRemaining ث',
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondaryLight,
                                  ),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 12),

                // Info note
                Text(
                  'إذا لم يصلك الرمز خلال دقيقة، يرجى الرجوع والمحاولة مرة أخرى.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
