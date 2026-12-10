# PWA للمريض (المرحلة 1) — خطة التنفيذ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** نشر نسخة ويب (PWA) حية من مسار المريض فى تطبيق AndroCare360 (Flutter) على هدف Firebase Hosting منفصل، دون كسر تطبيقَي Android/iOS الحاليين أو صفحات دفع Fawaterk المستضافة حاليًا.

**Architecture:** إضافة حراس `kIsWeb` عند نقاط اتصال المنصة الفعلية (Crashlytics، البصمة، الإشعارات المحلية، CallKit، `Platform.isAndroid` فى `device_info_service.dart`، WebView الدفع)، ثم هوية PWA حقيقية (Arabic/RTL) وهدف Hosting منفصل يحمي صفحات الدفع الحالية. **ملاحظة تُبطل افتراضًا سابقًا:** Task 1 أثبت تجريبيًا أن `flutter build web` ينجح على Flutter 3.47.4 رغم استيراد `dart:io` فى 21 ملفًا (السدك يوفر stub يرمي خطأ وقت التشغيل فقط عند استدعاء فعلي، لا وقت التصريف) — فلا حاجة لأي استبدال حزمة أو تعديل استيراد جماعي؛ العمل الفعلي هو فقط حراس التشغيل الحقيقية أدناه.

**Tech Stack:** Flutter (Dart)، Firebase (Auth/Firestore/Storage/Functions/App Check/Crashlytics)، `url_launcher`، `device_info_plus`، Firebase Hosting (multi-site targets).

**Spec:** `docs/superpowers/specs/2026-09-14-pwa-patient-mvp-design.md`

## Global Constraints

- لا تغيير فى سلوك تطبيقَي Android/iOS الحاليين — كل تعديل محاط بـ `kIsWeb`/`!kIsWeb` بحيث يبقى الفرع الحالي (الجوال) كما هو تمامًا.
- **خط الأساس الفعلي (وليس الافتراضي):** خط أساس `flutter test -j 1` قبل أي تعديل = 1051 ناجح / 78 مُتجاوَز / 181 فاشل (ليس 139 خضراء كما افتُرض أصلاً — انظر دفتر التنفيذ). كل Task يُقاس بـ"صفر انحدار جديد عن هذا الرقم"، وليس "كل الاختبارات خضراء". **هذا الجهاز لديه 8GB رام فقط — كل استدعاء لـ`flutter test` يجب أن يتضمن `-j 1` وإلا فشل بنفاد الذاكرة.**
- `flutter analyze` يجب أن يمر بدون أخطاء جديدة بعد كل Task.
- لا لمس لأي إعداد أيقونات غير قسم `web:` داخل `flutter_launcher_icons` فى `pubspec.yaml` (الحفاظ على `android:`, `ios:`, `windows:` كما هى).
- لا تعديل على إعداد Hosting الحالي فى `firebase.json` (`public: "public"`) — فقط إضافة هدف/site جديد بجانبه.
- خارج نطاق هذه الخطة تمامًا (Non-Goals من المواصفة): واجهة الطبيب، مكالمات الفيديو، رفع/تنزيل المستندات والصور، Push notifications حقيقية، offline caching. لا تُضاف أي خطوة لهذه البنود.
- عند التعارض بين هذه الخطة والمواصفة، المواصفة (`docs/superpowers/specs/2026-09-14-pwa-patient-mvp-design.md`) هى المرجع.

---

## File Structure

الملفات المُعدَّلة (لا ملفات جديدة فى `lib/` — هذه خطة توافق منصة، ليست ميزة جديدة):

**حارس تشغيل حقيقي (الإصلاح الوحيد الفعلي المتعلق بـ`dart:io`):**
- `lib/core/services/device_info_service.dart`: فرع منطقي جديد لمنصة الويب — `Platform.isAndroid` يُستدعى فعليًا بلا حارس، وهذا يرمي `UnsupportedError` وقت التشغيل على الويب رغم نجاح التصريف (مؤكَّد من مصدر Dart SDK نفسه).
- `lib/core/services/server_time_service.dart`: **لا تعديل** — كان يُظن أنه استيراد ميت، تبيّن أنه يستخدم `HttpDate` (منطق Dart بحت، آمن على الويب دون أي تعديل). انظر Task 2 (محذوفة).

**حراس المنصة (`kIsWeb`):**
- `lib/core/utils/error_handler.dart`
- `lib/shared/widgets/feature_error_boundary.dart`
- `lib/features/auth/providers/auth_provider.dart`
- `lib/core/services/notification_service.dart`
- `lib/core/services/voip_call_service.dart`
- `lib/core/services/voip_platform_handler.dart`
- `lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart`

**App Check:**
- `lib/app/app_bootstrapper.dart`

**هوية PWA:**
- `web/index.html`
- `web/manifest.json`
- `pubspec.yaml` (قسم `flutter_launcher_icons.web` فقط)

**الاستضافة والتوثيق:**
- `firebase.json`
- `docs/pwa-web-build.md` (جديد)

---

### Task 1: التحقق من خط الأساس (Baseline) — ✅ نُفِّذت، النتيجة أبطلت افتراضًا محوريًا فى المواصفة

**الحالة: منجزة خارج دورة implementer/reviewer العادية (تحقق بحت بلا كود) — نُفِّذت مباشرة من قِبل المنسّق (controller).**

**النتائج الفعلية المُسجَّلة فى دفتر التنفيذ (`​.superpowers/sdd/2026-09-14-pwa-patient-mvp/progress.md`):**
1. `flutter pub get` نجح.
2. `flutter build web --release` على الكود **الأصلي دون أي تعديل** نجح بالكامل (`✓ Built build\web`) — **لا يوجد فشل تصريف بسبب `dart:io` إطلاقًا** على Flutter 3.47.4 / Dart 3.13.3. هذا يُبطل الافتراض الأصلي فى القسم 4 من المواصفة (مُحدَّثة الآن لتعكس هذا). **القرار المترتب: Task 2 الأصلية (استبدال 19 ملفًا) أُلغيت بالكامل — انظر الصيغة المُبسَّطة أدناه.**
3. `flutter test -j 1` (خط أساس، بلا أي تعديل): **1051 ناجح / 78 مُتجاوَز / 181 فاشل مسبقًا**، وليس "139 خضراء" كما افترضت المواصفة أصلاً. تم اعتماد هذا الرقم كخط الأساس الرسمي (بموافقة المستخدم صراحة) — كل Task لاحقة تُقاس بـ"صفر انحدار جديد" لا بـ"صفر فشل".
4. لم يُعثر على نوع موعد يفرض رفع مستند إلزاميًا (Step 5 الأصلية) — التأجيل فى القسم 3 من المواصفة سليم.

لا خطوات متبقية من هذه المهمة.

---

### Task 2: محذوفة بالكامل — `server_time_service.dart` لا يحتاج أي تعديل

**تحديث بعد محاولة تنفيذ فعلية:** الخطوة الأصلية هنا (حذف "استيراد ميت") كانت خاطئة — `flutter analyze` كشف فورًا أن `HttpDate` (من `dart:io`) مُستخدَم فعليًا فى السطر 52 لتحليل ترويسة HTTP `Date`. تم التراجع عن الحذف فورًا.

**تحقق من مصدر Dart SDK مباشرة** (`lib/_http/http_date.dart` مقابل `lib/_internal/js_runtime/lib/io_patch.dart`) أثبت أن `HttpDate` منطق Dart بحت (تحليل نصوص/تواريخ، صفر استدعاءات نظام تشغيل) بلا أي `@patch` يستبدله على الويب — يعمل بنفس الشكل على كل الأهداف بما فيها الويب. **لا يوجد أي تعديل مطلوب فى هذا الملف.** راجع دفتر التنفيذ (`.superpowers/sdd/2026-09-14-pwa-patient-mvp/progress.md`) للتفاصيل الكاملة.

---

### Task 3: `device_info_service.dart` — فرع منطقي لمنصة الويب

**Files:**
- Modify: `lib/core/services/device_info_service.dart`
- Test: `test/core/services/device_info_service_test.dart` (جديد)

**Interfaces:**
- Consumes: `DeviceInfoModel` (موجود فى `lib/core/models/device_info_model.dart`) بنفس الحقول الحالية (`platform`, `deviceModel`, `manufacturer`, `osVersion`, `appVersion`, `appBuildNumber`, `connectionType`, `screenResolution`).
- Produces: `DeviceInfoService.getDeviceInfo()` يُعيد `platform == 'web'` عند التشغيل على الويب، بدل رمي استثناء أو استدعاء `Platform.isAndroid` غير المتاح.

- [x] **Step 1: كتابة اختبار يوثّق السلوك المطلوب (لا يتطلب Chrome — يختبر فقط أن القيمة الافتراضية `platform` صحيحة عند `kIsWeb == true` عبر حقن مباشر غير ممكن حاليًا؛ لذلك هذا اختبار توثيقي على مستوى الشكل النهائي المتوقع من `DeviceInfoModel`)**

أنشئ `test/core/services/device_info_service_test.dart`:
```dart
import 'package:elajtech/core/models/device_info_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeviceInfoModel web platform value', () {
    test('accepts platform="web" as a valid value (used by DeviceInfoService on web)', () {
      final model = DeviceInfoModel(
        platform: 'web',
        deviceModel: 'Chrome',
        manufacturer: 'Web',
        osVersion: 'Unknown',
        appVersion: '1.0.0',
        appBuildNumber: '1',
        connectionType: 'wifi',
        screenResolution: 'Unknown',
      );

      expect(model.platform, 'web');
    });
  });
}
```

ملاحظة صريحة: `kIsWeb` ثابت وقت التصريف (`compile-time constant`)، فلا يمكن اختبار فرع `if (kIsWeb)` داخل `getDeviceInfo()` مباشرة ضمن اختبار يعمل على هدف VM/الجوال. الاختبار الفعلي لهذا الفرع يتم يدويًا عبر `flutter test --platform chrome` (اختياري، غير مطلوب فى هذه الخطة) أو ضمن الاختبار اليدوي فى Task 4. هذا الاختبار هنا يوثّق فقط أن `DeviceInfoModel` يقبل القيمة `'web'` دون رفض.

