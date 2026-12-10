# إصلاح ظهور الباقات على موبايل الويب + سعر الكشف والتحويل لفواتيرك — خطة التنفيذ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** إظهار تبويبَي «الباقات/باقاتي» على متصفح الموبايل، وإظهار سعر الكشف الحقيقي مع التحويل الفعلي إلى بوابة فواتيرك (Fawaterak) عند الحجز.

**Architecture:** ثلاثة أسباب جذرية متراكبة: (1) إعداد Firestore `android_payment_enabled=false` يُطفئ كل ميزات الدفع على متصفح/جهاز أندرويد، (2) رسوم `consultationFee = 0` في مستندات معظم الأطباء تجعل السحابة تعتبر الحجز مجانياً فلا تُنشئ فاتورة، (3) تصنيف منصة خاطئ في كود الويب يرسل `'android'` من متصفح سطح المكتب ويُقيّم الويب بمفاتيح الجوال. الإصلاح: تصحيح بيانات + جعل الويب يتبع الراية العامة فقط في كل الطبقات.

**Tech Stack:** Flutter Web (PWA) + Riverpod + Cloud Functions for Firebase (Node, region europe-west1) + Firestore (database `elajtech`) + Jest (functions/test) + flutter_test.

## Global Constraints

- قاعدة البيانات المسماة `elajtech` هي المصدر (`FirebaseFirestore.instanceFor(databaseId: 'elajtech')`).
- لا تغيير على `firestore.rules` ولا على سلوك «وضع مراجع أبل» (`ios_payment_enabled` يبقى مفتاحاً مستقلاً للـ iOS الأصلي).
- الويب (PWA) يتبع **الراية العامة فقط** `enable_payment_gateway` — مفاتيح `ios_payment_enabled`/`android_payment_enabled` تخص تطبيقات المتاجر الأصلية ولا تُطبق على الويب.
- لا نثق بأي قيمة سعرية من العميل (السحابة تقرأ الرسوم من مستند الطبيب — كما هو الآن).
- الأكواد العربية للواجهة كما هي؛ التعليقات بالعربية عند إضافة تعليق جديد.
- العمليات على بيانات الإنتاج (Firestore) قراءة/كتابة محدودة بماهية المهمة، مع تحقق قراءة-فقط بعد كل كتابة.

## ملخص الأدلة (نتائج الفحص بتاريخ 2026-09-18)

| الدليل | القيمة |
|---|---|
| `system_config/payment_settings` (db elajtech) | `enable_payment_gateway: true`, `ios_payment_enabled: true`, **`android_payment_enabled: false`** |
| مستندات الأطباء (`users` حيث `userType=doctor`) | معظمهم `consultationFee: 0` أو null — فقط طبيبان لديهما 100 |
| اختبار حي (سطح المكتب) | «الباقات» و«باقاتي» ظاهران، وشاشة الحجز أظهرت «إجمالي الرسوم: 0 ريال» |
| `payment_settings_provider.dart:35-44` | على الويب-iPhone يُقيَّم بمفتاح iOS، وعلى الويب-أندرويد بمفتاح أندرويد |
| `book_appointment_screen.dart:210` | يرسل `'android'` لأي منصة غير iOS (بما فيها ويب سطح المكتب) |
| `functions/index.js:3546-3549` | `platform==='web'` يسلك مسار الراية العامة فقط (سلوك صحيح موروث — يُوثَّق باختبار) |

---

### Task 1: تصحيح إعداد `payment_settings` في Firestore (بيانات إنتاج)

**Files:**
- لا ملفات كود. كتابة على `projects/elajtech-fc804/databases/elajtech/documents/system_config/payment_settings`.

**Interfaces:**
- Consumes: لا شيء.
- Produces: `android_payment_enabled = true` — تُعتمد عليه مهام التحقق اللاحقة.

