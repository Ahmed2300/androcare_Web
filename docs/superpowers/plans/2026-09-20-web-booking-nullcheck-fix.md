# خطة إصلاح أخطاء Null Check في أيقونة التشخيص عند حجز المواعيد على الويب

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**الهدف:** إزالة أخطاء `[flutter] Null check operator used on a null value` التي تظهر في أداة التقاط الأخطاء داخل الصفحة أثناء تدفّق حجز المواعيد على الويب، وتحسين الأداة نفسها لالتقاط سياق الأخطاء مستقبلاً، ثم نشر نسخة ويب حية مع التحقق E2E.

**المعمارية:** الخطأ ليس في كود AndroCare360 بل في إطار Flutter نفسه (`DirectionalFocusTraversalPolicyMixin._popPolicyDataIfNeeded` → `popOrInvalidate` في `focus_traversal.dart`)، ويصل إليه التطبيق عبر قناتين مُثبتتين: (1) اختصارات الأسهم الافتراضية في `WidgetsApp.defaultShortcuts`، (2) اختصارات `DirectionalFocusIntent` المتداخلة داخل عناصر `DropdownButton` المفتوحة على الويب (`dropdown.dart` `_webShortcuts`) التي تتجاوز خريطة shortcuts التطبيق. لذا يحيّد الإصلاح النية عند **الطبقتين معاً**: تجريد الأسهم من خريطة `shortcuts` على الويب، **و**تخطيط `DirectionalFocusIntent` إلى `DoNothingAction` في خريطة `actions` الجذرية (دفاع متعمّق — القانية الثانية تلتقط أي مصدر مستقبلي من SDK).

**التقنيات:** Flutter 3.47.4 stable (web release via dart2js)، flutter_riverpod، table_calendar 3.2.0، `flutter test`.

## Global Constraints

- كل نشر ويب يتم حصراً عبر `build_web.ps1` (يمنع حادثة البناء بلا مفتاح App Check — درس 2026-09-18).
- قبل أي Commit بعد تعديل كود/اختبارات: تشغيل حاميَي `clean-code-guard` و`test-guard` (docs/important-rules.md §15).
- بعد أي تعديل كود: `flutter analyze` على **المشروع كاملاً** بلا مسارات مفرّدة (docs/important-rules.md §14.2).
- اختبارات Functions (إن لمستَها) عبر `jest.config.standalone.js` حصراً — غير مطلوب في هذه الخطة.
- لغة الواجهة عربية؛ لا تغييرات على نصوص UI في هذه الخطة إلا ما ذُكر صراحة.
- لا نعدّل إطار Flutter ولا حزم pub الخارجية.

---

## التشخيص المثبَّت (Root Cause — Phase 1&2 من systematic-debugging)

**الوقائع:** حجز موعدَي 7:00 و6:30 مساءً على `androcare360.web.app` أنتج أخطاء `[flutter] Null check operator used on a null value` في أداة التشخيص (`lib/core/debug/web_error_reporter.dart` — تلتقط عبر `FlutterError.onError`).

**سلسلة الأدلة:**

1. **تطابق البناء:** هاش SHA256 للنسخة المنشورة `main.dart.js` يطابق البناء المحلي تماماً (`CF05D53A65420688474CCD53F0909F6272C97CC558AD06C045273AAC32E1EF2B`) — التحليل على الملف المحلي صحيح.
2. **فكّ المكدس المصغّر:** الإطار الداخلي (موقع الرمي) عند السطر 163301 = داخل الدالة `b60` من الكلاس `A.aZq`، بجانب الصف `aZv` الذي ينتهي باستدعاء `$2$alignmentPolicy`.
3. **المطابقة البنيوية مع مصدر SDK 3.47.4:** `A.aZq` = `DirectionalFocusTraversalPolicyMixin` (focus_traversal.dart) بدليل تطابق نصي بنيوي:
   - `p=q.B0$, o=p.h(0,b)` = `final _DirectionalPolicyData? policyData = _policyData[nearestScope];`
   - `s=s.length!==0&&B.e.ga2(s).a!==a` = `policyData.history.isNotEmpty && policyData.history.first.direction != direction`
   - `B.e.ga6(s).b.Q==null` = `policyData.history.last.node.parent == null`
   - `new A.aZv(q,o,b)` = إغلاق `popOrInvalidate` الذي ينتهي بـ`requestFocusCallback(lastNode, alignmentPolicy: …)` مع switch تحويل الاتجاه إلى `keepVisibleAtStart/End`.
   - سلسلا `baN`/`baO` مع `"Invalid direction "` = `_findNextFocusInDirection`.
