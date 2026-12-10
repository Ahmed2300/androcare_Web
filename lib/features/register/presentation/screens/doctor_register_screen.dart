import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/utils/validators.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/shared/constants/clinic_types.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:elajtech/shared/utils/toast_utils.dart';
import 'package:elajtech/shared/widgets/custom_button.dart';
import 'package:elajtech/shared/widgets/custom_text_field.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:elajtech/features/register/presentation/screens/sign_up_otp_screen.dart';

/// Doctor Register Screen - شاشة تسجيل الطبيب الجديد
class DoctorRegisterScreen extends ConsumerStatefulWidget {
  const DoctorRegisterScreen({super.key});

  @override
  ConsumerState<DoctorRegisterScreen> createState() =>
      _DoctorRegisterScreenState();
}

class _DoctorRegisterScreenState extends ConsumerState<DoctorRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _licenseNumberController = TextEditingController();
  final _usernameController = TextEditingController();
  final _clinicAddressController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Selections
  String? _selectedClinicType;
  final List<String> _selectedConsultationTypes = [];

  bool _agreedToTerms = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _licenseNumberController.dispose();
    _clinicAddressController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Clears the provider error before each attempt.
  void _clearError() {
    ref.read(authProvider.notifier).clearSignUpError();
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

    if (_selectedClinicType == null) {
      _showError('يرجى اختيار نوع العيادة');
      return;
    }

    if (_selectedConsultationTypes.isEmpty) {
      _showError('يرجى اختيار نوع استشارة واحد على الأقل');
      return;
    }

    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      try {
        // Register and login with the provided data as doctor
        await ref
            .read(authProvider.notifier)
            .startSignUpWithEmailAndPhone(
              email: _emailController.text.trim(),
              password: _passwordController.text,
              fullName: _fullNameController.text.trim(),
              phoneNumber: _phoneController.text.trim(),
              username: _usernameController.text.trim(),
              userType: UserType.doctor,
              licenseNumber: _licenseNumberController.text.trim(),
              specializations: <String>[
                ClinicTypes.arabicLabel(_selectedClinicType!),
              ],
              clinicType: _selectedClinicType,
              clinicAddress: _clinicAddressController.text.trim(),
              consultationTypes: _selectedConsultationTypes,
            );

        if (!mounted) return;

        final authState = ref.read(authProvider);

        // Check if registration failed
        if (authState.signUpError != null) {
          _showError(authState.signUpError!);
          return;
        }

        // Navigate to OTP screen
        if (authState.signUpVerificationId != null) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const SignUpOtpScreen(),
            ),
          );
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
  }

  Future<void> _showTermsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(AppStrings.termsAndConditions),
        content: const SingleChildScrollView(
          child: Text(
            'هنا يتم عرض الشروط والأحكام الخاصة بالأطباء...\n\n'
            '1. يجب على الطبيب تقديم معلومات صحيحة\n'
            '2. يجب أن يكون لديه ترخيص طبي ساري\n'
            '3. يلتزم الطبيب بالمعايير الطبية والأخلاقية\n'
            '4. يحق للتطبيق تعديل الشروط في أي وقت\n\n'
            'وغيرها من الشروط والأحكام...',
          ),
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
      title: const Text(AppStrings.doctorRegister),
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
                'إنشاء حساب طبيب جديد',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              Text(
                'املأ البيانات التالية للتسجيل كطبيب',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Grouped Form Card 1: Personal Info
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
                    const SizedBox(height: 16),

                    // Email
                    CustomTextField(
                      label: AppStrings.email,
                      hint: 'doctor@example.com',
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: Icons.email_outlined,
                      validator: Validators.email,
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(height: 16),

                    // License Number
                    CustomTextField(
                      label: AppStrings.licenseNumber,
                      hint: 'أدخل رقم الترخيص الطبي',
                      controller: _licenseNumberController,
                      prefixIcon: Icons.badge_outlined,
                      validator: (value) =>
                          Validators.required(value, fieldName: 'رقم الترخيص'),
                      textDirection: TextDirection.ltr,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Grouped Form Card 2: Professional Info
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المعلومات المهنية',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),

                    // Clinic Type
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع العيادة',
                        prefixIcon: Icon(Icons.local_hospital_outlined),
                        border: OutlineInputBorder(),
                      ),
                      initialValue: _selectedClinicType,
                      items: ClinicTypes.values
                          .map(
                            (clinicType) => DropdownMenuItem(
                              value: clinicType,
                              child: Text(ClinicTypes.arabicLabel(clinicType)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedClinicType = value;
                        });
                      },
                      validator: (value) =>
                          value == null ? 'يرجى اختيار نوع العيادة' : null,
                    ),
                    const SizedBox(height: 16),

                    // Consultation Types
                    const Text(
                      'أنواع الاستشارات المتاحة',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      title: const Text('استشارة في العيادة'),
                      value: _selectedConsultationTypes.contains('clinic'),
                      onChanged: (val) {
                        setState(() {
                          if (val ?? false) {
                            _selectedConsultationTypes.add('clinic');
                          } else {
                            _selectedConsultationTypes.remove('clinic');
                          }
                        });
                      },
                      secondary: const Icon(
                        Icons.apartment,
                        color: AppColors.primary,
                      ),
                    ),
                    CheckboxListTile(
                      title: const Text('استشارة فيديو (أونلاين)'),
                      value: _selectedConsultationTypes.contains('video'),
                      onChanged: (val) {
                        setState(() {
                          if (val ?? false) {
                            _selectedConsultationTypes.add('video');
                          } else {
                            _selectedConsultationTypes.remove('video');
                          }
                        });
                      },
                      secondary: const Icon(
                        Icons.videocam,
                        color: AppColors.secondary,
                      ),
                    ),

                    // Clinic Address
                    if (_selectedConsultationTypes.contains('clinic')) ...[
                      const SizedBox(height: 16),
                      CustomTextField(
                        label: 'عنوان العيادة',
                        hint: 'المدينة، الحي، اسم المبنى...',
                        controller: _clinicAddressController,
                        prefixIcon: Icons.location_on_outlined,
                        validator: (value) =>
                            Validators.required(value, fieldName: 'عنوان العيادة'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Grouped Form Card 3: Security & Credentials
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
                    // Username
                    CustomTextField(
                      label: AppStrings.username,
                      hint: 'اختر اسم مستخدم',
                      controller: _usernameController,
                      prefixIcon: Icons.alternate_email,
                      validator: Validators.username,
                      textDirection: TextDirection.ltr,
                    ),
                    const SizedBox(height: 16),

                    // Password
                    CustomTextField(
                      label: AppStrings.password,
                      controller: _passwordController,
                      obscureText: true,
                      prefixIcon: Icons.lock_outline,
                      validator: Validators.password,
                    ),
                    const SizedBox(height: 16),

                    // Confirm Password
                    CustomTextField(
                      label: AppStrings.confirmPassword,
                      controller: _confirmPasswordController,
                      obscureText: true,
                      prefixIcon: Icons.lock_outline,
                      validator: (value) => Validators.confirmPassword(
                        value,
                        _passwordController.text,
                      ),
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
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                    onPressed: () => Navigator.pop(context),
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
          text: AppStrings.doctorRegister,
          onPressed: _isLoading ? null : _handleRegister,
          isLoading: _isLoading,
          height: 52,
        ),
      ),
    ),
  );
}
