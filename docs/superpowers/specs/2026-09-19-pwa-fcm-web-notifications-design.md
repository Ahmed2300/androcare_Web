# AndroCare360 — المرحلة 2: إشعارات FCM على الويب (VAPID) + بديل التذكيرات المحلية + زر التثبيت

**التاريخ:** 2026-09-19
**الحالة:** بانتظار مراجعة المستخدم
**النطاق:** تفعيل Push Notifications حقيقية عبر FCM على نسخة PWA للمريض (androcare360.web.app)، واعتماد بديل خادمي للتذكيرات المحلية، وإضافة زر تثبيت PWA — دون كسر إشعارات تطبيقي Android/iOS أو منطق المكالمات.
**القرارات المعتمدة من المستخدم في هذا الجلسة:** (1) حقل منفصل `fcmTokenWeb` + إرسال مزدوج، (2) بانر تثبيت في الرئيسية + بند دائم في شاشة الإشعارات، (3) بانر صريح لتفعيل الإشعارات بعد تسجيل الدخول + مفتاح دائم.

---

## 1. الخلفية

مواصفة المرحلة 1 (`docs/superpowers/specs/2026-09-14-pwa-patient-mvp-design.md`، بند القسم 3) أجّلت صراحةً «Push notifications حقيقية عبر FCM على الويب» إلى مرحلة 2 منفصلة لأنها تتطلب VAPID key و`firebase-messaging-sw.js`. هذه الوثيقة تنفّذ ذلك التأجيل بعد فحص كامل للكود الفعلي؛ كل مسار ورقم سطر أدناه متحقق منه في المستودع بتاريخ هذه الوثيقة.

## 2. الوضع الحالي (متحقق منه)

| النقطة | الحالة | الدليل |
|---|---|---|
| `FCMService.initialize()` | يعيد مباشرة على الويب `if (kIsWeb) return;` | `lib/core/services/fcm_service.dart:285` |
| `NotificationService` (flutter_local_notifications) | `init()` يعيد مباشرة على الويب | `lib/core/services/notification_service.dart:79` |
| التذكير المحلي عند الحجز | يُجدول قبل 30 دقيقة، جوال فقط، داخل try/catch | `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart:277` |
| تذكير خادمي موجود مسبقاً | `checkAppointmentReminders` (pubsub كل 5 دقائق، نافذة 29–31 دقيقة) يرسل للمريض والطبيب | `functions/index.js:3036`، `handleAppointmentReminder:3372` |
| تخزين التوكن | حقل واحد `users/{uid}.fcmToken` — 17 قراءة و12 موضع إرسال | `functions/index.js` (جدول القسم 5) |
| Service Worker على الويب | لا يوجد سوى `flutter_service_worker.js` المولَّد تلقائياً؛ لا `firebase-messaging-sw.js` | `web/` |
| VAPID | غير موجود في الكود ولا الوثائق | بحث شامل |
| App Check على الويب | يعمل عبر `ReCaptchaEnterpriseProvider` مع preload بنمط `?render=` (إصلاح c45e86a) | `lib/app/app_bootstrapper.dart:139-198` |
| إصدار Firebase JS داخل الحزمة المبنية | **11.9.1** (من gstatic CDN) | `build/web/main.dart.js` |
| زر التثبيت | لا يوجد أي كود `beforeinstallprompt` | بحث شامل |
| شروط تثبيت Chrome | متوفرة: manifest `standalone` + أيقونات 192/512 + maskable | `web/manifest.json` |

**الاكتشاف المحوري:** بديل التذكيرات المحلية على الويب موجود أصلاً خادمياً (`handleAppointmentReminder` يرسل للمريض قبل 30 دقيقة). المطلوب على الويب ليس بناء نظام تذكير، بل تسجيل توكن الويب في حقل جديد حتى تصل الرسائل الموجودة أصلاً + تجاوز الجدولة المحلية الميتة على الويب.

## 3. الأهداف

