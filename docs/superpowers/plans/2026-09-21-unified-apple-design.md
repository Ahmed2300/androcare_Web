# توحيد الهوية البصرية "Apple Clean" (تصميم الطبيب) على واجهة المريض وكامل التطبيق Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**الهدف (Goal):** نقل لغة التصميم البصرية لواجهة الطبيب ("Apple Clean Design" في `doctor_dashboard_screen.dart`) إلى واجهة المريض وبقية شاشات التطبيق (المواعيد، الحجز، الملف الشخصي، السجلات، الإشعارات، الباقات، المصادقة، الأدمن) — **دون أي تغيير وظيفي أو سلوكي**، ودون كسر تصميم لوحة الطبيب نفسها.

**المعمارية (Architecture):** التصميم الجميل موجود اليوم **مكتوب يدوياً داخل 3 شاشات طبيب فقط** وليس في نظام الثيم. التوحيد يتم على 3 طبقات تصب بعضها في بعض:
1. **Tokens** — استخراج الألوان/الزوايا/الظلال إلى `lib/core/theme/apple_design.dart` (مصدر حقيقة واحد).
2. **Theme عام** — تحديث `LightTheme` (scaffold/بطاقات/نصوص/تنقل) بحيث ترث كل شاشة تستخدم عناصر Material الافتراضية المظهر الجديد تلقائياً بأقل تعديل.
3. **مكونات مشتركة** — استخراج ودجتس لوحة الطبيب الخاصة (`_AppleStatCard`, `_AppleWelcomeBanner`, `_AppleEmptyStateCard`, بطاقة الموعد) إلى `lib/shared/widgets/apple/` وتعميمها على شاشات المريض، مع إعادة توجيه لوحة الطبيب نفسها إليها (مقارنة بصرية قبل/بعد تضمن بقائها مطابقة).

**Tech Stack:** Flutter (Dart 3.9، `withValues(alpha:)` لا `withOpacity` المهمَلة)، google_fonts (Cairo ثابت لا يُغيَّر)، flutter_test لاختبارات Tokens/الودجتس، `build_web.ps1` للنشر، أتمتة كروم حقيقي + CDP عبر WebSocket للتحقق البصري الحي (درس 2026-09-20: IAB يتجمد عند App Check).

## Global Constraints (من قواعد المشروع وتاريخ التنفيذ)

- **لا تغيير وظيفي إطلاقاً**: كل تعديل بصري فقط — لا مساس بـ providers/repositories/services/مسارات التنقل/منطق الأزرار. أي اختلاف نصّي في labels أو ترتيب عناصر = خطأ.
- **خط Cairo ثابت** في كل الأنماط (GoogleFonts.cairo) — لا استبدال خطوط.
- **`AppColors.primary = 0xFF4A90E2` يبقى كما هو** — لوحة الطبيب نفسها تستخدمه في الشارات/الروابط/الأزرار؛ تغييره يغيّر تصميم الطبيب المجرَّب.
- **API الحديث إلزامي**: `withValues(alpha: x)` بدل `withOpacity` (المهمَل في Flutter الحالي) — اتبع نمط `doctor_dashboard_screen.dart`.
- **شاشات المكالمات خارج النطاق تماماً**: `lib/features/patient/consultation/**` (خاصة `web_video_call_screen.dart` — أُثبت حياً E2E في المرحلة 3 commit 179d854). لا فتحها للتعديل.
- **الوضع الفاتح فقط**: `my_app.dart:26` يفرض `themeMode: ThemeMode.light`؛ فروع `isDarkMode` القائمة في شاشات الطبيب تبقى كما هي دون تعديل سلوكي.
- **حرسا §15.1/§15.2 بعد كل مهمة**: `clean-code-guard` ثم `test-guard` قبل كل Commit، و`flutter analyze` صفر قضايا.
- **لا Golden tests**: لا توجد baselines قائمة (`test/golden/` قالب معطّل فقط)؛ حماية الانحدار البصري تكون باختبارات Tokens/الودجتس + مقارنات لقطات حية.
- **التحقق البصري الحي**: كروم حقيقي + CDP عبر WebSocket فقط (لا IAB)؛ الحسابات: مريض `انظر info.txt`، طبيب `انظر info.txt` (وفّرها المالك 2026-09-21).
- **build_web.ps1 إلزامي** قبل أي نشر ويب (يتحقق من مفاتيح reCAPTCHA/VAPID) ثم `firebase deploy --only hosting:pwa --project elajtech-fc804`.
- كل مهمة: اختبار فاشل (إن أمكن اختباره بflutter_test) → تنفيذ → اختبار ناجح → Commit. مهام الشاشات البصرية البحتة: analyze + اختبارات موجودة + لقطة حية.
- **قيد معروف (مقبول):** حماية "التطابق البصري قبل/بعد" للوحة الطبيب اعتماد بشري على مقارنة اللقطات (لا golden baselines) — خطر متبقٍ موثق في D7 يخففه أن T3 نسخ حرفي للكود مع استبدال قيم حرفية بثوابت متطابقة.

---

## 0) وضع الكود الحالي (حقائق مثبتة بالفحص 2026-09-21)

| الحقيقة | الدليل |
|---|---|
| ثيم عام واحد فقط `LightTheme.theme` مفروض على كل التطبيق (`themeMode: ThemeMode.light`)؛ `dark_theme.dart` و`theme_provider.dart` موجودان غير موصولين | `lib/app/my_app.dart:25-26` |
| الثيم العام على الهوية القديمة: primary `0xFF4A90E2`، scaffold أبيض، نصوص `0xFF333333/0xFF666666`، بطاقات radius 12 بظل elevation 2 بلا حدود | `lib/core/constants/app_colors.dart:9,29-31`، `lib/core/theme/light_theme.dart:14-55` |
| **تصميم الطبيب "Apple Clean" غير مُرمَّز**: لوحة slate كاملة مكتوبة inline في 3 ملفات فقط (`doctor_dashboard_screen.dart`، `doctor_appointments_screen.dart` — 74 لوناً hardcoded، `add_prescription_screen.dart` — 24 لوناً) | `doctor_dashboard_screen.dart:138,208-234,366-381,511-531,694` |
| وصفة التصميم: scaffold `0xFFF8FAFC`، بطاقات بيضاء radius 18-24 بحد `0xFFE5E7EB` 1px وظل `black 2-3% blur 12-20`، نصوص `0xFF1F2937/0xFF64748B/0xFF6B7280`، بانر تدرج `0xFF2563EB→0xFF3B82F6→0xFF1D4ED8` radius 24 بظل أزرق `alpha 0.25 blur 20`، لهجات sky `0xFF0284C7` (خلفية `0xFFE0F2FE`) وemerald `0xFF16A34A` (خلفية `0xFFDCFCE7`)، وأزرار حبّية radius 30 | `doctor_dashboard_screen.dart` (المواقع أعلاه) |
| ودجتس الطبيب **خاصة (private)** داخل ملف اللوحة — غير قابلة لإعادة الاستخدام | `_AppleWelcomeBanner:351`، `_AppleStatCard:490`، `_AppleEmptyStateCard:583`، `_AppleAppointmentCard:679` |
| واجهة المريض على الثيم القديم: ترويسة بتدرج `AppColors.primary→primaryLight` وزوايا 32، لافتة ترويجية **بنفسجية** `Colors.purple→deepPurple` خارج اللوحة، BottomNavigationBar افتراضي بلا تنسيق | `patient_home_screen.dart:216-226,978-983`، `patient_main_screen.dart:56-88` |
| شاشات المريض الوظيفية الافتراضية (Material خام سيرث الثيم): `patient_appointments_screen.dart`، `book_appointment_screen.dart`، `my_patients_screen.dart:27-28`، `doctor_card.dart:36-136`، ملف المريض | فحص الاستكشاف §7 |
| شاشات الدخول **مطابقة أصلاً للوحة slate** (`0xFFEFF6FF/0xFFDBEAFE/0xFF64748B/0xFFE2E8F0`) — أقرب للتطبيق الجديد من الثيم | `login_screen.dart:195-329` |
| الأدمن بلوحة رمادية مستقلة `0xFFF4F6F9` | `admin_dashboard_screen.dart:84` |
| ودجتس مشتركة قديمة على `AppColors.primary`/Material: `custom_button.dart:38,53`، `app_loading_screen.dart:25-48`، `app_error_widget.dart:40` (Colors.red خام) | `lib/shared/widgets/` |
| ملف شارد 1,658 سطراً يحوي `PatientProfileScreen` + `AppointmentsManagementScreen` (تبويب المواعيد في الشل!) + `_InfoCard` + `_SettingsTile` | `lib/features/patient_profile_screen.dart` (يستورده `patient_main_screen.dart:6`) |
| لا توجد أي اختبارات ودجتس لشاشات الطبيب؛ اختبارات المريض: `patient_home_screen_test.dart`، `booking_screen_test.dart`، `medical_records_screen_test.dart`، `doctors_list_screen_test.dart`، `test/widget/features/packages/patient/*` (3 ملفات)، `patient_appointments_actions_test.dart` | فحص الاستكشاف §9 |
| الحسابات الحية: `https://androcare360.web.app` — مريض `انظر info.txt`، طبيب `انظر info.txt` (المالك وفّرها لهذه الخطة) | ذاكرة المشروع + مدخل المالك |