4. **عمليات الـnull check القابلة للرمي** داخل `popOrInvalidate`:
   - `Scrollable.maybeOf(lastNode.context!)` — العقدة أُزيلت من الشجرة (unmounted).
   - `Scrollable.maybeOf(primaryFocus!.context!)` — الـprimaryFocus صار null أثناء معالجة تغيّر التركيز.
5. **قناة الدخول الأولى في تطبيقنا:** `my_app.dart` لا يعرّف `shortcuts` مخصصة → خريطة `WidgetsApp.defaultShortcuts` الافتراضية نشطة وتحوّل أسهم لوحة المفاتيح إلى `DirectionalFocusIntent` → `inDirection()`. على الويب المكتبي، ضغط الأسهم أثناء إعادة بناء شاشة الحجز (اختيار يوم في `table_calendar` يفعل `setState` + `_loadBookedSlots()` فيبدّل شبكة الأوقات وعُقد التركيز) يجعل سجلّ التباطؤ (hysteresis) في `_policyData` يشير لعُقد مُتلفة → الرمي.
6. **قناة الدخول الثانية (اكتشفتها مراجعة المفوَّض، مُتحقَّق منها في مصدر SDK):** `dropdown.dart:203-208` يعرّف `_webShortcuts` (سهم أعلى/أسفل → `DirectionalFocusIntent`) ويلفّه `Shortcuts(...)` متداخلاً حول كل عنصر قائمة منسدلة مفعّل على الويب (`dropdown.dart:244` — `if (kIsWeb && dropdownMenuItem.enabled)`) — مستقل كلياً عن خريطة shortcuts التطبيق، وحلّ النية يصعد إلى `WidgetsApp.defaultActions` حيث `DirectionalFocusAction` الذي يستدعي `primaryFocus!.focusInDirection()` → نفس مسار الانهيار بالضبط. `DropdownButton` مستخدم في شاشات المريض/الطبيب/الإدارة (patient_profile_screen، doctor_appointments_screen، add_prescription_screen، admin_doctor_detail_screen وغيرها).
7. **حزم مرشحة مستبعدة:** `table_calendar` 3.2.0 لا يحتوي أي تعامل مع لوحة المفاتيح أو Focus (فُحص مصدره) — ليس طرفاً. ولا يوجد أي استدعاء مباشر لـ`focusInDirection`/`DirectionalFocusIntent`/`Shortcuts` في `lib/` (فُحص بالبحث).

**التأثير الوظيفي:** الخطأ يُلتقط عبر `FlutterError.onError` فلا يُسقط التطبيق؛ الحجوزتان سُجّلتا. الضرر: تلوّث سجل التشخيص (يخفي أخطاء أخرى محتملة)، وقفزات تركيز محتملة، وضجيج يقلق المالك.

**مقايضة الوصولية (a11y) — مقصودة وموثقة:** الإصلاح يعطّل حركة التركيز بأسهم لوحة المفاتيح على **الويب كاملاً**، شاملاً التنقل بالأسهم داخل قائمة منسدلة مفتوحة (محاكاة `<select>`). التبرير: (أ) التطبيق PWA موجّه للمس/اللمس أولاً والأسهم ميزة سطح مكتب نادرة الاستخدام في سياق طبي عربي RTL؛ (ب) التنقل بـTab (التالي/السابق) يبقى سالماً — مسار `ReadingOrderTraversalPolicy.next` مختلف وغير متأثر؛ (ج) التقييد محلياً بشاشة الحجز فقط سيترك نفس مسار الانهيار حياً عبر القوائم المنسدلة في شاشات المريض/الطبيب/الإدارة — فالنطاق الشامل هو الصحيح بقناتَي الدخول المثبتتين؛ (د) ضجيج الانهيار المتكرر في سجل التشخيص يخفي أخطاء حقيقية أخطر من خسارة ميزة أسهم نادرة.

