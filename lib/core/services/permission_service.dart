import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/constants/specialty_constants.dart';
import 'package:elajtech/shared/models/appointment_model.dart';
import 'package:elajtech/shared/models/user_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

/// Permissions Service - خدمة الصلاحيات والأذونات
///
/// Manages two types of permissions in the elajtech application:
/// 1. **Business Logic Permissions**: Role-based access control for EMR tabs and
///    appointment editing based on doctor specialization and appointment timing
/// 2. **System Permissions**: Android runtime permissions for notifications, overlays,
///    and alarms required for VoIP call functionality
///
/// تدير نوعين من الصلاحيات في تطبيق elajtech:
/// 1. **صلاحيات منطق الأعمال**: التحكم في الوصول بناءً على الدور للوصول إلى
///    علامات تبويب EMR وتحرير المواعيد بناءً على تخصص الطبيب وتوقيت الموعد
/// 2. **أذونات النظام**: أذونات وقت التشغيل لنظام Android للإشعارات والتراكبات
///    والمنبهات المطلوبة لوظيفة مكالمات VoIP
///
/// **Key Features:**
/// - Specialty-based EMR tab visibility control (Andrology, Internal Medicine, Nutrition, Physiotherapy)
/// - Investigation tabs visibility based on doctor specialty
/// - Time-based appointment editing permissions (same day, after appointment time)
/// - Android runtime permissions management (notifications, overlay, exact alarms)
/// - User-friendly permission request dialogs with Arabic explanations
///
/// **Business Rules:**
/// - EMR tabs are specialty-specific and only visible to authorized doctors
/// - Investigation tabs hidden for Nutrition and Physiotherapy doctors
/// - Doctors can only edit appointments on the same day after the appointment time
/// - All permission checks include debug logging for troubleshooting
///
/// **Dependency Injection:**
/// This service uses static methods and does not require dependency injection.
/// All methods can be called directly via `PermissionsService.methodName()`.
///
/// Example usage:
/// ```dart
/// // Check if doctor can view Nutrition EMR
/// final doctor = ref.watch(authProvider).user;
/// if (PermissionsService.canViewNutritionEMR(doctor)) {
///   // Show Nutrition EMR tab
/// }
///
/// // Check if doctor can edit appointment record
/// if (PermissionsService.canEditRecord(appointment, doctor.id)) {
///   // Enable edit button
/// }
///
/// // Request Android permissions for VoIP
/// await PermissionsService.checkAndRequestPermissions(context);
/// ```
class PermissionsService {
  /// Check if doctor can view Andrology EMR tab - التحقق من صلاحية عرض علامة تبويب EMR للذكورة
  ///
  /// Determines if the doctor has permission to view the Andrology EMR tab based
  /// on their specialization. Only doctors with Andrology-related specializations
  /// (Male Surgery, Infertility, Prostate Diseases) can access this tab.
  ///
  /// يحدد ما إذا كان الطبيب لديه صلاحية لعرض علامة تبويب EMR للذكورة بناءً على
  /// تخصصه. فقط الأطباء ذوو التخصصات المتعلقة بالذكورة (جراحة الذكورة، العقم،
  /// أمراض البروستاتا) يمكنهم الوصول إلى هذه العلامة.
  ///
  /// **Allowed Specializations:**
  /// - Male Surgery (Andrology) - جراحة الذكورة
  /// - Infertility - العقم
  /// - Prostate Diseases - أمراض البروستاتا
  ///
  /// Parameters:
  /// - [doctor]: The doctor user model to check (nullable)
  ///   نموذج مستخدم الطبيب للتحقق منه (قابل للقيمة الفارغة)
  ///
  /// Returns: `true` if doctor can view Andrology EMR, `false` otherwise
  ///   يُرجع `true` إذا كان الطبيب يمكنه عرض EMR للذكورة، `false` خلاف ذلك
  ///
  /// **Debug Logging:** Logs permission check results in debug mode
  ///
  /// Example:
  /// ```dart
  /// final doctor = ref.watch(authProvider).user;
  /// if (PermissionsService.canViewEMR(doctor)) {
  ///   // Show Andrology EMR tab in UI
  ///   tabs.add(Tab(text: 'Andrology EMR'));
  /// }
  /// ```
  static bool canViewEMR(UserModel? doctor) {
    if (doctor == null || doctor.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint(
          '❌ [EMR Permission] Doctor is null or not a doctor type',
        );
      }
      return false;
    }
    if (doctor.specializations == null || doctor.specializations!.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '❌ [EMR Permission] Doctor has no specializations - ID: ${doctor.id}',
        );
      }
      return false;
    }

    if (kDebugMode) {
      debugPrint('🔍 [EMR Permission] Checking doctor specializations:');
      for (final spec in doctor.specializations!) {
        debugPrint('   - "$spec"');
      }
    }

    // Use SpecialtyConstants for accurate detection
    final isAndrology = SpecialtyConstants.isAndrologyDoctor(
      doctor.specializations,
    );

    if (kDebugMode) {
      debugPrint(
        '✅ [EMR Permission] Andrology doctor? $isAndrology',
      );
    }

    return isAndrology;
  }

  /// Check if doctor can view Internal Medicine EMR tab - التحقق من صلاحية عرض علامة تبويب EMR للطب الباطني
  ///
  /// Determines if the doctor has permission to view the Internal Medicine EMR tab
  /// based on their specialization. Only doctors with Internal Medicine or Family
  /// Medicine specializations can access this tab.
  ///
  /// يحدد ما إذا كان الطبيب لديه صلاحية لعرض علامة تبويب EMR للطب الباطني بناءً
  /// على تخصصه. فقط الأطباء ذوو تخصصات الطب الباطني أو طب الأسرة يمكنهم الوصول
  /// إلى هذه العلامة.
  ///
  /// **Allowed Specializations:**
  /// - Internal Medicine - الطب الباطني
  /// - Family Medicine - طب الأسرة
  ///
  /// Parameters:
  /// - [doctor]: The doctor user model to check (nullable)
  ///   نموذج مستخدم الطبيب للتحقق منه (قابل للقيمة الفارغة)
  ///
  /// Returns: `true` if doctor can view Internal Medicine EMR, `false` otherwise
  ///   يُرجع `true` إذا كان الطبيب يمكنه عرض EMR للطب الباطني، `false` خلاف ذلك
  ///
  /// **Debug Logging:** Logs permission check results in debug mode
  ///
  /// Example:
  /// ```dart
  /// if (PermissionsService.canViewInternalMedicineEMR(doctor)) {
  ///   tabs.add(Tab(text: 'Internal Medicine EMR'));
  /// }
  /// ```
  static bool canViewInternalMedicineEMR(UserModel? doctor) {
    if (doctor == null || doctor.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Internal Medicine Permission] Doctor is null or not a doctor type',
        );
      }
      return false;
    }
    if (doctor.specializations == null || doctor.specializations!.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Internal Medicine Permission] Doctor has no specializations - ID: ${doctor.id}',
        );
      }
      return false;
    }

    if (kDebugMode) {
      debugPrint(
        '🔍 [Internal Medicine Permission] Checking doctor specializations:',
      );
      for (final spec in doctor.specializations!) {
        debugPrint('   - "$spec"');
      }
    }

    // Use SpecialtyConstants for accurate detection
    final isInternalMedicine = SpecialtyConstants.isInternalMedicineDoctor(
      doctor.specializations,
    );

    if (kDebugMode) {
      debugPrint(
        '✅ [Internal Medicine Permission] Internal Medicine doctor? $isInternalMedicine',
      );
    }

    return isInternalMedicine;
  }

  /// Check if doctor can view Nutrition EMR tab - التحقق من صلاحية عرض علامة تبويب EMR للتغذية
  ///
  /// Determines if the doctor has permission to view the Nutrition EMR tab based
  /// on their specialization. Only doctors with Nutrition & Obesity Therapy
  /// specialization can access this tab.
  ///
  /// يحدد ما إذا كان الطبيب لديه صلاحية لعرض علامة تبويب EMR للتغذية بناءً على
  /// تخصصه. فقط الأطباء ذوو تخصص التغذية وعلاج السمنة يمكنهم الوصول إلى هذه العلامة.
  ///
  /// **Allowed Specializations:**
  /// - Nutrition & Obesity Therapy - التغذية وعلاج السمنة
  ///
  /// Parameters:
  /// - [doctor]: The doctor user model to check (nullable)
  ///   نموذج مستخدم الطبيب للتحقق منه (قابل للقيمة الفارغة)
  ///
  /// Returns: `true` if doctor can view Nutrition EMR, `false` otherwise
  ///   يُرجع `true` إذا كان الطبيب يمكنه عرض EMR للتغذية، `false` خلاف ذلك
  ///
  /// **Debug Logging:** Logs permission check results in debug mode
  ///
  /// Example:
  /// ```dart
  /// if (PermissionsService.canViewNutritionEMR(doctor)) {
  ///   tabs.add(Tab(text: 'Nutrition EMR'));
  /// }
  /// ```
  static bool canViewNutritionEMR(UserModel? doctor) {
    if (doctor == null || doctor.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Nutrition Permission] Doctor is null or not a doctor type',
        );
      }
      return false;
    }
    if (doctor.specializations == null || doctor.specializations!.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Nutrition Permission] Doctor has no specializations - ID: ${doctor.id}',
        );
      }
      return false;
    }

    if (kDebugMode) {
      debugPrint('🔍 [Nutrition Permission] Checking doctor specializations:');
      for (final spec in doctor.specializations!) {
        debugPrint('   - "$spec"');
      }
    }

    // Use SpecialtyConstants for accurate detection
    final isNutrition = SpecialtyConstants.isNutritionDoctor(
      doctor.specializations,
    );

    if (kDebugMode) {
      debugPrint(
        '✅ [Nutrition Permission] Nutrition doctor? $isNutrition',
      );
    }

    return isNutrition;
  }

  /// Check if doctor can view Physiotherapy EMR tab - التحقق من صلاحية عرض علامة تبويب EMR للعلاج الطبيعي
  ///
  /// Determines if the doctor has permission to view the Physiotherapy EMR tab
  /// based on their specialization. Only doctors with Physiotherapy & Rehabilitation
  /// specialization can access this tab.
  ///
  /// يحدد ما إذا كان الطبيب لديه صلاحية لعرض علامة تبويب EMR للعلاج الطبيعي بناءً
  /// على تخصصه. فقط الأطباء ذوو تخصص العلاج الطبيعي والتأهيل يمكنهم الوصول إلى
  /// هذه العلامة.
  ///
  /// **Allowed Specializations:**
  /// - Physiotherapy & Rehabilitation - العلاج الطبيعي والتأهيل
  ///
  /// Parameters:
  /// - [doctor]: The doctor user model to check (nullable)
  ///   نموذج مستخدم الطبيب للتحقق منه (قابل للقيمة الفارغة)
  ///
  /// Returns: `true` if doctor can view Physiotherapy EMR, `false` otherwise
  ///   يُرجع `true` إذا كان الطبيب يمكنه عرض EMR للعلاج الطبيعي، `false` خلاف ذلك
  ///
  /// **Debug Logging:** Logs permission check results in debug mode
  ///
  /// Example:
  /// ```dart
  /// if (PermissionsService.canViewPhysiotherapyEMR(doctor)) {
  ///   tabs.add(Tab(text: 'Physiotherapy EMR'));
  /// }
  /// ```
  static bool canViewPhysiotherapyEMR(UserModel? doctor) {
    if (doctor == null || doctor.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Physiotherapy Permission] Doctor is null or not a doctor type',
        );
      }
      return false;
    }
    if (doctor.specializations == null || doctor.specializations!.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Physiotherapy Permission] Doctor has no specializations - ID: ${doctor.id}',
        );
      }
      return false;
    }

    if (kDebugMode) {
      debugPrint(
        '🔍 [Physiotherapy Permission] Checking doctor specializations:',
      );
      for (final spec in doctor.specializations!) {
        debugPrint('   - "$spec"');
      }
    }

    // Use SpecialtyConstants for accurate detection
    final isPhysiotherapy = SpecialtyConstants.isPhysiotherapyDoctor(
      doctor.specializations,
    );

    if (kDebugMode) {
      debugPrint(
        '✅ [Physiotherapy Permission] Physiotherapy doctor? $isPhysiotherapy',
      );
    }

    return isPhysiotherapy;
  }

  /// Check if Investigation tabs should be shown for doctor - التحقق من عرض علامات تبويب الفحوصات
  ///
  /// Determines whether Investigation tabs (Lab, Radiology, Device) should be
  /// displayed based on the doctor's specialization. These tabs are hidden for
  /// Nutrition and Physiotherapy doctors as they typically don't order lab tests
  /// or imaging studies.
  ///
  /// يحدد ما إذا كان يجب عرض علامات تبويب الفحوصات (المختبر، الأشعة، الأجهزة)
  /// بناءً على تخصص الطبيب. يتم إخفاء هذه العلامات لأطباء التغذية والعلاج الطبيعي
  /// حيث أنهم عادة لا يطلبون فحوصات مخبرية أو دراسات تصويرية.
  ///
  /// **Investigation tabs HIDDEN for:**
  /// - Nutrition doctors - أطباء التغذية
  /// - Physiotherapy doctors - أطباء العلاج الطبيعي
  ///
  /// **Investigation tabs SHOWN for:**
  /// - Andrology doctors - أطباء الذكورة
  /// - Internal Medicine doctors - أطباء الباطنية
  /// - All other specialties - جميع التخصصات الأخرى
  ///
  /// Parameters:
  /// - [doctor]: The doctor user model to check (nullable)
  ///   نموذج مستخدم الطبيب للتحقق منه (قابل للقيمة الفارغة)
  ///
  /// Returns: `true` if Investigation tabs should be shown, `false` to hide them
  ///   يُرجع `true` إذا كان يجب عرض علامات تبويب الفحوصات، `false` لإخفائها
  ///
  /// **Default Behavior:** Returns `true` if doctor has no specializations (show by default)
  ///
  /// **Debug Logging:** Logs visibility decision in debug mode
  ///
  /// Example:
  /// ```dart
  /// if (PermissionsService.shouldShowInvestigationTabs(doctor)) {
  ///   tabs.addAll([
  ///     Tab(text: 'Lab Tests'),
  ///     Tab(text: 'Radiology'),
  ///     Tab(text: 'Device Tests'),
  ///   ]);
  /// }
  /// ```
  static bool shouldShowInvestigationTabs(UserModel? doctor) {
    if (doctor == null || doctor.userType != UserType.doctor) {
      if (kDebugMode) {
        debugPrint(
          '❌ [Investigation Visibility] Doctor is null or not a doctor type',
        );
      }
      return false;
    }

    if (doctor.specializations == null || doctor.specializations!.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '⚠️ [Investigation Visibility] Doctor has no specializations - showing tabs by default',
        );
      }
      // Default: show investigation tabs if specialty is unknown
      return true;
    }

    if (kDebugMode) {
      debugPrint(
        '🔍 [Investigation Visibility] Checking if investigation tabs should be shown:',
      );
    }

    // Check if doctor is Nutrition or Physiotherapy
    final isNutrition = SpecialtyConstants.isNutritionDoctor(
      doctor.specializations,
    );
    final isPhysiotherapy = SpecialtyConstants.isPhysiotherapyDoctor(
      doctor.specializations,
    );

    // Hide investigation tabs for Nutrition and Physiotherapy doctors
    final shouldHide = isNutrition || isPhysiotherapy;
    final shouldShow = !shouldHide;

    if (kDebugMode) {
      debugPrint('   - Is Nutrition doctor? $isNutrition');
      debugPrint('   - Is Physiotherapy doctor? $isPhysiotherapy');
      debugPrint('   - Should SHOW Investigation tabs? $shouldShow');
    }

    return shouldShow;
  }

  /// Check if doctor can edit/add records for an appointment - التحقق من صلاحية تحرير السجلات
  ///
  /// Determines if a doctor has permission to edit or add medical records for a
  /// specific appointment based on three strict business rules:
  ///
  /// يحدد ما إذا كان الطبيب لديه صلاحية لتحرير أو إضافة سجلات طبية لموعد محدد
  /// بناءً على ثلاثة قواعد عمل صارمة:
  ///
  /// **Business Rules:**
  /// 1. **Doctor Assignment**: Must be the assigned doctor for the appointment
  ///    يجب أن يكون الطبيب المعين للموعد
  /// 2. **Same Day**: Current date must match the appointment date
  ///    يجب أن يكون التاريخ الحالي مطابقاً لتاريخ الموعد
  /// 3. **After Start Time**: Current time must be after the appointment start time
  ///    يجب أن يكون الوقت الحالي بعد وقت بدء الموعد
  ///
  /// **Rationale:**
  /// - Prevents editing appointments before they occur
  /// - Prevents editing past appointments (different day)
  /// - Ensures only the assigned doctor can modify records
  ///
  /// Parameters:
  /// - [appointment]: The appointment to check edit permissions for (required)
  ///   الموعد للتحقق من صلاحيات التحرير له (مطلوب)
  /// - [doctorId]: The ID of the doctor attempting to edit (required)
  ///   معرف الطبيب الذي يحاول التحرير (مطلوب)
  ///
  /// Returns: `true` if all three conditions are met, `false` otherwise
  ///   يُرجع `true` إذا تم استيفاء جميع الشروط الثلاثة، `false` خلاف ذلك
  ///
  /// **Debug Logging:** Logs detailed permission check results including timestamps
  ///
  /// Example:
  /// ```dart
  /// final appointment = await appointmentRepo.getAppointment(appointmentId);
  /// final doctor = ref.watch(authProvider).user;
  ///
  /// if (PermissionsService.canEditRecord(appointment, doctor.id)) {
  ///   // Enable "Add EMR" button
  ///   showAddEMRButton = true;
  /// } else {
  ///   // Show read-only view
  ///   showAddEMRButton = false;
  /// }
  /// ```
  static bool canEditRecord(AppointmentModel appointment, String doctorId) {
    if (kDebugMode) {
      debugPrint('🔍 [Edit Permission] Checking edit permissions:');
      debugPrint('   - Appointment Doctor ID: ${appointment.doctorId.length > 6 ? '${appointment.doctorId.substring(0, 6)}...' : appointment.doctorId}');
      debugPrint('   - Current Doctor ID: ${doctorId.length > 6 ? '${doctorId.substring(0, 6)}...' : doctorId}');
      debugPrint('   - Appointment Status: ${appointment.status}');
    }

    // 1. Must be the doctor of the appointment
    if (appointment.doctorId != doctorId) {
      if (kDebugMode) {
        debugPrint('❌ [Edit Permission] Not the assigned doctor');
      }
      return false;
    }

    // 2. Must be completed status
    if (appointment.status != AppointmentStatus.completed) {
      if (kDebugMode) {
        debugPrint('❌ [Edit Permission] Appointment is not completed');
      }
      return false;
    }

    final now = DateTime.now();
    final completionTime = appointment.completedAt?.toLocal() ?? appointment.appointmentDate.toLocal();

    if (kDebugMode) {
      debugPrint('   - Current Time: $now');
      debugPrint('   - Completion/Appointment Time: $completionTime');
    }

    // 3. Must be the same day as the completion day
    final isSameDay =
        now.year == completionTime.year &&
        now.month == completionTime.month &&
        now.day == completionTime.day;

    if (!isSameDay) {
      if (kDebugMode) {
        debugPrint('❌ [Edit Permission] Not the same day as completion');
      }
      return false;
    }

    if (kDebugMode) {
      debugPrint('✅ [Edit Permission] All conditions met - can edit');
    }

    return true;
  }

  /// Check and request all necessary permissions for VoIP calls - التحقق من أذونات مكالمات VoIP وطلبها
  ///
  /// Checks the status of all Android runtime permissions required for VoIP call
  /// functionality and displays a user-friendly dialog if any permissions are missing.
  /// This method is Android-specific and does nothing on iOS.
  ///
  /// يتحقق من حالة جميع أذونات وقت التشغيل لنظام Android المطلوبة لوظيفة مكالمات
  /// VoIP ويعرض مربع حوار سهل الاستخدام إذا كانت أي أذونات مفقودة. هذه الطريقة
  /// خاصة بنظام Android ولا تفعل شيئاً على iOS.
  ///
  /// **Required Permissions (Android):**
  /// 1. **Notifications** (Android 13+): For displaying incoming call notifications
  ///    الإشعارات: لعرض إشعارات المكالمات الواردة
  /// 2. **System Alert Window**: For displaying call UI over other apps and when locked
  ///    الظهور فوق التطبيقات: لعرض واجهة المكالمة فوق التطبيقات الأخرى وعند القفل
  /// 3. **Schedule Exact Alarm** (Android 12+): For precise appointment reminders
  ///    المنبهات الدقيقة: لتذكيرات المواعيد الدقيقة
  ///
  /// **User Experience:**
  /// - If permissions are missing, shows an Arabic dialog explaining why each permission is needed
  /// - User can choose to grant permissions immediately or defer to later
  /// - Dialog is non-dismissible to ensure user makes a conscious choice
  ///
  /// Parameters:
  /// - [context]: BuildContext for showing the permission dialog (required)
  ///   سياق البناء لعرض مربع حوار الأذونات (مطلوب)
  ///
  /// **Platform Support:**
  /// - Android: Checks and requests all three permissions
  /// - iOS: No-op (iOS handles permissions differently via Info.plist)
  ///
  /// **Important:** Should be called during app initialization or before initiating
  /// the first VoIP call to ensure all permissions are granted.
  ///
  /// Example:
  /// ```dart
  /// // In main app initialization
  /// @override
  /// void initState() {
  ///   super.initState();
  ///   WidgetsBinding.instance.addPostFrameCallback((_) {
  ///     PermissionsService.checkAndRequestPermissions(context);
  ///   });
  /// }
  ///
  /// // Or before initiating a call
  /// Future<void> initiateCall() async {
  ///   await PermissionsService.checkAndRequestPermissions(context);
  ///   // Proceed with call setup
  /// }
  /// ```
  static bool _isCheckingPermissions = false;
  static bool _hasPromptedThisSession = false;

  /// Resets session flags for testing purposes.
  ///
  /// إعادة تعيين متغيرات الجلسة لأغراض الاختبار.
  @visibleForTesting
  static void resetSessionFlags() {
    _isCheckingPermissions = false;
    _hasPromptedThisSession = false;
  }

  /// Check and request all necessary permissions for VoIP calls - التحقق من أذونات مكالمات VoIP وطلبها
  ///
  /// Checks the status of Android runtime permissions required for VoIP call functionality
  /// (Notification and System Alert Window overlay). If already granted, returns silently
  /// without showing any UI or dialog. If permissions are missing, prompts the native OS
  /// permission dialog directly once per session.
  ///
  /// يتحقق من حالة أذونات وقت التشغيل لنظام Android المطلوبة لمكالمات VoIP (الإشعارات والظهور
  /// فوق التطبيقات). إذا كانت ممنوحة مسبقاً، يعود بهدوء دون إظهار أي نوافذ أو حوارات.
  /// إذا كانت مفقودة، يطلب إذن النظام الأصلي مباشرة مرة واحدة لكل جلسة.
  static Future<void> checkAndRequestPermissions(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    if (_isCheckingPermissions || _hasPromptedThisSession) return;
    _isCheckingPermissions = true;

    try {
      // 1. Check notification permission (Android 13+)
      final notificationStatus = await Permission.notification.status;

      // 2. Check SYSTEM_ALERT_WINDOW (Display over other apps)
      final overlayStatus = await Permission.systemAlertWindow.status;

      final isNotificationOk =
          notificationStatus.isGranted || notificationStatus.isLimited;
      final isOverlayOk =
          overlayStatus.isGranted || overlayStatus.isLimited;

      // If both essential permissions are already granted, exit silently with zero UI intrusion.
      if (isNotificationOk && isOverlayOk) {
        if (kDebugMode) {
          debugPrint('✅ [PermissionsService] All essential VoIP permissions are already granted.');
        }
        return;
      }

      _hasPromptedThisSession = true;

      // Request directly via native OS prompts (no blocking custom Flutter dialog)
      if (!isNotificationOk) {
        await Permission.notification.request();
      }

      if (!isOverlayOk) {
        await Permission.systemAlertWindow.request();
      }

      // Flutter CallKit's own permission request (specifically for full screen intent)
      await FlutterCallkitIncoming.requestNotificationPermission(null);

      if (kDebugMode) {
        debugPrint('✅ [PermissionsService] Native permission request flow completed');
      }
    } on Object catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [PermissionsService] Error checking/requesting permissions: $e');
      }
    } finally {
      _isCheckingPermissions = false;
    }
  }
}

