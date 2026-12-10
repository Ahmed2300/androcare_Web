import 'dart:async';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/utils/validators.dart';
import 'package:elajtech/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:elajtech/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/register/presentation/screens/patient_register_screen.dart';
import 'package:elajtech/features/auth/presentation/screens/auth_wrapper.dart';
import 'package:elajtech/shared/utils/toast_utils.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:elajtech/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Login Screen - شاشة تسجيل الدخول
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.returnOnSuccess = false,
  });

  /// Whether to pop with `true` after successful authentication instead of replacing the stack.
  final bool returnOnSuccess;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _handledAuthSuccess = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkAutoBiometric());
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _isBiometricSupported = false;

  Future<void> _checkAutoBiometric() async {
    final notifier = ref.read(authProvider.notifier);
    
    final isSupported = await notifier.isBiometricSupported();
    if (mounted) {
      setState(() {
        _isBiometricSupported = isSupported;
      });
    }

    // Check if we should skip this time (e.g. after logout)
    if (notifier.skipAutoBiometric) {
      notifier.resetSkipAutoBiometric();
      return;
    }

    final isEnabled = await notifier.isBiometricEnabled();
    final hasCreds = await notifier.hasSavedCredentials();
    if (isSupported && isEnabled && hasCreds && mounted) {
      await _handleBiometricLogin();
    }
  }

  /// Clears the provider error before each login attempt.
  void _clearInlineError() {
    // Clear the provider error so the same error can be re-shown.
    ref.read(authProvider.notifier).clearError();
  }

  /// Handles patient login — routing is managed by `AuthWrapper` which
  /// watches `authProvider` and switches between admin / doctor / patient
  /// screens automatically when `isAuthenticated` becomes true.
  Future<void> _handleLogin() async {
    if (ref.read(authProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    _clearInlineError();

    if (_formKey.currentState!.validate()) {
      // لا نمرر userType: الشاشة العامة تخدم مريضاً وطبيباً (null = ثق بنوع
      // المستند الفعلي؛ التوجيه مسؤولية AuthWrapper). اختبار الانحدار
      // auth_provider_test يحمي هذا العقد من رجوع الافتراضي القديم.
      await ref
          .read(authProvider.notifier)
          .loginWithEmail(
            _emailController.text.trim(),
            _passwordController.text,
          );
    }
  }

  /// Handles biometric login — routing is managed by [AuthWrapper].
  Future<void> _handleBiometricLogin() async {
    if (ref.read(authProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    _clearInlineError();

    await ref.read(authProvider.notifier).loginWithBiometric();
  }

  /// Handles phone login navigation.
  Future<void> _handlePhoneLogin() async {
    FocusScope.of(context).unfocus();
    final verified = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (context) => PhoneLoginScreen(
          returnOnSuccess: widget.returnOnSuccess,
        ),
      ),
    );
    if ((verified ?? false) && widget.returnOnSuccess && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    ref.listen<AuthState>(authProvider, (previous, next) async {
      if (!mounted) {
        return;
      }

      final user = next.user;

      // Show inline error banner when a new error arrives.
      final hasNewError = next.error != null && next.error != previous?.error;
      if (hasNewError) {
        debugPrint(
          '🚫 [LoginScreen] patient redirect blocked reason=${next.error}',
        );
        ToastUtils.showError(
          context,
          next.error!,
          actionLabel: 'نسيت كلمة المرور؟',
          onAction: () async {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const ForgotPasswordScreen(),
              ),
            );
          },
        );
      }

      final hasNewSuccess =
          next.isAuthenticated && user != null && !_handledAuthSuccess;

      if (!hasNewSuccess) {
        return;
      }

      _handledAuthSuccess = true;
      debugPrint(
        '✅ [LoginScreen] signIn success received'
        ' | userType=${user.userType.name}'
        ' | isActive=${user.isActive}',
      );
      debugPrint(
        '🧭 [LoginScreen] navigation decision -> AuthWrapper'
        ' | userType=${user.userType.name}',
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تسجيل الدخول بنجاح!'),
          backgroundColor: AppColors.success,
        ),
      );

      if (widget.returnOnSuccess) {
        Navigator.of(context).pop(true);
        return;
      }

      await Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(builder: (_) => const AuthWrapper()),
        (_) => false,
      );
    });

    final canPop = Navigator.of(context).canPop();

    return Scaffold(
      appBar: canPop
          ? AppBar(
              title: const Text(AppStrings.login),
            )
          : null,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 40),

                // Logo
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.medical_services_rounded,
                      size: 48,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Title
                Text(
                  AppStrings.login,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                Text(
                  'مرحباً بك في ${AppStrings.appName}',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),

                // Email Field
                CustomTextField(
                  label: AppStrings.email,
                  hint: 'example@email.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.email_outlined,
                  validator: Validators.email,
                  textDirection: TextDirection.ltr,
                ),
                const SizedBox(height: 16),

                // Password Field
                CustomTextField(
                  label: AppStrings.password,
                  controller: _passwordController,
                  obscureText: true,
                  prefixIcon: Icons.lock_outline,
                  validator: Validators.password,
                ),
                const SizedBox(height: 8),

                // Forgot Password (Min 48dp tap target)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                    onPressed: () async {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => const ForgotPasswordScreen(),
                        ),
                      );
                    },
                    child: const Text(
                      AppStrings.forgotPassword,
                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Login Button
                CustomButton(
                  text: AppStrings.login,
                  onPressed: authState.isLoading ? null : _handleLogin,
                  isLoading: authState.isLoading,
                  height: 52,
                ),
                const SizedBox(height: 16),

                // Biometric Login Button
                if (_isBiometricSupported) ...[
                  CustomButton(
                    text: AppStrings.loginWithBiometric,
                    onPressed: authState.isLoading ? null : _handleBiometricLogin,
                    isOutlined: true,
                    icon: Icons.fingerprint,
                    height: 52,
                  ),
                  const SizedBox(height: 16),
                ],

                // Phone Login Button
                CustomButton(
                  text: 'تسجيل الدخول برقم الهاتف',
                  onPressed: _handlePhoneLogin,
                  isOutlined: true,
                  icon: Icons.phone_android_outlined,
                  height: 52,
                ),
                const SizedBox(height: 32),

                // Divider
                Row(
                  children: [
                    const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'أو',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                  ],
                ),
                const SizedBox(height: 24),

                // Register Link (Min 48dp tap target)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      AppStrings.dontHaveAccount,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                      ),
                      onPressed: () async {
                        final registered = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute<bool>(
                            builder: (context) => PatientRegisterScreen(
                              returnOnSuccess: widget.returnOnSuccess,
                            ),
                          ),
                        );
                        if ((registered ?? false) &&
                            widget.returnOnSuccess &&
                            mounted) {
                          if (!context.mounted) return;
                          Navigator.of(context).pop(true);
                        }
                      },
                      child: const Text(
                        AppStrings.register,
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