- استقبال إشعارات نظام حقيقية على PWA الويب (تبويب في الخلفية/مغلق، والمتصفح يعمل) عبر Service Worker.
- وصول تذكير الـ 30 دقيقة للمريض على الويب من الخادم الموجود، دون أي جدولة محلية على الويب.
- عدم فقدان إشعارات الجوال عند تسجيل الدخول من الويب والعكس (إرسال مزدوج للحقلين).
- زر تثبيت PWA (Chrome/Edge) + تعليمات يدوية (iOS Safari)، وبانرات غير مزعجة قابلة للإغلاق.
- `flutter analyze` + الـ 139 اختباراً دون كسر؛ كل التغييرات خلف حراس `kIsWeb` أو داخل كود خادمي جديد.

## 4. خارج النطاق (Non-Goals)

- إشعارات المكالمات على الويب (`incoming_call`, `call_ended`, `missed_call`, `call_declined`, `patient_answered`): تبقى جوالاً فقط — واجهة المكالمات غير موجودة على الويب أصلاً (قيود المرحلة 1).
- واجهة الطبيب على الويب — تبقى خارج النطاق.
- refactor مصفوفة `fcmTokens[]` لدعم أجهزة متعددة بشكل عام — مؤجل (الخيار ج المرفوض).
- العمل بدون اتصال / offline caching — مرحلة 4.
- iOS أقدم من 16.4: لا Web Push (قيد منصة، يُوثَّق ويُخفى البانر عنه).

## 5. تصميم الخادم — `sendToUser` وإرسال مزدوج (القرار المعتمد ب)

### 5.1 الدالة الجديدة في `functions/index.js`

```js
/**
 * يرسل إشعار FCM لكل توكنات المستخدم (الجوال + الويب).
 * - يقرأ fcmToken و fcmTokenWeb من users/{uid}
 * - يتجاهل وينظف التوكن الميت (messaging/registration-token-not-registered,
 *   messaging/invalid-registration-token) بحذف الحقل من Firestore
 * - يسجل في notification_logs عبر logNotificationEvent الموجودة
 * - لا يرمي على فشل توكن واحد (يرسل للآخر ويسجل partial_success)
 */
async function sendToUser(userId, { title, body, data = {}, androidChannel = 'main_channel' })
```

تنفيذها: قراءة `users/{userId}` مرة واحدة، بناء رسالتين مستقلتين (نفس `notification`/`data`، مع `android` config الحالي للجوال فقط)، `Promise.allSettled` للإرسالين، تنظيف الحقل الميت، تسجيل الحدث. لا تُستبدل بها مواضع المكالمات.

### 5.2 تصنيف مواضع الإرسال الـ 12 (متحقق من السياق لكل موقع)

| الدالة الحالية (سطر الإرسال) | المستفيد | التصنيف | السبب |
|---|---|---|---|
| `sendAppointmentOutcomeNotification` (:456) | مريض | **مزدوج** | نتيجة موعد، غير مرتبطة بمكالمة حية |
| `sendMissedCallNotification` (:476) | مريض | جوال فقط | مكالمة |
| `sendCallDeclinedNotification` (:514) | طبيب | جوال فقط | مكالمة |
| `sendConfirmationExpiredNotifications` (:549 مريض، :566 طبيب) | مريض + طبيب | **مزدوج** | انتهاء مهلة تأكيد حجز |
| `startAgoraCall` — إشعار المكالمة الواردة `incoming_call` (:1718، مع مسار APNs VoIP الإضافي) | مريض | جوال فقط | مكالمة حية — واجهتها غير موجودة على الويب |
| `endAgoraCall` — `call_ended` (:1954) | مريض | جوال فقط | مكالمة |
| `sendDoctorAppointmentNotification` (:2886) | طبيب | **مزدوج** | حجز جديد (يصل الطبيب أينما كان) |
| `sendDoctorRescheduleNotification` (:2963) | طبيب | **مزدوج** | تأجيل موعد |
| `handleAppointmentReminder` طبيب (:3393) | طبيب | **مزدوج** | تذكير 30 دقيقة |
| `handleAppointmentReminder` مريض (:3425) | مريض | **مزدوج** | تذكير 30 دقيقة — **هذا هو بديل التذكيرات المحلية على الويب** |
| `sendMedicalRecordNotification` (:4510، القراءة :4459) | مريض | **مزدوج** | وصفة/مختبر/أشعة/جهاز/EMR |

