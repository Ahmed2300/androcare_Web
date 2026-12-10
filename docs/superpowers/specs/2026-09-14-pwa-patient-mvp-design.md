# AndroCare360 — PWA للمريض (المرحلة 1): مواصفة التصميم

**التاريخ:** 2026-09-14
**الحالة:** بانتظار مراجعة المستخدم
**النطاق:** نسخة ويب حية (PWA) من تطبيق Flutter الحالي، مقتصرة على واجهة المريض، منشورة على هدف Firebase Hosting منفصل، دون كسر تطبيقَي Android/iOS الأصليين أو صفحات الدفع المستضافة حاليًا.

## 1. الخلفية والدافع

التطبيق الحالي (AndroCare360) مبني بـ Flutter، ويعمل حاليًا على Android وiOS فقط، مع اعتماد كامل على Firebase (Auth, Firestore, Storage, Functions, App Check, Crashlytics, FCM) و Agora RTC للمكالمات المرئية و Fawaterk كبوابة دفع تُعرض حاليًا داخل `WebView` (حزمة `webview_flutter`).

الدافعان الرئيسيان لإضافة نسخة PWA:

1. **وصول المرضى**: تمكين حجز موعد/تصفح الخدمة عبر رابط ويب مباشر (واتساب/SMS/بريد) دون الحاجة لتثبيت من متجر تطبيقات.
2. **مدفوعات iOS**: `webview_flutter` لا يوجد له أي تطبيق (implementation) على منصة الويب إطلاقًا، وبوابة الدفع داخل التطبيق على iOS تصطدم بقيود متجر Apple على معالجة المدفوعات داخل التطبيق لخدمات كهذه. حل ذلك هو توجيه مستخدم iOS لإتمام الدفع عبر متصفح خارجي/PWA بدل WebView داخلي.

تم فحص الكود الفعلي (وليس افتراضات) قبل كتابة هذه المواصفة؛ كل رقم ومسار ملف أدناه تم التحقق منه مباشرة فى المستودع بتاريخ هذه المواصفة.

## 2. الأهداف (Goals)

- نشر `flutter build web` لمسار المريض الكامل: تسجيل دخول → تصفح الأطباء → حجز موعد → دفع → عرض النتيجة → عرض السجل الطبي والمواعيد (قراءة فقط) — يعمل على Chrome (Android) وSafari (iOS).
- هوية PWA حقيقية: اسم/وصف عربي، `lang="ar" dir="rtl"`، ألوان وأيقونات حقيقية (192/512 + maskable)، بدل القيم الافتراضية الحالية لمشروع Flutter الجديد.
- عدم كسر أي شيء فى تطبيقَي Android/iOS الحاليين (نفس السلوك، نفس الاختبارات الـ139 تمر بنجاح).
- عدم كسر صفحات الدفع الثابتة الحالية (`public/payment-success.html`, `payment-fail.html`, `payment-pending.html`, `privacy-policy.html`) المستخدمة كروابط callback من Fawaterk.
- نجاح تصريف (`compile`) التطبيق بالكامل لهدف الويب، بما فى ذلك الشاشات غير المخصصة للمريض (طبيب/أدمن) التى لن تُختبر أو تُستخدم فعليًا فى هذا الإصدار، لأن Flutter يُصرِّف حزمة ويب واحدة تشمل كل الشاشات المستوردة بغض النظر عن دور المستخدم وقت التشغيل.

## 3. خارج النطاق (Non-Goals) — قيود معروفة وموثّقة صراحة لهذا الإصدار

هذه ميزات لن تعمل، أو لن تُختبر، أو ستُعطَّل عمدًا على الويب فى هذه المرحلة تحديدًا (وليس بشكل دائم):