**ملاحظة مهمة عن لقطة الشاشة:** ظهرت خلفها عبارة «لا توجد مواعيد قادمة» — الفحص تم بعد ~20:36 بالساعة المحلية بينما الموعودان 18:30 و19:00، و`isExpiredAt` (appointment_model.dart:706) ينقل المنتهي لتبويب «السابقة» — أي **سلوك صحيح غالباً**. تُحسم نهائياً بخطوة التحقق E2E (Task 3) بحجز موعد **مستقبلي**: إن ظهر في «القادمة» فلا مشكلة، وإن لم يظهر نفتح تشخيصاً منفصلاً (اشتباه وحيد: تحويل المنطقة الزمنية في `fullDateTime`).

---

### Task 1: وحدة الاختصارات/الأكشنز الآمنة للويب + ربطها في MyApp (TDD)

**Files:**
- Create: `lib/core/utils/app_shortcuts.dart`
- Modify: `lib/app/my_app.dart` (استيرادان + سطران في `MaterialApp`)
- Test: `test/core/utils/app_shortcuts_test.dart`

**Interfaces:**
- Produces:
  - `Map<ShortcutActivator, Intent> buildAppShortcuts({required bool isWeb})` — `isWeb: true` ⇒ الافتراضيات بلا كل `DirectionalFocusIntent`؛ `isWeb: false` ⇒ `WidgetsApp.defaultShortcuts` كما هي.
  - `Map<Type, Action<Intent>> buildAppActions({required bool isWeb})` — `isWeb: true` ⇒ `WidgetsApp.defaultActions` مع تخطيط `DirectionalFocusIntent → DoNothingAction()`؛ `isWeb: false` ⇒ الافتراضيات كما هي.
- باراميتر `isWeb` صريح (بدل قراءة `kIsWeb` داخل الدالتين) ليُختبر على VM دون منصة ويب.
- الطبقتان معاً ضروريتان: القناة الأولى (shortcuts) تمنع توليد النية أصلاً، والثانية (actions) قانية الخلفية تُسقط أي نية تصدر من اختصارات SDK المتداخلة (القوائم المنسدلة).

- [ ] **Step 1: اكتب الاختبار الفاشل**

```dart
// test/core/utils/app_shortcuts_test.dart
import 'package:elajtech/core/utils/app_shortcuts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildAppShortcuts', () {
    test('on web removes all directional focus traversal intents', () {
      final shortcuts = buildAppShortcuts(isWeb: true);

      expect(
        shortcuts.values.whereType<DirectionalFocusIntent>(),
        isEmpty,
        reason:
            'أسهم التنقل الاتجاهي تمر عبر popOrInvalidate في focus_traversal.dart '
            'التي ترمي "Null check operator" عند سباقها مع إعادة البناء — يُحظر تفعيلها على الويب',
      );
    });

    test('on web keeps Tab/Tab-reverse focus traversal intact', () {
      final shortcuts = buildAppShortcuts(isWeb: true);

      expect(shortcuts.values.whereType<NextFocusIntent>(), isNotEmpty);
      expect(shortcuts.values.whereType<PreviousFocusIntent>(), isNotEmpty);
    });

    test('off web returns platform defaults untouched', () {
      final shortcuts = buildAppShortcuts(isWeb: false);

      expect(shortcuts, same(WidgetsApp.defaultShortcuts));
      expect(shortcuts.values.whereType<DirectionalFocusIntent>(), isNotEmpty);
    });

    test('does not mutate the framework defaults map', () {
      final before = WidgetsApp.defaultShortcuts.length;

      buildAppShortcuts(isWeb: true);

      expect(WidgetsApp.defaultShortcuts.length, before);
    });
  });

  group('buildAppActions', () {
    test('on web maps DirectionalFocusIntent to DoNothingAction', () {
      final actions = buildAppActions(isWeb: true);

      expect(
        actions[DirectionalFocusIntent],
        isA<DoNothingAction>(),
        reason:
            'اختصارات _webShortcuts المتداخلة في dropdown.dart تولّد DirectionalFocusIntent '
            'بمعزل عن shortcuts التطبيق — تخطيطها في actions هو القانية التي تسدّ القناة الثانية',
      );
    });

    test('on web keeps other default actions (activate, tab, scroll…)', () {
      final actions = buildAppActions(isWeb: true);
      final defaults = WidgetsApp.defaultActions;

      for (final type in defaults.keys) {
        expect(actions.containsKey(type), isTrue, reason: '$type مفقود');
      }
    });

    test('off web returns default actions untouched', () {
      final actions = buildAppActions(isWeb: false);

      expect(
        actions[DirectionalFocusIntent],
        isNot(isA<DoNothingAction>()),
      );
    });
  });
}
```