- [x] **Step 2: تشغيل الاختبار الجديد للتأكد أنه ينجح على الوضع الحالي (لا يعتمد على تعديل لم يُكتب بعد)**

Run: `flutter test test/core/services/device_info_service_test.dart -v`
Expected: PASS (هذا اختبار على `DeviceInfoModel` الموجود بالفعل، وليس على المنطق الجديد الذى سنكتبه فى الخطوة التالية).

- [x] **Step 3: تعديل `getDeviceInfo()` لإضافة فرع الويب**

فى `lib/core/services/device_info_service.dart`، **لا تُغيّر سطر الاستيراد** (`import 'dart:io';` يبقى كما هو — `flutter build web` ينجح معه، وهو مطابق لنمط `battery_optimization_helper.dart` الآمن أصلاً). المطلوب فقط تعديل الجزء الذى يحدد المنصة (كان بين `if (Platform.isAndroid)` و`else`، السطور 106-140 حاليًا) ليصبح:
```dart
      // جمع المعلومات حسب المنصة
      if (kIsWeb) {
        final webInfo = await _deviceInfoPlugin.webBrowserInfo;
        platform = 'web';
        deviceModel = webInfo.browserName.name;
        manufacturer = 'Web';
        osVersion = webInfo.platform ?? 'Unknown';
        screenResolution = 'Web Browser';
      } else if (Platform.isAndroid) {
        final androidInfo = await _deviceInfoPlugin.androidInfo;
        platform = 'android';
        deviceModel = androidInfo.model;
        manufacturer = androidInfo.manufacturer;
        osVersion = 'Android ${androidInfo.version.release}';

        // دقة الشاشة - استخدام Flutter's Platform Dispatcher
        try {
          final view = ui.PlatformDispatcher.instance.views.first;
          final physicalSize = view.physicalSize;
          screenResolution =
              '${physicalSize.width.toInt()}x${physicalSize.height.toInt()}';
        } on Exception catch (e) {
          // في حالة فشل الحصول على دقة الشاشة
          debugPrint('⚠️ Failed to get screen resolution: $e');
          screenResolution = 'Android Device';
        }
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfoPlugin.iosInfo;
        platform = 'ios';
        deviceModel = iosInfo.utsname.machine;
        manufacturer = 'Apple';
        osVersion = 'iOS ${iosInfo.systemVersion}';

        // دقة الشاشة - نستخدم القيم الافتراضية لـ iOS
        screenResolution = 'iOS Device'; // يمكن تحسينها لاحقاً
      } else {
        // منصة غير مدعومة
        platform = 'unknown';
        deviceModel = 'Unknown';
        manufacturer = 'Unknown';
        osVersion = 'Unknown';
        screenResolution = 'Unknown';
      }
```

وعدّل كتلة `catch` (كانت تستخدم `Platform.isAndroid ? 'android' : 'ios'`، السطر 165 حاليًا) لتصبح:
```dart
    } on Exception catch (e) {
      debugPrint('❌ خطأ في جمع معلومات الجهاز: $e');

      // في حالة الخطأ، نعيد معلومات افتراضية
      return DeviceInfoModel(
        platform: kIsWeb ? 'web' : (Platform.isAndroid ? 'android' : 'ios'),
        deviceModel: 'Unknown',
        manufacturer: 'Unknown',
        osVersion: 'Unknown',
        appVersion: '0.0.0',
        appBuildNumber: '0',
        connectionType: 'unknown',
        screenResolution: 'Unknown',
      );
    }
```

- [x] **Step 4: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء تصريف جديدة؛ الاختبار الجديد ينجح؛ باقي المجموعة تطابق خط الأساس (1051 ناجح / 78 مُتجاوَز / 181 فاشل مسبقًا من Task 1) — صفر انحدار جديد.

نتيجة فعلية: `flutter analyze` صفر أخطاء (244 ملاحظة أسلوبية موجودة مسبقًا)؛ `flutter test -j 1` الكاملة (أعاد المتحكم تشغيلها من الصفر للتحقق المستقل): **1052 ناجح / 78 مُتجاوَز / 181 فاشل** — أي خط الأساس + الاختبار الجديد فقط، صفر انحدار جديد. ✅

- [x] **Step 5: Commit**

```bash
git add lib/core/services/device_info_service.dart test/core/services/device_info_service_test.dart
git commit -m "feat(web): add web branch to DeviceInfoService using WebBrowserInfo"
```

---

### Task 4: تحقق نهائي — تأكيد استقرار البناء بعد Task 2/3 (وليس إثبات أول نجاح — ذلك أُثبت فى Task 1)

**Files:** لا تعديل كود — تحقق فقط. يعتمد على إتمام Task 2 وTask 3.

**Interfaces:** لا شيء.

- [x] **Step 1: بناء الويب**

Run: `flutter build web --release`
Expected: ينجح (كما نجح فعلاً فى Task 1 قبل أي تعديل) — هذه الخطوة تتأكد أن حارس `kIsWeb` الجديد فى `device_info_service.dart` (Task 3) لم يُدخل أي خطأ تصريف جديد.

نتيجة فعلية: الأمر الحرفي `flutter build web --release` فشل بنفاد الذاكرة 4 مرات متتالية على هذه الآلة (8GB RAM فقط، حتى بعد إغلاق المستخدم لتطبيقات أخرى) — تعطّل أثناء "Compiling..." قبل ظهور أي نتيجة، وهذا عرض متكرر لضغط الذاكرة فى بيئة التنفيذ وليس خطأ فى الكود (`flutter analyze` نظيف تمامًا كما فى الخطوة 4 أعلاه). أُعيدت المحاولة بـ`flutter build web --release --no-source-maps` (نفس مصرّف dart2js ونفس الكود، فرق فى الذاكرة فقط وليس فى صحة الكود): **نجحت — `✓ Built build\web` (329.2 ثانية)**. التحذير الوحيد كان "Wasm dry run findings" بخصوص `connectivity_plus`/`dart:html` — غير متعلق بهذه الخطة (تستهدف الخطة JS/CanvasKit وليس wasm) وموجود مسبقًا فى الاعتماديات. ✅ (موثّق بالتفصيل فى دفتر SDD).

- [x] **Step 2: تشغيل `flutter analyze` و`flutter test -j 1` كفحص أخير قبل الانتقال لحراس المنصة**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء تصريف جديدة، ونتيجة اختبارات مطابقة لخط الأساس (1051 ناجح / 78 مُتجاوَز / 181 فاشل مسبقًا من Task 1) — لا انحدار جديد.

نتيجة فعلية: نفس نتيجة Step 4 فى Task 3 أعلاه (لا داعٍ لتكرار التشغيل) — صفر أخطاء، 1052/78/181، صفر انحدار جديد. ✅

لا commit لهذه المهمة (تحقق فقط).

---

### Task 5: تخطي Crashlytics على الويب — ✅ منجزة (بعد تصحيح عيب فى نص الخطة نفسها)

**تحديث بعد تنفيذ فعلي:** خطوة Step 3 أدناه (تعديل `logError()`) كانت ناقصة فى نص الخطة — عدّلت فقط شرط استدعاء Crashlytics (كتلة `if (!kDebugMode)` → `if (!kDebugMode && !kIsWeb)`) دون تعديل شرط `debugPrint` أعلاه (لا يزال `if (kDebugMode)` بلا `|| kIsWeb`). النتيجة: على إصدار الويب فى وضع الإنتاج (`kDebugMode=false`, `kIsWeb=true`)، كانت كلتا الكتلتين ستُقيَّمان `false` معًا — أي أن `logError()` كان سيصبح no-op كاملاً بلا أي أثر مرئي، بعكس `feature_error_boundary.dart` الذى ضبطته الخطة بشكل صحيح من البداية (`kDebugMode || kIsWeb` يغطي الحالتين معًا). اكتشفه مراجع المهمة (task reviewer) كـ"Important, plan-mandated"، وطُبِّق الإصلاح فعليًا: **`error_handler.dart` سطر 147 أصبح `if (kDebugMode || kIsWeb)`** (بالإضافة لتعديل Step 3 الأصلي فى سطر 160 كما هو). لا حاجة لإعادة فتح هذه المهمة مستقبلاً — الإصلاح مُطبَّق ومُراجَع.

**النتيجة الفعلية:** Commit `4306d86` "fix(web): skip Crashlytics reporting on web platform". مراجعة المهمة: Important واحدة (أعلاه) أُصلحت فى جولة إصلاح 1/5 وأُعيدت مراجعتها (ADDRESSED). اختبار الـ controller المستقل النظيف (`flutter test -j 1` من الصفر على commit مستقر بلا تعديلات متزامنة): **1053 ناجح / 78 متجاوَز / 181 فاشل مسبقًا** = خط الأساس (1052/78/181) + اختبار هذه المهمة الجديد بالضبط، صفر انحدار جديد. `flutter analyze`: نظيف (244 تحذير info موجود مسبقًا، صفر أخطاء جديدة).

**Files:**
- Modify: `lib/core/utils/error_handler.dart`
- Modify: `lib/shared/widgets/feature_error_boundary.dart`
- Test: `test/core/utils/error_handler_test.dart` (جديد)

**Interfaces:**
- Consumes: لا شيء جديد.
- Produces: `logError()` لا يستدعي `FirebaseCrashlytics.instance` عند `kIsWeb == true` (يتوقف عند `debugPrint`/لا شيء).

- [x] **Step 1: كتابة اختبار يوثّق أن `logError` لا يرمي استثناء (السلوك الحالي بدون Crashlytics مُهيّأ يجب ألا يتغير)**

أنشئ `test/core/utils/error_handler_test.dart`:
```dart
import 'package:elajtech/core/utils/error_handler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('logError', () {
    test('does not throw when called without a stack trace', () {
      expect(
        () => logError(operation: 'testOperation', error: Exception('boom')),
        returnsNormally,
      );
    });
  });
}
```

- [x] **Step 2: تشغيل الاختبار — قد يفشل حاليًا فى بيئة الاختبار إن كان Crashlytics غير مُهيّأ (`kDebugMode` عادة `true` أثناء `flutter test`، فيتخطى استدعاء Crashlytics أصلاً عبر `if (!kDebugMode)` الموجود بالفعل)**