النتيجة: 8 مواضع إرسال (في 6 دوال مساعدة) تتحول إلى `sendToUser`، و4 مواضع مكالمات تبقى كما هي حرفياً. حقلا `doctorReminderSent`/`patientReminderSent` و`notification_logs` كما هما دون تغيير.

### 5.3 نموذج البيانات

- حقل جديد: `users/{uid}.fcmTokenWeb` (string) + `fcmTokenWebUpdatedAt` (timestamp).
- قواعد Firestore: **لا تحتاج أي تعديل** — تحقق: قاعدة `match /users/{userId}` تسمح للمالك بتحديث مستنده عبر `isOwner(userId) && !writesAdminOnlyDoctorFields()`، و`fcmTokenWeb` ليس ضمن قائمة `adminOnly` المحمية (السطور 42-52) — نفس وضع `fcmToken` الحالي. تنطبق نفس القراءة على النسختين (`firestore.rules` و`firebase_backend/firestore.rules`)؛ وقاعدة المشروع الثابتة: أي تعديل مستقبلي للقواعد يُطبَّق على **النسختين معاً**.
- منطق فك الارتباط عند تبديل الحساب (الموجود لـ `fcmToken` في `_saveFCMToken`) يُعمم ليشمل `fcmTokenWeb`.

## 6. تصميم العميل (Flutter)

### 6.1 `FCMService` — مسار ويب مستقل

يبقى مسار الجوال الحالي حرفياً. يُضاف فرع ويب في `initialize()` بدل `return;`:

1. `requestPermission()` (alert/badge/sound) — عند الرفض: لا getToken، وتُحدَّث حالة التفعيل في الإعدادات.
2. `getToken(vapidKey: const String.fromEnvironment('VAPID_PUBLIC_KEY'))` — يتطلب الـ SW (القسم 7). الحفظ في `fcmTokenWeb` بنفس منطق `_saveFCMToken` (فك ارتباط الحساب السابق عبر استعلام `where('fcmTokenWeb', isEqualTo: token)`).
3. `FirebaseMessaging.onMessage` → بانر داخل التطبيق (القسم 6.3) — إشعارات المكالمات تُتجاهل صراحةً (defense-in-depth بجانب فلترة الخادم).
4. `onMessageOpenedApp` + `getInitialMessage` → نفس منطق `_handleMessageOpenedApp` الحالي (تنقل لتفاصيل الموعد عبر `AppointmentsManagementScreen`) مع حراسة `kIsWeb` على مسارات المكالمات/VoIP القائمة (وهي محصورة أصلاً).
5. `onTokenRefresh` → إعادة حفظ `fcmTokenWeb`.
6. مسارات `deleteToken`/`clearFCMTokenOnLogout` تُعمم: على الويب تُنظف `fcmTokenWeb` فقط.

ملاحظة معمارية: منطق المكالمات (`VoIPCallService`, CallKit, dedup المكالمات) لا يدخل المسار الويبي إطلاقاً — الأهداف هنا إشعارات معلوماتية فقط.

### 6.2 بديل التذكيرات المحلية عند الحجز

في `book_appointment_screen.dart` حول السطر 277: حارس `if (!kIsWeb)` حول كتلة الجدولة المحلية (حساب `tz.TZDateTime` + `scheduleNotification`). على الويب لا يُجدول شيء محلياً؛ التذكير يصل خادمياً بعد 30 دقيقة عبر الـ SW حتى والتبويب مغلقاً. تعليق قصير يشير إلى الاعتماد على `appointment_reminder_patient`.

### 6.3 بانر داخل التطبيق للرسائل الأمامية (foreground)

عند `onMessage` على الويب (التبويب نشط): إظهار بانر/`SnackBar` عربي عبر `getIt<GlobalKey<NavigatorState>>` (نفس نمط التنقل الموجود). النقر ينفذ نفس توجيه `_handleMessageOpenedApp`. بلا أي واجهة مكالمات.

### 6.4 بانر «تفعيل الإشعارات» بعد تسجيل الدخول (القرار المعتمد أ)

