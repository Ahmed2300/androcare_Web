// lib/core/utils/app_shortcuts.dart
import 'package:flutter/widgets.dart';

/// Web-safe keyboard shortcut and action maps for the whole app.
///
/// خرائط اختصارات وأكشنز التطبيق. على الويب يُحيَّد التنقل الاتجاهي
/// (DirectionalFocusIntent) عند الطبقتين معاً لأن مساره في إطار Flutter
/// (DirectionalFocusTraversalPolicyMixin._popPolicyDataIfNeeded → popOrInvalidate)
/// يرمي "Null check operator used on a null value" عندما يشير سجلّ التباطؤ
/// لعُقد تركيز أُزيلت من الشجرة أثناء إعادة البناء — وُثّق حياً 2026-09-20
/// أثناء حجز المواعيد على الويب (docs/superpowers/plans/2026-09-20-web-booking-nullcheck-fix.md).
///
/// قناتا الوصول المثبتتان:
/// 1. WidgetsApp.defaultShortcuts (أسهم لوحة المفاتيح عامة) → تُجرَّد من shortcuts.
/// 2. _webShortcuts المتداخلة في dropdown.dart حول عناصر القوائم المنسدلة
///    المفتوحة — تتجاوز shortcuts التطبيق، لذا تخطيط DirectionalFocusIntent
///    إلى DoNothingAction في actions هو القانية الخلفية لأي مصدر مستقبلي من SDK.
///
/// مقايضة a11y مقصودة: لا حركة تركيز بالأسهم على الويب (شاملاً قائمة منسدلة
/// مفتوحة)؛ تنقل Tab سالماً — التفصيل في قسم "مقايضة الوصولية" بالخطة.
Map<ShortcutActivator, Intent> buildAppShortcuts({required bool isWeb}) {
  final defaults = WidgetsApp.defaultShortcuts;
  if (!isWeb) {
    return defaults;
  }
  return Map<ShortcutActivator, Intent>.of(defaults)
    ..removeWhere((_, intent) => intent is DirectionalFocusIntent);
}

Map<Type, Action<Intent>> buildAppActions({required bool isWeb}) {
  final actions = <Type, Action<Intent>>{...WidgetsApp.defaultActions};
  if (isWeb) {
    actions[DirectionalFocusIntent] = DoNothingAction();
  }
  return actions;
}