- [ ] **Step 2: شغّل الاختبار وتحقق من فشله**

Run: `flutter test test/core/utils/app_shortcuts_test.dart`
Expected: FAIL — `Error: Couldn't resolve the package 'elajtech/core/utils/app_shortcuts.dart'` (الملف غير موجود بعد).

- [ ] **Step 3: اكتب التنفيذ الأدنى**

```dart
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
  final webSafe = Map<ShortcutActivator, Intent>.of(defaults);
  webSafe.removeWhere((_, intent) => intent is DirectionalFocusIntent);
  return webSafe;
}

Map<Type, Action<Intent>> buildAppActions({required bool isWeb}) {
  final actions = <Type, Action<Intent>>{...WidgetsApp.defaultActions};
  if (isWeb) {
    actions[DirectionalFocusIntent] = DoNothingAction();
  }
  return actions;
}
```

- [ ] **Step 4: شغّل الاختبار وتحقق من نجاحه**

Run: `flutter test test/core/utils/app_shortcuts_test.dart`
Expected: PASS — 7 tests.

- [ ] **Step 5: اربطهما في MyApp**

في `lib/app/my_app.dart`:

أضف الاستيرادين:
```dart
import 'package:elajtech/core/utils/app_shortcuts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
```

وعدّل الـ`MaterialApp` (بعد سطر `navigatorKey` مباشرة):
```dart
    navigatorKey: appNavigatorKey,
    shortcuts: buildAppShortcuts(isWeb: kIsWeb),
    actions: buildAppActions(isWeb: kIsWeb),
```

- [ ] **Step 6: تشغيل الحاميات والاختبارات الكاملة**

Run: `flutter analyze`
Expected: `No issues found!` على المشروع كاملاً (§14.2 — ممنوع التحليل المفرّد).

Run: `flutter test`
Expected: كل الاختبارات خضراء (0 failures).

ثم نفّذ حاميَي §15: `clean-code-guard` ثم `test-guard` — لا commit قبل اجتيازهما.

- [ ] **Step 7: Commit**

```bash
git add lib/core/utils/app_shortcuts.dart lib/app/my_app.dart test/core/utils/app_shortcuts_test.dart
git commit -m "fix(web): neutralize directional focus traversal at shortcuts+actions layers — framework popOrInvalidate null-check crash during booking rebuilds (incl. dropdown _webShortcuts vector)"
```

---

### Task 2: إثراء أداة التشخيص بسياق الخطأ (تشخيص مستقبلي أسرع)

**Files:**
- Modify: `lib/core/debug/web_error_reporter.dart:108-111` (معالج `FlutterError.onError` فقط)