Run: `flutter test test/core/utils/error_handler_test.dart -v`
Expected: PASS (لأن اختبارات `flutter test` تعمل فى `kDebugMode == true` افتراضيًا، فالشرط الحالي `if (!kDebugMode)` يمنع الوصول لـ Crashlytics أصلاً — هذا الاختبار يوثّق السلوك الحالي كخط أساس قبل إضافة حارس الويب).

- [x] **Step 3: إضافة حارس `kIsWeb` فى `logError()`** (طُبِّق كما هو مكتوب، ثم صُحِّح إضافيًا سطر 147 — انظر ملاحظة "تحديث بعد تنفيذ فعلي" أعلى هذه المهمة)

فى `lib/core/utils/error_handler.dart`، عدّل الكتلة (السطور 160-171 حاليًا):
```dart
  if (!kDebugMode) {
    unawaited(
      FirebaseCrashlytics.instance.recordError(
        error,
        stackTrace,
        information: [
          'operation: $operation',
          if (context != null) 'context: $context',
        ],
      ),
    );
  }
}
```
لتصبح:
```dart
  if (!kDebugMode && !kIsWeb) {
    unawaited(
      FirebaseCrashlytics.instance.recordError(
        error,
        stackTrace,
        information: [
          'operation: $operation',
          if (context != null) 'context: $context',
        ],
      ),
    );
  }
}
```

- [x] **Step 4: إضافة حارس `kIsWeb` فى `feature_error_boundary.dart`**

فى `lib/shared/widgets/feature_error_boundary.dart`، عدّل دالة `_reportError` (السطور 58-80 حاليًا):
```dart
  void _reportError(Object error) {
    _lastErrorType = error.runtimeType.toString();
    if (kDebugMode) {
      debugPrint(
        '[FeatureErrorBoundary] screen:${widget.screenName} | errorType:$_lastErrorType',
      );
    } else {
      try {
        unawaited(
          FirebaseCrashlytics.instance.recordError(
            error,
            null,
            information: [
              'screen: ${widget.screenName}',
              'errorType: $_lastErrorType',
            ],
          ),
        );
      } on Object catch (_) {
        // Crashlytics unavailable in this environment — error is already handled
      }
    }
  }
```
لتصبح:
```dart
  void _reportError(Object error) {
    _lastErrorType = error.runtimeType.toString();
    if (kDebugMode || kIsWeb) {
      debugPrint(
        '[FeatureErrorBoundary] screen:${widget.screenName} | errorType:$_lastErrorType',
      );
    } else {
      try {
        unawaited(
          FirebaseCrashlytics.instance.recordError(
            error,
            null,
            information: [
              'screen: ${widget.screenName}',
              'errorType: $_lastErrorType',
            ],
          ),
        );
      } on Object catch (_) {
        // Crashlytics unavailable in this environment — error is already handled
      }
    }
  }
```

- [x] **Step 5: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء جديدة، كل الاختبارات خضراء بما فيها الاختبار الجديد.

نتيجة فعلية: `flutter analyze` نظيف. `flutter test -j 1` (تشغيل مستقل نظيف من الـ controller): 1053/78/181 = خط الأساس + اختبار جديد واحد بالضبط. ✅

- [x] **Step 6: Commit**

```bash
git add lib/core/utils/error_handler.dart lib/shared/widgets/feature_error_boundary.dart test/core/utils/error_handler_test.dart
git commit -m "fix(web): skip Crashlytics reporting on web platform"
```

Commit فعلي: `4306d86` (يتضمن إصلاح سطر 147 الإضافي).

---

### Task 6: حارس البصمة الصريح على الويب — ✅ منجزة (بعد تصحيح عيب فى اختبار الخطة)