- [ ] **Step 1: الكتابة عبر Firebase Console** (يتطلب صلاحية مالك المشروع — ملاحظة: `firebase_backend/functions/service-account.json` **فاسد/منتهٍ** وفشل بـ `UNAUTHENTICATED`)

  Firebase Console → Firestore Database → اختر قاعدة البيانات `elajtech` → المجموعة `system_config` → المستند `payment_settings` → عدّل الحقل:
  ```
  android_payment_enabled: false  →  true
  ```
  (تبقى `enable_payment_gateway: true` و `ios_payment_enabled: true` كما هي.)

  بديل برمجي (بعد تجديد مفتاح خدمة صالح):
  ```bash
  node -e "
  const admin = require('firebase-admin');
  const sa = require('<مسار-حساب-خدمة-صالح>.json');
  admin.initializeApp({ credential: admin.credential.cert(sa) });
  const db = admin.firestore(admin.app(), 'elajtech');
  db.collection('system_config').doc('payment_settings')
    .set({ android_payment_enabled: true }, { merge: true })
    .then(() => { console.log('OK'); process.exit(0); })
    .catch(e => { console.error(e.message); process.exit(1); });
  "
  ```

- [ ] **Step 2: تحقق قراءة-فقط**

  ```bash
  gcloud firestore documents describe --database=elajtech --project=elajtech-fc804 "system_config/payment_settings" --format=json
  ```
  المتوقع: `"android_payment_enabled": true` (أو عبر Console نفس الشاشة).

- [ ] **Step 3: تحقق وظيفي فوري بالمتصفح (PWA الحية)**

  افتح https://androcare360.web.app من متصفح موبايل أندرويد (أو DevTools بوضع جوال مع UA حقيقي) بعد إعادة تحميل كاملة:
  - بطاقة «الباقات» في الرئيسية + «باقاتي» في الملف الشخصي **ظاهرتان**.

---

### Task 2: مزوّد إعدادات الدفع — الويب يتبع الراية العامة فقط (كود + اختبار)

**Files:**
- Modify: `lib/shared/providers/payment_settings_provider.dart:35-44`
- Test (Create): `test/unit/shared/payment_settings_test.dart`

**Interfaces:**
- Consumes: `PaymentSettings` (موجود).
- Produces: `PaymentSettings.isEnabledFor({required bool isWeb, required TargetPlatform platform}) → bool` — تستخدمه الاختبارات و`isCurrentPlatformPaymentEnabled`.

- [ ] **Step 1: اكتب الاختبار الفاشل**

  ```dart
  // test/unit/shared/payment_settings_test.dart
  import 'package:elajtech/shared/providers/payment_settings_provider.dart';
  import 'package:flutter/foundation.dart';
  import 'package:flutter_test/flutter_test.dart';

  void main() {
    group('PaymentSettings.isEnabledFor', () {
      test('الويب يتبع الراية العامة فقط حتى لو كانت مفاتيح الجوال مغلقة', () {
        const settings = PaymentSettings(
          enablePaymentGateway: true,
          iosPaymentEnabled: false,
          androidPaymentEnabled: false,
        );
        expect(settings.isEnabledFor(isWeb: true, platform: TargetPlatform.android), isTrue);
        expect(settings.isEnabledFor(isWeb: true, platform: TargetPlatform.iOS), isTrue);
        expect(settings.isEnabledFor(isWeb: true, platform: TargetPlatform.windows), isTrue);
      });

      test('الراية العامة تطفئ المدفوعات على كل المنصات بما فيها الويب', () {
        const settings = PaymentSettings(enablePaymentGateway: false);
        expect(settings.isEnabledFor(isWeb: true, platform: TargetPlatform.android), isFalse);
        expect(settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS), isFalse);
      });

      test('أندرويد الأصلي يتبع مفتاح أندرويد فقط', () {
        const settings = PaymentSettings(
          enablePaymentGateway: true,
          androidPaymentEnabled: false,
        );
        expect(settings.isEnabledFor(isWeb: false, platform: TargetPlatform.android), isFalse);
        expect(settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS), isTrue);
      });

      test('iOS الأصلي يبقى مغلقاً افتراضياً (وضع مراجع أبل)', () {
        const settings = PaymentSettings();
        expect(settings.isEnabledFor(isWeb: false, platform: TargetPlatform.iOS), isFalse);
      });
    });
  }
  ```