- **واجهة الطبيب بالكامل** (بما فى ذلك استقبال مكالمات الفيديو الواردة). السبب: `flutter_callkit_incoming` (شاشة اتصال نظام التشغيل) لا يوجد له أي تطبيق ويب إطلاقًا — لا تجريبي ولا جزئي. تأجيل واجهة الطبيب بالكامل يتجنّب الوعد بتجربة لن تعمل بجودة مقبولة.
- **رفع/تنزيل المستندات والصور** (من أي دور: مريض/طبيب/أدمن). السبب: يتطلب إعادة هيكلة حقيقية (بايتات `Uint8List` بدل مسار ملف `File`) فى 7 ملفات — مؤجّل لمرحلة لاحقة مخصصة. تم التحقق أن شاشة حجز الموعد الحالية (`book_appointment_screen.dart`) لا تتطلب رفع مستند إلزاميًا، فتأجيل هذه الميزة لا يعطّل مسار الحجز الأساسي للمريض.
- **Push notifications حقيقية عبر FCM على الويب** (تحتاج VAPID key + `firebase-messaging-sw.js` — مرحلة 2 منفصلة).
- **العمل بدون اتصال (offline-first)** عبر Service Worker caching مخصص (مرحلة 4 منفصلة).
- **تسجيل الدخول بالبصمة/الوجه** (`local_auth`) — مُعطَّل بالفعل على الويب فى الكود الحالي (`auth_provider.dart`)، هذه المواصفة تُبقيه معطَّلاً فقط.
- **التشغيل فى الخلفية أثناء إغلاق المتصفح تمامًا** (`workmanager`, `BackgroundService`) — غير ممكن ببنية المتصفحات، لا حل مطروح له فى أي مرحلة.

## 4. `dart:io` عبر 21 ملفًا — تصحيح تجريبي (تم التحقق فعليًا أثناء التنفيذ)

فحص مباشر بـ `grep -rl "import 'dart:io'" lib` أظهر 21 ملفًا يستوردون `dart:io`. **الافتراض الأصلي فى هذه المواصفة كان أن ذلك يُفشل `flutter build web` بخطأ تصريف — وقد تبيّن أن هذا الافتراض خاطئ.**

**النتيجة التجريبية (Task 1 من خطة التنفيذ، Flutter 3.47.4 / Dart 3.13.3):** `flutter build web --release` على الكود الأصلي **دون أي تعديل** نجح بالكامل (`✓ Built build\web`)، رغم استيراد `dart:io` فى كل الـ21 ملفًا. السبب: نسخة Dart SDK الحالية توفر "stub" لمكتبة `dart:io` على الويب — الاستيراد وفحوصات النوع (`on SocketException catch`) تُصرَّف بنجاح، وفقط **استدعاء فعلي** لعضو غير مدعوم (مثل `Platform.isAndroid` أو `File(...).readAsBytes()`) يرمي `UnsupportedError` **وقت التشغيل**، لا وقت التصريف.

**الأثر العملي:** لا حاجة إطلاقًا لاستبدال `dart:io` بـ `universal_io` فى الـ19 ملفًا التى كانت مُصنَّفة سابقًا كـ"إصلاح تصريف" (الفئتان 4.1 و4.2 أدناه، بالإضافة إلى 4.4 و4.5). تحقّق مباشر من مصدر Dart SDK المُثبَّت (`lib/_internal/js_runtime/lib/io_patch.dart` مقابل `lib/_http/http_date.dart`) يوضح النمط الدقيق: كل عضو `dart:io` غير مدعوم على الويب (`Platform._operatingSystem`, `Directory.*`, ...) **مُصحَّح صراحة (`@patch`) ليرمي `UnsupportedError` عند الاستدعاء الفعلي فقط**، بينما أعضاء أخرى (مثل `HttpDate` بالكامل — منطق تحليل نصوص بحت) تعمل بلا أي تصحيح لأنها لا تحتاج نظام تشغيل أصلاً. المشكلة الحقيقية المتبقية أضيق بكثير: فقط الملفات التى **تستدعي فعليًا** عضوًا مُصحَّحًا كهذا **فى مسار قابل للتنفيذ من واجهة المريض على الويب** تحتاج تعديلاً — وهذه هى بالضبط حراس `kIsWeb` فى القسم 5 (`device_info_service.dart` تحديدًا، إذ يستدعي `Platform.isAndroid` بلا حارس). تفاصيل التصنيف الأصلي (4.1-4.6) أُبقيت أدناه للسياق التاريخي فقط — **لا شيء منها مطلوب التنفيذ**، بما فيها 4.5 (تبيّن أثناء محاولة تنفيذها أنها كانت خاطئة أصلاً؛ انظر تصحيحها أدناه).

تصنيف الـ21 ملفًا حسب طريقة الإصلاح:

### 4.1 المجموعة أ — استبدال ميكانيكي (14 ملفًا، صفر تغيير منطق)
تستخدم `dart:io` فقط من أجل `catch (SocketException)` لرصد انقطاع الشبكة. الإصلاح: استبدال السطر `import 'dart:io';` بـ `import 'package:universal_io/io.dart';` (حزمة توفر واجهة متوافقة مع `dart:io` تُصرَّف بنجاح على الويب كـ stub لا يُطلق فعليًا، وهو سلوك مقبول لأن أخطاء الشبكة على الويب تُرصد بآلية مختلفة أصلاً عبر `http`/`Firebase SDK`).