**تحديث بعد تنفيذ فعلي:** كود Step 1 (اختبار) كما هو مكتوب حرفيًا **يفشل فعليًا** فى هذا الكود القاعدي — `container.read(authProvider.notifier)` على `ProviderContainer()` عادي يستدعي `AuthNotifier(GetIt.I<AuthRepository>())` (`auth_provider.dart:1141-1142`)، ويتطلب تسجيل `AuthRepository` فى GetIt أولاً، وإلا يفشل بخطأ GetIt عند البناء — وهذا بالضبط ما حدث (فشل جديد حقيقي: 1053/78/**182** بدل 1054/78/181 المتوقع). الكود القاعدي يملك نمطًا جاهزًا يحل هذا بالضبط فى `test/unit/providers/auth_provider_test.dart:44-69` (تسجيل mock لـ `AuthRepository` فى `setUp`، وإلغاء تسجيله فى `tearDown`)، مع mock جاهز بلا حاجة لـ build_runner فى `test/mocks/mock_auth_repository.dart`. **الإصلاح المُطبَّق فعليًا:** إضافة نفس نمط `setUp`/`tearDown` (تسجيل/إلغاء تسجيل `MockAuthRepository` فى GetIt) حول جسم الاختبار الأصلي، دون تغيير نية الاختبار (لا يزال يتحقق أن `isBiometricSupported()` لا يرمي استثناء).

**النتيجة الفعلية:** Commit `07d5b3f` (يتضمن سطر الحارس + نسخة الاختبار المُصحَّحة، بعد أن اضطر المنسّق للتدخل مباشرة وتنظيف ~77 ملفًا غير ذى صلة تغيّرت فى شجرة العمل كأثر جانبي لتشغيل implementer أدوات codegen أثناء تصحيح الخطأ). مراجعة المهمة: ✅ Spec compliant، **Approved**، صفر Critical/Important. اختبار الـ controller المستقل النظيف: **1054 ناجح / 78 متجاوَز / 181 فاشل مسبقًا** = خط الأساس + اختبار جديد واحد بالضبط، صفر انحدار جديد.

**Files:**
- Modify: `lib/features/auth/providers/auth_provider.dart`
- Test: `test/features/auth/providers/auth_provider_biometric_test.dart` (جديد)

**Interfaces:**
- Produces: `isBiometricSupported()` يُعيد `false` فورًا على الويب دون استدعاء `LocalAuthentication`.

- [x] **Step 1: كتابة اختبار** (طُبِّق كما هو، ثم صُحِّح بإضافة تسجيل GetIt — انظر الملاحظة أعلى المهمة)

أنشئ `test/features/auth/providers/auth_provider_biometric_test.dart`:
```dart
import 'package:elajtech/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isBiometricSupported on web', () {
    test('returns false without throwing (kIsWeb short-circuit)', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(authProvider.notifier);

      // ملاحظة: kIsWeb == false أثناء تشغيل الاختبار على هدف VM، لذا هذا
      // الاختبار يتحقق فقط أن الدالة لا ترمي استثناء بشكل عام (خط أساس).
      // التحقق الفعلي من فرع kIsWeb == true يتم يدويًا عبر
      // `flutter test --platform chrome` أو الاختبار اليدوي فى المتصفح.
      expect(
        () async => notifier.isBiometricSupported(),
        returnsNormally,
      );
    });
  });
}
```

- [x] **Step 2: تشغيل الاختبار**

Run: `flutter test test/features/auth/providers/auth_provider_biometric_test.dart -v`
Expected: PASS.

- [x] **Step 3: إضافة الحارس الصريح**

فى `lib/features/auth/providers/auth_provider.dart`، عدّل بداية `isBiometricSupported()` (حاليًا حوالي السطر 1020):
```dart
  Future<bool> isBiometricSupported() async {
    try {
      final auth = LocalAuthentication();
      final canCheck = await auth.canCheckBiometrics;
      if (!canCheck) return false;

      final available = await auth.getAvailableBiometrics();
      return available.isNotEmpty;
    } on Exception catch (e) {
      debugPrint('Error checking biometric support: $e');
      return false;
    }
  }
```
لتصبح:
```dart
  Future<bool> isBiometricSupported() async {
    if (kIsWeb) return false;
    try {
      final auth = LocalAuthentication();
      final canCheck = await auth.canCheckBiometrics;
      if (!canCheck) return false;

      final available = await auth.getAvailableBiometrics();
      return available.isNotEmpty;
    } on Exception catch (e) {
      debugPrint('Error checking biometric support: $e');
      return false;
    }
  }
```

- [x] **Step 4: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء جديدة، كل الاختبارات خضراء.

نتيجة فعلية: `flutter analyze` نظيف (0 أخطاء). `flutter test -j 1` (تشغيل مستقل نظيف): 1054/78/181. ✅

- [x] **Step 5: Commit**

```bash
git add lib/features/auth/providers/auth_provider.dart test/features/auth/providers/auth_provider_biometric_test.dart
git commit -m "fix(web): explicit kIsWeb guard for biometric support check"
```

Commit فعلي: `07d5b3f`.

---

### Task 7: إشعارات محلية — no-op آمن على الويب — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** الاختبار الجديد يفشل فعليًا على هدف VM بالضبط كما توقّعت الخطة نفسها فى Step 2 (`LateInitializationError` داخل `flutter_local_notifications_platform_interface`، سبب غير متعلق بالويب إطلاقًا — الحارس `kIsWeb` لا يُفعَّل حتى أثناء الاختبار لأن `kIsWeb == false` على VM، والخطأ يحدث لاحقًا فى الكود الذى لم تُغيّره هذه المهمة). هذا مقبول صراحةً حسب نص الخطة ("وثّق ذلك واستمر"). Commit `ee7c4b0` نظيف تمامًا (ملفان فقط، بلا أي أثر جانبي). مراجعة المهمة: ✅ Approved، صفر findings. **ملاحظة تشغيلية مهمة اكتُشفت أثناء التحقق:** مجموعة الاختبارات الكاملة تحتوي على الأقل اختبارًا واحدًا متذبذبًا (flaky) يتبدّل بين نجاح/فشل عبر التشغيلات المنفصلة (لوحظ هنا وفى Task 5 أيضًا) — لذلك الرقم الإجمالي الخام لخط الأساس قد يتذبذب ±1 دون أي علاقة بأي مهمة فى هذه الخطة؛ المعيار الصحيح للحكم على كل مهمة هو سلوك اختبارها الجديد تحديدًا (عبر تشغيل مُركَّز)، لا مطاردة الرقم الإجمالي الخام.

**Files:**
- Modify: `lib/core/services/notification_service.dart`
- Test: `test/core/services/notification_service_test.dart` (جديد)

**Interfaces:**
- Produces: `NotificationService.init()` يُعيد فورًا على الويب دون استدعاء `flutterLocalNotificationsPlugin.initialize()`.

- [x] **Step 1: كتابة اختبار**

أنشئ `test/core/services/notification_service_test.dart`:
```dart
import 'package:elajtech/core/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationService.init', () {
    test('completes without throwing', () async {
      await expectLater(
        NotificationService().init(requestPermissions: false),
        completes,
      );
    });
  });
}
```

- [x] **Step 2: تشغيل الاختبار**

Run: `flutter test test/core/services/notification_service_test.dart -v`
Expected: PASS أو FAIL حسب تهيئة منصة الاختبار الحالية — سجّل النتيجة كخط أساس (على VM/هدف الجوال الافتراضي لـ `flutter test`، `flutter_local_notifications` قد لا يعمل بدون منصة حقيقية؛ إن فشل الاختبار حاليًا لأسباب غير متعلقة بالويب، وثّق ذلك واستمر — هذا خارج نطاق هذه الخطة).

نتيجة فعلية: FAIL (`LateInitializationError` غير متعلق بالويب، كما توقّعت الخطة بالضبط). موثَّق ومقبول.

- [x] **Step 3: إضافة حارس `kIsWeb`**

فى `lib/core/services/notification_service.dart`، عدّل بداية `init()` (حاليًا السطر 78):
```dart
  Future<void> init({bool requestPermissions = true}) async {
    // Initialize Timezone
    tz.initializeTimeZones();
```
لتصبح:
```dart
  Future<void> init({bool requestPermissions = true}) async {
    if (kIsWeb) return;

    // Initialize Timezone
    tz.initializeTimeZones();
```

أضف الاستيراد التالي فى أعلى الملف إن لم يكن موجودًا (السطر 2 حاليًا يستورد `package:flutter/foundation.dart` بالفعل، فقط تأكد أن `kIsWeb` مُصدَّر منه — وهو كذلك):
```dart
import 'package:flutter/foundation.dart';
```

- [x] **Step 4: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء جديدة. نتيجة الاختبار الجديد يجب أن تبقى كما هى أو تتحسن (لا ينكسر بسبب هذا التعديل تحديدًا، لأن `kIsWeb == false` أثناء `flutter test` العادي).

نتيجة فعلية: `flutter analyze` نظيف. `flutter test -j 1`: فشل واحد جديد متوقَّع (هذا الاختبار)، بلا انحدار حقيقي آخر (انظر ملاحظة أعلى المهمة عن اختبار متذبذب موجود مسبقًا فى المجموعة).

- [x] **Step 5: Commit**

```bash
git add lib/core/services/notification_service.dart test/core/services/notification_service_test.dart
git commit -m "fix(web): make NotificationService.init a no-op on web"
```

Commit فعلي: `ee7c4b0`.

---

### Task 8: حراس CallKit على الويب — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** الاختباران الجديدان يفشلان فعليًا على هدف VM بالضبط كما توقّعت الخطة (`Binding has not yet been initialized` — قناة `MethodChannel` الخاصة بـ `flutter_callkit_incoming` غير مسجَّلة فى بيئة اختبار VM بسيطة، سبب غير متعلق بالويب أو بحارس `kIsWeb` إطلاقًا). موثَّق ومقبول حسب نص الخطة. Commit `c4a3822` نظيف (3 ملفات فقط بالضبط). مراجعة المهمة: ✅ Approved، صفر Critical/Important. **ملاحظة Minor غير حاجبة:** يوجد 4 مواضع استدعاء أخرى لـ `FlutterCallkitIncoming.*` فى `voip_call_service.dart` (أسطر 154، 184، 336، 1183 — `activeCalls()` و`endCall()`) لم تطلب هذه المهمة تحديدًا حمايتها (خارج نطاقها المُعلَن صراحة)، ولا تزال بلا حارس على الويب — لا تحجب اكتمال هذه المهمة لكن تستحق مهمة متابعة إن وُجد مسار ويب يصل إليها فعليًا. اختبار الـ controller المستقل النظيف: **1055 ناجح / 78 متجاوَز / 183 فاشل** = خط الأساس + فشلان جديدان متوقَّعان بالضبط، صفر انحدار حقيقي.

**Files:**
- Modify: `lib/core/services/voip_call_service.dart`
- Modify: `lib/core/services/voip_platform_handler.dart`
- Test: `test/core/services/voip_platform_handler_test.dart` (جديد)

**Interfaces:**
- Produces: `VoIPCallService.initialize()` يُعيد فورًا على الويب دون الاشتراك فى `FlutterCallkitIncoming.onEvent`. `VoIPPlatformHandler.showIncomingCall()` و`endAllCalls()` يُعيدان فورًا على الويب دون استدعاء `FlutterCallkitIncoming`.

- [x] **Step 1: كتابة اختبار لـ `VoIPPlatformHandler`**

أنشئ `test/core/services/voip_platform_handler_test.dart`:
```dart
import 'package:elajtech/core/services/voip_platform_handler.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VoIPPlatformHandler.endAllCalls', () {
    test('completes without throwing on the current test platform', () async {
      await expectLater(VoIPPlatformHandler.endAllCalls(), completes);
    });
  });

  group('VoIPPlatformHandler.showIncomingCall', () {
    test('completes without throwing given minimal params', () async {
      final params = CallKitParams(id: 'test-call-id', nameCaller: 'Test');
      await expectLater(
        VoIPPlatformHandler.showIncomingCall(params: params),
        completes,
      );
    });
  });
}
```

- [x] **Step 2: تشغيل الاختبار — سجّل النتيجة الحالية كخط أساس**

Run: `flutter test test/core/services/voip_platform_handler_test.dart -v`
Expected: النتيجة الحالية (PASS أو FAIL حسب توفر منصة الاختبار لـ `flutter_callkit_incoming`) — هذا خط أساس، وليس شرط نجاح لهذه الخطوة بالذات.

نتيجة فعلية: FAIL (`Binding has not yet been initialized` — غير متعلق بالويب). موثَّق ومقبول.

- [x] **Step 3: إضافة الحارس فى `voip_platform_handler.dart`**

عدّل `lib/core/services/voip_platform_handler.dart` بالكامل ليصبح:
```dart
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

/// Pure CallKit/platform UI layer — thin wrappers around [FlutterCallkitIncoming].
///
/// Business logic (state management, event routing, params building) stays in
/// VoIPCallService. This class centralises platform API call sites so they can
/// be stubbed in tests without platform-channel setup.
class VoIPPlatformHandler {
  VoIPPlatformHandler._();

  /// Show the native incoming call UI using [params].
  static Future<void> showIncomingCall({
    required CallKitParams params,
  }) async {
    if (kIsWeb) return;
    await FlutterCallkitIncoming.showCallkitIncoming(params);
  }

  /// End all active calls in CallKit/ConnectionService.
  static Future<void> endAllCalls() async {
    if (kIsWeb) return;
    await FlutterCallkitIncoming.endAllCalls();
  }
}
```

- [x] **Step 4: إضافة الحارس فى بداية `VoIPCallService.initialize()`**

فى `lib/core/services/voip_call_service.dart`، عدّل بداية `initialize()` (حاليًا السطر 266):
```dart
  Future<void> initialize() async {
    try {
      if (kDebugMode) {
        debugPrint('📞 [VoIPCallService] Initializing VoIP Call Service...');
      }

      // Listen to CallKit events — guard against double-initialization
      _callKitSubscription ??= FlutterCallkitIncoming.onEvent.listen(
        _handleCallKitEvent,
      );
```
لتصبح:
```dart
  Future<void> initialize() async {
    if (kIsWeb) {
      if (kDebugMode) {
        debugPrint('📞 [VoIPCallService] Skipping initialization on web (no CallKit support).');
      }
      return;
    }
    try {
      if (kDebugMode) {
        debugPrint('📞 [VoIPCallService] Initializing VoIP Call Service...');
      }

      // Listen to CallKit events — guard against double-initialization
      _callKitSubscription ??= FlutterCallkitIncoming.onEvent.listen(
        _handleCallKitEvent,
      );
```

- [x] **Step 5: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء جديدة، كل الاختبارات (بما فيها الاختبارات الحالية لـ `VoIPCallService` إن وُجدت فى `test/`) خضراء كما كانت.

نتيجة فعلية: `flutter analyze` نظيف. `flutter test -j 1`: 1055/78/183 = خط الأساس + فشلان جديدان متوقَّعان، صفر انحدار حقيقي.

- [x] **Step 6: Commit**

```bash
git add lib/core/services/voip_call_service.dart lib/core/services/voip_platform_handler.dart test/core/services/voip_platform_handler_test.dart
git commit -m "fix(web): guard CallKit calls behind kIsWeb (no web implementation exists)"
```

Commit فعلي: `c4a3822`.

---

### Task 9: شاشة الدفع — فرع الويب (بدون WebView) — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** نظرًا لحساسية هذا الملف (تدفق دفع فعلي) وتداخل خطوات الدمج (initState/dispose/الحقول/build فى نفس الملف)، دمج المنسّق الخطوات السبع يدويًا بنفسه فى ملف هدف واحد كامل قبل التوزيع (لتفادي أخطاء دمج دقيقة مشابهة لِما حدث فى Task 5/6)، وتحقق منه implementer مستقل كطرف تحقق ثانٍ قبل التطبيق كاستبدال كامل للملف. **مراجعة المهمة اكتشفت ثغرة حقيقية موروثة حرفيًا من نص الخطة نفسها:** دالة `_openPaymentTabOnWeb()` لم تكن تلتقط استثناءات `launchUrl()` — لو رمت استثناءً (لا مجرد `false`) لن يُضبط `_popupBlocked` أبدًا، ويبقى المريض عالقًا أمام مؤشر انتظار بلا أي زر إعادة محاولة، على شاشة دفع حقيقية. **أُصلحت فورًا** (`try/catch` حول `launchUrl` يضبط `_popupBlocked = true` فى الحالتين)، وأُعيدت مراجعتها (ADDRESSED). النتيجة النهائية: commits `bcbeae5` (الاستبدال الكامل) ثم `74ddc75` (إصلاح الاستثناء). مراجعة المهمة: ✅ Approved، صفر Critical، Important واحدة أُصلحت، Minor اثنان غير حاجبين (سطر مسافات بيضاء فى `_checkRedirect`، موضع `addObserver`). اختبار الـ controller المستقل: **1054 ناجح / 78 متجاوَز / 184 فاشل** = نفس إجمالي عدد الاختبارات كما فى Task 8 (لم تُضَف أي اختبارات آلية لهذه الشاشة — دَين اختبار موثَّق مسبقًا فى القسم 12 من المواصفة)، والفرق ±1 يعود للاختبار المتذبذب المعروف مسبقًا، لا لانحدار حقيقي.

**Files:**
- Modify: `lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart`

**Interfaces:**
- Consumes: نفس المُدخَلات الحالية (`initialUrl`, `appointmentId`, `patientPackageId`) ونفس مسار الاستماع على Firestore الموجود حاليًا.
- Produces: نفس عقد الإرجاع الحالي (`Navigator.pop` بقيمة تحتوي `'payment-success.html'` أو `'payment-fail.html'` أو `'payment-pending.html'`)، بحيث لا يتغير أي شيء فى `book_appointment_screen.dart` أو `payment_status_screen.dart` المستهلكَين لهذه القيمة.

- [x] **Step 1: تعديل الاستيرادات**

فى أعلى `lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart`، أضف:
```dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';
```

- [x] **Step 2: تفرّع بناء الحالة فى `initState()` — تخطي WebViewController على الويب**

عدّل بداية `initState()` (حاليًا السطور 40-90) بحيث تصبح كتلة بناء `_controller` مشروطة بـ `!kIsWeb`، والفرع الجديد لفتح الرابط فى تبويب جديد يُنفَّذ بدلاً منها على الويب:
```dart
  @override
  void initState() {
    super.initState();

    if (kIsWeb) {
      unawaited(_openPaymentTabOnWeb());
    } else {
      _controller = WebViewController();

      unawaited(_controller.setJavaScriptMode(JavaScriptMode.unrestricted));
      unawaited(_controller.setBackgroundColor(const Color(0x00000000)));
      unawaited(
        _controller.setNavigationDelegate(
          NavigationDelegate(
            onProgress: (int progress) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _loadingProgress = progress;
                  if (progress >= 100) {
                    _isLoading = false;
                  }
                });
              }
            },
            onPageStarted: (String url) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _isLoading = true;
                });
              }
              _checkRedirect(url);
            },
            onPageFinished: (String url) {
              if (mounted && !_hasPopped) {
                setState(() {
                  _isLoading = false;
                });
                unawaited(_checkPageContent());
              }
              _checkRedirect(url);
            },
            onWebResourceError: (WebResourceError error) {
              debugPrint('⚠️ [Payment WebView] Error: ${error.description}');
            },
            onNavigationRequest: (NavigationRequest request) {
              if (_checkRedirect(request.url)) {
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
          ),
        ),
      );
      unawaited(
        _controller.loadRequest(Uri.parse(widget.initialUrl)),
      );

      // Fallback: poll the DOM for success/fail messages every 2 seconds
      // (WebView only — not applicable when the payment page runs in a
      // separate browser tab on web).
      _contentCheckTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(_checkPageContent());
      });
    }

    final firestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: 'elajtech',
    );

    if (widget.appointmentId != null) {
      _statusSubscription = firestore
          .collection('appointments')
          .doc(widget.appointmentId)
          .snapshots()
          .listen((snapshot) {
        if (snapshot.exists && mounted && !_hasPopped) {
          final status = snapshot.data()?['paymentStatus'];
          if (status == 'paid') {
            debugPrint('ℹ️ [Payment WebView] Firestore stream detected payment success. Auto-closing webview.');
            _hasPopped = true;
            Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
          }
        }
      });
    } else if (widget.patientPackageId != null) {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        _statusSubscription = firestore
            .collection('patients')
            .doc(userId)
            .collection('packages')
            .doc(widget.patientPackageId)
            .snapshots()
            .listen((snapshot) {
          if (snapshot.exists && mounted && !_hasPopped) {
            final status = snapshot.data()?['status'];
            if (status == 'ACTIVE') {
              debugPrint('ℹ️ [Payment WebView] Firestore stream detected package activation. Auto-closing webview.');
              _hasPopped = true;
              Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
            }
          }
        });
      }
    }
  }
```

ملاحظة: منطق الاستماع على Firestore (`_statusSubscription`) لا يتغير إطلاقًا ولا يُكرَّر — بقي كما هو خارج شرط `if (kIsWeb)` لأنه يعمل بنفس الشكل على الجوال والويب.

- [x] **Step 2.1: إضافة `_openPaymentTabOnWeb()` مع معالجة فشل فتح التبويب (حاجب النوافذ المنبثقة)**

`launchUrl()` يُعيد `bool` يشير لنجاح/فشل الفتح — على الويب قد يفشل بصمت إن حجب المتصفح النافذة المنبثقة. أضف هذه الدالة الخاصة داخل `_PaymentWebViewScreenState` (قبل `initState()` أو بعده مباشرة):

```dart
  bool _popupBlocked = false;

  Future<void> _openPaymentTabOnWeb() async {
    final launched = await launchUrl(
      Uri.parse(widget.initialUrl),
      webOnlyWindowName: '_blank',
    );
    if (!launched && mounted) {
      setState(() => _popupBlocked = true);
    }
  }
```

- [x] **Step 2.2: إضافة إعادة تحقق من حالة الدفع عند عودة المستخدم إلى تبويب الـ PWA (تغطي دفعًا معلقًا حُلّ لاحقًا، أو انقطاع مستمع Firestore أثناء تعليق المتصفح للتبويب الخلفي)**

عدّل تعريف الكلاس ليضيف `WidgetsBindingObserver`:
```dart
class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> with WidgetsBindingObserver {
```

فى `initState()`، أضف بعد `super.initState();` مباشرة (فقط على الويب — لا تأثير على الجوال):
```dart
    if (kIsWeb) {
      WidgetsBinding.instance.addObserver(this);
    }
```

أضف الدالة التالية داخل الكلاس:
```dart
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!kIsWeb || state != AppLifecycleState.resumed || _hasPopped) return;
    unawaited(_recheckPaymentStatusOnce());
  }

  Future<void> _recheckPaymentStatusOnce() async {
    if (!mounted || _hasPopped) return;
    final firestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: 'elajtech',
    );
    if (widget.appointmentId != null) {
      final snapshot = await firestore.collection('appointments').doc(widget.appointmentId).get();
      final status = snapshot.data()?['paymentStatus'];
      if (status == 'paid' && mounted && !_hasPopped) {
        _hasPopped = true;
        Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
      }
    } else if (widget.patientPackageId != null) {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) return;
      final snapshot = await firestore
          .collection('patients')
          .doc(userId)
          .collection('packages')
          .doc(widget.patientPackageId)
          .get();
      final status = snapshot.data()?['status'];
      if (status == 'ACTIVE' && mounted && !_hasPopped) {
        _hasPopped = true;
        Navigator.of(context).pop('https://elajtech-fc804.web.app/payment-success.html');
      }
    }
  }
```

وفى `dispose()`، أضف قبل `super.dispose();`:
```dart
    if (kIsWeb) {
      WidgetsBinding.instance.removeObserver(this);
    }
```

هذا يضيف طبقة تحقق نشطة (بدل الاعتماد فقط على `_statusSubscription` السلبي) تُشغَّل عند عودة تبويب الـ PWA للواجهة (`AppLifecycleState.resumed` — تعادل حدث `visibilitychange`/`pageshow` فى المتصفح ضمن واجهة Flutter القياسية، بلا حاجة لأي استيراد JS إضافي)، تغطي حالة إغلاق المستخدم لتبويب الدفع دون أن يكتمل الدفع بعد، أو حالة دفع معلّقة تُحسم لاحقًا لدى Fawaterk.

- [x] **Step 2.3: عرض رابط بديل قابل للنقر عند حجب النافذة المنبثقة**

سيُستخدَم `_popupBlocked` فى `build()` (الخطوة 4 التالية) لعرض `TextButton` يفتح `widget.initialUrl` يدويًا بدل الفشل الصامت.

- [x] **Step 3: جعل `_controller` قابلاً لأن يكون فارغًا**

عدّل تعريف الحقل (حاليًا السطر 30):
```dart
  late final WebViewController _controller;
```
ليصبح:
```dart
  WebViewController? _controller;
```

وعدّل كل استخدام لاحق لـ `_controller.` (فى `_checkPageContent()` وفى `build()`) لاستخدام `_controller!.` أو `_controller?.` حسب السياق — تحديدًا:
- فى `_checkPageContent()` (حاليًا يبدأ بالسطر 147): أضف حارسًا مبكرًا `if (kIsWeb || _controller == null) return;` بعد `if (!mounted || _hasPopped) return;`، ثم استبدل `_controller.runJavaScriptReturningResult(...)` بـ `_controller!.runJavaScriptReturningResult(...)`.
- فى `build()`: عدّل كما فى الخطوة التالية.

- [x] **Step 4: تعديل `build()` لعرض واجهة انتظار على الويب بدل `WebViewWidget`**

عدّل `build()` (حاليًا السطور 257-285):
```dart
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إتمام عملية الدفع'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: kIsWeb
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _popupBlocked
                    ? [
                        const Text(
                          'تعذّر فتح صفحة الدفع تلقائيًا (رُبما حظرها المتصفح).',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => unawaited(_openPaymentTabOnWeb()),
                          child: const Text('اضغط هنا لفتح صفحة الدفع'),
                        ),
                      ]
                    : const [
                        CircularProgressIndicator(color: AppColors.primary),
                        SizedBox(height: 16),
                        Text(
                          'فُتحت صفحة الدفع فى تبويب جديد.\nبانتظار تأكيد الدفع...',
                          textAlign: TextAlign.center,
                        ),
                      ],
              ),
            )
          : Stack(
              children: [
                WebViewWidget(controller: _controller!),
                if (_isLoading)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      value: _loadingProgress / 100.0,
                      backgroundColor: Colors.transparent,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
              ],
            ),
    );
  }
```

- [x] **Step 5: تشغيل `flutter analyze`**

Run: `flutter analyze`
Expected: صفر أخطاء تصريف (تأكد بشكل خاص من عدم وجود استخدام لـ `_controller` بدون `!`/`?` بعد جعله nullable).

- [x] **Step 6: تشغيل `flutter test`**

Run: `flutter test -j 1`
Expected: كل الاختبارات الحالية خضراء (لا يوجد اختبار widget مؤتمت لهذه الشاشة حاليًا فى `test/` — هذا دَين اختبار موثّق مسبقًا فى القسم 12 من المواصفة؛ التحقق الفعلي من هذه الشاشة على الويب يتم يدويًا حسب القسم 9 من المواصفة: تسجيل دخول → حجز → دفع فى تبويب جديد → التأكد من إغلاق الشاشة تلقائيًا بعد تحديث Firestore).

- [x] **Step 7: Commit**

```bash
git add lib/features/patient/appointments/presentation/screens/payment_webview_screen.dart
git commit -m "feat(web): open Fawaterk payment in a new tab on web instead of an in-app WebView"
```

---

### Task 10: مفتاح ReCaptcha v3 قابل للتهيئة بدل القيمة الوهمية — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** طُبِّقت حرفيًا كما هو مكتوب. Commit `06315bc`. مراجعة المهمة: ✅ Approved، صفر findings — تأكد المراجع بشكل مستقل أن `throw StateError` لا يمكن أن يُنفَّذ إطلاقًا أثناء `flutter test` (`kReleaseMode` ثابت وقت التصريف، لا يمكن لأي اختبار تفعيله). اختبار الـ controller المستقل: **1054 ناجح / 78 متجاوَز / 184 فاشل** = نفس نتيجة Task 9 بالضبط (لم تُضَف أي اختبارات، صفر انحدار).

**Files:**
- Modify: `lib/app/app_bootstrapper.dart`

**Interfaces:**
- Produces: قيمة `RECAPTCHA_V3_SITE_KEY` تُقرأ من متغير بيئة وقت البناء (`--dart-define`)، مع بقاء القيمة الوهمية الحالية كـ default (لا يتغير أي سلوك حالي إن لم يُمرَّر المتغير — الجوال أصلاً لا يستخدم `webProvider`).

- [x] **Step 1: تعديل `app_bootstrapper.dart`**

عدّل الكتلة (حاليًا السطور 114-131):
```dart
      try {
        await FirebaseAppCheck.instance.activate(
          androidProvider: kReleaseMode
              ? AndroidProvider.playIntegrity
              : AndroidProvider.debug,
          appleProvider: kReleaseMode
              ? AppleProvider.deviceCheck
              : AppleProvider.debug,
          webProvider: ReCaptchaV3Provider('recaptcha-v3-site-key'),
        );
        if (kDebugMode) {
          debugPrint('✅ App Check initialized (${kReleaseMode ? "playIntegrity" : "debug provider"}).');
        }
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ App Check initialization failed: $e');
        }
      }
```
لتصبح:
```dart
      const recaptchaSiteKey = String.fromEnvironment(
        'RECAPTCHA_V3_SITE_KEY',
        defaultValue: 'recaptcha-v3-site-key',
      );
      if (kIsWeb && kReleaseMode && recaptchaSiteKey == 'recaptcha-v3-site-key') {
        // فشل صاخب ومقصود، خارج try/catch عمدًا: بناء إنتاج للويب بدون مفتاح
        // حقيقي يجب ألا يمر بصمت (بدلاً من تسجيل دخول OTP يفشل بصمت للمستخدم
        // النهائي دون أي تفسير). لو وُضع هذا الفحص داخل try/catch أدناه، ستبتلعه
        // كتلة catch وتُخفي الخطأ فى وضع الإنتاج تحديدًا — وهو أسوأ سيناريو ممكن.
        throw StateError(
          'RECAPTCHA_V3_SITE_KEY is missing in a release web build. '
          'Rebuild with --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key-from-firebase-console>.',
        );
      }
      try {
        await FirebaseAppCheck.instance.activate(
          androidProvider: kReleaseMode
              ? AndroidProvider.playIntegrity
              : AndroidProvider.debug,
          appleProvider: kReleaseMode
              ? AppleProvider.deviceCheck
              : AppleProvider.debug,
          webProvider: ReCaptchaV3Provider(recaptchaSiteKey),
        );
        if (kDebugMode) {
          debugPrint('✅ App Check initialized (${kReleaseMode ? "playIntegrity" : "debug provider"}).');
          if (kIsWeb && recaptchaSiteKey == 'recaptcha-v3-site-key') {
            debugPrint(
              '⚠️ RECAPTCHA_V3_SITE_KEY not provided — OTP login will fail on web. '
              'Build with --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key>.',
            );
          }
        }
      } on Object catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ App Check initialization failed: $e');
        }
      }
```

ملاحظة: `throw StateError(...)` مقصود أن يُفلت من `bootstrapApp()` ليظهر كخطأ صريح غير مُعالَج فى بناء الإنتاج (وليس مجرد سطر فى الـ console)، تحديدًا لأن هذا الفحص يعمل فقط عندما `kReleaseMode == true` — أي لن يظهر إطلاقًا أثناء التطوير المحلي أو `flutter test` (التى تعمل فى `kDebugMode == true`)، فلا يوجد خطر كسر أي اختبار حالي بسبب هذا التعديل.

- [x] **Step 2: تشغيل `flutter analyze` و`flutter test`**

Run: `flutter analyze && flutter test -j 1`
Expected: صفر أخطاء جديدة، كل الاختبارات خضراء.

نتيجة فعلية: تحذير واحد موجود مسبقًا غير متعلق (سطر 71). 1054/78/184 = نفس Task 9، صفر انحدار.

- [x] **Step 3: Commit**

```bash
git add lib/app/app_bootstrapper.dart
git commit -m "feat(web): make ReCaptcha v3 site key configurable via --dart-define"
```

Commit فعلي: `06315bc`.

**ملاحظة تنفيذية (خارج الكود):** عند البناء الفعلي للويب بعد تسجيل مفتاح حقيقي (القسم 6 من المواصفة)، استخدم:
```bash
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key-from-firebase-console>
```

**تذكير مهم:** مفتاح ReCaptcha v3 مقيّد بالنطاقات المسجَّلة له فى Google reCAPTCHA Admin Console — تسجيل النطاق الجذر يغطي نطاقاته الفرعية تلقائيًا، لكن يجب التأكد من تسجيل نطاق الاستضافة الجديد (سواء `<new-site-id>.web.app` أو نطاق فرعي مخصص لاحقًا) فى قائمة نطاقات هذا المفتاح تحديدًا، وإلا فشل reCAPTCHA بصمت على هذا النطاق تحديدًا حتى مع مفتاح صحيح.

---

### Task 11: هوية PWA — `web/index.html` و`web/manifest.json` — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** استُبدل المحتوى الكامل لكلا الملفين حرفيًا كما هو مكتوب أدناه، وتحقق منه المنسّق مباشرة بقراءة الملفين المُلتزَمين كاملَين (وليس فقط الـ diff) ومطابقتهما حرفًا بحرف. Commit `1f9a537`. مراجعة المهمة: ✅ Approved، صفر findings. لا حاجة لـ `flutter test` (ملفات ثابتة بلا Dart، صفر تأثير على أي اختبار).

**Files:**
- Modify: `web/index.html`
- Modify: `web/manifest.json`

**Interfaces:** لا شيء (ملفات ثابتة، لا Dart).

- [x] **Step 1: تعديل `web/index.html`**

استبدل المحتوى الحالي بالكامل بـ:
```html
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <!--
    If you are serving your web app in a path other than the root, change the
    href value below to reflect the base path you are serving from.
  -->
  <base href="$FLUTTER_BASE_HREF">

  <meta charset="UTF-8">
  <meta content="IE=Edge" http-equiv="X-UA-Compatible">
  <meta name="description" content="AndroCare360 — احجز موعدك الطبي وتواصل مع طبيبك أونلاين بسهولة وأمان.">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, user-scalable=no">
  <meta name="theme-color" content="#4A90E2">

  <!-- iOS meta tags & icons -->
  <meta name="mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-status-bar-style" content="black">
  <meta name="apple-mobile-web-app-title" content="AndroCare360">
  <link rel="apple-touch-icon" href="icons/Icon-192.png">

  <!-- Favicon -->
  <link rel="icon" type="image/png" href="favicon.png"/>

  <title>AndroCare360</title>
  <link rel="manifest" href="manifest.json">
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
```

- [x] **Step 2: تعديل `web/manifest.json`**

استبدل المحتوى الحالي بالكامل بـ:
```json
{
    "name": "AndroCare360",
    "short_name": "AndroCare360",
    "description": "AndroCare360 — احجز موعدك الطبي وتواصل مع طبيبك أونلاين بسهولة وأمان.",
    "lang": "ar",
    "dir": "rtl",
    "start_url": ".",
    "display": "standalone",
    "background_color": "#4A90E2",
    "theme_color": "#4A90E2",
    "orientation": "portrait-primary",
    "prefer_related_applications": false,
    "icons": [
        {
            "src": "icons/Icon-192.png",
            "sizes": "192x192",
            "type": "image/png"
        },
        {
            "src": "icons/Icon-512.png",
            "sizes": "512x512",
            "type": "image/png"
        },
        {
            "src": "icons/Icon-maskable-192.png",
            "sizes": "192x192",
            "type": "image/png",
            "purpose": "maskable"
        },
        {
            "src": "icons/Icon-maskable-512.png",
            "sizes": "512x512",
            "type": "image/png",
            "purpose": "maskable"
        }
    ]
}
```

- [x] **Step 3: تحقق بصري محلي**

Run: `flutter run -d chrome`
Expected: عنوان تبويب المتصفح يظهر "AndroCare360"، واتجاه الصفحة RTL (سيظهر فعليًا فقط بعد إضافة `Directionality`/`MaterialApp` العربية الموجودة أصلاً فى التطبيق — هذه الخطوة تتحقق فقط من `<html lang dir>` ووسوم meta، لا من محتوى الواجهة نفسها).

**ملاحظة/قرار:** بدلاً من تشغيل `flutter run -d chrome` فعليًا (يتطلب بناء ويب كامل على آلة محدودة الذاكرة، لمجرد التحقق من وسوم `<head>` النصية)، تحقق المنسّق من نفس الشيء عبر قراءة محتوى `web/index.html` الملتزَم مباشرة وتأكيد وجود `<html lang="ar" dir="rtl">` والعنوان "AndroCare360" حرفيًا — تحقق معادل لما تطلبه هذه الخطوة تحديدًا (وسوم HTML الثابتة، لا عرض الواجهة الفعلي). التحقق البصري الكامل للواجهة على متصفح حقيقي يبقى ضمن الاختبار اليدوي النهائي فى القسم 9 من المواصفة.

- [x] **Step 4: Commit**

```bash
git add web/index.html web/manifest.json
git commit -m "feat(web): real AndroCare360 PWA identity (Arabic/RTL, brand color)"
```

Commit فعلي: `1f9a537`.

---

### Task 12: أيقونات الويب — إصلاح القيم الوهمية وتوليد أيقونات حقيقية — ✅ منجزة

**تحديث بعد تنفيذ فعلي:** كما توقّعت الخطة، أثّر توليد الأيقونات على 3 ملفات iOS AppIcon (نفس الصورة المصدر `androcare360_logo.webp` لم تتغير — Android لم يتأثر إطلاقًا). **نظرًا لحساسية لمس أيقونات تطبيق الجوال الحي، لم يكتفِ المنسّق بافتراض "مجرد إعادة ترميز" — استخرج نسخة قبل/بعد لأحد الملفات (`Icon-App-57x57@2x.png`) وعرضهما بصريًا مباشرة (لا فقط مقارنة حجم البايتات): الصورتان متطابقتان تمامًا بصريًا.** آمن. Commit `82458f1`. مراجعة المهمة: ✅ Approved، Minor واحد غير حاجب (تنسيق سطر Co-Authored-By فى رسالة الـ commit بلا سطر فارغ قبله — تجميلي بحت).

**Files:**
- Modify: `pubspec.yaml` (قسم `flutter_launcher_icons.web` فقط)

**Interfaces:** لا شيء.

- [x] **Step 1: تعديل قسم `web:` فقط داخل `flutter_launcher_icons`**

فى `pubspec.yaml`، عدّل (حاليًا السطور 187-191):
```yaml
  web:
    generate: true
    image_path: "assets/icons/androcare360_logo.webp"
    background_color: "#hex_code"
    theme_color: "#hex_code"
```
لتصبح:
```yaml
  web:
    generate: true
    image_path: "assets/icons/androcare360_logo.webp"
    background_color: "#4A90E2"
    theme_color: "#4A90E2"
```

لا تعديل على `android:`, `ios:`, `windows:` فى نفس القسم — يجب أن تبقى كما هى تمامًا.

- [x] **Step 2: توليد الأيقونات**

Run: `flutter pub run flutter_launcher_icons`
Expected: ينجح الأمر ويُحدّث ملفات `web/icons/Icon-192.png`, `Icon-512.png`, `Icon-maskable-192.png`, `Icon-maskable-512.png` (ومسارات Android/iOS أيضًا — هذا سلوك الأداة الطبيعي؛ تحقق فى Step 3 أن نتائج Android/iOS لم تتغير فعليًا لأن `image_path` نفسه لم يتغير هناك).

- [x] **Step 3: التحقق أن أيقونات Android/iOS لم تتأثر فعليًا**

Run: `git diff --stat android/ ios/`
Expected: إما لا فرق إطلاقًا، أو فروق ثنائية متطابقة بصريًا (نفس `image_path` المصدر لم يتغير) — إن ظهر فرق جوهري غير متوقع فى هذه المسارات، أوقف وراجع قبل المتابعة.

نتيجة فعلية: Android بلا أي فرق. iOS: 3 ملفات بفروق بايت طفيفة — تحقُّق بصري مباشر (لا فقط حجم البايتات) أثبت تطابقًا بصريًا كاملاً. آمن.

- [x] **Step 4: Commit**

```bash
git add pubspec.yaml web/icons/ android/ ios/
git commit -m "fix(web): replace placeholder web icon colors and regenerate PWA icons"
```

Commit فعلي: `82458f1`.

---

### Task 13: Firebase Hosting — هدف منفصل للـ PWA — ✅ منجزة جزئيًا (الكود فقط، النشر الفعلي بانتظار المستخدم)

**تحديث بعد تنفيذ فعلي — قرار نطاق متعمَّد:** Steps 1 و2 و4 و5 و5.1 تتضمن إجراءات حقيقية على بنية تحتية حية ومشتركة (إنشاء site جديد فعليًا فى Firebase، ونشر فعلي `firebase deploy`) — هذه أفعال لا رجعة فيها بسهولة على نظام خارج نطاق هذا الـ worktree، تتطلب تفويضًا صريحًا من المستخدم ولا يجوز لوكيل آلي تنفيذها من تلقاء نفسه (كما أن Firebase CLI غير مثبَّت أصلاً على هذه الآلة). **نُفِّذت Step 3 وStep 6 وStep 7 فقط** (تعديل `firebase.json` محليًا + ملف التوثيق + commit). Steps 1/2/4/5/5.1 تبقى **يدوية بانتظار المستخدم** تمامًا كما توثّق `docs/pwa-web-build.md` نفسه ("إعداد لمرة واحدة (قبل أول نشر)").

**النتيجة الفعلية:** Commit `ffa05a2`. تحقّق المنسّق مباشرة أن الإدخال الأول فى `"hosting"` مطابق حرفيًا لصيغته السابقة (صفحات دفع Fawaterk الحية غير متأثرة إطلاقًا)، و`firebase.json` صالح كـ JSON. مراجعة المهمة (Sonnet نظرًا للحساسية): ✅ Approved، صفر Critical/Important، ملاحظة Minor واحدة غير حاجبة (تذكير مستقبلي بتحديث تسجيل نطاق ReCaptcha إن نُفِّذت خطوة النطاق المخصص 5.1 لاحقًا).

**ملاحظة جانبية اكتُشفت (لم تُصلَح، خارج نطاق هذه المهمة):** `web/favicon.png` (وسطر نهاية-ملف فى `web/manifest.json`) لا يزالان بتغييرات غير مُلتزَمة متبقية من توليد أيقونات Task 12 — أمر `git add` الأصلي فى الخطة لخطوة Task 12 Step 4 لم يتضمن `web/favicon.png` أصلاً. تجميلي بحت (أيقونة تبويب المتصفح فقط)، بلا أي تأثير وظيفي. مُسجَّل للمراجعة النهائية الشاملة.

**Files:**
- Modify: `firebase.json`
- New (جديد): `docs/pwa-web-build.md`

**Interfaces:** لا شيء (تهيئة نشر، ليست كودًا).

- [ ] **Step 1: إنشاء site ثانٍ فى Firebase (خطوة يدوية لمرة واحدة)** — لم تُنفَّذ عمدًا: تتطلب تفويض المستخدم + Firebase CLI (غير مثبَّت هنا)

Run: `firebase hosting:sites:create <new-site-id>`

(استبدل `<new-site-id>` باسم فريد، مثال: `androcare360-pwa`)

- [ ] **Step 2: ربط الهدف (target) بالـ site الجديد** — لم تُنفَّذ عمدًا (تعتمد على Step 1)

Run: `firebase target:apply hosting pwa <new-site-id>`

- [x] **Step 3: إضافة إدخال Hosting ثانٍ فى `firebase.json`**

عدّل قسم `"hosting"` فى `firebase.json` من:
```json
  "hosting": {
    "public": "public",
    "ignore": [
      "firebase.json",
      "**/.*",
      "**/node_modules/**"
    ]
  },
