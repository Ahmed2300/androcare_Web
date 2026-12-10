# بناء ونشر AndroCare360 PWA (نسخة الويب للمريض)

## ⚠️ تحذير حرج (حادثة 2026-09-18)
بناء `flutter build web --release` **بدون** `--dart-define=RECAPTCHA_V3_SITE_KEY` يُنتج نسخة تنهار عند الإقلاع بخطأ
«RECAPTCHA_V3_SITE_KEY is missing in a release web build» — لا تمرّ على هذا الأمر أبداً. استخدم الأمر الكامل أدناه حرفياً.

## 💳 ملاحظات بوابة فواتيرك (مُثبتة 2026-09-19)

- **توقيع الويب هوك**: فواتيرك staging يحسب `hashKey` بـ HMAC-SHA256 على
  `InvoiceId=..&InvoiceKey=..&PaymentMethod=..` **بمفتاح API** (وليس مفتاح الـ vendor).
  `fawaterkWebhook` يقبل الآن المفتاحين: env أولاً (`FAWATERAK_API_KEY` / `FAWATERAK_VENDOR_KEY`)
  ثم نسخة `system_config/fawaterk_settings` — وقراءة ذلك المستند **مغلقة للعملاء** في
  `firestore.rules` (فتحها يعيد فتح ثغرة تزوير دفع: المريض يرى `paymentInvoiceKey` في موعده).
- **الحجوزات الملغاة**: ويب هوك `paid` متأخر على موعد ملغى يسجّل `paymentStatus=paid`
  **دون إحياء الموعد أو قفل الموعد** (المعاملة تعيد قراءة الحالة داخل الـ transaction).
- **غريب staging (مراقب، غير مؤكد على الإنتاج)**: staging يمنع إنشاء فاتورة جديدة للعميل
  ما دامت لديه فاتورة غير مدفوعة ويعيد القديمة بنفس `invoice_id` (تكرر مرتين في 2026-09-19).
  إن ظهر في الإنتاج: تحقق من تطابق بيانات الفاتورة المرجعة قبل الربط بالموعد.
- **تحقق العميل الاحتياطي**: شاشة انتظار الدفع تستدعي `verifyAppointmentFawaterkPayment`
  كل 10 ثوان وعند عودة التبويب — فلا يبقى الحجز `unpaid` حتى لو فشل الويب هوك.

## البناء المحلي
```bash
flutter pub get
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c
```
المفتاح أعلاه هو reCAPTCHA Enterprise site key (عام بطبيعته — يُشحن داخل حزمة JS المنشورة) مرتبط بالنطاقين
`androcare360.web.app` و`androcare360.firebaseapp.com`. يوجد مفتاح Enterprise ثانٍ في المشروع
(`6LelXMItAAAAAHdMspsBg-t0r2BdIDp2TUx2RP1P`) لنفس النطاقين — إن فشل App Check مستقبلاً جرّب تبديله.
(لعرض مفاتيح المشروع: `GET https://recaptchaenterprise.googleapis.com/v1/projects/elajtech-fc804/keys` بصلاحية مالك.)

## 🔔 إشعارات الويب (المرحلة 2 — منفذة)

- مفتاح **VAPID** من Firebase Console → Cloud Messaging → Web Push certificates، مضبوط داخل `build_web.ps1`
  (`$VapidPublicKey`) ويُمرَّر `--dart-define=VAPID_PUBLIC_KEY`. النشر يُرفض آلياً بدون المفتاح.
- `web/firebase-messaging-sw.js` مثبّت على Firebase JS **11.9.1** — عند ترقية `firebase_messaging` راجع الإصدار
  داخل `build/web/main.dart.js` وحدّث `importScripts` في الـ SW بنفس الإصدار.
- توكن الويب يُحفظ في `users/{uid}.fcmTokenWeb` (بالتوازي مع `fcmToken` للجوال) — الخادم يرسل للحقلين
  عبر `sendToUser`. **إشعارات المكالمات تبقى جوالاً فقط** (فلترة مزدوجة خادم + SW).
