import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/app_strings.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/constants/medical_specializations.dart';
import 'package:elajtech/core/constants/specialty_constants.dart';
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:elajtech/core/widgets/web_notify_banner.dart';
import 'package:elajtech/features/auth/presentation/helpers/guest_auth_guard.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/appointments/presentation/screens/select_doctor_for_appointment_screen.dart';
import 'package:elajtech/features/packages/presentation/pages/package_categories_page.dart';
import 'package:elajtech/shared/providers/payment_settings_provider.dart';
import 'package:elajtech/features/patient/home/presentation/screens/doctors_list_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/lab_tests_info_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/medical_departments_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/sub_specialties_screen.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/doctor_card.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/install_app_banner.dart';
import 'package:elajtech/features/patient/navigation/presentation/helpers/patient_navigation_helper.dart';
import 'package:elajtech/features/patient_profile_screen.dart';
import 'package:elajtech/shared/widgets/notification_icon.dart';
import 'package:elajtech/features/patient/self_assessment/presentation/screens/self_assessment_list_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/devices_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/medical_screening_screen.dart';
import 'package:elajtech/shared/providers/registered_doctors_provider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Patient Home Screen - الصفحة الرئيسية للمريض
class PatientHomeScreen extends ConsumerStatefulWidget {
  const PatientHomeScreen({super.key});

  @override
  ConsumerState<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends ConsumerState<PatientHomeScreen> {
  static const _scrollThreshold = 180.0;

  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;

  bool _showInstallBanner = false;
  StreamSubscription<dynamic>? _installStateSub;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
    unawaited(_initInstallBanner());
  }