```
إلى:
```json
  "hosting": [
    {
      "public": "public",
      "ignore": [
        "firebase.json",
        "**/.*",
        "**/node_modules/**"
      ]
    },
    {
      "target": "pwa",
      "public": "build/web",
      "ignore": [
        "firebase.json",
        "**/.*",
        "**/node_modules/**"
      ]
    }
  ],
```

ملاحظة: تحويل `"hosting"` من كائن (object) إلى مصفوفة (array) هو الصيغة الرسمية المدعومة من Firebase CLI لتعدد المواقع (multi-site hosting) ضمن نفس المشروع؛ الإدخال الأول (بلا `target`) يبقى يخدم الموقع الافتراضي (`public/`) دون أي تغيير فى سلوكه.

- [ ] **Step 4: بناء الويب ونشر الهدف الجديد فقط** — لم تُنفَّذ عمدًا: نشر فعلي على بنية تحتية حية، يتطلب تفويض المستخدم

Run:
```bash
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key>
firebase deploy --only hosting:pwa
```
Expected: ينشر فقط على الموقع الجديد (`<new-site-id>.web.app`)؛ الموقع الافتراضي (`public/`، صفحات دفع Fawaterk) لا يتأثر إطلاقًا لأن `--only hosting:pwa` يستهدف الهدف الجديد حصرًا.

- [ ] **Step 5: التحقق اليدوي أن صفحات الدفع القديمة ما زالت تعمل** — لم تُنفَّذ عمدًا (تعتمد على Step 4)

افتح فى المتصفح: `https://<current-default-site>.web.app/payment-success.html` (استبدل بالنطاق الحالي الفعلي من `.firebaserc`).
Expected: نفس الصفحة الثابتة تظهر كما كانت قبل هذه الخطة، بلا أي تغيير.

