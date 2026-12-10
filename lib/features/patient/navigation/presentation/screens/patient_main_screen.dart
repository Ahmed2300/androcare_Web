import 'dart:async';

import 'package:elajtech/core/navigation/web_back_guard.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/features/auth/presentation/widgets/guest_auth_prompt.dart';
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:elajtech/features/patient/home/presentation/screens/doctors_list_screen.dart';
import 'package:elajtech/features/patient/home/presentation/screens/patient_home_screen.dart';
import 'package:elajtech/features/patient/medical_records/presentation/screens/medical_records_screen.dart';
import 'package:elajtech/features/patient_profile_screen.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// مزود التبويب المحدد في شاشة المريض الرئيسية
/// Shared tab-index provider for PatientMainScreen.
/// Write to this from any descendant widget to switch tabs programmatically.
final patientMainTabProvider = StateProvider<int>((ref) => 0);

/// Patient Main Screen - الشاشة الرئيسية للمريض مع شريط التنقل السفلي
class PatientMainScreen extends ConsumerStatefulWidget {
  /// إنشاء الشاشة الرئيسية للمريض
  const PatientMainScreen({
    this.screensOverride,
    super.key,
  });

  /// Optional screens override for focused widget tests.
  final List<Widget>? screensOverride;

  @override
  ConsumerState<PatientMainScreen> createState() => _PatientMainScreenState();
}

class _PatientMainScreenState extends ConsumerState<PatientMainScreen> {
  final WebBackGuard _webBackGuard = WebBackGuard();
  bool _isExitDialogOpen = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _webBackGuard.attach(_handleBackPress);
    }
  }

  @override
  void dispose() {
    _webBackGuard.detach();
    super.dispose();
  }

  /// الحصول على قائمة الشاشات المتاحة
  List<Widget> _getScreens({required bool isAuthenticated}) {
    if (widget.screensOverride != null) {
      return widget.screensOverride!;
    }
    return [
      const PatientHomeScreen(), // 0: الرئيسية
      const DoctorsListScreen(), // 1: الأطباء
      if (isAuthenticated)
        const AppointmentsManagementScreen() // 2: المواعيد
      else
        const GuestAuthPrompt(
          title: 'مواعيدي',
          message: 'سجّل دخولك لعرض وإدارة مواعيدك الطبية',
          icon: Icons.calendar_today_outlined,
        ),
      if (isAuthenticated)
        const MedicalRecordsScreen() // 3: السجل الطبي
      else
        const GuestAuthPrompt(
          title: 'السجل الطبي',
          message: 'سجّل دخولك للاطلاع على سجلك الطبي والوصفات',
          icon: Icons.medical_information_outlined,
        ),
    ];
  }

  /// معالجة زر الرجوع الموحدة (موبايل وويب/PWA):
  /// 1. إذا كان المريض في أي تبويب غير الرئيسية (مثل المواعيد) يعود للرئيسية أولاً.
  /// 2. عند الضغط مرة أخرى وهو في الرئيسية تظهر رسالة تأكيد "هل تريد الخروج من البرنامج؟".
  Future<bool> _handleBackPress() async {
    if (!mounted || _isExitDialogOpen) return false;

    final selectedIndex = ref.read(patientMainTabProvider);
    if (selectedIndex != 0) {
      ref.read(patientMainTabProvider.notifier).state = 0;
      return false;
    }

    _isExitDialogOpen = true;
    try {
      final shouldExit = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تأكيد الخروج'),
            content: const Text('هل تريد الخروج من البرنامج؟'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('إلغاء'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: TextButton.styleFrom(
                  foregroundColor: AppleColors.danger,
                ),
                child: const Text('خروج'),
              ),
            ],
          ),
        ),
      );
      return shouldExit ?? false;
    } finally {
      _isExitDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // قراءة الفهرس من المزود المشترك حتى تستطيع أي شاشة فرعية التبديل برمجياً
    final selectedIndex = ref.watch(patientMainTabProvider);
    final isAuthenticated = widget.screensOverride != null ||
        ref.watch(
          authProvider.select((s) => s.isAuthenticated && s.user != null),
        );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldExit = await _handleBackPress();
        if (shouldExit && mounted) {
          if (kIsWeb) {
            _webBackGuard.exitApp();
          } else {
            await SystemNavigator.pop();
          }
        }
      },
      child: Scaffold(
        // منع تغيير حجم الواجهة عند ظهور لوحة المفاتيح
        resizeToAvoidBottomInset: false,

        // الشاشة الحالية
        body: IndexedStack(
          index: selectedIndex,
          children: _getScreens(isAuthenticated: isAuthenticated),
        ),

        // شريط التنقل السفلي بشكل أكثر إحكاماً لتقليل الفراغ العلوي
        bottomNavigationBar: Directionality(
          textDirection: TextDirection.rtl, // RTL للغة العربية
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: const Border(top: BorderSide(color: AppleColors.border)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: BottomNavigationBar(
              currentIndex: selectedIndex,
              onTap: (index) {
                ref.read(patientMainTabProvider.notifier).state = index;
                if (kIsWeb) {
                  _webBackGuard.ensureGuardEntry();
                }
              },
              type: BottomNavigationBarType.fixed,
              showUnselectedLabels: true,
              items: const [
                // عائلة أيقونات واحدة فقط (_outlined للخامل و_rounded للمحدد) —
                // لا توجد في Flutter لاحقة مركّبة مثل home_outlined_rounded.
                BottomNavigationBarItem(
                  icon: Icon(Icons.home_outlined),
                  activeIcon: Icon(Icons.home_rounded),
                  label: 'الرئيسية',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.medical_services_outlined),
                  activeIcon: Icon(Icons.medical_services_rounded),
                  label: 'الأطباء',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.calendar_today_outlined),
                  activeIcon: Icon(Icons.calendar_today_rounded),
                  label: 'المواعيد',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.folder_outlined),
                  activeIcon: Icon(Icons.folder_rounded),
                  label: 'السجل الطبي',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