- مكوّن ويب فقط (`kIsWeb`) في `PatientHomeScreen` (الملف: `lib/features/patient/home/presentation/screens/patient_home_screen.dart`) يظهر **فقط** عندما: مستخدم مسجل + صلاحية الإشعارات `denied`/لم تُطلب + المستخدم لم يرفض البانر سابقاً.
- رفض البانر (إغلاق) يُحفظ محلياً (`SharedPreferences`) ولا يعاود الظهور؛ الإعدادات تبقى المدخل الدائم.
- الزر «تفعيل» ينفذ `requestPermission` → عند المنح: getToken + حفظ + إخفاء البانر؛ عند الرفض: رسالة إرشادية تذكر مكان الإعدادات.

### 6.5 المفاتيح الدائمة في شاشة الإشعارات

`lib/features/patient/notifications/presentation/screens/notifications_screen.dart` تضيف بطاقة إعدادات (ويب فقط) أعلى القائمة:
- مفتاح «إشعارات هذا الجهاز» — يعرض حالة الصلاحية الحالية ويتيح الطلب/التوجيه لإعدادات المتصفح عند `denied`.
- بند «تثبيت التطبيق على جهازك» (القسم 6.6) يظهر فقط عندما `canInstall == true` أو iOS غير مثبت.

### 6.6 زر التثبيت (القرار المعتمد أ)

- خدمة `PwaInstallService` (`lib/core/services/pwa_install_service.dart`) بـ `dart:js_interop`: تلتقط حدث `beforeinstallprompt` (deferred prompt) وتكشف `canInstall` / `isStandalone` / `promptInstall()`؛ `appinstalled` يحدّث الحالة.
- **الرئيسية:** بانر «ثبّت AndroCare360 على جهازك» قابل للإغلاق (تذكّر الرفض محلياً) يظهر فقط لغير المثبت.
- **الإعدادات (شاشة الإشعارات):** بند دائم كما في 6.5.
- **iOS Safari:** `beforeinstallprompt` غير مدعوم — يُعرض بدلاً من الزر نافذة تعليمات «مشاركة ← Add to Home Screen» (كشف iOS عبر `WebBrowserInfo` الموجود أو UA). تُخفى كل واجهات التثبيت عند `isStandalone` (مثبت فعلاً).

## 7. Service Worker — `web/firebase-messaging-sw.js`

- ملف في جذر `web/` (يُنسخ تلقائياً إلى `build/web` بنطاق الجذر — شرط لعمل `getToken` أصلاً).
- `importScripts` لإصدار **11.9.1** المطابق للحزمة: `firebase-app-compat.js` + `firebase-messaging-compat.js` من `https://www.gstatic.com/firebasejs/11.9.1/`.
- `firebase.initializeApp()` بنفس إعدادات `firebase_options.dart` للويب (قيم عامة قابلة للنشر بطبيعتها).
- `onBackgroundMessage`: تجاهل أنواع المكالمات (`incoming_call`, `call_ended`, `cancel_call`, `missed_call`, `call_declined`) — طبقة ثانية فوق فلترة الخادم؛ وإلا `self.registration.showNotification(title, {body, icon: '/icons/Icon-192.png', lang:'ar', dir:'rtl', data})` مع معالج `notificationclick` يفتح/يركّز `start_url` (أو `data.link` إن وُجد).
- تعايش مع `flutter_service_worker.js` المولَّد: لا تعارض — كلاهما مسجل منفصل النطاق عن الجذر.
- الإصدار مثبّت صراحةً ويُراجع عند ترقية `firebase_messaging` (تحقق أثناء خطة التنفيذ من `pubspec.lock` فعلياً).

## 8. VAPID وخط أنبوب البناء

- **خطوة يدوية للمستخدم (مرة واحدة):** Firebase Console → Project settings → Cloud Messaging → Web Push certificates → Generate key pair (مفتاح عام غير سري، مرتبط بمشروع `elajtech-fc804`).
- يُمرَّر `--dart-define=VAPID_PUBLIC_KEY=<key>` بنفس نمط `RECAPTCHA_V3_SITE_KEY`.
- **`build_web.ps1` يُحدَّث:** يقرأ المفتاح، يمرره للبناء، ويرفض النشر إن غاب عن `main.dart.js` (نفس حماية حادثة 2026-09-18).
- **`docs/pwa-web-build.md` يُحدَّث:** قسم VAPID، وترقية بند القيود «لا إشعارات على الويب» من قائمة المرحلة 1.