الملفات:
1. `lib/core/utils/error_handler.dart`
2. `lib/core/services/voip_call_service.dart`
3. `lib/core/services/agora_service.dart`
4. `lib/core/services/call_monitoring_service.dart`
5. `lib/core/services/video_consultation_service.dart`
6. `lib/core/services/file_upload_service.dart` *(مستخدَم أيضًا فى 4.2 — انظر ملاحظة أدناه)*
7. `lib/core/data/repositories/admin_approval_repository_impl.dart`
8. `lib/core/data/repositories/doctor_registration_repository_impl.dart`
9. `lib/features/admin/data/repositories/admin_repository_impl.dart`
10. `lib/features/appointments/data/repositories/appointment_repository_impl.dart`
11. `lib/features/auth/data/repositories/auth_repository_impl.dart`
12. `lib/features/doctor/medical_records/data/repositories/physiotherapy_emr_repository.dart`
13. `lib/features/packages/domain/usecases/upload_package_document_usecase.dart` *(مستخدَم أيضًا فى 4.2)*
14. `lib/features/packages/data/datasources/firebase_storage_package_datasource.dart` *(مستخدَم أيضًا فى 4.2)*

### 4.2 المجموعة ب — نفس الاستبدال، لكنها تحتوي استخدام `File(path)` حقيقيًا (7 ملفات، إصلاح تصريف فقط فى هذه المرحلة — ليس إصلاح ميزة)
```
lib/core/services/file_upload_service.dart
lib/core/services/storage_service.dart
lib/features/packages/presentation/widgets/document_upload_bottom_sheet.dart
lib/features/packages/domain/usecases/upload_package_document_usecase.dart
lib/features/packages/data/datasources/firebase_storage_package_datasource.dart
lib/features/admin/analytics/data/repositories/payout_export_repository_impl.dart
lib/features/admin/presentation/screens/admin_doctor_detail_screen.dart
```
نفس استبدال `import 'dart:io'` → `import 'package:universal_io/io.dart'` يكفي لجعل هذه الملفات تُصرَّف بنجاح على الويب (الحزمة توفر صنف `File` قابل للتصريف). **لن تُبنى أي واجهة رفع/تنزيل فعلية تعمل على الويب فى هذه المرحلة** — هذه الملفات غير قابلة للوصول من واجهة المريض أصلاً (رفع الحزم/المستندات خاص بالأدمن والطبيب)، فالغرض الوحيد من التعديل هنا هو نجاح البناء لا أكثر.

### 4.3 حالة خاصة — `device_info_service.dart`
يستخدم `Platform.isAndroid` / `Platform.isIOS` مباشرة (سطور 106، 124، 165) بدون أي حارس منصّة حاليًا. الإصلاح: إضافة فرع `if (kIsWeb)` يستخدم `WebBrowserInfo` من حزمة `device_info_plus` (الموجودة أصلاً فى `pubspec.yaml: device_info_plus: ^12.0.0` وتدعم الويب) بدل استدعاء `Platform.*` مباشرة، مع استبدال `import 'dart:io'` كباقي الملفات.

### 4.4 حالة خاصة — `battery_optimization_helper.dart` (نمط الحل الصحيح موجود بالفعل فى الكود)
هذا الملف يحتوي فعلاً على الحارس الصحيح: `if (kIsWeb || !Platform.isAndroid) return true;` — بفضل التقييم القصير (`short-circuit`) لعامل `||`، لا يُستدعى `Platform.isAndroid` إطلاقًا إذا كان `kIsWeb == true`. **هذا هو النمط المرجعي** الذى يجب تطبيقه على استدعاء `Platform.*` غير المحمي فى القسم 4.3 (`device_info_service.dart`). المطلوب هنا فقط استبدال سطر `import 'dart:io'` بـ `import 'package:universal_io/io.dart'` — المنطق لا يتغير لأنه صحيح بالفعل.