## 1) القرارات المعمارية (تحتاج موافقة المالك)

| # | القرار | البديل المرفوض والسبب |
|---|---|---|
| D1 | التوحيد عبر 3 طبقات (Tokens → Theme → مكونات مشتركة) بلا أي حزمة جديدة | إطار تصميم خارجي (material_design_3 custom...) = تعقيد بلا حاجة؛ YAGNI |
| D2 | المحايدات تتبع Apple بالكامل (`F8FAFC/E5E7EB/1F2937/64748B/94A3B8`)، و`AppColors.primary=4A90E2` يبقى لوناً تفاعلياً موحداً كما في لوحة الطبيب نفسها، والتدرج الملكي `2563EB→1D4ED8` للبانرات والتنقل المحدد فقط | تغيير primary إلى 2563EB عالمياً = إعادة ضبط كل الشاشات المجرَّبة دون داعٍ؛ الطبيب نفسه يمزج الاثنين أصلاً |
| D3 | استخراج ودجتس الطبيب إلى `lib/shared/widgets/apple/` وإعادة توجيه لوحة الطبيب إليها، مع **لقطة قبل/بعد للوحة** تثبت تطابقها | ترك الخصائص مكررة = انحراف تصميمي مستقبلي مؤكد |
| D4 | ترويسة المريض تتحول من full-bleed بزوايا 32 إلى **بطاقة hero عائمة** radius 24 بهوامش 20 مطابقة للطبيب | إبقاؤها full-bleed بتدرج جديد = "شبه مطابق" لا يحقق طلب المالك |
| D5 | شاشات المكالمات `patient/consultation/**` محذورة من النطاق (phase3 مثبتة حياً) | لمسها = مخاطرة بلا عائد بصري يُذكر |
| D6 | الأدمن ومشاركة المصادقة: **لمسة خفيفة** (خلفية/بطاقات/ودجتس مشتركة) بلا إعادة تصميم كاملة — الأدمن ليس واجهة المالك الأساسية | إعادة تصميم أدمن كاملة = تضخيم نطاق بلا طلب |
| D7 | حماية الانحدار: اختبارات Tokens (قيم hex مثبتة) + اختبارات ودجتس Apple + لقطات حية قبل/بعد للوحة الطبيب والرئيسية | Golden tests = بنية تحتية جديدة (golden_toolkit) خارج النطاق |
| D8 | ترتيب التنفيذ: Tokens → Theme → ودجتس → شل المريض والرئيسية → المواعيد/الحجز → الملف/السجلات/الإشعارات/الباقات → الشاشات الثانوية → المصادقة/الأدمن/الودجتس القديمة → النشر والتحقق الحي | إعادة الستايل قبل الTheme = مضاعفة العمل على كل شاشة |

## 2) مرجع لغة التصميم الموحدة (Reference — ينسخ منه كل المنفذون)

### 2.1 جدول Tokens (يُنشأ في T1 — القيم منسوخة حرفياً من لوحة الطبيب)

| Token | القيمة | الاستخدام |
|---|---|---|
| `AppleColors.scaffoldBg` | `0xFFF8FAFC` | خلفية كل الشاشات |
| `AppleColors.card` | `Colors.white` | سطح البطاقات |
| `AppleColors.border` | `0xFFE5E7EB` | حد البطاقات 1px |
| `AppleColors.borderSoft` | `0xFFE2E8F0` | حدود الحقول/التبويبات |
| `AppleColors.textPrimary` | `0xFF1F2937` | نص أساسي |
| `AppleColors.textSecondary` | `0xFF64748B` | نص ثانوي |
| `AppleColors.textTertiary` | `0xFF6B7280` | نص ثالثي/تسميات |
| `AppleColors.textHint` | `0xFF94A3B8` | hints |
| `AppleColors.accent` | `= AppColors.primary (0xFF4A90E2)` | روابط/شارات/أزرار تفاعلية |
| `AppleColors.heroBlue / Mid / Deep` | `0xFF2563EB / 0xFF3B82F6 / 0xFF1D4ED8` | تدرج البانر |
| `AppleColors.sky / skyBg` | `0xFF0284C7 / 0xFFE0F2FE` | لهجة "مواعيد/فيديو" وحالة "معلق" |
| `AppleColors.emerald / emeraldBg` | `0xFF16A34A / 0xFFDCFCE7` | لهجة "مرضى/ناجح" وحالة "مؤكد" |
| `AppleColors.danger / dangerBg` | `0xFFDC2626 / 0xFFFEE2E2` | حالة "ملغى/خطأ" (امتداد متسق مع اللوحة — Tabtail 600 لslate) |
| `AppleColors.sunnyYellow` | `0xFFFDE047` | أيقونة الترحيب |
| `AppleRadius.cardDefault / card / listCard / hero / badge / chip / pill` | `16 / 20 / 18 / 24 / 14 / 12 / 30` | زوايا — `cardDefault` لـCardTheme العام (Material الافتراضي)، والبقية للودجتس المبنية يدوياً كما في اللوحة |
| `AppleShadows.card / listCard / emptyState / hero` | `black 3% blur16 (0,4)` / `black 2% blur12 (0,3)` / `black 3% blur20 (0,4)` / `heroBlue 25% blur20 (0,8)` | ظلال — `emptyState` من `_AppleEmptyStateCard:601-607` حرفياً |

### 2.2 الوصفة القياسية (تُطبَّق حرفياً في كل شاشة)