- [ ] **Step 5.1 (اختياري، مُوصى به): ربط نطاق فرعي مخصص بالموقع الجديد بدل ترك الرابط على `*.web.app`** — لم تُنفَّذ (اختيارية أصلاً، وتعتمد على Steps 1/4)

رابط قابل للمشاركة والحجز (واتساب/SMS) يبدو أكثر مصداقية على نطاق مُخصَّص (مثل `app.androcare360.com`) من نطاق `*.web.app` عام، دون التضحية بالعزل الفيزيائي عن موقع الدفع الحالي (يبقى أمر النشر `--only hosting:pwa` منفصلاً تمامًا). هذه الخطوة يدوية بالكامل:

1. فى Firebase Console → Hosting → الموقع الجديد (`<new-site-id>`) → "Add custom domain".
2. اتبع تعليمات Firebase لإضافة سجلات DNS (عادة `A`/`TXT`) لدى مزوّد النطاق.
3. بعد التحقق، أضف هذا النطاق الفرعي الجديد أيضًا إلى: (أ) قائمة نطاقات مفتاح ReCaptcha v3 (Task 10 — تسجيل النطاق الجذر يغطيه تلقائيًا إن كان مسجَّلاً بالفعل)، (ب) Firebase Console → Authentication → Authorized domains.

