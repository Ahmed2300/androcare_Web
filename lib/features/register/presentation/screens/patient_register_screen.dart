import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/utils/validators.dart';
import 'package:elajtech/features/auth/presentation/screens/otp_verification_screen.dart';
import 'package:elajtech/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/register/presentation/screens/doctor_register_screen.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/utils/toast_utils.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:elajtech/shared/widgets/custom_text_field.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Patient Register Screen - شاشة تسجيل المريض الجديد بالاسم والموبايل ورمز OTP
class PatientRegisterScreen extends ConsumerStatefulWidget {
  const PatientRegisterScreen({
    super.key,
    this.returnOnSuccess = false,
  });

  /// Whether to pop with `true` after successful OTP verification.
  final bool returnOnSuccess;

  @override
  ConsumerState<PatientRegisterScreen> createState() =>
      _PatientRegisterScreenState();
}

class _PatientRegisterScreenState extends ConsumerState<PatientRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _agreedToTerms = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  /// Clears the provider error before each attempt.
  void _clearError() {
    ref.read(authProvider.notifier).clearPhoneError();
  }

  /// Shows an error toast with [message].
  void _showError(String message) {
    if (mounted) ToastUtils.showError(context, message);
  }

  Future<void> _handleRegister() async {
    _clearError();

    if (!_agreedToTerms) {
      _showError(AppStrings.mustAgreeToTerms);
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) return;

    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      final phoneNumber = _phoneController.text.trim();
      final fullName = _fullNameController.text.trim();

      await ref.read(authProvider.notifier).startPhoneVerification(phoneNumber);

      if (!mounted) return;

      final authState = ref.read(authProvider);

      if (authState.phoneAuthErrorMessage != null) {
        _showError(authState.phoneAuthErrorMessage!);
        return;
      }

      if (authState.verificationId != null) {
        final verified = await Navigator.push<bool>(
          context,
          MaterialPageRoute<bool>(
            builder: (_) => OtpVerificationScreen(
              phoneNumber: phoneNumber,
              fullName: fullName,
              requestedUserType: UserType.patient,
              returnOnSuccess: widget.returnOnSuccess,
            ),
          ),
        );
        if ((verified ?? false) && widget.returnOnSuccess && mounted) {
          Navigator.of(context).pop(true);
        }
      }
    } on Exception catch (e) {
      if (mounted) {
        final msg = e.toString().contains(':')
            ? e.toString().split(':').last.trim()
            : 'فشل التسجيل. يرجى المحاولة مرة أخرى.';
        _showError(msg.isNotEmpty ? msg : 'فشل التسجيل. يرجى المحاولة مرة أخرى.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showTermsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(AppStrings.termsAndConditions),
        content: const SingleChildScrollView(
          child: Text(AppStrings.termsAndConditionsFullText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(AppStrings.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF8FAFC),
    appBar: AppBar(
      title: const Text(AppStrings.register),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        onPressed: () => Navigator.maybePop(context),
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Text(
                'إنشاء حساب جديد',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              Text(
                'سجّل بالاسم ورقم الموبايل وسيتم إرسال رمز تحقق (OTP)',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),

              // Doctor Registration Banner Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.medical_services_rounded,
                        color: AppColors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'هل أنت طبيب؟',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppColors.textPrimaryLight,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'سجل كطبيب للوصول إلى لوحة التحكم',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      onPressed: () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => const DoctorRegisterScreen(),
                          ),
                        );
                      },
                      child: const Text(
                        AppStrings.registerAsDoctor,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Grouped Form Card: Account Info (Name + Phone only)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Full Name
                    CustomTextField(
                      label: AppStrings.fullName,
                      hint: 'أدخل اسمك الكامل',
                      controller: _fullNameController,
                      prefixIcon: Icons.person_outline,
                      validator: (value) =>
                          Validators.required(value, fieldName: 'الاسم الكامل'),
                    ),
                    const SizedBox(height: 16),

                    // Phone Number
                    CustomTextField(
                      label: AppStrings.phoneNumber,
                      hint: '+9665XXXXXXXX',
                      helperText: 'اكتب رقم الموبايل بصيغة دولية مثل +9665XXXXXXXX',
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      prefixIcon: Icons.phone_outlined,
                      validator: Validators.phoneNumber,
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Unified Terms & Conditions Card Row (Adaptive Switch + Link)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    CupertinoSwitch(
                      value: _agreedToTerms,
                      activeTrackColor: AppColors.primary,
                      onChanged: (value) {
                        setState(() {
                          _agreedToTerms = value;
                        });
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _agreedToTerms = !_agreedToTerms;
                              });
                            },
                            child: const Text(
                              'أوافق على ',
                              style: TextStyle(
                                fontSize: 14,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () async => _showTermsDialog(),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                AppStrings.viewTerms,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Login Link
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    AppStrings.alreadyHaveAccount,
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
                      final result = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute<bool>(
                          builder: (context) => PhoneLoginScreen(
                            returnOnSuccess: widget.returnOnSuccess,
                          ),
                        ),
                      );
                      if ((result ?? false) && widget.returnOnSuccess && mounted) {
                        if (!context.mounted) return;
                        Navigator.of(context).pop(true);
                      }
                    },
                    child: const Text(
                      AppStrings.login,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    ),
    // Pinned Bottom Primary Action Button
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: CustomButton(
          text: 'إرسال رمز التحقق (OTP)',
          onPressed: _isLoading ? null : _handleRegister,
          isLoading: _isLoading,
          height: 52,
        ),
      ),
    ),
  );
}