- [ ] **Step 2: شغّله وتأكد أنه يفشل**

  ```bash
  flutter test test/unit/shared/payment_settings_test.dart
  ```
  المتوقع: FAIL — `isEnabledFor` غير معرّف.

- [ ] **Step 3: التنفيذ الأدنى**

  في `lib/shared/providers/payment_settings_provider.dart` استبدل getter `isCurrentPlatformPaymentEnabled` (الأسطر 35-44) بـ:

  ```dart
  bool get isCurrentPlatformPaymentEnabled =>
      isEnabledFor(isWeb: kIsWeb, platform: defaultTargetPlatform);

  /// تقييم تفعيل الدفع لمنصة محددة (قابل للاختبار بدون kIsWeb الثابت زمن الترجمة).
  /// الويب (PWA) يتبع الراية العامة فقط: مفاتيح متاجر التطبيقات لا تنطبق عليه.
  bool isEnabledFor({required bool isWeb, required TargetPlatform platform}) {
    if (!enablePaymentGateway) return false;
    if (isWeb) return true;
    if (platform == TargetPlatform.iOS) return iosPaymentEnabled;
    if (platform == TargetPlatform.android) return androidPaymentEnabled;
    return true;
  }
  ```
  (`kIsWeb` و`defaultTargetPlatform` من `package:flutter/foundation.dart` المستورد أصلاً.)

- [ ] **Step 4: شغّل الاختبار حتى يمر**

  ```bash
  flutter test test/unit/shared/payment_settings_test.dart
  ```
  المتوقع: All tests passed!

- [ ] **Step 5: Commit**

  ```bash
  git add lib/shared/providers/payment_settings_provider.dart test/unit/shared/payment_settings_test.dart
  git commit -m "fix(payments): treat web platform by global payment flag only"
  ```

---

### Task 3: شاشة الحجز — إرسال `platform: 'web'` على الويب

**Files:**
- Modify: `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart:210`

**Interfaces:**
- Consumes: `kIsWeb` (foundation).
- Produces: قيمة `platform` صحيحة للسحابة: `'web' | 'ios' | 'android'`.

- [ ] **Step 1: عدّل السطر 210**

  من:
  ```dart
  final currentPlatform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  ```
  إلى:
  ```dart
  // الويب يُرسل 'web' حتى لا يخضع لمفاتيح متاجر الجوال في initiateFawaterkPayment
  final currentPlatform = kIsWeb
      ? 'web'
      : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
  ```
  تأكد من وجود `import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;` (أضف `kIsWeb` للقائمة إن كان الاستيراد مقيداً بـ show).

- [ ] **Step 2: تحقق ثابت**

  ```bash
  flutter analyze lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart
  ```
  المتوقع: No issues found!

- [ ] **Step 3: Commit**

  ```bash
  git add lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart
  git commit -m "fix(booking): send platform=web from PWA booking flow"
  ```

---

### Task 4: اختبار السحابة يوثّق سلوك الويب (حماية من قلب المفاتيح مستقبلاً)

**Files:**
- Test (Modify): `functions/test/fawaterak-payment.test.js` (داخل `describe('2. initiateFawaterkPayment Cloud Function')`)
- كود السحابة **لا يحتاج تغييراً**: `clientPlatform==='web'` لا يطابق شرطي ios/android فيبقى القرار للراية العامة (`functions/index.js:3546-3549`). الاختبار يثبّت هذا السلوك.

**Interfaces:**
- Consumes: `initiateFawaterkPayment`, `createDoctorFixture`, `createPatientFixture`, `createMockContext`, `functionsTest` (نمط `fawaterak-payment.test.js` الحالي).
- Produces: اختبار يمنع أي انحدار مستقبلي يُخضع الويب لمفاتيح الجوال.