- التذكير قبل 30 دقيقة على الويب يأتي خادمياً — لا جدولة محلية على الويب إطلاقاً.
- **قيود iOS:** Web Push يتطلب iOS 16.4+ مع PWA مثبتة من الشاشة الرئيسية (تعليمات التثبيت اليدوي تظهر تلقائياً).
- إغلاق المتصفح كلياً على سطح المكتب يؤخر تسليم الإشعار حتى فتح المتصفح (طبيعة المنصة).

## النشر
```bash
firebase deploy --only hosting:pwa
```
هذا الأمر ينشر فقط على هدف PWA المنفصل (`pwa` → `<new-site-id>`)، ولا يمس الموقع الافتراضي (`public/`) الذى يستضيف صفحات دفع Fawaterk (`payment-success.html`, `payment-fail.html`, `payment-pending.html`) وصفحة سياسة الخصوصية.

## إعداد لمرة واحدة (قبل أول نشر)
1. `firebase hosting:sites:create <new-site-id>`
2. `firebase target:apply hosting pwa <new-site-id>`
3. إنشاء مفتاح reCAPTCHA Enterprise (score-based site key) فى Google Cloud Console → reCAPTCHA Enterprise، مرتبط بالنطاقين `<new-site-id>.web.app` و `<new-site-id>.firebaseapp.com`. ملاحظة: Google أوقفت تسجيلات App Check الجديدة بمفتاح reCAPTCHA الكلاسيكي (v3) — قسم الكلاسيكي معطّل في Firebase Console، والكود يستخدم `ReCaptchaEnterpriseProvider`.
4. تسجيل نفس الـ site key فى Firebase Console → App Check → تطبيق الويب تحت مزوّد **reCAPTCHA Enterprise** (وليس قسم reCAPTCHA الكلاسيكي).
5. تسجيل نطاق `<new-site-id>.web.app` ضمن Firebase Console → Authentication → Authorized domains.

## القيود المعروفة فى هذا الإصدار (المرحلة 1)
- لا تعمل واجهة الطبيب (تشمل استقبال مكالمات الفيديو) — غير مدعومة على الويب فى هذه المرحلة.
- لا يعمل رفع/تنزيل المستندات والصور من المريض — مؤجّل لمرحلة لاحقة.
- ~~لا توجد إشعارات Push حقيقية على الويب~~ — منفذة في المرحلة 2 (انظر قسم إشعارات الويب أعلاه).
- لا يعمل التطبيق بدون اتصال (offline) — مؤجّل للمرحلة 4.
- تسجيل الدخول بالبصمة/الوجه معطَّل على الويب (قيد متصفح، لا حل مطروح).
- هذا الفرع تم التحقق من أنه **يُصرَّف (compiles) للويب فقط** — ولا توجد أي تغطية اختبارات آلية (automated) لأي سلوك يعمل فعليًا عند `kIsWeb == true`. هذا قيد بنيوي وليس نقصًا يمكن سده لاحقًا بسهولة: بما أن `kIsWeb` قيمة ثابتة وقت الترجمة (compile-time constant)، فإن أي اختبار يعمل عبر VM بواسطة `flutter test` لا يمكنه أبدًا تنفيذ مسار `kIsWeb == true` فعليًا (القيمة تكون `false` دائمًا داخل بيئة الاختبار). لذلك، الاختبار اليدوي عبر متصفح حقيقي (تسجيل الدخول ← حجز موعد ← الدفع ← العودة من صفحة الدفع)، ويُفضَّل أن يكون على متصفح Chrome على هاتف أندرويد تحديدًا، هو التحقق الوحيد الذى مرّ به هذا الفرع فعليًا، ويظل **إلزاميًا وليس اختياريًا** قبل تعريض أي مريض حقيقي لهذا الإصدار.

المرجع الكامل: `docs/superpowers/specs/2026-09-14-pwa-patient-mvp-design.md`

## 🔐 App Check & reCAPTCHA Enterprise (2026-09-19)

### الأعراض
أيقونة تشخيص الأخطاء (⛔) كانت تمتلئ بـ: `FirebaseError: AppCheck: 403 error. Attempts allowed again after 01d:00m:00s (appCheck/initial-throttle)` ثم `appCheck/throttled` مع كل طلب لمدة 24 ساعة. كما تظهر تحذيرات `AppCheck token was rejected / Decoding App Check token failed` في سجلات Cloud Functions. **لا تأثير وظيفي** — الخادم لا يفرض App Check (enforcement معطّل) فالحجز والدفع ينجحان.