  Future<void> _initInstallBanner() async {
    if (!kIsWeb) return;
    try {
      final service = PwaInstallService.instance..init();
      _installStateSub = service.stateStream.listen((_) {
        if (mounted) {
          setState(() => _showInstallBanner = _shouldShowInstallBanner());
        }
      });
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _showInstallBanner = _shouldShowInstallBanner(
          prefsDismissed:
              prefs.getBool('pwa_install_banner_dismissed') ?? false,
        );
      });
    } on Exception catch (e) {
      debugPrint('⚠️ install banner init failed: $e');
    }
  }

  bool _shouldShowInstallBanner({bool prefsDismissed = false}) {
    final service = PwaInstallService.instance;
    if (prefsDismissed || service.isInstalled) return false;
    if (!service.isIos) return service.canInstall;
    return service
        .iosPushCapable; // على iOS: نعرض تعليمات فقط لأجهزة 16.4+ (شرط الإشعارات)
  }

  Future<void> _onInstallPressed() async {
    final service = PwaInstallService.instance;
    if (service.isIos) {
      await showIosInstallInstructions(context);
      return;
    }
    final ok = await service.promptInstall();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر فتح نافذة التثبيت الآن — حاول لاحقاً'),
        ),
      );
    }
  }

  Future<void> _dismissInstallBanner() async {
    setState(() => _showInstallBanner = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pwa_install_banner_dismissed', true);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    unawaited(_installStateSub?.cancel());
    _installStateSub = null;
    super.dispose();
  }

  void _handleScroll() {
    final isScrolled = _scrollController.offset > _scrollThreshold;
    if (isScrolled == _isScrolled) return;

    setState(() {
      _isScrolled = isScrolled;
    });

    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isScrolled ? Brightness.dark : Brightness.light,
        statusBarBrightness: isScrolled ? Brightness.light : Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final isPaymentEnabled = ref.watch(isPaymentEnabledProvider);
    const bottomSpacing = 16.0;

    return Scaffold(
      body: SingleChildScrollView(
        controller: _scrollController,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Welcome Section — بطاقة hero عائمة مطابقة للوحة الطبيب
              Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: MediaQuery.of(context).padding.top + 12,
                ),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppleRadius.hero),
                    gradient: AppleGradients.hero,
                    boxShadow: AppleShadows.hero(),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: -20,
                        top: -20,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 40,
                        bottom: -30,
                        child: Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Custom top bar containing logo and actions (scrolls with content)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Image.asset(
                            'assets/icons/androcare360_logo_transparent.png',
                            height: 40,
                            fit: BoxFit.contain,
                            semanticLabel: AppStrings.appName,
                          ),
                          if (user != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                    color: Colors.white,
                                  ),
                                  onPressed: () async {
                                    await Navigator.push<void>(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (context) =>
                                            const AppointmentsManagementScreen(),
                                      ),
                                    );
                                  },
                                  tooltip: 'مواعيدي',
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.person_outline,
                                    color: Colors.white,
                                  ),
                                  onPressed: () async {
                                    await PatientNavigationHelper.openProfile(
                                      context,
                                    );
                                  },
                                  tooltip: 'الملف الشخصي',
                                ),
                                const NotificationIcon(
                                  color: Colors.white,
                                  borderColor: Colors.white,
                                ),
                              ],
                            )
                          else
                            TextButton.icon(
                              onPressed: () async {
                                await ensureAuthenticated(context, ref);
                              },
                              icon: const Icon(
                                Icons.login_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                              label: const Text(
                                'تسجيل الدخول',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.18,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      user != null
                          ? 'مرحباً ${user.fullName.trim().split(' ').first} 👋'
                          : 'أهلاً بك في أندروكير 👋',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'كيف يمكننا مساعدتك اليوم؟',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 24),

                    // Search Bar
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: TextField(
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          hintText: AppStrings.search,
                          prefixIcon: Icon(Icons.search, color: AppColors.primary),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                        onSubmitted: (value) async {
                          if (value.isNotEmpty) {
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    DoctorsListScreen(searchQuery: value),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
                      ),
                    ],
                  ),
                ),
              ),

              if (user != null) const WebNotifyBanner(),
              if (kIsWeb && _showInstallBanner)
                InstallAppBanner(
                  isIos: PwaInstallService.instance.isIos,
                  onInstall: _onInstallPressed,
                  onDismiss: _dismissInstallBanner,
                ),

              const SizedBox(height: 24),

              // Quick Actions
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    if (isPaymentEnabled) ...[
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.card_membership,
                          title: 'الباقات',
                          color: AppColors.primary,
                          onTap: () async {
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    const PackageCategoriesPage(),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.calendar_today,
                        title: 'حجز موعد',
                        color: AppColors.secondary,
                        onTap: () async {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) =>
                                  const SelectDoctorForAppointmentScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                    if (!isPaymentEnabled) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.health_and_safety,
                          title: AppStrings.medicalScreening,
                          color: Colors.purple,
                          onTap: () async {
                            final allowed = await ensureAuthenticated(
                              context,
                              ref,
                              reasonMessage:
                                  'يرجى تسجيل الدخول لإجراء الفحص الطبي المبدئي',
                            );
                            if (!allowed || !context.mounted) return;
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    const MedicalScreeningScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Second Row of Quick Actions
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.devices_other,
                        title: AppStrings.myDevices,
                        color: Colors.indigo,
                        onTap: () async {
                          final allowed = await ensureAuthenticated(
                            context,
                            ref,
                            reasonMessage:
                                'يرجى تسجيل الدخول للاطلاع على أجهزتك الطبية',
                          );
                          if (!allowed || !context.mounted) return;
                          await PatientNavigationHelper.openMedicalRecords(
                            context,
                            initialIndex: 4,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.settings_input_component,
                        title: AppStrings.devices,
                        color: Colors.orange,
                        onTap: () async {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => const DevicesScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Third Row of Quick Actions (Lab Tests)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.biotech,
                        title: AppStrings.myLabTests,
                        color: Colors.teal,
                        onTap: () async {
                          final allowed = await ensureAuthenticated(
                            context,
                            ref,
                            reasonMessage:
                                'يرجى تسجيل الدخول للاطلاع على فحوصاتك المخبرية',
                          );
                          if (!allowed || !context.mounted) return;
                          await PatientNavigationHelper.openMedicalRecords(
                            context,
                            initialIndex: 2,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.add_circle_outline,
                        title: AppStrings.labTestRequestBtn,
                        color: Colors.blueAccent,
                        onTap: () async {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => const LabTestsInfoScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Fourth Row of Quick Actions (Medical History + Self Assessment)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.folder_outlined,
                        title: AppStrings.medicalRecords,
                        color: Colors.blueGrey,
                        semanticsLabel:
                            'السجل الطبي، يفتح صفحة السجل الطبي للمريض',
                        onTap: () async {
                          final allowed = await ensureAuthenticated(
                            context,
                            ref,
                            reasonMessage:
                                'يرجى تسجيل الدخول للاطلاع على سجلك الطبي',
                          );
                          if (!allowed || !context.mounted) return;
                          await PatientNavigationHelper.openMedicalRecords(
                            context,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.fact_check_outlined,
                        title: AppStrings.testYourSexualHealth,
                        color: AppColors.sexualHealth,
                        semanticsLabel:
                            'اختبر صحتك الجنسية، يفتح صفحة التقييم الذاتي',
                        onTap: () async {
                          final allowed = await ensureAuthenticated(
                            context,
                            ref,
                            reasonMessage:
                                'يرجى تسجيل الدخول لإجراء التقييم الذاتي',
                          );
                          if (!allowed || !context.mounted) return;
                          await PatientNavigationHelper.openSelfAssessment(
                            context,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Fifth Row of Quick Actions (Medical Screening + My Packages)
              if (isPaymentEnabled) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.health_and_safety,
                          title: AppStrings.medicalScreening,
                          color: Colors.purple,
                          onTap: () async {
                            final allowed = await ensureAuthenticated(
                              context,
                              ref,
                              reasonMessage:
                                  'يرجى تسجيل الدخول لإجراء الفحص الطبي المبدئي',
                            );
                            if (!allowed || !context.mounted) return;
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    const MedicalScreeningScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _QuickActionCard(
                          icon: Icons.card_membership_outlined,
                          title: 'باقاتي',
                          color: AppColors.primary,
                          semanticsLabel: 'باقاتي، يفتح صفحة الباقات الخاصة بك',
                          onTap: () async {
                            final allowed = await ensureAuthenticated(
                              context,
                              ref,
                              reasonMessage:
                                  'يرجى تسجيل الدخول للاطلاع على باقاتك',
                            );
                            if (!allowed || !context.mounted) return;
                            await PatientNavigationHelper.openMyPackages(context);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              const SizedBox(height: 32),

              // Medical Departments Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppStrings.medicalDepartments,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) =>
                                const MedicalDepartmentsScreen(),
                          ),
                        );
                      },
                      child: const Text('عرض الكل'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Medical Main Categories
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: MedicalSpecializations.mainCategories
                      .map(
                        (category) => Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: AppleColors.card,
                            borderRadius: BorderRadius.circular(AppleRadius.card),
                            border: Border.all(color: AppleColors.border),
                            boxShadow: AppleShadows.card(),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(20),
                            leading: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppleColors.accent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(AppleRadius.badge),
                              ),
                              child: Icon(
                                MedicalSpecializations.getIcon(category),
                                color: AppleColors.accent,
                                size: 24,
                              ),
                            ),
                            title: Text(
                              category,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: AppleColors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              '${MedicalSpecializations.getSubSpecialties(category).length} تخصصات',
                              style: const TextStyle(
                                color: AppleColors.textSecondary,
                              ),
                            ),
                            trailing: const Icon(
                              Icons.arrow_forward_ios,
                              size: 20,
                              color: AppleColors.accent,
                            ),
                            onTap: () async {
                              if (category ==
                                  MedicalSpecializations.andrologyClinic) {
                                await Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (context) =>
                                        const DoctorsListScreen(
                                          category: SpecialtyConstants
                                              .andrologyClinic,
                                        ),
                                  ),
                                );
                              } else {
                                await Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (context) => SubSpecialtiesScreen(
                                      mainCategory: category,
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),

              const SizedBox(height: 32),

              // Doctors Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppStrings.doctors,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => const DoctorsListScreen(),
                          ),
                        );
                      },
                      child: const Text('عرض الكل'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Doctors List
              _buildDoctorsSection(context, ref),

              const SizedBox(height: 32),

              // Educational Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'معلومات تهمك',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      button: true,
                      label:
                          'أحدث أساليب علاج الضعف الجنسي، يفتح صفحة معلومات تثقيفية عن العلاجات المتاحة',
                      child: InkWell(
                        onTap: () async {
                          await PatientNavigationHelper.openSexualHealthEducation(
                            context,
                          );
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.sexualHealth,
                                AppColors.sexualHealth.withValues(alpha: 0.82),
                              ],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.sexualHealth.withValues(
                                  alpha: 0.24,
                                ),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(
                                  Icons.menu_book_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'أحدث أساليب علاج الضعف الجنسي',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'تعرّف على الخيارات العلاجية المتاحة ومتى قد يناسبك كل نوع بعد تقييم الطبيب.',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.9,
                                        ),
                                        fontSize: 14,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        GestureDetector(
                                          onTap: () async {
                                            await PatientNavigationHelper.openSexualHealthEducation(
                                              context,
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(
                                                alpha: 0.14,
                                              ),
                                              borderRadius: BorderRadius.circular(
                                                999,
                                              ),
                                              border: Border.all(
                                                color: Colors.white.withValues(
                                                  alpha: 0.22,
                                                ),
                                              ),
                                            ),
                                            child: const Text(
                                              'اطلع على التفاصيل',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: () async {
                                            await Navigator.push<void>(
                                              context,
                                              MaterialPageRoute<void>(
                                                builder: (context) =>
                                                    const DoctorsListScreen(
                                                      category:
                                                          SpecialtyConstants
                                                              .andrologyClinic,
                                                    ),
                                              ),
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(
                                                999,
                                              ),
                                            ),
                                            child: const Text(
                                              'احجز استشارة',
                                              style: TextStyle(
                                                color: AppColors.sexualHealth,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Icon(
                                Icons.arrow_forward_ios,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Self Assessment Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'قيم نفسك',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final allowed = await ensureAuthenticated(
                              context,
                              ref,
                              reasonMessage:
                                  'يرجى تسجيل الدخول لإجراء التقييم الذاتي',
                            );
                            if (!allowed || !context.mounted) return;
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) =>
                                    const SelfAssessmentListScreen(),
                              ),
                            );
                          },
                          child: const Text('عرض الكل'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () async {
                        final allowed = await ensureAuthenticated(
                          context,
                          ref,
                          reasonMessage:
                              'يرجى تسجيل الدخول لإجراء التقييم الذاتي',
                        );
                        if (!allowed || !context.mounted) return;
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const SelfAssessmentListScreen(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: AppleGradients.hero,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: AppleColors.heroBlue.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.fact_check_outlined,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'اختبر صحتك الجنسية',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'قيم حالتك واحصل على نصائح طبية فورية',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios,
                              color: Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: bottomSpacing),
            ],
          ),
        ),
    );
  }

  Widget _buildDoctorsSection(BuildContext context, WidgetRef ref) {
    final doctorsAsync = ref.watch(doctorsListProvider);

    return doctorsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: 8),
              Text(
                'خطأ في تحميل الأطباء',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
      data: (doctors) => doctors.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    const Icon(
                      Icons.person_search,
                      size: 60,
                      color: AppColors.textSecondaryLight,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'لا يوجد أطباء مسجلين حالياً',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: doctors.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: DoctorCard(doctor: doctors[index]),
              ),
            ),
    );
  }
}

/// Quick Action Card Widget
class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
    this.semanticsLabel,
  });
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final card = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );

    if (semanticsLabel == null) {
      return card;
    }

    return Semantics(
      button: true,
      label: semanticsLabel,
      child: card,
    );
  }
}
