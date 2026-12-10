// ثوابت نصوص حراسة شاشات PHI — ثنائية اللغة (عربي / إنجليزي)
// PHI screen guard bilingual string constants.
//
// All guard-related UI strings are centralized here.
// Usage: `import 'package:elajtech/core/constants/guard_strings.dart';`
//
// Do NOT log these strings or any user data in guard debug output.
// Guard debug logs MUST emit only GuardDecision enum names.

// ---------------------------------------------------------------------------
// Inactive-account message
// ---------------------------------------------------------------------------

/// رسالة تعطيل الحساب — عربي
/// Inactive-account message — Arabic.
const String kAccountDisabledAr = 'الحساب معطّل، برجاء التواصل مع الدعم.';

/// رسالة تعطيل الحساب — إنجليزي
/// Inactive-account message — English.
const String kAccountDisabledEn = 'Account disabled. Please contact support.';

// ---------------------------------------------------------------------------
// Generic access-denied message
// ---------------------------------------------------------------------------

/// رسالة رفض الوصول العامة — عربي
/// Generic access-denied message — Arabic.
const String kAccessDeniedAr = 'غير مصرح لك بالوصول إلى هذه الصفحة.';

/// رسالة رفض الوصول العامة — إنجليزي
/// Generic access-denied message — English.
const String kAccessDeniedEn = 'You are not authorized to view this page.';

// ---------------------------------------------------------------------------
// Guard decision enum
// ---------------------------------------------------------------------------

/// نتيجة منطقية لفحص صلاحية الشاشة — لا تُخزَّن في Firestore
/// Logical outcome of a screen-level authorization check — not persisted.
///
/// Computed synchronously in each PHI screen's `build()` method.
/// Only the enum name may appear in debug logs — never user data.
enum GuardDecision {
  /// المستخدم مصرح له — عرض محتوى الشاشة
  /// Authorized — render PHI screen content.
  authorized,

  /// جارٍ تحميل حالة المصادقة — عرض شاشة التحميل
  /// Auth state is still resolving — show loading screen.
  loading,

  /// لا يوجد جلسة مستخدم نشطة — عرض شاشة رفض الوصول
  /// No active user session — show access-denied widget.
  unauthenticated,

  /// الحساب معطّل — عرض رسالة التعطيل
  /// Account is disabled (`isActive == false`) — show inactive-account message.
  inactive,

  /// الدور لا يتطابق مع متطلبات الشاشة — عرض شاشة رفض الوصول
  /// User role does not meet the screen requirement — show access-denied widget.
  wrongRole,
}
