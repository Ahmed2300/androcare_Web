# App Check 403 / reCAPTCHA render Fix — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** إيقاف أخطاء `⛔ FirebaseError: AppCheck: 403 / appCheck/throttled` المتكرّرة في أيقونة التشخيص على الـ PWA، بجعل مفتاح reCAPTCHA Enterprise مُسجّلاً فعلياً في عميل reCAPTCHA قبل تفعيل App Check.

**Architecture:** سبب الخطأ الجذري (مُثبت تجريبياً على الموقع الحي): سكربت `https://www.google.com/recaptcha/enterprise.js` يُحمَّل في الصفحة **بدون** باراميتر `?render=<siteKey>` (يحقنه Google Identity Services `accounts.google.com/gsi/client` المستخدم لتسجيل الدخول بجوجل)، فلا يُسجَّل مفتاح `6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c` في عميل reCAPTCHA إطلاقاً. عندئذٍ `grecaptcha.enterprise.execute(KEY)` يفشل برسالة `Invalid site key or not loaded in api.js`، ويفشل تبادل التوكن مع App Check بـ403، ويدخل Firebase SDK في خنق 24 ساعة (`appCheck/initial-throttle` ثم `appCheck/throttled` مع كل طلب) — وهذه الأخطاء غير الملتقطة تصل إلى `window.onerror` فتظهر في أيقونة التشخيص. **الإثبات:** تحميل نفس السكربت يدوياً بـ`?render=KEY` في نفس الصفحة جعل `execute()` ينجح فوراً وينتج توكن 2856 حرفاً — المفتاح سليم والنطاق `androcare360.web.app` مسموح في مفتاح Enterprise (تم التحقق من `recaptchaenterprise.googleapis.com`). الحل: حقن السكربت بـ`render` مبكراً في الإقلاع (نفس الـconst المستخدم في `activate`)، مع تخفيف تكرار رسائل الخنق في أيقونة التشخيص كطبقة دفاعية.

**Tech Stack:** Flutter Web (release PWA)، firebase_app_check_web 0.2.0+14، reCAPTCHA Enterprise (score-based key)، build_web.ps1 (بوابة البناء)، Firebase Hosting.

## Global Constraints

- المفتاح الحالي `6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c` سليم ومُسجَّل Enterprise وله النطاقان `androcare360.web.app` و`androcare360.firebaseapp.com` — **لا تغيّر المفتاح ولا تعيد إنشاءه**.
- أي إعادة بناء ويب **يجب** أن تمر عبر `build_web.ps1` (يتحقق من وجود المفتاح داخل main.dart.js قبل النشر).
- لا تعطّل App Check ولا تفعّل فرضه (enforcement) على الخادم — الوضع الحالي (تفعيل بلا فرض) مقصود.
- لا تلمس `firestore.rules` أو `functions/index.js` في هذه الخطة.
- ملفات `.tmp-diagnostics` التي تحتوي توكنات **تُحذف فور انتهاء الاستخدام** (طبقتَها مرتين في هذه الخطة).
- التواصل مع المستخدم بالعربية؛ قبل أي تنفيذ يتجاوز الخطة يجب مراجعته.

---

### Task 1: حقن سكربت reCAPTCHA Enterprise بـ`render` قبل تفعيل App Check

**Files:**
- Modify: `lib/app/app_bootstrapper.dart` (داخل `bootstrapApp`، قبل كتلة `try { await FirebaseAppCheck.instance.activate(...)` عند السطر ~163)

**Interfaces:**
- Consumes: `recaptchaSiteKey` (const موجود أصلاً في نفس الملف من `String.fromEnvironment('RECAPTCHA_V3_SITE_KEY', ...)`).
- Produces: عنصر `<script src="https://www.google.com/recaptcha/enterprise.js?render=<KEY>">` في `<head>` قبل `activate()` — لا واجهات برمجية جديدة.

- [ ] **Step 1: أضف الحقن قبل كتلة App Check**

عدّل `lib/app/app_bootstrapper.dart`: بعد شرط الحارس (`if (kIsWeb && kReleaseMode && recaptchaSiteKey == 'recaptcha-v3-site-key') { ... return; }`) وقبل `try { await FirebaseAppCheck.instance.activate(...)` مباشرة، أضف:

```dart
      // إصلاح App Check 403: يجب أن يُحمَّل سكربت reCAPTCHA Enterprise مع
      // ?render=<siteKey> حتى يُسجَّل المفتاح في عميل grecaptcha. مكوّن تسجيل
      // الدخول بجوجل (gsi/client) يحقن نفس السكربت بلا render فيتسبّب في
      // "Invalid site key" ثم خنق App Check (appCheck/throttled). الحقن هنا
      // يضمن تسجيل المفتاح قبل activate() بغضّ النظر عن ترتيب التحميل.
      if (kIsWeb && kReleaseMode) {
        try {
          final alreadyInjected = web.document
              .querySelectorAll(
                  'script[src*="recaptcha/enterprise.js?render=$recaptchaSiteKey"]')
              .length;
          if (alreadyInjected == 0) {
            final script = web.HTMLScriptElement()
              ..src =
                  'https://www.google.com/recaptcha/enterprise.js?render=$recaptchaSiteKey'
              ..async = true;
            web.document.head?.appendChild(script);
          }
        } catch (_) {
          // فشل الحقن لا يجب أن يمنع إقلاع التطبيق — سلوك App Check الحالي
          // (403 + خنق) هو الوضع الراهن على أي حال، والخادم لا يفرض التحقق.
        }
      }
```

مع إضافة الاستيراد في أعلى الملف (إن لم يكن موجوداً):

```dart
import 'package:web/web.dart' as web;
```

- [ ] **Step 2: تحقق من التحليل الثابت**

Run: `flutter analyze lib/app/app_bootstrapper.dart`
Expected: لا أخطاء جديدة (No issues found! أو التحذيرات الموجودة مسبقاً فقط).

- [ ] **Step 3: Commit**

```bash
git add lib/app/app_bootstrapper.dart
git commit -m "fix(web): preload reCAPTCHA Enterprise script with render= before AppCheck activation"
```

---

### Task 2: منع إغراق أيقونة التشخيص برسائل خنق App Check المتكرّرة

**Files:**
- Modify: `lib/core/debug/web_error_reporter.dart` (دالة `push` عند السطر ~65)

**Interfaces:**
- Consumes: لا شيء.
- Produces: سلوك عرض جديد — رسائل `appCheck/throttled` و`appCheck/initial-throttle` تُطوى في مدخل واحد يعرض العدد، بدل مدخل لكل خطأ (كانت تستهلك حد 20 مدخلاً كاملاً وتخفي أي خطأ آخر حقيقي).

- [ ] **Step 1: عدّل دالة `push`**

في `lib/core/debug/web_error_reporter.dart`، استبدل دالة `push` الحالية:

```dart
  void push(String label, Object? error, [StackTrace? stack]) {
    count += 1;
    final entry = '$error';
    // أخطاء خنق App Check تتكرر مع كل طلب (حتى 24 ساعة) — تُطوى في مدخل
    // واحد حتى لا تغرق السجل وتخفي أخطاء أخرى حقيقية.
    final isAppCheckThrottle = entry.contains('appCheck/throttled') ||
        entry.contains('appCheck/initial-throttle');
    if (isAppCheckThrottle && appCheckThrottleCount > 0) {
      appCheckThrottleCount += 1;
      entries
        ..removeWhere((e) => e.startsWith(appCheckEntryPrefix))
        ..add(
            '$appCheckEntryPrefix ×$appCheckThrottleCount (App Check throttling — لا يؤثر على الخدمة، انظر خطة إصلاح المفتاح)');
      render();
      return;
    }
    if (isAppCheckThrottle) {
      appCheckThrottleCount = 1;
      entries.add('$appCheckEntryPrefix ×1 (App Check throttling — لا يؤثر على الخدمة)');
    } else {
      entries.add('#$count [$label] $entry'
          '${stack == null ? '' : '\n$stack'}');
    }
    while (entries.length > 20) {
      entries.removeAt(0);
    }
    render();
  }
```

وأضف المتغيرات المساعدة بجانب `var count = 0;`:

```dart
  var appCheckThrottleCount = 0;
  static const appCheckEntryPrefix = '[appcheck-throttle]';
```

- [ ] **Step 2: تحقق من التحليل الثابت**

Run: `flutter analyze lib/core/debug/web_error_reporter.dart`
Expected: No issues found!

- [ ] **Step 3: Commit**

```bash
git add lib/core/debug/web_error_reporter.dart
git commit -m "fix(web): collapse repeated AppCheck throttle errors into one pill entry"
```

---

### Task 3: إعادة البناء عبر build_web.ps1 والنشر على Hosting

**Files:**
- Modify: `build/web/**` (مخرجات البناء فقط — غير ملتزمة في git)

**Interfaces:**
- Consumes: تعديلا Task 1 و2.
- Produces: نشر PWA محدّث على `https://androcare360.web.app/`.

- [ ] **Step 1: بناء الويب عبر البوابة**

Run: `powershell -ExecutionPolicy Bypass -File build_web.ps1`
Expected: يطبع `==> flutter build web --release (مع RECAPTCHA_V3_SITE_KEY)` ثم ينجح ويتحقق من وجود المفتاح في main.dart.js (`✅` guard).

- [ ] **Step 2: تأكد من سلوك الحقن في المخرجات**

Run: `grep -c "recaptcha/enterprise.js?render=" build/web/main.dart.js`
Expected: `>= 1`

- [ ] **Step 3: انشر على Hosting**