- **Scaffold**: `backgroundColor: AppleColors.scaffoldBg` (أو عبر الثيم بعد T2 — لا تكرّرها يدوياً إن كان Scaffold افتراضياً).
- **بطاقة**: `Container` بألوان `AppleColors.card` + `BorderRadius.circular(AppleRadius.card)` + `Border.all(color: AppleColors.border)` + `AppleShadows.card()` — **لا `Card` widget بظل**.
- **بانر Hero**: بطاقة radius 24 بتدرج `AppleGradients.hero` + `AppleShadows.hero()` + دوائر زخرفية بيضاء `alpha 0.1/0.06` + محتوى أبيض.
- **شارة عدد**: حاوية `accent.withValues(alpha: 0.12)` radius `AppleRadius.chip` نص `accent` w700 بحجم 13.
- **زر حبّي**: `ElevatedButton` elevation 0، radius `AppleRadius.pill`، خلفية `AppleColors.accent`، padding `h20 v10`.
- **تبويبات حبّية (Pill Tabs)**: حاوية `0xFFE2E8F0` radius pill، المحدد أبيض بظل خفيف، نص محدد `textPrimary` w700، غير محدد `textSecondary`.
- **قاعدة الوصولية (من ui-ux-pro-max)**: أهداف اللمس ≥44pt، تباين النصوص المذكورة فوق سليم (`1F2937` على `F8FAFC` ≈ 13.9:1، `64748B` ≈ 5.0:1) — لا تستخدم `94A3B8` لنص أساسي أبداً (hints فقط).

---

## 3) المهام

### Task 1: ملف Tokens `apple_design.dart` + اختبار تثبيت القيم

**Files:**
- Create: `lib/core/theme/apple_design.dart`
- Test: `test/widget/theme/apple_design_test.dart`

**Interfaces (Produces):** `AppleColors`، `AppleRadius`، `AppleShadows`، `AppleGradients` — ستستهلكها كل المهام التالية.

- [ ] **Step 1: اكتب الاختبار الفاشل**

```dart
// test/widget/theme/apple_design_test.dart
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppleDesign tokens — لغة تصميم لوحة الطبيب مثبتة بالقيم', () {
    test('الألوان المحايدة تطابق لوحة الطبيب', () {
      expect(AppleColors.scaffoldBg, const Color(0xFFF8FAFC));
      expect(AppleColors.card, Colors.white);
      expect(AppleColors.border, const Color(0xFFE5E7EB));
      expect(AppleColors.borderSoft, const Color(0xFFE2E8F0));
      expect(AppleColors.textPrimary, const Color(0xFF1F2937));
      expect(AppleColors.textSecondary, const Color(0xFF64748B));
      expect(AppleColors.textTertiary, const Color(0xFF6B7280));
      expect(AppleColors.textHint, const Color(0xFF94A3B8));
    });

    test('اللون التفاعلي = AppColors.primary دون تغيير', () {
      expect(AppleColors.accent, const Color(0xFF4A90E2));
    });

    test('تدرج البانر الملكي ولهجات الحالة', () {
      expect(AppleColors.heroBlue, const Color(0xFF2563EB));
      expect(AppleColors.heroBlueMid, const Color(0xFF3B82F6));
      expect(AppleColors.heroBlueDeep, const Color(0xFF1D4ED8));
      expect(AppleColors.sky, const Color(0xFF0284C7));
      expect(AppleColors.skyBg, const Color(0xFFE0F2FE));
      expect(AppleColors.emerald, const Color(0xFF16A34A));
      expect(AppleColors.emeraldBg, const Color(0xFFDCFCE7));
      expect(AppleColors.danger, const Color(0xFFDC2626));
      expect(AppleColors.dangerBg, const Color(0xFFFEE2E2));
      expect(AppleColors.sunnyYellow, const Color(0xFFFDE047));
    });

    test('الزوايا والظلال والتدرج', () {
      expect(AppleRadius.cardDefault, 16);
      expect(AppleRadius.card, 20);
      expect(AppleRadius.listCard, 18);
      expect(AppleRadius.hero, 24);
      expect(AppleRadius.badge, 14);
      expect(AppleRadius.chip, 12);
      expect(AppleRadius.pill, 30);

      expect(AppleGradients.hero.colors, const [
        Color(0xFF2563EB),
        Color(0xFF3B82F6),
        Color(0xFF1D4ED8),
      ]);
      expect(AppleGradients.hero.begin, Alignment.topRight);
      expect(AppleGradients.hero.end, Alignment.bottomLeft);

      final hero = AppleShadows.hero();
      expect(hero.single.blurRadius, 20);
      expect(hero.single.offset, const Offset(0, 8));

      final empty = AppleShadows.emptyState();
      expect(empty.single.blurRadius, 20);
      expect(empty.single.offset, const Offset(0, 4));
      expect(empty.single.color.a, closeTo(0.03, 0.001));

      final card = AppleShadows.card();
      expect(card.single.blurRadius, 16);
      expect(card.single.color.a, closeTo(0.03, 0.001));
    });
  });
}
```

- [ ] **Step 2: شغّله للتأكد من الفشل**

Run: `flutter test test/widget/theme/apple_design_test.dart`
Expected: FAIL — `apple_design.dart` غير موجود (خطأ ترجمة).

- [ ] **Step 3: أنشئ ملف الTokens بالكامل**

```dart
// lib/core/theme/apple_design.dart
import 'package:flutter/material.dart';

/// Apple Clean Design Tokens
/// لغة التصميم الموحدة للتطبيق — مستخرجة حرفياً من لوحة الطبيب
/// (lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart).
/// أي تغيير هنا يغير هوية التطبيق كلها — عدّل بعد موافقة المالك فقط.
///
/// ملاحظة: اللون التفاعلي هو AppColors.primary نفسه (0xFF4A90E2) كما
/// تستخدمه لوحة الطبيب في الشارات والروابط؛ لا تغيّره من هنا.
class AppleColors {
  AppleColors._();

  // ── المحايدات (سطوح) ──
  static const Color scaffoldBg = Color(0xFFF8FAFC);
  static const Color card = Colors.white;
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderSoft = Color(0xFFE2E8F0);

  // ── النصوص ──
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF6B7280);
  static const Color textHint = Color(0xFF94A3B8);

  // ── اللون التفاعلي (نفس AppColors.primary عمداً) ──
  static const Color accent = Color(0xFF4A90E2);

  // ── تدرج البانر الملكي ──
  static const Color heroBlue = Color(0xFF2563EB);
  static const Color heroBlueMid = Color(0xFF3B82F6);
  static const Color heroBlueDeep = Color(0xFF1D4ED8);

  // ── لهجات الحالة (كما في بطاقات إحصاء الطبيب) ──
  static const Color sky = Color(0xFF0284C7);
  static const Color skyBg = Color(0xFFE0F2FE);
  static const Color emerald = Color(0xFF16A34A);
  static const Color emeraldBg = Color(0xFFDCFCE7);
  static const Color sunnyYellow = Color(0xFFFDE047);

  // ── حالة سلبيّة (ملغى/خطأ) — امتداد بنفس أسلوب لهجات اللوحة ──
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerBg = Color(0xFFFEE2E2);

  // ── بدائل الوضع الداكن (كما في فروع isDarkMode بلوحة الطبيب — غير مفعلة عالمياً) ──
  static const Color darkScaffoldBg = Color(0xFF121212);
  static const Color darkCard = Color(0xFF1E1E1E);
}

/// زوايا Apple Clean
class AppleRadius {
  AppleRadius._();
  static const double cardDefault = 16; // CardTheme العام (عناصر Material الافتراضية)
  static const double card = 20; // بطاقات إحصاء
  static const double listCard = 18; // بطاقات القوائم (المواعيد)
  static const double hero = 24; // البانر والبطاقات الكبيرة
  static const double badge = 14; // حاوية الأيقونة 44x44
  static const double chip = 12; // شارات العدد والوقت
  static const double pill = 30; // الأزرار والتبويبات الحبّية
}

/// ظلال فائقة النعومة
class AppleShadows {
  AppleShadows._();

  static List<BoxShadow> card({double alpha = 0.03}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: alpha),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> listCard() => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.02),
      blurRadius: 12,
      offset: const Offset(0, 3),
    ),
  ];

  /// ظل بطاقة الحالة الفارغة — مطابق حرفياً لـ `_AppleEmptyStateCard:601-607`
  static List<BoxShadow> emptyState() => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.03),
      blurRadius: 20,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> hero() => [
    BoxShadow(
      color: AppleColors.heroBlue.withValues(alpha: 0.25),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}

/// التدرجات
class AppleGradients {
  AppleGradients._();

  static const LinearGradient hero = LinearGradient(
    colors: [AppleColors.heroBlue, AppleColors.heroBlueMid, AppleColors.heroBlueDeep],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
}
```