### 4.5 حالة خاصة — `server_time_service.dart` — **تصحيح: لا حاجة لأي تعديل**
الفحص الأصلي (grep عن `Platform.`/`File(`/`SocketException`) فاته استخدام حقيقي: هذا الملف يستدعي `HttpDate.parse()` (سطر 52) لتحليل ترويسة HTTP `Date`. محاولة حذف الاستيراد أثناء التنفيذ الفعلي كشفها `flutter analyze` فورًا (`Undefined name 'HttpDate'`). التحقق من مصدر Dart SDK (`lib/_http/http_date.dart`) أثبت أن `HttpDate` منطق Dart بحت بلا أي `@patch` يستبدله على الويب (بعكس `Platform`، المُصحَّح صراحة ليرمي `UnsupportedError` — انظر `lib/_internal/js_runtime/lib/io_patch.dart`) — يعمل بنفس الشكل على كل الأهداف. **لا تعديل مطلوب فى هذا الملف إطلاقًا.**

### 4.6 لماذا لا يكفي تضييق نطاق الاختبار (المريض فقط) لتقليل هذا العمل
تم التحقق من `lib/app/app_router.dart`: كل الشاشات (مريض/طبيب/أدمن) تدخل فى نفس شجرة الاستيراد المُصرَّفة لحزمة الويب الواحدة؛ Flutter/Dart لا يدعم استبعاد كود حسب دور المستخدم وقت التصريف (فقط "tree-shaking" لكود غير مستخدم فعليًا داخل الشجرة المُصرَّفة، لا استبعاد شجرة كاملة). لذلك: **كل الـ21 ملفًا يجب إصلاحها فى هذه المرحلة لنجاح البناء**، حتى لو ميزاتها (رفع ملفات، لوحة الطبيب) غير مُختبرة أو غير مُستخدمة فعليًا من قِبل المريض.

## 5. حراس المنصة (`kIsWeb`) — الميزات التى تُعطَّل أو تُستبدل فعليًا على الويب

| الملف | التغيير |
|---|---|
| `lib/core/utils/error_handler.dart` | تخطي استدعاء `FirebaseCrashlytics` على الويب (بديل: `debugPrint`/console)، بالإضافة لاستبدال `dart:io` (بند 4.1). |
| `lib/shared/widgets/feature_error_boundary.dart` | نفس مبدأ تخطي Crashlytics على الويب. |
| `lib/features/auth/providers/auth_provider.dart` | التأكد أن خيار تسجيل الدخول بالبصمة (`local_auth`) مخفي تمامًا من واجهة المستخدم على الويب (الفحص الأولي: `kIsWeb` مستخدم بالفعل فى هذا الملف فى سياقات أخرى — يجب التأكد أن مسار البصمة تحديدًا مُغطّى بنفس الحارس). |
| `lib/core/services/notification_service.dart` | جعل `init()` بديلًا "no-op" آمنًا على الويب (`if (kIsWeb) return;` فى بداية الدالة) بدل الاعتماد على أن `flutter_local_notifications` قد يفشل أو يتصرف بشكل غير متوقع على الويب. الإشعارات الفعلية على الويب مؤجّلة بالكامل للمرحلة 2 (FCM Web + Service Worker). |
| `lib/core/services/voip_call_service.dart` + `voip_platform_handler.dart` | حارس `if (kIsWeb) return;` (أو ما يعادله) قبل أي استدعاء لـ `flutter_callkit_incoming`، بما يمنع أي استثناء وقت التشغيل (runtime exception) إن استُدعيت هذه الخدمة عرَضًا من مسار مشترك مع صفحة المريض. |
| `lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart` | فرع `kIsWeb`: تخطي بناء `WebViewController`/`WebViewWidget` بالكامل (لأن `webview_flutter` بلا دعم ويب)، واستخدام `url_launcher` لفتح `widget.initialUrl` (رابط Fawaterk) **فى تبويب جديد** (`launchUrl(uri, webOnlyWindowName: '_blank')`) — وليس نفس التبويب، لأن التنقل فى نفس التبويب يُنهي تشغيل تطبيق الويب بالكامل (JS/Wasm instance) ويُفقد `_statusSubscription` النشط. مع إبقاء تبويب PWA الأصلي مفتوحًا وفعالًا، يستمر نفس `StreamSubscription<DocumentSnapshot>` الموجود بالفعل فى الملف بالاستماع على Firestore وسيُغلق الشاشة تلقائيًا بمجرد تحديث حالة الدفع (عبر Webhook من Fawaterk يُحدّث Firestore من جهة الخادم) — بصرف النظر عمّا يحدث فى التبويب الآخر. تُستبدل `WebViewWidget` فى `build()` بواجهة انتظار بسيطة (مؤشر تحميل + نص "بانتظار تأكيد الدفع"). |
| — | **تصحيح لافتراض سابق:** تم التحقق أن السلسلة الثابتة `https://elajtech-fc804.web.app` فى كل من `book_appointment_screen.dart` و`payment_webview_screen.dart` هى قيمة داخلية (sentinel) تُقارَن عبر `resultUrl.contains('payment-success.html')` فى `payment_status_screen.dart:196/199`، وليست رابط تنقّل فعلي يُبنى من هذه القيمة. الرابط الفعلي المُرسَل لـ Fawaterk (`paymentUrl`) يُبنى بالكامل من جهة الخادم (Cloud Function، عبر `paymentResult['paymentUrl']`) ولا علاقة له بهذا النص الثابت. **لذلك لا حاجة لأي استبدال بـ `Uri.base.origin`** فى هذين الملفين؛ النصوص الثابتة الحالية تعمل بشكل صحيح على الويب كما هى دون أي تعديل. |