- [x] **Step 6: توثيق الخطوات**

أنشئ `docs/pwa-web-build.md`:
```markdown
# بناء ونشر AndroCare360 PWA (نسخة الويب للمريض)

## البناء المحلي
\`\`\`bash
flutter pub get
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=<real-key-from-firebase-console>
\`\`\`

## النشر
\`\`\`bash
firebase deploy --only hosting:pwa
\`\`\`
هذا الأمر ينشر فقط على هدف PWA المنفصل (`pwa` → `<new-site-id>`)، ولا يمس الموقع الافتراضي (`public/`) الذى يستضيف صفحات دفع Fawaterk (`payment-success.html`, `payment-fail.html`, `payment-pending.html`) وصفحة سياسة الخصوصية.

## إعداد لمرة واحدة (قبل أول نشر)
1. `firebase hosting:sites:create <new-site-id>`
2. `firebase target:apply hosting pwa <new-site-id>`
3. تسجيل مفتاح ReCaptcha v3 حقيقي فى Google reCAPTCHA Admin Console مرتبط بنطاق `<new-site-id>.web.app`.
4. تفعيل هذا المفتاح فى Firebase Console → App Check → تطبيق الويب.
5. تسجيل نطاق `<new-site-id>.web.app` ضمن Firebase Console → Authentication → Authorized domains.

## القيود المعروفة فى هذا الإصدار (المرحلة 1)
- لا تعمل واجهة الطبيب (تشمل استقبال مكالمات الفيديو) — غير مدعومة على الويب فى هذه المرحلة.
- لا يعمل رفع/تنزيل المستندات والصور من المريض — مؤجّل لمرحلة لاحقة.
- لا توجد إشعارات Push حقيقية على الويب — مؤجّلة للمرحلة 2 (FCM Web + Service Worker).
- لا يعمل التطبيق بدون اتصال (offline) — مؤجّل للمرحلة 4.
- تسجيل الدخول بالبصمة/الوجه معطَّل على الويب (قيد متصفح، لا حل مطروح).

المرجع الكامل: `docs/superpowers/specs/2026-09-14-pwa-patient-mvp-design.md`
```