- [ ] **Step 4: شغّل الاختبار حتى النجاح**

Run: `flutter test test/widget/theme/apple_design_test.dart`
Expected: PASS — 4 اختبارات.

- [ ] **Step 5: حرسا §15 ثم Commit**

Run: `flutter analyze` (Expected: No issues found!) ثم `clean-code-guard` و`test-guard`.

```bash
git add lib/core/theme/apple_design.dart test/widget/theme/apple_design_test.dart
git commit -m "feat(design): Apple Clean design tokens extracted from doctor dashboard (T1)"
```

---

### Task 2: ترقية `AppColors` و`LightTheme` — وراثة التصميم عالمياً

**Files:**
- Modify: `lib/core/constants/app_colors.dart:19-31,69-73` (قيم المحايدات فقط)
- Modify: `lib/core/theme/light_theme.dart:14-55,212-226`
- Test: `test/widget/theme/light_theme_apple_test.dart` (جديد)

**Interfaces:** Consumes: `AppleColors` من T1. Produces: ثيم عام يمنح كل شاشة Material افتراضية مظهر Apple — تُبنى عليه مهام الشاشات.

**قيم AppColors المتغيرة (old → new) — المحايدات فقط، لا تلمس primary/secondary/status/department:**

| الحقل | القديم | الجديد |
|---|---|---|
| `surfaceLight` (:20) | `0xFFF5F7FA` | `0xFFF8FAFC` |
| `textPrimaryLight` (:29) | `0xFF333333` | `0xFF1F2937` |
| `textSecondaryLight` (:30) | `0xFF666666` | `0xFF64748B` |
| `textHintLight` (:31) | `0xFF999999` | `0xFF94A3B8` |
| `borderLight` (:69) | `0xFFE0E0E0` | `0xFFE5E7EB` |
| `dividerLight` (:73) | `0xFFEEEEEE` | `0xFFE2E8F0` |

- [ ] **Step 1: اكتب الاختبار الفاشل**

```dart
// test/widget/theme/light_theme_apple_test.dart
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/theme/apple_design.dart';
import 'package:elajtech/core/theme/light_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final theme = LightTheme.theme;

  group('LightTheme — مظهر Apple Clean العام', () {
    test('خلفية الشاشات والمحايدات', () {
      expect(theme.scaffoldBackgroundColor, AppleColors.scaffoldBg);
      expect(AppColors.textPrimaryLight, const Color(0xFF1F2937));
      expect(AppColors.textSecondaryLight, const Color(0xFF64748B));
      expect(AppColors.surfaceLight, const Color(0xFFF8FAFC));
      // الأساسي لا يتغير أبداً
      expect(AppColors.primary, const Color(0xFF4A90E2));
    });

    test('البطاقات: بيضاء بحد وظل صفري وزاوية AppleRadius.cardDefault', () {
      final card = theme.cardTheme;
      expect(card.color, Colors.white);
      expect(card.elevation, 0);
      expect(card.shadowColor, Colors.transparent);
      final shape = card.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(AppleRadius.cardDefault));
      expect(shape.side.color, const Color(0xFFE5E7EB));
      expect(shape.side.width, 1);
    });

    test('شريط التنقل السفلي: أبيض بظل ناعم ومحدد أزرق ملكي وخط Cairo', () {
      final nav = theme.bottomNavigationBarTheme;
      expect(nav.backgroundColor, Colors.white);
      expect(nav.elevation, 0);
      expect(nav.selectedItemColor, const Color(0xFF2563EB));
      expect(nav.unselectedItemColor, const Color(0xFF94A3B8));
      // قيد "خط Cairo ثابت": لا يجوز أن تسقط تسميات التنقل إلى الخط الافتراضي
      expect(nav.selectedLabelStyle!.fontFamily, contains('Cairo'));
    });

    test('الحقول تبقى على الحادوة slate (مطابقة أصلاً)', () {
      expect(theme.inputDecorationTheme.fillColor, const Color(0xFFF8FAFC));
    });
  });
}
```

- [ ] **Step 2: شغّله للتأكد من الفشل**

Run: `flutter test test/widget/theme/light_theme_apple_test.dart`
Expected: FAIL (scaffold أبيض، elevation 2، لا حد).

- [ ] **Step 3: طبّق التعديلات**

**أ. `app_colors.dart`** — استبدل القيم الست في الجدول أعلاه (تعديل قيمة فقط، لا تغيير أسماء — كل المستهلكين يرثون تلقائياً).

**ب. `light_theme.dart`** — عدّل المقاطع التالية:

```dart
// الاستيراد الجديد أعلى الملف:
import 'package:elajtech/core/theme/apple_design.dart';

// colorScheme: surface يرث القيمة الجديدة تلقائياً من AppColors.surfaceLight — لا تعديل
// scaffold (سطر 24):
scaffoldBackgroundColor: AppleColors.scaffoldBg,

// appBarTheme (سطر 27-28): خلفية الscaffold الجديدة
backgroundColor: AppleColors.scaffoldBg,

// cardTheme (سطور 48-55) — استبدال كامل:
cardTheme: const CardThemeData(
  color: Colors.white,
  elevation: 0,
  shadowColor: Colors.transparent,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppleRadius.cardDefault)),
    side: BorderSide(color: AppleColors.border, width: 1),
  ),
),

// bottomNavigationBarTheme (سطور 212-226) — استبدال كامل.
// مهم: يبقى غير-const لأن GoogleFonts.cairo() دالة عادية لا تقبل const —
// إزالة Cairo هنا ستُسقط خط التسميات إلى Roboto ويخالف قيد "خط Cairo ثابت".
bottomNavigationBarTheme: BottomNavigationBarThemeData(
  backgroundColor: Colors.white,
  selectedItemColor: AppleColors.heroBlue,
  unselectedItemColor: AppleColors.textHint,
  selectedLabelStyle: GoogleFonts.cairo(fontSize: 12, fontWeight: FontWeight.w600),
  unselectedLabelStyle: GoogleFonts.cairo(fontSize: 12, fontWeight: FontWeight.normal),
  type: BottomNavigationBarType.fixed,
  elevation: 0,
),
```