**السياق:** هذا التحقيق استغرق وقتاً لأن المكدس مصغّر (dart2js). إضافة `FlutterErrorDetails.context` للمدخل تجعل أخطاء الإطار القادمة ذاتية التفسير (مثلاً: "while dispatching shortcuts"). لا نضيف `details.library` لأنها `"Flutter framework"` افتراضياً لكل أخطاء الإطار فقيمتها التمييزية شبه معدومة.

**Interfaces:**
- تعديل توقيع `push` الخاص: `void push(String label, Object? error, [StackTrace? stack, String? note])` — يُلحق `$note` بذيل المدخل إن وُجد. الاستدعاءات الأخرى داخل الملف (platform/window/promise) لا تمرر note فتبقى متوافقة.

- [ ] **Step 1: عدّل معالج FlutterError.onError**

```dart
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    final context = details.context;
    push('flutter', details.exception, details.stack,
        context == null ? null : 'context: ${context.toDescription()}');
  };
```

وعدّل توقيع `push` وإلحاق الملاحظة:
```dart
  void push(String label, Object? error, [StackTrace? stack, String? note]) {
    count += 1;
    final entry = '$error${note == null ? '' : '\n[$note]'}';
```
(بقية الدالة كما هي — المتغير `entry` هو موضع التغيير الوحيد.)

- [ ] **Step 2: تحقق**

Run: `flutter analyze`
Expected: `No issues found!` على المشروع كاملاً.

ملاحظة اختبارية مقصودة: الأداة تعتمد `dart:js_interop` فلا تُستورد في اختبارات VM إطلاقاً؛ استخراج منطق تنسيق `note` إلى وحدة منفصلة لإخضاعه لاختبار يعني إعادة هيكلة تتجاوز نطاق إصلاح ثلاثي الأسطر — التحقق النهائي حي ضمن Task 3 خطوة 2.

- [ ] **Step 3: الحاميات ثم Commit**

نفّذ `clean-code-guard` ثم `test-guard` (§15).

```bash
git add lib/core/debug/web_error_reporter.dart
git commit -m "feat(debug): surface FlutterError context in web error reporter entries"
```

---

### Task 3: النشر الحي + تحقق E2E (يشمل وصول تراكميات سابقة للإنتاج)

**السياق:** النسخة الحية (14:02 اليوم) سابقة لكوميتَي 96cabae و6968913 — النشر التالي يوصل أيضاً: بطاقة المريض «مؤكد» للحالة مدفوع+قيدالانتظار، وإشعار تأكيد الحجز الداخلي N8. هذا مقصود ومطلوب.

**Files:** لا تعديل كود — نشر وقياس.

- [ ] **Step 1: بناء ونشر عبر السكربت المعتمد**

Run: `powershell -File build_web.ps1`
Expected: `flutter build web --release` ناجح، فحوص المفاتيح (reCAPTCHA/VAPID) خضراء، نشر Firebase يتم، ويظهر رابط النشر.

- [ ] **Step 2: تحقق حي — فحص دخان (smoke test) وليس إثباتاً قاطعاً**

ملاحظة منهجية: الخلل الأصلي race condition متقطع، وغيابه في جلسة يدوية واحدة دليل ضعيف بذاته؛ الإثبات البنيوي هو اختبارات Task 1 (حياد النية عند الطبقتين). هذه الخطوة فحص دخان للنسخة الحية فقط:

1. افتح `https://androcare360.web.app/?debug=1` (Chrome مكتبي) وسجّل بحساب الاختبار `انظر info.txt`.
2. اضغط الأسهم يميناً/يساراً/أعلى/أسفل 10-20 مرة في شاشة الحجز أثناء تبديل الأيام (مُحاكي المُشغِّل الأصلي).
3. افتح أي قائمة منسدلة (مثلاً فلتر الحالة في صفحة المواعيد) وتنقّل بأسهم أعلى/أسفل داخلها ثم أغلقها.
4. أتمم حجزاً كاملاً: اختر طبيباً → يوم مستقبلي → وقت (مثلاً 19:00) → ملاحظات → تأكيد.
5. Expected: أيقونة التشخيص **لا تسجّل أي `[flutter] Null check` جديد** خلال التدفّق كاملاً (قد يظهر مدخل `[appcheck-throttle]` مطويّ — خارج نطاق هذه الخطة). وأي خطأ جديد سيظهر الآن مع سطر `[context: …]` يفسّر نفسه (تحقق Task 2).