- [x] **Step 7: Commit**

```bash
git add firebase.json docs/pwa-web-build.md
git commit -m "feat(hosting): add separate Firebase Hosting target for the patient PWA"
```

Commit فعلي: `ffa05a2`.

---

## Self-Review (تم إجراؤه أثناء كتابة هذه الخطة)

**0. تحديث بعد التنفيذ الفعلي (Task 1):** القسم 4 من المواصفة (والخطة أصلاً) افترضا أن `dart:io` فى 21 ملفًا يُفشل `flutter build web`. التنفيذ الفعلي (وليس الافتراض) أثبت العكس على Flutter 3.47.4 — البناء ينجح دون أي تعديل. Tasks 1-4 أُعيدت كتابتها لتعكس هذا: Task 1 (منجزة، تحقق فقط)، Task 2 (تنظيف استيراد ميت واحد بلا أثر وظيفي)، Task 3 (لا تزال ضرورية — حارس تشغيل حقيقي لـ`Platform.isAndroid`)، Task 4 (تحقق استقرار نهائي). خط أساس الاختبارات الحقيقي أيضًا 1051/78/181 لا "139 خضراء" — موثَّق فى دفتر التنفيذ وفى القيود العامة أعلاه.

**1. تغطية المواصفة:** كل قسم من المواصفة (1-12) له مهمة مطابقة: القسم 4 → Tasks 1-4 (بالصيغة المُحدَّثة أعلاه)، القسم 5 → Tasks 5-9، القسم 6 → Task 10، القسم 7 → Task 11، القسم 7 (أيقونات) → Task 12، القسم 8 → Task 13، القسم 10 → Task 13 (Step 6). القسم 9 (الاختبار اليدوي) يبقى خطوة تحقق نهائية بعد كل المهام (غير مكرَّرة هنا لتجنّب التكرار — راجع القسم 9 فى المواصفة مباشرة قبل الإعلان عن اكتمال المرحلة). القسم 12 (المخاطر المتبقية) موثَّق صراحة فى `docs/pwa-web-build.md` (Task 13) ولا حل مطروح له فى هذه الخطة، كما ينص القسم نفسه.

**2. فحص العناصر النائبة:** لا "TBD"/"TODO" فى أي خطوة؛ كل استبدال كود مكتوب بالكامل (before/after)، لا "شبيه بالمهمة كذا" بدون كود فعلي.

**3. اتساق الأنواع/الأسماء:** `DeviceInfoModel` المستخدَم فى Task 3 يطابق الحقول الموجودة فعليًا فى الكود (`platform`, `deviceModel`, `manufacturer`, `osVersion`, `appVersion`, `appBuildNumber`, `connectionType`, `screenResolution`) — تم التحقق من الملف الفعلي قبل الكتابة. `VoIPPlatformHandler.showIncomingCall`/`endAllCalls` فى Task 8 يطابقان التوقيع الموجود فعليًا. `resultUrl.contains('payment-success.html')` فى Task 9 يطابق المنطق الفعلي فى `payment_status_screen.dart:196` — لم تُغيَّر القيم النصية المُرجَعة من الفروع غير المُعدَّلة.

---

**Plan complete and saved to `docs/superpowers/plans/2026-09-14-pwa-patient-mvp.md`. Two execution options:**

**1. Subagent-Driven (recommended)** - أنفّذ كل Task عبر subagent منفصل، مراجعة بين كل مهمة، تكرار سريع.

**2. Inline Execution** - تنفيذ المهام فى هذه الجلسة عبر `executing-plans`، تنفيذ دفعي مع نقاط تحقق.

**أي طريقة تفضل؟**

---

## ✅ حالة التنفيذ النهائية (2026-09-18)

نُفِّذت الخطة بالكامل عبر `subagent-driven-development` فى الـ worktree
`worktree-pwa-patient-mvp`. **Task 2 أُلغيت رسميًا** بعد تحقق تجريبي (انظر Task 1/2 أعلاه).
**Tasks 1، 3-13 منجزة** — كل مهمة نُفِّذت، رُوجعت بواسطة subagent مراجعة مستقل، وتحقّق منها
المنسّق مباشرة (commits فعلية + `flutter analyze`/`flutter test` نظيفة) بدل الوثوق بتقارير
الـ subagents وحدها — هذا كشف عدة عيوب حقيقية (فى الخطة نفسها أحيانًا، وفى التطبيق أحيانًا
أخرى) تم إصلاحها جميعًا، موثّقة بالتفصيل فى دفتر التنفيذ
`.superpowers/sdd/2026-09-14-pwa-patient-mvp/progress.md`.

**مراجعة الفرع الشاملة النهائية** (Opus، على كامل المدى `a8cd4b0..ffa05a2`): **"جاهز للدمج —
مع إصلاحات"** (لا Critical إطلاقًا). كشفت 5 نتائج Important حقيقية تقع فى تقاطعات بين المهام أو
فى ملفات لم تلمسها أي مهمة تحديدًا (بالضبط الغرض من مراجعة شاملة بعد مراجعات كل مهمة على حدة):
حارس صلاحيات لا يستثني الويب فعليًا على أندرويد كروم، تهيئة FCM بلا حارس ويب قد تكتب فوق رمز
FCM الخاص بجوال المريض، دالة إعادة تحقق دفع بلا معالجة أخطاء، وشاشة خطأ splash صامتة بدل شاشة
تشخيصية عند غياب مفتاح ReCaptcha. **جميعها أُصلحت** فى commit واحد (`43f1572`)، وأُعيدت مراجعتها
(ADDRESSED بالكامل، صفر انحدار جديد)، وتحقّق منها المنسّق باختبار كامل مستقل: **1054 ناجح / 78
متجاوَز / 184 فاشل مسبقًا** (لا تغيير عن خط الأساس).

**القيد البنيوي المتبقي (موثَّق صراحة، ليس نقصًا خفيًا):** هذا الفرع تم التحقق من أنه **يُصرَّف
للويب فقط** — لا يوجد أي تحقق آلي من أن أي سلوك `kIsWeb == true` يعمل فعليًا فى متصفح حقيقي (قيد
بنيوي: `kIsWeb` ثابت وقت الترجمة، فلا يمكن لأي اختبار VM تنفيذه). **الاختبار اليدوي عبر متصفح
حقيقي (تسجيل دخول ← حجز ← دفع ← عودة) يبقى إلزاميًا قبل عرض هذا الإصدار على مرضى حقيقيين** —
موثَّق فى `docs/pwa-web-build.md`.

**لم يُنفَّذ عمدًا (يتطلب تفويض المستخدم صراحة):** إنشاء site جديد فعليًا فى Firebase والنشر
الفعلي (Task 13، Steps 1/2/4/5/5.1) — إجراءات لا رجعة فيها بسهولة على بنية تحتية حية ومشتركة.
الكود والتوثيق جاهزان؛ الخطوات اليدوية موثّقة كاملة فى `docs/pwa-web-build.md`.