- [ ] **Step 1: أضف الاختبار التالي** بعد اختبار «free consultation» (السطر ~186):

  ```js
  test('should NOT bypass payment for platform "web" even when mobile switches are off', async () => {
    // محاكاة حالة إنتاج حقيقية (2026-09-18): android_payment_enabled=false
    await db.collection('system_config').doc('payment_settings').set({
      enable_payment_gateway: true,
      android_payment_enabled: false,
      ios_payment_enabled: false,
    });

    const doctor = createDoctorFixture({ id: 'doctor_test_web_01', consultationFee: 150, currency: 'SAR' });
    const patient = createPatientFixture({ id: 'patient_test_web_01', fullName: 'مريض ويب' });
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    const context = createMockContext(patient.id);
    global.fetch.mockResolvedValue({
      ok: true,
      json: async () => ({
        status: 'success',
        data: { invoice_id: 111222, invoice_key: 'k', payment_url: 'https://staging.fawaterk.com/invoice/111222' },
      }),
    });

    const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString().split('T')[0] + 'T00:00:00.000Z';
    const result = await functionsTest.wrap(initiateFawaterkPayment)({
      doctorId: doctor.id,
      date: tomorrow,
      timeSlot: '06:00 م',
      platform: 'web',
    }, context);

    expect(result.success).toBe(true);
    expect(result.bypassedPayment).toBe(false);
    expect(result.invoiceId).toBe(111222); // فاتورة حقيقية — لا bypass

    // تنظيف حتى لا يلوّث هذا الاختبار بقية الحالات
    await db.collection('system_config').doc('payment_settings').delete();
    await db.collection('appointment_slots').doc(`${doctor.id}_web_cleanup`).delete().catch(() => {});
  });
  ```

- [ ] **Step 2: شغّل اختبارات الدوال**

  ```bash
  cd functions && npm test
  ```
  المتوقع: تمر الاختبارات كلها، وبخاصة `should NOT bypass payment for platform "web"`.

- [ ] **Step 3: Commit**

  ```bash
  git add functions/test/fawaterak-payment.test.js
  git commit -m "test(fawaterak): lock web platform to global payment flag"
  ```

---

### Task 5: تصحيح رسوم الأطباء في Firestore (بيانات إنتاج — يتطلب قرار أسعار)

**Files:**
- Create (سكربت تشغيلي اختياري): `functions/scripts/set-doctor-fees.js`
- كتابة على `users/{doctorId}.consultationFee` للأطباء ذوي القيمة 0/null.

> **قرار مطلوب من المالك قبل التنفيذ:** السعر الافتراضي للاستشارة لمن لا قيمة له (الاقتراح: **100 ريال** لمواءمة الطبيبَين الحاليَّين `عبد الرحمن محمد` و`معاذ محمد`، مع مراجعة يدوية لاحقة لكل طبيب من لوحة الإدارة). يمكن تمرير قيمة مختلفة أو قائمة أسعار بالاسم.

**Interfaces:**
- Consumes: حساب خدمة Firebase صالح بصلاحية كتابة على `elajtech` (المفتاح الحالي في `firebase_backend/functions/service-account.json` فاسد — يجب تجديده أو التنفيذ يدوياً من Console).
- Produces: `consultationFee` رقم > 0 لكل الأطباء النشطين.

- [ ] **Step 1: أنشئ السكربت**

  ```js
  // functions/scripts/set-doctor-fees.js
  // الاستخدام: node set-doctor-fees.js <السعر الافتراضي> [مسار مفتاح الخدمة]
  const admin = require('firebase-admin');
  const fee = Number(process.argv[2]);
  if (!fee || fee <= 0) { console.error('مرّر سعراً موجباً: node set-doctor-fees.js 100'); process.exit(1); }
  const keyPath = process.argv[3];
  const sa = keyPath ? require(keyPath) : require('../../firebase_backend/functions/service-account.json');
  admin.initializeApp({ credential: admin.credential.cert(sa) });
  const db = admin.firestore(admin.app(), 'elajtech');

  (async () => {
    const snap = await db.collection('users').where('userType', '==', 'doctor').get();
    const batch = db.batch();
    let changed = 0;
    snap.forEach((doc) => {
      const data = doc.data() || {};
      const current = typeof data.consultationFee === 'number'
        ? data.consultationFee
        : (parseFloat(data.consultationFee) || 0);
      if (current <= 0) {
        batch.update(doc.ref, { consultationFee: fee });
        changed++;
        console.log(`سيتم تحديث: ${data.fullName || doc.id} : ${current} -> ${fee}`);
      }
    });
    if (changed === 0) { console.log('لا يوجد أطباء برسوم صفرية/ناقصة.'); return; }
    await batch.commit();
    console.log(`تم تحديث ${changed} طبيباً بسعر ${fee}.`);
  })().catch((e) => { console.error('ERR', e.message); process.exit(1); });
  ```