## 6. App Check و reCAPTCHA للويب

الكود الحالي فى `lib/app/app_bootstrapper.dart` (سطر 122) يستدعي بالفعل:
```dart
webProvider: ReCaptchaV3Provider('recaptcha-v3-site-key'),
```
لكن القيمة `'recaptcha-v3-site-key'` **وهمية حرفيًا** وليست مفتاحًا حقيقيًا. هذا يعني أن تسجيل الدخول عبر OTP (والذى يعتمد على reCAPTCHA غير المرئي) **لن يعمل على الويب إطلاقًا** حتى تُستبدل هذه القيمة بمفتاح ReCaptcha v3 حقيقي.

**خطوة يدوية مطلوبة من المستخدم (خارج نطاق الكود):**
1. تسجيل مفتاح ReCaptcha v3 فى Google reCAPTCHA Admin Console مرتبط بنطاق الاستضافة الجديد.
2. تفعيل هذا المفتاح فى Firebase Console → App Check → تطبيق الويب.
3. تسجيل نطاق الاستضافة الجديد ضمن Firebase Console → Authentication → Authorized domains.

الكود سيُعدَّل فقط لقراءة المفتاح الحقيقي بدل النص الوهمي (لن يُدرَج المفتاح كنص صريح فى الكود المصدري إن كان حساسًا؛ سيُستخدم نفس أسلوب التهيئة الحالي فى الملف، وهو مفتاح عام "publishable" بطبيعته وليس سرًا كأسرار Firebase الأخرى).

## 7. هوية PWA (`web/`)

الوضع الحالي (تم التحقق): `web/manifest.json` و`web/index.html` بقيم Flutter الافتراضية الكاملة (`"name": "elajtech"`, `"description": "A new Flutter project."`, بلا `lang="ar"` أو `dir="rtl"`، أيقونات placeholder). التعديلات:

- `web/index.html`: عنوان "AndroCare360"، `<meta name="description">` بالعربية، `<html lang="ar" dir="rtl">`، `theme-color` من هوية التطبيق، `apple-touch-icon` حقيقي.
- `web/manifest.json`: `name`/`short_name` بالعربية والإنجليزية، `background_color`/`theme_color` من هوية التطبيق الفعلية (وليس أزرق Flutter الافتراضي `#0175C2`)، أيقونات `any` و`maskable` حقيقية 192/512.
- إصلاح قسم `web:` فقط داخل `flutter_launcher_icons` فى `pubspec.yaml` (استبدال `background_color: "#hex_code"` و`theme_color: "#hex_code"` بقيم حقيقية). **لن يُمس أي إعداد آخر فى نفس القسم** (`android:`, `ios:`, `windows:`) حفاظًا على أيقونات التطبيقات الأصلية كما هى تمامًا.
- توليد الأيقونات عبر `flutter pub run flutter_launcher_icons` بعد الإصلاح، مع مراجعة بصرية للعرض على Chrome/Safari (خط عربي + RTL) قبل النشر.

## 8. الاستضافة (Firebase Hosting)

الوضع الحالي (تم التحقق من `firebase.json`): إعداد Hosting واحد يخدم `public/` كجذر الموقع مباشرة، وفيه فعليًا `payment-success.html`, `payment-fail.html`, `payment-pending.html`, `privacy-policy.html` — وهذه روابط callback حقيقية مستخدمة من Fawaterk حاليًا فى الإنتاج.