ملاحظات: (1) أنماط labels في bottomNav تبقى `GoogleFonts.cairo` — التغيير ألوان فقط. (2) لا تغيّر ElevatedButton/Input/Dialog/Chip themes (الحقول مطابقة أصلاً للApple: fill `F8FAFC` + حد `E2E8F0`).

- [ ] **Step 4: قياس أثر الثيم على كامل المجموعة**

Run: `flutter test`
Expected: كل المجموعة PASS. **إن فشل اختبار ودجتس قائم يعتمد على لون/ظل محدد** (مثلاً يبحث عن `Card` بظل): لا تعدّل الاختبار لتجميل النتيجة — قيّم: إن كان التأكيد بصرياً محضاً (لون/ظل) عدّله للقيمة الجديدة مع تعليق يذكر التغيير؛ إن كان يؤكد سلوكاً فالخطأ في تعديلك — أصلحه.

- [ ] **Step 5: حرسا §15 ثم Commit**

```bash
git add lib/core/constants/app_colors.dart lib/core/theme/light_theme.dart test/widget/theme/light_theme_apple_test.dart
git commit -m "feat(design): global LightTheme upgraded to Apple Clean neutrals — cards bordered, slate text (T2)"
```

---

### Task 3: ودجتس Apple المشتركة + إعادة توجيه لوحة الطبيب (حماية باللقطة)

**Files:**
- Create: `lib/shared/widgets/apple/apple_hero_banner.dart`
- Create: `lib/shared/widgets/apple/apple_stat_card.dart`
- Create: `lib/shared/widgets/apple/apple_section_header.dart`
- Create: `lib/shared/widgets/apple/apple_empty_state.dart`
- Create: `lib/shared/widgets/apple/apple_list_card.dart`
- Create: `lib/shared/widgets/apple/apple_widgets.dart` (barrel export)
- Modify: `lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart` (حذف الخصائص الأربعة واستيراد المشتركة)
- Test: `test/widget/shared/apple_widgets_test.dart` (جديد)
- **قبل البدء (لقطة الأساس):** صوّر لوحة الطبيب الحية الحالية بـ CDP (كروم حقيقي، دخول `انظر info.txt`) واحفظ `scratch/design_before_doctor_dashboard.png` — ستقارن بها بعد التحويل.

**Interfaces (Produces):** التواقيع العامة التي ستستهلكها مهام الشاشات (نسخة مطابقة لواجهات الخصائص الحالية):

```dart
AppleHeroBanner({required String title, required String chipText, required IconData chipIcon,
                 IconData icon = Icons.waving_hand_rounded, Color iconColor = AppleColors.sunnyYellow})
AppleStatCard({required IconData icon, required String title, required String value,
               required Color accentColor, required Color badgeBgColor, VoidCallback? onTap})
AppleSectionHeader({required String title, int? count, String viewAllLabel = 'عرض الكل', VoidCallback? onViewAll})
AppleEmptyState({required IconData icon, required String title, required String message,
                 String? actionLabel, VoidCallback? onAction})
AppleListCard({required Widget avatar, required String title, String? subtitle,
               IconData? metaIcon, String? metaText, Widget? trailing, VoidCallback? onTap,
               Color avatarBg = const Color(0x1F4A90E2), Color avatarFg = const Color(0xFF4A90E2)})
```

- [ ] **Step 1: اكتب اختبار الودجتس الفاشل**

```dart
// test/widget/shared/apple_widgets_test.dart
import 'package:elajtech/core/theme/light_theme.dart';
import 'package:elajtech/shared/widgets/apple/apple_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  theme: LightTheme.theme,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('AppleStatCard يعرض القيمة والعنوان ويستجيب للنقر', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(AppleStatCard(
      icon: Icons.calendar_month_rounded,
      title: 'المواعيد القادمة',
      value: '7',
      accentColor: const Color(0xFF0284C7),
      badgeBgColor: const Color(0xFFE0F2FE),
      onTap: () => tapped = true,
    )));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('المواعيد القادمة'), findsOneWidget);
    await tester.tap(find.byType(AppleStatCard));
    expect(tapped, isTrue);
  });

  testWidgets('AppleHeroBanner يعرض العنوان ونص الشارة', (tester) async {
    await tester.pumpWidget(_host(AppleHeroBanner(
      title: 'مرحباً د. أحمد',
      chipText: 'لديك 3 مواعيد اليوم',
      chipIcon: Icons.calendar_today_rounded,
    )));
    expect(find.text('مرحباً د. أحمد'), findsOneWidget);
    expect(find.text('لديك 3 مواعيد اليوم'), findsOneWidget);
  });

  testWidgets('AppleSectionHeader يعرض العدد ورابط عرض الكل', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(AppleSectionHeader(
      title: 'مواعيد اليوم',
      count: 4,
      onViewAll: () => tapped = true,
    )));
    expect(find.text('مواعيد اليوم'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('عرض الكل'), findsOneWidget);
    await tester.tap(find.text('عرض الكل'));
    expect(tapped, isTrue);
  });

  testWidgets('AppleEmptyState يعرض المحتوى والزر', (tester) async {
    await tester.pumpWidget(_host(AppleEmptyState(
      icon: Icons.event_available_rounded,
      title: 'لا توجد مواعيد',
      message: 'جميع المواعيد مكتملة',
      actionLabel: 'استعراض',
      onAction: () {},
    )));
    expect(find.text('لا توجد مواعيد'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsOneWidget);
  });

  testWidgets('AppleListCard يعرض العناصر وth يستجيب للنقر', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_host(AppleListCard(
      avatar: const Text('أ'),
      title: 'اسم المريض',
      subtitle: 'زيارة عيادة',
      trailing: const Text('10:30'),
      onTap: () => tapped = true,
    )));
    expect(find.text('اسم المريض'), findsOneWidget);
    await tester.tap(find.text('اسم المريض'));
    expect(tapped, isTrue);
  });
}
```

- [ ] **Step 2: شغّله للتأكد من الفشل**

Run: `flutter test test/widget/shared/apple_widgets_test.dart`
Expected: FAIL — الملفات غير موجودة.

- [ ] **Step 3: أنشئ الودجتس الخمس** — انقل الكود **حرفياً** من الخصائص في `doctor_dashboard_screen.dart` مع التعويلات التالية:
  - `AppleHeroBanner` (:351-487): عامّد `doctorName` → `title` نصاً كاملاً (اللوحة تمرر `'مرحباً د. $name'`)، و`todayAppointmentsCount` → `chipText` + `chipIcon` (اللوحة تقرر الأيقونة قبل التمرير — منطق `check_circle_outline/calendar_today` يبقى في اللوحة).
  - `AppleStatCard` (:490-580): نسخ حرفي مع استبدال القيم الحرفية بالـTokens (`0xFFE5E7EB→AppleColors.border` إلخ). النتيجة البصرية متطابقة.
  - `AppleEmptyState` (:583-676): عامّد النصوص الثابتة إلى `title/message/actionLabel` + `icon`.
  - `AppleListCard` (:679-790 إلى نهاية الكلاس): استخرج بنية بطاقة الموعد إلى مكون عام (دائرة avatar + عنوان + صف meta + trailing) — اللوحة تبني دائرة الحرف والتشيب داخل `avatar/trailing`.
  - `apple_widgets.dart`: `export 'apple_hero_banner.dart'; ...` للخمسة.
  - كل ملف: توثيق عربي سطرين + `AppleColors/AppleRadius/AppleShadows` حصراً (لا hex inline).