### السبب الجذري (مُثبت تجريبياً على الموقع الحي)
مكوّن تسجيل الدخول بجوجل (`accounts.google.com/gsi/client`) يحقن في الصفحة سكربت `https://www.google.com/recaptcha/enterprise.js` **بدون** باراميتر `?render=<siteKey>`. بدون هذا الباراميتر لا يُسجَّل مفتاح `6LejbsIt…` في عميل grecaptcha إطلاقاً، فيفشل `grecaptcha.enterprise.execute(KEY)` برسالة `Invalid site key or not loaded in api.js`، ويفشل تبادل التوكن مع App Check بـ403، ويدخل Firebase SDK خنقاً ذاتياً 24 ساعة. الإثبات: تحميل نفس السكربت يدوياً بـ`?render=KEY` في نفس الصفحة جعل `execute()` ينجح فوراً؛ والمفتاح نفسه سليم ومسجّل Enterprise والنطاقان `androcare360.web.app` و`androcare360.firebaseapp.com` مسموحان (تحقق عبر `recaptchaenterprise.googleapis.com`).

### الحل (المطبّق في `lib/app/app_bootstrapper.dart`)
حقن سكربت `enterprise.js?render=<siteKey>` في `<head>` قبل `FirebaseAppCheck.instance.activate()` — نفس قيمة `RECAPTCHA_V3_SITE_KEY` من `--dart-define`، بحقن مكرر-المنع (idempotent) ومحاط بـtry/catch لا يمنع الإقلاع. تسجيل المفتاح بغضّ النظر عن ترتيب تحميل سكربت gsi. مع طيّ رسائل الخنق المتكررة في مدخل واحد `[appcheck-throttle] ×N` في أيقونة التشخيص (`lib/core/debug/web_error_reporter.dart`).

### التحقق بعد الإصلاح (2026-09-19)
سكربت الـrender ظاهر في DOM الجلسة الحية، `execute()` ينتج توكناً صالحاً، الشريط `⛔ 0` طوال مسار الحجز مع استدعاءات الدوال السحابية، وسجلات الخادم **صفر** تحذيرات App Check بعد النشر.

### طوارئ (فقط إذا عاد الخطأ)
إن ظهرت أخطاء `appCheck/throttled` مجدداً بعد هذا الإصلاح فالسبب المحتمل تسجيل المفتاح في Firebase Console → App Check → تطبيق الويب (تحت مزوّد reCAPTCHA Enterprise). قراءة/تعديل هذا التسجيل عبر REST تتطلب نطاق OAuth أوسع من توكن firebase-tools (`ACCESS_TOKEN_TYPE_UNSUPPORTED`) — خطوة Console يدوية لدقيقة واحدة.

## المرحلة 3 — المكالمات الحية على الويب (2026-09-21) ✅
المريض يستقبل مكالمات الفيديو في المتصفح حياً (تحقق E2E كامل: رنين ← قبول ← Agora Web SDK 4.24.8 ← إنهاء ← ملخص).

**القيود المعروفة:**
- **متصفح مغلق تماماً**: لا توصيل push موثوق (قيد كروم) — يغطيه إشعار "مكالمة فائتة" لاحقاً؛ التغطية المضمونة: تبويب مفتوح أمامي/خلفي + متصفح شغّال.
- **الرنين في الخلفية**: إشعار `requireInteraction` من SW؛ نقره يفتح جذر التطبيق مع `?appointment=<id>` فيُستأنف الرنين (نفس قيد deep-link الموثق أعلاه).
- **المتصفحات المدعومة**: Chrome/Edge (سطح مكتب + Android) أولاً؛ Safari/iOS PWA يتطلب iOS≥16.4 + تثبيت PWA — تحقق يدوي لاحق.
- إيقاف الطبيب كاميرته يجمّد آخر إطار بلا مؤشر (تحسين لاحق).
- إشعار الرنين (incoming_call) يُرسل بـ TTL 60s وdata-only؛ المسح (call_ended/cancel_call) بـ TTL 0.