- [ ] **Step 3: تحقق E2E — حسم مسألة «لا توجد مواعيد قادمة»**

1. تبويب «القادمة» في صفحة المواعيد.
2. Expected: الموعد المستقبلي المحجوز في Step 2 ظاهر فيها بحالة «مؤكد/قيد الانتظار».
3. إن لم يظهر: أوقف — سجّل `date/time/appointmentTimestamp` من Firestore (REST بحساب الاختبار) وافتح تشخيصاً منفصلاً لتحويل المنطقة الزمنية في `fullDateTime` (خارج هذه الخطة عمداً).
4. نظّف الأثر: ألغِ الموعد التجريبي من التطبيق نفسه (ينتقل لـ«السابقة» — بلا بقايا تتطلب حذفاً يدوياً).
5. تأكد أيضاً أن إشعار تأكيد الحجز الداخلي (N8) وصل داخل التطبيق — أول ظهور حي له بعد هذا النشر.

- [ ] **Step 4: تحديث الذاكرة والتوثيق**

- حدّث ملف ذاكرة الجلسة بنتائج التحقق الحي.
- Commit (إن تغيّر أي توثيق):
```bash
git add docs/superpowers/plans/2026-09-20-web-booking-nullcheck-fix.md
git commit -m "docs(plan): web booking nullcheck fix — executed & live-verified"
```

---

## Self-Review (بعد جولة مراجعة claude-delegate الأولى — REJECT عولج)

1. **تغطية الشكوى:** أخطاء أيقونة التشخيص عند الحجز → Task 1 (الجذر عند الطبقتين) + Task 2 (أداة) + Task 3 (فحص دخان حي). «لا توجد مواعيد قادمة» → مشخّصة كسلوك متوقع زمنياً + Task 3 Step 3 يحسمها إجرائياً. ✔
2. **P0 المراجعة (مسار dropdown):** مُتحقَّق منه يدوياً في `dropdown.dart:203-208,244` — عولج بـ`buildAppActions` + تخطيط `DoNothingAction`، وصياغة «المعمارية» وأعيدت كتابتها فلا تدّعي إغلاقاً من shortcuts وحدها. ✔
3. **P1 المراجعة:** `flutter analyze` أصبح للمشروع كاملاً (§14.2) ✔ — مقايضة a11y أصبحت مقطعاً موثقاً بتبرير النطاق الشامل ✔ — فحص Task 3 المُعاد تصنيفه فحص دخان صريح والإثبات الحاسم اختبارات Task 1 ✔.
4. **P2 المراجعة:** مبرر غياب اختبار وحدة لـ`push` موثق بجملة ✔ — حُذف حقل `library` منخفض القيمة ✔.
5. **مسح العناصر النائبة:** لا TBD/TODO؛ كل خطوات الكود تحوي الكود الفعلي والأوامر والنتائج المتوقعة. ✔
6. **اتساق الأنواع:** `buildAppShortcuts({required bool isWeb})` و`buildAppActions({required bool isWeb})` موحّدتان بين الاختبار والتنفيذ والربط؛ توقيع `push` الجديد متسق مع بقية استدعاءاته. ✔

## مهام متراكمة خارج نطاق هذه الخطة (للعرض على المالك — قيد الانتظار أصلاً)

- خطة إصلاح مفتاح App Check/reCAPTCHA render (بانتظار موافقة المالك — docs/superpowers/plans/2026-09-19-appcheck-recaptcha-render-fix.md).
- FCM: تجديد توكن الجوال بفتح التطبيق + E2E اليدوي للمرحلة 2.
- حذف الموعد التجريبي القديم `4zY3YkWk7L1wmhyqnNme` (يخص حساباً آخر — يتطلب وصولاً إدارياً).