- [ ] **Step 4: حوّل اللوحة إلى الودجتس المشتركة (خريطة تحويل صريحة)**

في `doctor_dashboard_screen.dart`: احذف الخصائص الأربعة واستبدل كل استدعاء بالودجت الجديدة **بتحويل المعاملات التالي** (التواقيع مختلفة عمداً — انظر Step 3):

| الاستدعاء القائم | الاستدعاء الجديد |
|---|---|
| `_AppleWelcomeBanner(doctorName: user?.fullName ?? '', todayAppointmentsCount: todayAppointments.length)` (:193) | `AppleHeroBanner(title: 'مرحباً د. ${user?.fullName ?? ''}', chipText: todayAppointmentsCount == 0 ? 'لا توجد مواعيد متبقية اليوم' : 'لديك $todayAppointmentsCount ${todayAppointmentsCount == 1 ? "موعد" : "مواعيد"} اليوم', chipIcon: todayAppointmentsCount == 0 ? Icons.check_circle_outline_rounded : Icons.calendar_today_rounded)` — منطق النص/الأيقونة الشرطي ينتقل من الودجت القديمة (:460-470) إلى موقع الاستدعاء |
| `_AppleStatCard(icon:…, title:…, value:…, accentColor:…, badgeBgColor:…, onTap:…)` (:204، :225) | `AppleStatCard(...)` — تواقيع متطابقة 1:1، استبدال اسم الكلاس فقط |
| `_AppleEmptyStateCard(onExplore: …)` (:323) | `AppleEmptyState(icon: Icons.event_available_rounded, title: 'لا توجد مواعيد متبقية اليوم', message: 'جميع مواعيد اليوم مكتملة أو يمكنك استعراض المواعيد القادمة', actionLabel: 'استعراض جدول المواعيد', onAction: …)` — النصوص الثابتة القديمة (:634-659) تنتقل إلى موقع الاستدعاء |
| `_AppleAppointmentCard(appointment: appointment)` (:339) | بناء `AppleListCard` بالمعاملات: `avatar: Container(46x46, لون AppColors.primary alpha 0.12 دائري, Text(حرف أول))`، `title: appointment.patientName`، `metaIcon/metaText: أيقونة+نص النوع الشرطي (:744-751)`، `trailing: تشيب الوقت (:764-769)`، `onTap` — أي منطق `isVideo` يبقى في اللوحة ويُمرَّر كقيم |

وأضف `import 'package:elajtech/shared/widgets/apple/apple_widgets.dart';`. **الشرط الحاكم:** النتيجة البصرية للوحة يجب أن تبقى مطابقة — إن اضطررت لالتفاف صغير (wrapper) لتحقيق التطابق فلا بأس، الاختبار الحاكم هو لقطة T3/Step 5.

- [ ] **Step 5: تحقق — اختبارات + تحليل + لقطة تطابق**

Run: `flutter test test/widget/shared/apple_widgets_test.dart` (PASS) ثم `flutter analyze` (No issues!) ثم `flutter test` كاملة (لا انحدار).
**لقطة تطابق:** شغّل `.\build_web.ps1` ثم `firebase deploy --only hosting:pwa --project elajtech-fc804` (أو قدّم محلياً بـ`flutter run -d chrome` عبر CDP)، سجّل `انظر info.txt`، صوّر اللوحة إلى `scratch/design_after_doctor_dashboard.png` وقارن بصرياً بأساس قبل البدء — **يجب أن تكون متطابقة** (ترتيب/نصوص/ألوان). أي اختلاف = رجوع وإصلاح قبل الCommit.

- [ ] **Step 6: حرسا §15 ثم Commit**

```bash
git add lib/shared/widgets/apple/ lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart test/widget/shared/apple_widgets_test.dart
git commit -m "refactor(design): extract Apple widgets to shared, doctor dashboard consumes them pixel-identically (T3)"
```

---

### Task 4: شل المريض + الرئيسية — الواجهة الأهم

**Files:**
- Modify: `lib/features/patient/navigation/presentation/screens/patient_main_screen.dart:56-88`
- Modify: `lib/features/patient/home/presentation/screens/patient_home_screen.dart` (الترويسة :207-320، اللافتة البنفسجية :978-983، بطاقات الأقسام/الأطباء داخل الملف)
- Test: تحقق بعدّل `test/widget/screens/patient_home_screen_test.dart` القائم

**Interfaces:** Consumes: `AppleWidgets` (T3)، `AppleColors` (T1).

- [ ] **Step 1: شريط التنقل السفلي بستايل Apple** — في `patient_main_screen.dart` استبدل `bottomNavigationBar:` (:56-88):

```dart
bottomNavigationBar: Directionality(
  textDirection: TextDirection.rtl,
  child: Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border(
        top: BorderSide(color: AppleColors.border),
      ),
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
      onTap: (index) => ref.read(patientMainTabProvider.notifier).state = index,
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
```

(الألوان المحددة/غير المحددة تأتي من الثيم بعد T2 — heroBlue/عنصر غير محدد `94A3B8`.)

- [ ] **Step 2: ترويسة الرئيسية → بطاقة Hero عائمة مطابقة للطبيب** — في `patient_home_screen.dart` حوّل الـContainer الأب (:208-226) من full-bleed إلى بطاقة داخل padding:

البنية الجديدة: `Padding(horizontal:20, top: padding.top+12)` → `Container(width: double.infinity, decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppleRadius.hero), gradient: AppleGradients.hero, boxShadow: AppleShadows.hero()))` مع دوائر زخرفية `Positioned` (alpha 0.1 يسار-أعلى 120px، alpha 0.06 يسار-أسفل 90px) كما في اللوحة، والمحتوى القائم (الشعار/الأزرار/الترحيب/البحث) يبقى **بدون أي تغيير** داخله مع `Padding(all:22)` وإزالة هوامش البداية القديمة.
- الترحيب (:307-313) يبقى نفسه (أبيض bold) — لا تلمس النصوص أو 👋 (طلب المالك).
- **اللافتة البنفسجية** (:978-983): استبدل `Colors.purple/deepPurple` بتدرج `AppleGradients.hero` (أو احذف اللافتة إن كانت محتوى مؤقتاً — اسأل نفسك: إن كانت تروّج لميزة قائمة أبقِها بالتدرج الملكي).

- [ ] **Step 3: بطاقات الأقسام والأطباء داخل الرئيسية → الوصفة القياسية** — طبّق §2.2 على بطاقات الأقسام الطبية/الأطباء في الملف: أبيض + حد `AppleColors.border` + `AppleRadius.card`/`listCard` + ظل ناعم، وأيقونة القسم داخل حاوية 44x44 radius `AppleRadius.badge` بخلفية لهجتها. لا تغيير في البيانات أو ترتيب العناصر.

- [ ] **Step 4: تحقق**

Run: `flutter analyze` (No issues!) ثم `flutter test test/widget/screens/patient_home_screen_test.dart` ثم `flutter test` كاملة.
Expected: PASS — إن اختبارات الرئيسية تبحث عن نصوص/أيقونات وظيفية فلن تتأثر؛ إن تأكدت من لون تدرج قديم حدّث التأكيد للقيمة الجديدة مع تعليق.
لقطة حية (`انظر info.txt`): الرئيسية + التبويبات الأربعة → `scratch/design_after_patient_home.png`.

- [ ] **Step 5: حرسا §15 ثم Commit**