Run: `cd build/web && firebase deploy --only hosting --project elajtech-fc804`
Expected: `Deploy complete!`
ملاحظات: إذا فشل `firebase` بـ"credentials no longer valid" فاستخدم أسلوب تبديل refresh_token الموثّق في `docs/pwa-web-build.md` (اكتب التوكنات في `.tmp-diagnostics` واحذفها فوراً بعد النشر).

---

### Task 4: تحقق حيّ من طرف إلى طرف

**Files:**
- لا تعديلات — تحقق فقط (متصفح + سجلات).

- [ ] **Step 1: جلسة نظيفة على الموقع الحي**

افتح `https://androcare360.web.app/?debug=1` في متصفح (tab جديد أو reload صلب)، سجّل الدخول بحساب الاختبار `انظر info.txt`.

- [ ] **Step 2: افحص شريط التشخيص بعد الإقلاع**

Expected (نجاح): أيقونة `⛔` لا تظهر إطلاقاً، أو تظهر بـ`⛔ 0` — **بدون** أي مدخل `appCheck/throttled` أو `appCheck/initial-throttle`.
إذا ظهر `appCheck/throttled` بعد هذا النشر: انتقل لخطوة الطوارئ في Task 5 (تسجيل المفتاح في Firebase Console) — فهي إشارة أن التبادل ما زال يفشل لسبب تسجيل وليس render.

- [ ] **Step 3: تحقق من تحميل السكربت الصحيح**

في DevTools/evaluate: `document.querySelectorAll('script[src*="recaptcha/enterprise.js?render=6LejbsIt"]').length`
Expected: `>= 1`
ثم: `grecaptcha.enterprise.execute('6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c',{action:'t'}).then(t=>t.length)`
Expected: رقم > 100 (وليس رفض "Invalid site key").

- [ ] **Step 4: نفّذ حجزاً تجريبياً كاملاً**

اختر طبيباً → فترة متاحة → تأكيد الحجز → شاشة الدفع (بطاقة الاختبار `انظر info.txt`) → نجاح الدفع.
Expected: المسار ينجح كما قبل، والشريط بلا أخطاء App Check جديدة.

- [ ] **Step 5: تحقق من سجلات الخادم**

Cloud Logging: `resource.type="cloud_function" AND severity>=WARNING AND timestamp>="<وقت الجلسة>"`
Expected: لا ظهور لـ`AppCheck token was rejected` / `Decoding App Check token failed` جديد خلال الجلسة (اختفاء التحذيرات = التوكنات أصبحت سليمة). إن بقيت التحذيرات مع غياب أخطاء العميل فراجع Task 5-طوارئ.

---

### Task 5: طوارئ موثّقة (فقط إذا فشل التحقق) + توثيق

**Files:**
- Modify: `docs/pwa-web-build.md`

- [ ] **Step 1 (طوارئ — لا تُنفّذ إلا إذا فشلت Task 4):** سجّل المفتاح في Firebase Console يدوياً:
  Firebase Console → Project `elajtech-fc804` → App Check → Web app (`1:375824242048:web:8bbdea84f709a608ea5d65`) → Manage reCAPTCHA Enterprise keys → تأكد أن `6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c` هو المفتاح المسجّل. هذه خطوة تحتاج صلاحية Console (لا يمكن أتمتتها بالتوكنات الحالية — قراءة `recaptchaEnterpriseConfig` تُرجع `ACCESS_TOKEN_TYPE_UNSUPPORTED`). ثم أعد Task 4.

- [ ] **Step 2: وثّق السبب الجذري والحل**

أضف إلى `docs/pwa-web-build.md` قسمًا بعنوان `## 🔐 App Check & reCAPTCHA Enterprise (2026-09-19)` يتضمن: سبب الـ403 (حقن gsi السكربت بلا render)، آلية الخنق 24 ساعة، الحل (الحقن المبكر بـrender في app_bootstrapper.dart)، وطريقة الطوارئ أعلاه.

- [ ] **Step 3: Commit**

```bash
git add docs/pwa-web-build.md
git commit -m "docs(web): document AppCheck 403 root cause (gsi bare enterprise.js) and fix"
```

---

## Self-Review Notes

- تغطية الأعراض الثلاثة من تقرير المستخدم: `appCheck/initial-throttle` (#1) و`appCheck/throttled` (#2-#8) يُعالجان في Task 1 (السبب) وTask 2 (التخفيف) وTask 4 (التحقق).
- المفتاح والنطاقان مؤكدان سليمان (فحص recaptchaenterprise API + تنفيذ ناجح مباشر) — لا مهمة تغيير مفاتيح عمداً.
- لا placeholders: كل الخطوات تحمل الكود/الأوامر كاملة.
- حذف `.tmp-diagnostics` ملتزم به في Global Constraints (استُخدم وأُفرغ خلال التشخيص).