- [ ] **Step 2: تشغيل + تحقق قراءة-فقط**

  ```bash
  cd functions && node scripts/set-doctor-fees.js 100
  ```
  ثم أعد استعلام REST القراءة (نفس استعلام الفحص: `users` بـ `userType=doctor`) وتأكد أن `consultationFee` لم يبق 0/null لأي طبيب.

- [ ] **Step 3: Commit السكربت**

  ```bash
  git add functions/scripts/set-doctor-fees.js
  git commit -m "chore(scripts): add set-doctor-fees utility for zero/null fees"
  ```

---

### Task 6: النشر والتحقق النهائي E2E في المتصفح

**Files:**
- لا ملفات جديدة. بناء ونشر PWA + تحقق حي.

**Interfaces:**
- Consumes: كل مهام 1-5 مكتملة.
- Produces: سلوك مصحح موثّق على الإنتاج.

- [ ] **Step 1: تحليل واختبار قبل النشر**

  ```bash
  flutter analyze
  flutter test
  ```
  المتوقع: No issues + كل الاختبارات تمر.

- [ ] **Step 2: بناء ونشر الويب**

  ```bash
  flutter build web --release
  firebase deploy --only hosting:pwa
  ```

- [ ] **Step 3: تحقق حي (متصفح سطح المكتب) — مسار الفاتورة الحقيقي**

  سيناريو إلزامي بحساب الاختبار `as@gmail.com`:
  1. الرئيسية: بطاقة «الباقات» ظاهرة؛ الملف الشخصي: «باقاتي» ظاهرة.
  2. حجز موعد مع طبيب رسومه 100 (مثل «معاذ محمد»): قسم «إجمالي الرسوم» يعرض **100 ريال**.
  3. عند التأكيد: فتح بوابة فواتيرك (`staging.fawaterk.com/...`) في تبويب/WebView — **لا** "0 ريال" ولا تخطي مباشر.
  4. إلغاء الموعد التجريبي من تطبيق المريض بعد التحقق.

- [ ] **Step 4: تحقق حي (موبايل أندرويد حقيقي)**

  من متصفح الموبايل: إعادة تحميل كاملة (إفراغ كاش PWA عند الحاجة) → ظهور «الباقات» و«باقاتي» + سعر الكشف صحيح + التحويل لفواتيرك.

- [ ] **Step 5: Commit أخير للتوثيق**

  ```bash
  git add docs/superpowers/plans/2026-09-18-mobile-packages-payment-fix.md
  git commit -m "docs: mobile packages & fawaterk redirect fix plan (verified)"
  ```

---

## ملاحظات جانبية مسجّلة أثناء الفحص (خارج نطاق هذه الخطة)

1. مراقب الأخطاء داخل الصفحة رصد أخطاء `[window] Uncaught` متكررة أثناء الجلسة (#1→#30) — تحتاج جلسة تنقيح مستقلة.
2. `firebase_backend/functions/service-account.json` غير صالح (UNAUTHENTICATED) — يُنصح بتجديده أو إزالته من المستودع لأسباب أمنية.
3. `firebase_backend/functions/index.js` (نسخة قديمة بلا `initiateFawaterkPayment`) نسخة مضللة بجوار `functions/index.js` الفعلية — يُقترح حذفها لاحقاً.