```bash
git add lib/features/patient/navigation/ lib/features/patient/home/
git commit -m "feat(design): patient shell + home restyled to Apple Clean — floating hero, bordered cards (T4)"
```

---

### Task 5: المواعيد والحجز والدفع

**Files:**
- Modify: `lib/features/patient_profile_screen.dart` — `AppointmentsManagementScreen` (تبويب المواعيد) + بطاقات الموعد
- Modify: `lib/features/patient/appointments/presentation/screens/patient_appointments_screen.dart`
- Modify: `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart`
- Modify: `lib/features/patient/appointments/presentation/screens/select_doctor_for_appointment_screen.dart`
- Modify: `lib/features/patient/appointments/presentation/screens/payment_status_screen.dart`
- Modify: `lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart` (سطح only: خلفية Scaffold تورَّث من الثيم تلقائياً — افحصها ولا تلمس أي منطق WebView/دفع)
- Modify: `lib/features/patient/home/presentation/widgets/doctor_card.dart:36-136` (بطاقة الطبيب للمريض)
- Test: `test/widget/screens/booking_screen_test.dart`، `test/integration/patient_appointments_actions_test.dart` (قائمة — يجب أن تمر)

**الوصفة:**
- بطاقات الموعد/الطبيب: `AppleListCard` أو الوصفة §2.2 (radius `listCard`).
- شارات الحالة (مؤكد/معلق/ملغى): chip `radius 12` — مؤكد `emerald/emeraldBg`، معلق `sky/skyBg`، ملغى `danger/dangerBg`. **تبرير التمييز الدلالي:** نفس الأزواج تستخدمها بطاقات الطبيب بمعناها الإيجابي (مرضى/فيديو)؛ هنا تُعاد كألوان حالة، والإشارة الدلالية الفعلية تحملها الأيقونة والنص وليس اللون وحده (قاعدة `color-not-only` من ui-ux-pro-max).
- شرائح الوقت في الحجز: تبويبات حبّية §2.2 (محدد = `heroBlue` خلفية بيضاء نص أبيض؟ لا — المحدد **خلفية heroBlue ونص أبيض**، غير محدد أبيض بحد `borderSoft` — نمط شائع في الطبيب `doctor_appointments_screen.dart:169`).
- زر تأكيد الحجز: زر حبّي pill.
- شاشة الحالة بعد الدفع: بطاقة أبيض كبيرة radius 24 + أيقونة داخل دائرة لهجة + نصوص Apple.

- [ ] **Step 1:** طبّق الوصفة على الملفات الستة — كل تعديل بصري فقط؛ لا تلمس أي `onPressed`/provider/stream.
- [ ] **Step 2:** Run: `flutter analyze` (No issues!) ثم `flutter test test/widget/screens/booking_screen_test.dart test/integration/patient_appointments_actions_test.dart` ثم المجموعة كاملة — **اختبارات السلوك يجب أن تمر كما هي**.
- [ ] **Step 3:** لقطة حية: تبويب المواعيد + تدفق حجز حتى شاشة الدفع → `scratch/design_after_booking.png`.
- [ ] **Step 4:** حرسا §15 ثم:

```bash
git add lib/features/patient_profile_screen.dart lib/features/patient/appointments/ lib/features/patient/home/presentation/widgets/doctor_card.dart
git commit -m "feat(design): patient appointments/booking/payment restyled to Apple Clean (T5)"
```

---

### Task 6: الملف الشخصي + السجلات + الإشعارات + الباقات

**Files:**
- Modify: `lib/features/patient_profile_screen.dart` — `PatientProfileScreen` + `_InfoCard` + `_SettingsTile`
- Modify: `lib/features/patient/profile/presentation/screens/edit_profile_screen.dart`
- Modify: `lib/features/patient/medical_records/presentation/screens/medical_records_screen.dart`
- Modify: `lib/features/patient/notifications/presentation/screens/notifications_screen.dart`
- Modify: `lib/features/packages/presentation/pages/package_categories_page.dart`، `category_packages_list_page.dart`، `package_details_page.dart`، `my_packages_page.dart`، `my_packages_detail_page.dart`
- Test: `test/widget/screens/medical_records_screen_test.dart`، `test/widget/features/packages/patient/*` (قائمة)

**الوصفة:** بطاقات المعلومات/الإعدادات = الوصفة §2.2 مع صفوف `AppleListCard` (أيقونة 44x44 بلهجة + عنوان + سهم)؛ الباقات: بطاقة السعر بخلفية `heroBlue` نص أبيض للسعر البارز وبقية البطاقة قياسية؛ شاشة الإشعارات: بطاقات قائمة radius `listCard` غير المقروء بحد `accent.withValues(alpha:0.35)`.
- [ ] **Step 1:** طبّق على الملفات — بصري فقط.
- [ ] **Step 2:** Run: `flutter analyze` ثم `flutter test test/widget/screens/medical_records_screen_test.dart test/widget/features/packages/patient/` ثم المجموعة.
- [ ] **Step 3:** لقطة حية: الملف + السجلات + الإشعارات + الباقات → `scratch/design_after_profile.png`.
- [ ] **Step 4:** حرسا §15 ثم:

```bash
git add lib/features/patient_profile_screen.dart lib/features/patient/profile/ lib/features/patient/medical_records/ lib/features/patient/notifications/ lib/features/packages/
git commit -m "feat(design): patient profile/records/notifications/packages restyled to Apple Clean (T6)"
```

---

### Task 7: الشاشات الثانوية للمريض

**Files (كلها تعديلات وصفة §2.2 ميكانيكية):**
- `lib/features/patient/home/presentation/screens/doctors_list_screen.dart`، `doctor_details_screen.dart`، `medical_departments_screen.dart`، `sub_specialties_screen.dart`، `devices_screen.dart`، `lab_tests_info_screen.dart`، `medical_screening_screen.dart`
- `lib/features/patient/self_assessment/presentation/screens/` (الثلاثة)
- `lib/features/patient/education/presentation/screens/sexual_health_education_screen.dart`
- `lib/features/patient/shop/presentation/screens/medical_devices_shop_screen.dart`
- `lib/features/patient/ai_assistant/presentation/screens/ai_assistant_screen.dart`
- Test: `test/widget/screens/self_assessment_list_screen_test.dart`، `test/widget/screens/medical_screening_screen_test.dart`، `test/widget/features/patient/home/doctors_list_screen_test.dart`

**حصري:** `lib/features/patient/consultation/**` محظور تماماً (D5).
- [ ] **Step 1:** طبّق الوصفة: خلفية scaffold (تلقائية من T2)، بطاقات/قوائم/فارات §2.2، أزرار حبّية، شارات لهجات. شاشة الذكاء الاصطناعي: فقاعات المحادثة تبقى بألوانها الوظيفية (فقاعة المستخدم `heroBlue` نص أبيض، الرد أبيض بحد).
- [ ] **Step 2:** Run: `flutter analyze` ثم الاختبارات الثلاثة المذكورة ثم المجموعة كاملة.
- [ ] **Step 3:** لقطة حية: قائمة الأطباء + تقييم ذاتي → `scratch/design_after_secondary.png`.
- [ ] **Step 4:** حرسا §15 ثم:

```bash
git add lib/features/patient/
git commit -m "feat(design): secondary patient screens restyled to Apple Clean (T7)"
```

---

### Task 8: المصادقة/التسجيل + الأدمن + الودجتس المشتركة القديمة