## 9. معالجة الأخطاء

| الحالة | السلوك |
|---|---|
| صلاحية الإشعارات مرفوضة | لا getToken؛ بانر الرئيسية لا يعاود الظهور بعد رفض صريح؛ الإعدادات توجه لإعدادات المتصفح |
| `getToken` يفشل (App Check 403 / بلا SW) | تسجيل خطأ واضح في الكونسول + حالة «غير مفعل» في الإعدادات؛ لا انهيار واجهة |
| توكن ميت أثناء الإرسال الخادمي | حذف الحقل المتأثر + تسجيل `partial_success` في `notification_logs`؛ التوكِن الآخر يكمل |
| SW قديم بعد نشر جديد | `importScripts` من CDN يظل 11.9.1؛ تحديث الملف يتطلب تحديث SW — المتصفح يكتشفه عند أول زيارة بعد النشر |
| iOS < 16.4 | إخفاء كل واجهات الإشعارات/التثبيت على الويب القديم (كشف الإصدار) وتوثيق القيد |

## 10. الاختبار

- **تلقائي:** `flutter analyze` + `flutter test` (139) — لا كسر (كل التغييرات خلف `kIsWeb` أو في `index.js`). إضافة اختبارات وحدة لدالة `sendToUser` الخادمية إن كان Harness اختبارات `functions/test` الحالي يسمح (jest موجود).
- **E2E يدوي (النشر عبر `build_web.ps1`):**
  1. Chrome سطح مكتب: دخول المريض التجريبي `as@gmail.com` → تفعيل الإشعارات → ظهور `fcmTokenWeb` في Firestore.
  2. التحقق أن توكن الجوال لم يتأثر (كلا الحقلين معاً).
  3. حجز موعد بعد ~35 دقيقة → إغلاق التبويب (المتصفح يعمل) → وصول «تذكير بالموعد» كإشعار نظام قبل 30 دقيقة → النقر يفتح PWA.
  4. تبويب نشط: بانر داخلي بدل إشعار نظام.
  5. Chrome أندرويد + iOS Safari 16.4+ (بعد التثبيت من زر التثبيت/التعليمات) نفس السيناريو.
  6. إشعار وصفة/نتيجة مختبر من حساب الطبيب يصل للويب (دليل الإرسال المزدوج).
  7. بدء مكالمة من الطبيب: **لا** إشعار مكالمة على الويب (فلترة مزدوجة)، والجوال يستلم كالمعتاد.

## 11. المخاطر

- **App Check وgetToken:** تسجيل توكن FCM يمر عبر Firebase Installations المحمية بـ App Check؛ إصلاح Enterprise المضمّن (c45e86a) يجب أن يجعله يعمل. إن ظهر 403 throttled: نفس تشخيص 2026-09-19 (مفتاح/render) قبل أي تغيير كود.
- مطابقة إصدار SW (11.9.1) مع إصدار الإضافة عند أي ترقية مستقبلية لـ `firebase_messaging`.
- إغلاق المتصفح كلياً على سطح المكتب يؤخر التسليم حتى فتحه — طبيعة منصة، موثقة لا معالجة.
- رسائل Fawaterk/الدفع لا تُرسل push اليوم إلا لدفع الحزم (:4510 ضمن تدفق موحد) — نطاق التغيير كما في جدول 5.2 فقط.

## 12. أوامر التنفيذ المتوقعة

```
firebase functions:secrets / env — لا شيء جديد
flutter pub get
flutter analyze && flutter test
cd functions && npm test   # إن أضيفت اختبارات sendToUser
.\build_web.ps1            # بناء + تحقق مفتاحي VAPID وAppCheck + نشر pwa
firebase deploy --only functions   # نشر sendToUser والتعديلات
```

**ترتيب النشر:** Functions أولاً ثم الويب (الحقل الجديد `fcmTokenWeb` لا يُكتب إلا من إصدار الويب الجديد، والخادم الجديد يتحمل غيابه بأمان) — لا تبعية كسر في أي اتجاه.