**القرار المعتمد:** هدف Hosting منفصل (Firebase Hosting **target** ثانٍ ضمن نفس مشروع Firebase، عبر `firebase target:apply hosting <target-name> <site-id>` وإضافة إدخال ثانٍ فى مصفوفة `"hosting"` داخل `firebase.json` بـ `"target"` مختلف و`"public": "build/web"`) يخدم بناء الويب على نطاق فرعي/site منفصل. الموقع/الإعداد الحالي (`public/` + صفحات الدفع) **لا يتغير إطلاقًا** — لا نسخ ملفات، لا تعديل على `firebase.json` الحالي لهذا الهدف، فقط إضافة هدف جديد بجانبه. هذا يُلغي تمامًا خطر تعارض النشر مع صفحات دفع Fawaterk الحيّة.

**ملاحظة تنفيذية:** إنشاء site ثانٍ فى Firebase Hosting (عبر Firebase Console أو `firebase hosting:sites:create`) خطوة يدوية لمرة واحدة تسبق أول `firebase deploy`.

## 9. الاختبار

- **تلقائي:** `flutter analyze` و`flutter test` (139 ملف اختبار فى `test/` + ملفا `integration_test/`) يجب أن يمرّا دون أي كسر على تهيئة Android/iOS الحالية — هذه المواصفة لا تُدخل أي تغيير على منطق الجوال، فقط تُضيف فروع `kIsWeb`/`!kIsWeb` وتستبدل `dart:io` بحزمة متوافقة معه سلوكيًا على الجوال.
- **`flutter build web --release`**: يجب أن ينجح بدون أخطاء تصريف (المقياس المباشر لنجاح إصلاح القسم 4).
- **يدوي (Chrome على Android + Safari على iOS):**
  1. تسجيل دخول OTP كامل (يتطلب مفتاح reCAPTCHA حقيقي من القسم 6).
  2. تسجيل دخول Google، تسجيل دخول بريد/كلمة مرور.
  3. تصفح قائمة الأطباء، حجز موعد كامل.
  4. دورة الدفع كاملة: حجز → تحويل لصفحة Fawaterk → العودة → تحديث حالة الحجز فى الواجهة (اعتمادًا على `StreamSubscription` الموجود بالفعل).
  5. تصفح السجل الطبي والمواعيد (قراءة فقط).
  6. التأكد أن محاولة الوصول لمسارات الطبيب/الأدمن (إن وُجد رابط مباشر) لا تُسبب انهيارًا كاملاً للصفحة (حتى لو لم تُختبر وظيفيًا)، بفضل حراس `kIsWeb` فى القسم 5.
- **لا تُختبر فى هذه المرحلة (موثّقة كخارج نطاق):** لوحة الطبيب، استقبال مكالمة فيديو، رفع/تنزيل أي ملف.

## 10. التوثيق

تحديث `docs/` (ملف جديد أو قسم فى دليل موجود) بخطوات: بناء الويب محليًا، إنشاء site/target الاستضافة الثانى، تسجيل نطاق الاستضافة الجديد فى Firebase Console (App Check + Authorized domains)، وقائمة القيود المعروفة لهذا الإصدار (القسم 3 أعلاه).

## 11. أوامر التنفيذ المتوقعة

```
flutter build web --release   # خطوة أولى للتحقق قبل أي تعديل — انظر تنويه القسم 4
flutter pub get
flutter pub add universal_io
flutter pub run flutter_launcher_icons   # بعد إصلاح web: فى pubspec.yaml
flutter analyze
flutter test
flutter build web --release
firebase target:apply hosting <target-name> <new-site-id>
firebase deploy --only hosting:<target-name>
```

## 12. المخاطر المتبقية (موثّقة، بلا حل مطروح ضمن هذه المرحلة)

- **أمان التخزين على الويب**: `flutter_secure_storage` يعتمد على IndexedDB على الويب بدل Keychain/Keystore. لا يوجد فى هذه المرحلة تدقيق أمني منفصل لهذا الفرق؛ يُوصى به كبند مستقل قبل معالجة بيانات مرضى حقيقية بحجم كبير عبر الويب.
- **تعرض النموذج العام لحجز/دفع بلا حواجز المتجر**: احتمالية استخدام آلي (Bots) أعلى من نسخة المتجر؛ App Check (القسم 6) يخفف هذا لكن لا يُلغيه بالكامل.
- **دَين اختبار**: فروع `kIsWeb` الجديدة (القسم 5) غير مغطاة بالـ139 اختبارًا الحالية تلقائيًا؛ لا تُضاف اختبارات جديدة ضمن نطاق هذه المواصفة (يمكن إضافتها كبند منفصل عند كتابة خطة التنفيذ إن رغب المستخدم).