**Files:**
- Modify: `lib/features/register/presentation/screens/patient_register_screen.dart`، `doctor_register_screen.dart`، `sign_up_otp_screen.dart`
- Modify: `lib/core/presentation/screens/doctor_registration_screen.dart`، `admin_approval_screen.dart` (خارج مجلدات features — ضمن مسار تسجيل/اعتماد الأطباء)
- Modify: `lib/features/admin/presentation/screens/admin_dashboard_screen.dart:84` (bg `0xFFF4F6F9`→`AppleColors.scaffoldBg`) + بطاقات لوحة الأدمن → الوصفة §2.2 (لمسة خفيفة فقط حسب D6)
- Modify: `lib/shared/widgets/custom_button.dart` — **قرار واحد صريح:** أضف `shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppleRadius.pill))` + `elevation: 0` صراحة داخل الودجت في موضعي styleFrom (:38 و:53) واستبدل `AppColors.primary` بـ`AppleColors.accent`. الزر الحبّي هو نمط CTA لوحة الطبيب (`doctor_dashboard_screen.dart:666-668`)، وهذا يرقّي كل CTA القديمة دفعة واحدة — تغيير متعمد يغطيه الanalyze + المجموعة كاملة + اللقطات الحية.
- Modify: `lib/shared/widgets/app_loading_screen.dart:25-48`، `app_error_widget.dart:40` (`Colors.red`→`AppColors.error`)
- **تدقيق بقية `lib/shared/widgets/`** (لا افتراض — افحص كل ملف): `custom_error_dialog.dart`، `inline_error_banner.dart`، `access_denied_widget.dart`، `feature_error_boundary.dart`، `custom_nav_item.dart`، `notification_icon.dart`، `pulsing_indicator.dart`، `biometric_switch.dart`، `smart_text_form_field.dart`، `appointments/appointment_history_card.dart`، `emr/emr_record_view.dart` — أي ملف فيه لون/زاوية صريحة خارج الـTokens يُطبَّق عليه الوصفة §2.2؛ من يرث الثيم بالكامل (مثل `custom_text_field.dart` — مثبت أثناء المراجعة أنه بلا ألوان صريحة) يُوثَّق كذلك في رسالة الCommit دون تعديل.
- Test: اختبارات الأدمن القائمة `test/widget/features/admin/**`

- [ ] **Step 1:** طبّق التعديلات (تسجيل الدخول `login_screen.dart` لا يُلمس — مطابق أصلاً).
- [ ] **Step 2:** Run: `flutter analyze` ثم `flutter test test/widget/features/admin/` ثم المجموعة.
- [ ] **Step 3:** لقطة حية: شاشة التسجيل + دخول أدمن تجريبي إن توفر → `scratch/design_after_auth_admin.png`.
- [ ] **Step 4:** حرسا §15 ثم:

```bash
git add lib/features/register/ lib/features/admin/ lib/core/presentation/screens/ lib/shared/widgets/
git commit -m "feat(design): auth/register + admin light-touch + legacy shared widgets to Apple Clean (T8)"
```

---

### Task 9: النشر الحي + التحقق النهائي E2E

**Files:** لا كود جديد — نشر وتحقق (وثّق النتائج في تقرير المالك).

- [ ] **Step 1:** Run: `flutter analyze` (No issues!) + `flutter test` كاملة (PASS) — بوابة نهائية.
- [ ] **Step 2:** `.\build_web.ps1` ثم `firebase deploy --only hosting:pwa --project elajtech-fc804`.
- [ ] **Step 3:** تحقق حي على `https://androcare360.web.app` (كروم حقيقي + CDP):
  - مريض `انظر info.txt`: الرئيسية، الأطباء، المواعيد، السجل — لقطات `scratch/design_live_final_patient_*.png`.
  - طبيب `انظر info.txt`: اللوحة + المواعيد — لقطات `scratch/design_live_final_doctor_*.png` وقارن بأساس T3 (**التطابق إلزامي**).
  - تدفق حجز كامل حتى الدفع (بطاقة اختبار `انظر info.txt`) — **وظيفي بلا تغيير**.
  - إشعار/تبويبات التنقل الأربعة تعمل.
- [ ] **Step 4:** Commit توثيقي (إن وُجد تعديل) + تحديث ذاكرة المشروع.

## 4) سجل مراجعة §15.3 (claude-delegate) — مكتملة 2026-09-21

**الحكم: APPROVE-WITH-FIXES** (جلسة Claude خارجية read-only، session `8261d2b4`). تحققت المراجعة من كل مسار/سطر ضد الشيفرة (100% صحيحة قبل التعديلات) وركزت 3 P0 و5 P1 و3 P2 — **كلها مدمجة في هذه النسخة:**

| # | الملاحظة | الإصلاح المدمج |
|---|---|---|
| P0-1 | أيقونات `*_outlined_rounded` غير موجودة في Flutter (كسر ترجمة) | T4: عائلة واحدة (`home_outlined`/`home_rounded`) + تعليق تحذيري |
| P0-2 | إسقاط Cairo من bottomNavigationBarTheme يخالف قيد الخط | T2: يبقى غير-const بـGoogleFonts.cairo — ألوان فقط + تأكيد اختبار `fontFamily contains Cairo` |
| P0-3 | ظل `_AppleEmptyStateCard` رابع غير مُرمَّز (كان سيُفشل لقطة التطابق) | T1: `AppleShadows.emptyState()` (3%/blur20/(0,4)) + اختبار |
| P1-1 | "بنفس المعاملات" تعليمة غير قابلة للتنفيذ | T3/Step4: خريطة تحويل صريحة لكل ودجت مع أرقام الأسطر المصدر |
| P1-2 | radius 16 حرفي خارج نظام الTokens | T1: `AppleRadius.cardDefault=16` + T2 يستخدمه في الكود والاختبار |
| P1-3 | `danger/dangerBg` كانت تعديلاً رجعياً بلا دورة اختبار | نُقلت إلى T1 أصلاً (جدول+كود+اختبار) |
| P1-4 | فجوات نطاق: payment_webview + ودجتس مشتركة غير مفحوصة + شاشات core/presentation | أُضيفت لـT5/T8 + تدقيق صريح لكل `lib/shared/widgets/` |
| P1-5 | تعليمة custom_button متناقضة ذاتياً (3 قيم في جملة) | قرار واحد: pill صريح داخل الودجت (نمط CTA اللوحة :666-668) |
| P2-1..3 | placeholder في اختبار T3 + تبرير شارات الحالة + قيد المقارنة البشرية | أُصلحت الثلاثة (host جاهز، تبرير color-not-only، قيد موثق في Global Constraints) |

نقاط أكدتها المراجعة: كل أرقام الأسطر صحيحة، `CardThemeData` مع `side:` صيغة مستخدمة فعلاً بالمستودع، لا اختبارات قائمة تثبّت المحايدات القديمة، `build_web.ps1` يتحقق من المفاتيح كما وُصف، قواعد §15 مطبقة بشكل صحيح.

## 5) خارج النطاق صراحةً

- الوضع الداكن (`themeMode.light` مفروض — فروع isDarkMode القائمة تبقى).
- شاشات المكالمات `patient/consultation/**` (D5).
- Golden tests وبنية `golden_toolkit` (D7).
- إعادة تصميم الأدمن الكاملة (D6 — لمسة خفيفة فقط).
- أي تغيير نصوص/محتوى عربي في الواجهات.
