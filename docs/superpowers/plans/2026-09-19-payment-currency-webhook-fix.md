# إصلاح عملة الفاتورة + تحديث حالة الدفع + شريط الأخطاء — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** إصلاح ثلاث مشاكل في مسار الحجز والدفع على PWA: (1) فاتورة فواتيرك تُصدر بجنيه مصري بدل ريال، (2) الموعد لا يتحول إلى «مدفوع» بعد الدفع لأن توقيع الويب هوك يُرفض، (3) شريط أخطاء الإنتاج يغطي أسفل الشاشة — ثم اختبار E2E كامل ببطاقة فواتيرك التجريبية.

**Architecture:** إصلاح الخادم أولاً (وحدة تحقق توقيع نقية + أولوية عملة من الخادم)، ثم إصلاح بيانات Firestore (عملة الأطباء)، ثم طبقة Flutter (حقل عملة في الموديلات + عرض موحد + دورة تحقق خادمية دورية)، ثم نشر واختبار حي عبر المتصفح.

**Tech Stack:** Flutter Web + Riverpod، Cloud Functions for Firebase (v1, nodejs22, europe-west1)، Firestore REST API مع توكن owner، Jest (standalone)، firebase-tools CLI v15.

## Global Constraints

- قاعدة Firestore المسماة `elajtech` (ليست default) — `FirebaseFirestore.instanceFor(databaseId: 'elajtech')`.
- دوال السحابة region `europe-west1` دائماً.
- لا نثق أبداً بقيم fee/currency القادمة من العميل في الخادم.
- بناء الويب يجب أن يمر عبر `build_web.ps1` (يتحقق من مفتاح reCAPTCHA داخل main.dart.js قبل النشر) — منع تكرار حادثة الانهيار.
- واجهة المستخدم بالعربية؛ تعرض العملة من مصدر موحد `CurrencyConstants`.
- `functions/.env` حالياً: `FAWATERAK_VENDOR_KEY=FAWATERAK.2568` — سنعلم أن فواتيرك يوقّع فعلياً بمفتاح API وليس vendor key (مُثبت أدناه).
- مفتاح API لفواتيرك يُقرأ من `system_config/fawaterk_settings.apiKey` (يبدأ بـ "Bearer " ويجب تجريده قبل HMAC).

## مراجعة النقاش (Debate v2 — 2026-09-19)

نوقشت الخطة في جلسة Claude Code منفصلة (`--read-only`, session `f014c0a2-8b11-4688-ba20-79427d9ecb9a`) وانتهت بحكم **REJECT** على v1. تحققتُ من ادعاءاته ضد الكود — كلها صحيحة — ودُمجت التعديلات التالية في هذه النسخة:

1. **🔒 P0 — ثغرة تزوير دفع (كانت ستُفتح بخطة v1!)**: `firestore.rules:409-412` تجعل `system_config` كله مقروءاً للعامة (`allow read: if true`)، و`initiateFawaterkPayment` يخزّن `paymentInvoiceKey` في مستند الموعد (index.js:3775) الذي يستطيع المريض قراءته. لو قبلنا توقيعاً محسوباً بمفتاح API مأخوذاً من Firestore (كما في v1) لاستطاع أي مريض قراءة `apiKey` + `invoiceKey` الخاص به، وحساب الـ HMAC محلياً، وإرسال ويب هوك مزوّر يعلّم موعده «مدفوعاً» مجاناً. **العلاج المدمج**: (أ) إغلاق قراءة `fawaterk_settings` في القواعد بشرط داخل الماتش العام (قواعد Firestore بمنطق OR — قاعدة `if false` متداخلة لا تُلغي `if true` العامة!)، (ب) سلاسل التوقيع من env أولاً (لا يصل للعملاء أبداً) ونسخة Firestore احتياطاً بعد إغلاق القراءة.
2. **P0 — القفل الأبدي للسلوتس**: معاملة فرع `paid` تُنشئ أقفال `appointment_slots` دائمة قبل أي فحص للإلغاء — ويب هوك متأخر على موعد ملغى يقفل موعد الطبيب للأبد. v2: إعادة قراءة الموعد داخل المعاملة، وعند `cancelled` لا تُنشأ أقفال إطلاقاً.
3. **P0 — الموديل الخاطئ**: `book_appointment_screen.dart:33` يعرّف `final UserModel doctor;` — v1 عدّلت `doctor_model.dart` وهو ميت لهذه الشاشة ولن يترجم الكود. v2: الحقل على `UserModel` (`user_model.dart`: constructor ~88، fromJson ~173، حقل ~323، toJson 383، copyWith 429) + إضافة `AppointmentModel.currency` أيضاً.
4. **P0 — حلقة TDD لن تعمل**: `jest.config.standalone.js` يقصر `testMatch` على `env-vars.test.js` فقط — v2 تضيف ملف الاختبار الجديد إليه أولاً.
5. **P1 — مواضع «ريال» إضافية فاتت v1**: `doctor_profile_screen.dart:321` و`admin_doctor_detail_screen.dart:862` — أُضيفت للمهمة 4.
6. **P2 — أمان الإقلاع**: `installWebErrorReporter()` يعمل قبل `runApp`؛ أي استثناء فيه يسقط التطبيق — v2 تلفه بـ try/catch وتُبقي نمط التنظيف اليدوي القائم بدل `childNodes.toDart`.
7. **P1 — لا نقطة تراجع**: v2 تضيف checkpoint بين موجة نشر الدوال وموجة نشر الويب + حذف `.tmp-diagnostics/` (يحتوي توكنات owner) **قبل** أي `git add -A`.
8. مسار الباقات يشارك نفس بوابة `isVerified` فيُصلَح تلقائياً بنفس التغيير، وعملة الباقات (`index.js:3904`) آمنة أصلاً ولم تُمس.

## الأدلة التشخيصية (مكتشفة قبل كتابة الخطة — 2026-09-19)

1. **العملة EGP**: طبيب «عبد الرحمن محمد» (`MXm0nSq4moc635STi8Miijam4M92`): `consultationFee=100, currency=null, phone=+201552406544`. الكود في `book_appointment_screen.dart:201-208` يستنتج العملة من مقدمة الهاتف (+20/01 → EGP)، والـ CF عند `functions/index.js:3560` (`doctorData.currency || clientCurrency || 'SAR'`) تأخذ EGP من العميل. الفاتورة 1107232 صدرت 100 **EGP** بينما الواجهة تعرض «100 ريال» مثبتة (`book_appointment_screen.dart:780`, `payment_status_screen.dart:408`, `payment_success_dialog.dart:115`). موديلات Doctor/Appointment لا تحتوي حقل currency أصلاً.
2. **التحديث لا يحدث أصلاً (ليس بطيئاً)**: فاتورة المستخدم 1107232 مدفوعة فعلاً لدى فواتيرك (`paid=1, 2026-09-19T07:05:27Z, Card, EGP 100`) لكن الموعد `MOmgWyIZy46xKQ9ZbmQX` ما زال `unpaid` حتى 07:20Z. سجلات Cloud Logging تُظهر أن `fawaterkWebhook` **استلم** الويب هوك بعد ثانية واحدة (07:05:28Z) لكنه رفضه: `❌ Webhook signature verification failed. Computed: b49c9fbb… Received: 35641999…`. المطابقة المحلية بالإثبات الحاسم: `HMAC-SHA256("InvoiceId=1107232&InvoiceKey=plCH0y1d6RX3UEN&PaymentMethod=Card", key=API_KEY)` = **35641999… تطابق تام**، بينما الحساب بمفتاح vendor `FAWATERAK.2568` = b49c9fbb… (النفس الذي حسبته الدالة). أي أن فواتيرك يوقّع بمفتاح API والدالة تتحقق بمفتاح vendor → رفض دائم. الشاشة تنتظر الويب هوك فقط لأن `verifyAppointmentFawaterkPayment` (التحقق السحبي البديل) يُستدعى مرة واحدة عند فتح شاشة الانتظار فقط (`payment_status_screen.dart:63-66`) وليس دورياً.
3. **موعدان عالقان مدفوعان لدى فواتيرك وغير مدفوعين عندنا**: `Sn9ojgNPGLKLTiyRnvNV` (فاتورة 1107231، key `5Ah4sbH2uAdSFvp`) و `MOmgWyIZy46xKQ9ZbmQX` (فاتورة 1107232، key `plCH0y1d6RX3UEN`).
4. **شريط الأخطاء**: ليس debug mode — هو `installWebErrorReporter()` في `lib/core/debug/web_error_reporter.dart` المستدعى دائماً على الويب من `lib/app/app_bootstrapper.dart:85` (بدون بوابة debug). يظهر فقط عند وقوع أخطاء غير ملتقطة (آخر 5 عناصر، ارتفاع 32% من الأسفل، `pointerEvents:none`). الصورة تعني أن أخطاء Uncaught متكررة تحدث فعلاً في الإنتاج — سجلاتها مصغّرة (main.dart.js) وتحتاج تشخيصاً بالمتصفح.

---

### Task 1: أمن الويب هوك — توقيع من env + إغلاق قراءة المفاتيح + حارس السلوتس (TDD)

**Files:**
- Create: `functions/payment_hash_utils.js`
- Create: `functions/test/payment_hash_utils.test.js`
- Modify: `functions/jest.config.standalone.js` (توسيع testMatch)
- Modify: `functions/index.js` (داخل `exports.fawaterkWebhook` ~سطر 4011-4180)
- Modify: `firestore.rules` (~سطر 409 — ماتش system_config العام)

**Interfaces:**
- Produces: `computeFawaterakHash(secret, invoiceId, invoiceKey, paymentMethod): string` و `isWebhookHashValid(hashKey, invoiceId, invoiceKey, paymentMethod, secrets: string[]): boolean` (تصدير CommonJS) — تستخدمهما index.js واختبارات Jest standalone. القاعدة الجديدة: `system_config/fawaterk_settings` غير مقروءة للعملاء.

- [ ] **Step 1: وسّع testMatch أولاً (وإلا فلن يُكتشف ملف الاختبار أصلاً)**

في `functions/jest.config.standalone.js` استبدل:

```js
  testMatch: ['**/test/env-vars.test.js'],
```

بـ:

```js
  testMatch: ['**/test/env-vars.test.js', '**/test/payment_hash_utils.test.js'],
```

- [ ] **Step 2: اكتب الاختبار الفاشل**

```js
// functions/test/payment_hash_utils.test.js
process.env.NODE_ENV = 'test';
const crypto = require('crypto');
const { computeFawaterakHash, isWebhookHashValid } = require('../payment_hash_utils');

describe('Fawaterak webhook hash validation', () => {
  const QUERY = 'InvoiceId=1107232&InvoiceKey=plCH0y1d6RX3UEN&PaymentMethod=Card';
  const sign = (secret) => crypto.createHmac('sha256', secret).update(QUERY).digest('hex');

  test('accepts hash signed with the API key (Fawaterak staging behavior)', () => {
    expect(isWebhookHashValid(sign('staging_api_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(true);
  });

  test('accepts hash signed with the vendor key', () => {
    expect(isWebhookHashValid(sign('FAWATERAK.2568'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(true);
  });

  test('strips "Bearer " prefix from API-key secrets before hashing', () => {
    expect(isWebhookHashValid(sign('staging_api_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['Bearer staging_api_key'])).toBe(true);
  });

  test('rejects a hash not signed with any configured secret', () => {
    expect(isWebhookHashValid(sign('attacker_key'), '1107232', 'plCH0y1d6RX3UEN', 'Card',
      ['FAWATERAK.2568', 'staging_api_key'])).toBe(false);
  });

  test('rejects missing/empty hashKey', () => {
    expect(isWebhookHashValid('', '1107232', 'plCH0y1d6RX3UEN', 'Card', ['x'])).toBe(false);
    expect(isWebhookHashValid(undefined, '1107232', 'plCH0y1d6RX3UEN', 'Card', ['x'])).toBe(false);
  });
});
```

- [ ] **Step 3: شغّله للتأكد من الفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/payment_hash_utils.test.js`
Expected: FAIL — `Cannot find module '../payment_hash_utils'`

- [ ] **Step 4: اكتب الوحدة**

```js
// functions/payment_hash_utils.js
const crypto = require('crypto');

/**
 * Fawaterak signs the webhook with HMAC-SHA256 over
 * "InvoiceId=..&InvoiceKey=..&PaymentMethod=..". Staging signs with the API
 * key while live accounts sign with the vendor key — we accept either.
 */
const clean = (s) => (s === null || s === undefined ? '' : s.toString().trim());

function computeFawaterakHash(secret, invoiceId, invoiceKey, paymentMethod) {
  const queryParam = `InvoiceId=${clean(invoiceId)}&InvoiceKey=${clean(invoiceKey)}&PaymentMethod=${clean(paymentMethod)}`;
  return crypto.createHmac('sha256', clean(secret).replace(/^Bearer /, '')).update(queryParam).digest('hex');
}

function isWebhookHashValid(hashKey, invoiceId, invoiceKey, paymentMethod, secrets) {
  const received = clean(hashKey).toLowerCase();
  if (!received) return false;
  return (secrets || []).filter(Boolean).some(
    (secret) => computeFawaterakHash(secret, invoiceId, invoiceKey, paymentMethod).toLowerCase() === received
  );
}

module.exports = { computeFawaterakHash, isWebhookHashValid };
```

- [ ] **Step 5: شغّل الاختبار ليَمُرّ**

Run: `cd functions && npx jest --config jest.config.standalone.js test/payment_hash_utils.test.js`
Expected: PASS (5 tests)

- [ ] **Step 6: اربط الوحدة في fawaterkWebhook داخل index.js — سلاسل من env أولاً**

أضف أعلى الملف (بقية الـ requires):

```js
const { isWebhookHashValid } = require('./payment_hash_utils');
```

واستبدل كتلة التحقق الحالية داخل `fawaterkWebhook` (المصدر: مفتاح vendor من env + كتلة `queryParam`/`computedHash`/`isVerified`):

```js
      const payment_method_val = body.payment_method || body.paymentMethod || '';
      // فواتيرك staging يوقّع الويب هوك بمفتاح API (مُثبت 2026-09-19 بمطابقة HMAC).
      // ترتيب السلاسل: env أولاً (لا يصل للعملاء أبداً)، ثم نسخة Firestore كاحتياط —
      // ويجب أن تكون قراءة fawaterk_settings مغلقة في firestore.rules قبل اعتمادها
      // (Step 8) وإلا صار المفتاح قابلًا للسرقة من أي عميل.
      const fkSettingsSnap = await db.collection('system_config').doc('fawaterk_settings').get();
      const fkSettings = fkSettingsSnap.exists ? fkSettingsSnap.data() : {};
      const signingSecrets = [
        process.env.FAWATERAK_API_KEY || process.env.FAWATERK_API_KEY,
        fkSettings.apiKey,
        process.env.FAWATERAK_VENDOR_KEY,
        fkSettings.vendorKey,
      ].filter(Boolean);

      if (signingSecrets.length === 0) {
        console.error('❌ No Fawaterak signing secret configured (env API/vendor key, or fawaterk_settings)');
        return res.status(500).json({ success: false, message: 'Internal Server Error: configuration missing' });
      }

      const isVerified = isWebhookHashValid(hashKey, inv_id, inv_key, payment_method_val, signingSecrets);
```

(ملاحظة: قيمة `FAWATERAK_API_KEY` في `functions/.env` بلا بادئة Bearer بينما نسخة Firestore بها — وحدة `payment_hash_utils` تجرّد البادئة من كلا الشكلين، واختبار Step 2 يغطي ذلك.)

- [ ] **Step 7: أعد بناء معاملة فرع paid — لا أقفال للمواعيد الملغاة مهما تأخر الدفع**

استبدل كتلة `if (inv_status === 'paid') { await db.runTransaction(...) }` كاملةً:

```js
      if (inv_status === 'paid') {
        await db.runTransaction(async (transaction) => {
          // ── ALL READS FIRST (Firestore requirement) ──
          // نعيد قراءة الموعد داخل المعاملة: الحالة قد تكون تغيرت (إلغاء)
          // بين لحظة الاستعلام الأولي ولحظة المعاملة.
          const freshApptDoc = await transaction.get(appointmentRef);
          const fresh = freshApptDoc.exists ? freshApptDoc.data() : appointmentData;
          const wasCancelled = fresh.status === 'cancelled';

          const slotDoc = await transaction.get(slotRef);
          const patientSlotDoc = await transaction.get(patientSlotRef);

          // ── ALL WRITES AFTER ──
          if (wasCancelled) {
            // إلغاء ثم اكتمال الدفع متأخراً: نثبت الحقيقة المالية (paid) فقط،
            // ولا نُحيي أي قفل موعد — إنشاء قفل دائم هنا كان يعطّل موعد
            // الطبيب إلى الأبد. الاسترداد قرار للمسؤول من لوحة الإدارة.
            transaction.update(appointmentRef, { paymentStatus: 'paid' });
          } else {
            if (slotDoc.exists) {
              transaction.update(slotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(slotRef, {
                appointmentId: appointmentId,
                patientId: fresh.patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            if (patientSlotDoc.exists) {
              transaction.update(patientSlotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(patientSlotRef, {
                appointmentId: appointmentId,
                patientId: fresh.patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            transaction.update(appointmentRef, {
              paymentStatus: 'paid',
              status: 'pending'
            });
          }
        });

        console.log(`✅ Appointment ${appointmentId} updated to paid${appointmentData.status === 'cancelled' ? ' (kept cancelled — late payment, refund review)' : '/pending'}`);
```

- [ ] **Step 8: أغلق قراءة مفاتيح فواتيرك في firestore.rules**

قواعد Firestore بمنطق OR: قاعدة `allow read: if false` متداخلة **لا تُلغي** `allow read: if true` العامة — الحظر يجب أن يكون شرطاً داخل الماتش العام. في `firestore.rules` (~409) استبدل:

```
    match /system_config/{configId} {
      allow read: if true;
      allow write: if isAdmin();
    }
```

بـ:

```
    match /system_config/{configId} {
      // fawaterk_settings تحمل apiKey لا يجوز وصوله للعملاء إطلاقاً —
      // دوال السحابة تقرأه عبر Admin SDK الذي يتجاوز القواعد.
      allow read: if configId != 'fawaterk_settings';
      allow write: if isAdmin();
    }
```

(تحقق أولاً بـ `grep -rn "fawaterk_settings" lib --include=*.dart` أنه لا يوجد قارئ عميل مشروع — النتيجة المرجعية عند كتابة الخطة: لا شيء.)

- [ ] **Step 9: انشر القواعد ثم الدالة (بالترتيب — القواعد قبل اعتماد نسخة Firestore كسرّ)**

Run: `cd "C:\Users\moham\Documents\Androcare360 app\Androcare 360" && firebase deploy --only firestore:rules --project elajtech-fc804 && firebase deploy --only functions:fawaterkWebhook --project elajtech-fc804`
Expected: `✔ Deploy complete!` مرتين.

- [ ] **Step 10: Commit**

```bash
git add functions/payment_hash_utils.js functions/test/payment_hash_utils.test.js functions/jest.config.standalone.js functions/index.js firestore.rules
git commit -m "fix(payments): webhook HMAC via env-first secrets, close public fawaterk_settings reads, no slot locks for cancelled late-paid bookings"
```

---

### Task 2: إصلاح الموعدَين العالقَين بإعادة إرسال ويب هوك موقّع حقيقياً

عملية بيانات عبر مسار الإنتاج الحقيقي — تُثبت إصلاح Task 1 حياً قبل أي اختبار يدوي. (يستخدم نفس أجسام الويب هوك المسجلة في Cloud Logging.)

ملاحظات المناقشة المدمجة: الإعادة **idempotent** — تكرارها يحدث نفس التحديثات بلا أثر تراكمي؛ وإذا كان `Sn9ojgNPGLKLTiyRnvNV` ملغَياً فمعاملة Task 1 المعدلة (Step 7) ستسجّل `paymentStatus='paid'` دون إنشاء أي أقفال أو إحياء الموعد.

**Files:**
- Create (مؤقت): `.tmp-diagnostics/replay_webhook.sh` — يُحذف في Task 8.

**Interfaces:**
- Consumes: `system_config/fawaterk_settings.apiKey` (لحساب hashKey)، رابط `https://europe-west1-elajtech-fc804.cloudfunctions.net/fawaterkWebhook`.
- Produces: موعدان `paymentStatus='paid'` في Firestore.

- [ ] **Step 1: جهّز توكن owner وجسمَي الويب هوك**

```bash
cd "C:\Users\moham\Documents\Androcare360 app\Androcare 360"
node -e "
const crypto=require('crypto');
const fk=JSON.parse(require('fs').readFileSync('.tmp-diagnostics/fk.json','utf8'));
const key=fk.apiKey.replace(/^Bearer /,'');
for(const inv of [{id:'1107231',k:'5Ah4sbH2uAdSFvp'},{id:'1107232',k:'plCH0y1d6RX3UEN'}]){
  const body={invoice_id:String(inv.id),invoice_key:inv.k,payment_method:'Card',invoice_status:'paid',
    hashKey:crypto.createHmac('sha256',key).update('InvoiceId='+inv.id+'&InvoiceKey='+inv.k+'&PaymentMethod=Card').digest('hex')};
  require('fs').writeFileSync('.tmp-diagnostics/wh_'+inv.id+'.json',JSON.stringify(body));
}
console.log('bodies written');
"
```

- [ ] **Step 2: أرسل الطلبين وتحقق من 200**

```bash
for f in .tmp-diagnostics/wh_1107231.json .tmp-diagnostics/wh_1107232.json; do
  curl -s -o /tmp/wh_resp.txt -w "%{http_code}\n" -X POST \
    "https://europe-west1-elajtech-fc804.cloudfunctions.net/fawaterkWebhook" \
    -H 'Content-Type: application/json' --data @$f
  cat /tmp/wh_resp.txt; echo
done
```
Expected: `200` + `{"success":true,...}` مرتين. أي 400 يعني أن إصلاح Task 1 لم ينتشر — أعد التحقق قبل المتابعة.

- [ ] **Step 3: تحقق من Firestore أن الموعدَين صارا paid**

(نفس نمط قراءة المستند المباشر بـ token المستخدم في `.tmp-diagnostics/run.sh` على `appointments/Sn9ojgNPGLKLTiyRnvNV` و `appointments/MOmgWyIZy46xKQ9ZbmQX`.)
Expected: `paymentStatus: "paid"`؛ ملاحظة: إن بقي أحد الاثنين `status:"cancelled"` فهذا هو سلوك الحارس المقصود (دفع متأخر على موعد ملغى — يُرفع للمستخدم لقرار الاسترداد).

- [ ] **Step 4: حدّث ذاكرة الجلسة بالنتيجة** (بلا commit — تغيير بيانات فقط)

---

### Task 3: توحيد العملة في الخادم + بيانات Firestore

**Files:**
- Modify: `functions/index.js:3518` و `:3560`
- Modify: `functions/test/fawaterak-payment.test.js` (اختبار emulator جديد — يتطلب Java، يُلتزم بلا تشغيل محلي كالسابق)
- بيانات: `system_config/payment_settings.currency='SAR'` + `currency:'SAR'` لكل مستندات الأطباء.

**Interfaces:**
- Consumes: `paymentSettings` المحمّلة أصلاً في `initiateFawaterkPayment` (سطر 3541).
- Produces: عقود فواتير بعملة SAR دائماً إلا إذا نصّ مستند الطبيب غير ذلك صراحة.

- [ ] **Step 1: عدّل الـ CF**

سطر 3518 — احذف استلام عملة العميل:

```js
    const { doctorId, date, timeSlot, fee: clientFee, isVideoConsultation, notes } = data;
```

سطر 3560 — استبدل:

```js
    const currency = doctorData.currency || clientCurrency || 'SAR';
```

بـ:

```js
    // العملة من مستند الطبيب ثم الإعداد العام ثم SAR — لا نثق بعملة العميل
    // (كان يُستنتج من مقدمة رقم الهاتف فيظهر جنيه مصري لأطباء اختبار مصريين).
    const currency = doctorData.currency || paymentSettings.currency || 'SAR';
```

ملاحظة المناقشة: مسار الباقات `initiatePackageFawaterkPayment` (سطر ~3904) يعتمد `packageData.currency || 'SAR'` — آمن أصلاً ولا يُمس بهذا التغيير؛ وفرع باقات الويب هوك يشارك نفس بوابة `isVerified` فيستفيد من Task 1 تلقائياً.

- [ ] **Step 2: أضف اختبار emulator لترتيب الأولوية** في `functions/test/fawaterak-payment.test.js` داخل describe 2:

```js
    test('currency: doctor doc wins over client value; defaults to SAR', async () => {
      const egpDoctor = createDoctorFixture({ id: 'doctor_cur_egp', consultationFee: 100, currency: 'EGP' });
      const sarDoctor = createDoctorFixture({ id: 'doctor_cur_null', consultationFee: 100 });
      delete sarDoctor.currency;
      const patient = createPatientFixture({ id: 'patient_cur_01' });
      await db.collection('users').doc(egpDoctor.id).set(egpDoctor);
      await db.collection('users').doc(sarDoctor.id).set(sarDoctor);
      await db.collection('users').doc(patient.id).set(patient);
      const context = createMockContext(patient.id);
      const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString().split('T')[0] + 'T00:00:00.000Z';

      const r1 = await functionsTest.wrap(initiateFawaterkPayment)({ doctorId: egpDoctor.id, date: tomorrow, timeSlot: '06:00 م', currency: 'SAR' }, context);
      const r2 = await functionsTest.wrap(initiateFawaterkPayment)({ doctorId: sarDoctor.id, date: tomorrow, timeSlot: '06:30 م' }, context);
      // r1: الطبيب مصرّح EGP فيفوز حتى لو أرسل العميل SAR
      expect(r1.bypassedPayment === false && r1.invoiceId !== 'FREE_CONSULTATION').toBe(true);
      const appt1 = await db.collection('appointments').doc(r1.appointmentId).get();
      expect(appt1.data().currency).toBe('EGP');
      // r2: بلا عملة في المستند وبلا إعداد → SAR
      const appt2 = await db.collection('appointments').doc(r2.appointmentId).get();
      expect(appt2.data().currency).toBe('SAR');
      await db.collection('appointments').doc(r1.appointmentId).delete();
      await db.collection('appointments').doc(r2.appointmentId).delete();
    });
```

- [ ] **Step 3: حاول تشغيله (محاكيات Firebase تحتاج Java غير مثبت — موثق سلفاً)**

Run: `cd functions && npm run test:emulator`
Expected: فشل بيئي `Could not spawn java -version` — مسموح؛ الالتزام بالاختبار يُوثق والتعويض Task 8 E2E حي.

- [ ] **Step 4: صحح بيانات Firestore (owner token)**

```bash
cd "C:\Users\moham\Documents\Androcare360 app\Androcare 360"
AT=$(cat .tmp-diagnostics/at.txt)
BASE="https://firestore.googleapis.com/v1/projects/elajtech-fc804/databases/elajtech"
# 1) payment_settings.currency = 'SAR'
curl -s -X PATCH "$BASE/documents/system_config/payment_settings?updateMask.fieldPaths=currency" \
  -H "Authorization: Bearer $AT" -H 'Content-Type: application/json' -d '{"fields":{"currency":{"stringValue":"SAR"}}}' | head -c 120; echo
# 2) كل الأطباء: currency = 'SAR'
curl -s -X POST "$BASE/documents:runQuery" -H "Authorization: Bearer $AT" -H 'Content-Type: application/json' \
  -d '{"structuredQuery":{"from":[{"collectionId":"users"}],"where":{"fieldFilter":{"field":{"fieldPath":"role"},"op":"EQUAL","value":{"stringValue":"doctor"}}},"limit":200}}' \
  | node -e "
let d='';process.stdin.on('data',c=>d+=c);process.stdin.on('end',()=>{
  const rows=JSON.parse(d);
  const ids=(rows||[]).filter(x=>x.document).map(x=>x.document.name.split('/').pop());
  require('fs').writeFileSync('.tmp-diagnostics/doctor_ids.json',JSON.stringify(ids));
  console.log('doctors:',ids.length);
})"
node -e "
const ids=JSON.parse(require('fs').readFileSync('.tmp-diagnostics/doctor_ids.json','utf8'));
const {execSync}=require('child_process');
const at=require('fs').readFileSync('.tmp-diagnostics/at.txt','utf8').trim();
for(const id of ids){
  execSync('curl -s -o /dev/null -w \"%{http_code}\" -X PATCH \"https://firestore.googleapis.com/v1/projects/elajtech-fc804/databases/elajtech/documents/users/'+id+'?updateMask.fieldPaths=currency\" -H \"Authorization: Bearer '+at+'\" -H \"Content-Type: application/json\" -d \'{\"fields\":{\"currency\":{\"stringValue\":\"SAR\"}}}\'',{stdio:'inherit'});
  process.stdout.write(' '+id+'\n');
}"
```
Expected: `200` لكل عمليات PATCH، وعدد الأطباء ~21.

- [ ] **Step 5: انشر دالة initiateFawaterkPayment**

Run: `firebase deploy --only functions:initiateFawaterkPayment --project elajtech-fc804`

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/fawaterak-payment.test.js
git commit -m "fix(payments): server-side currency resolution (doctor doc -> settings -> SAR), drop phone-prefix client inference"
```

---

### Task 4: العملة في تطبيق Flutter (موديلات + عرض موحد)

**Files:**
- Modify: `lib/shared/models/user_model.dart` — **النموذج الصحيح**: شاشة الحجز تعرّف `final UserModel doctor;` (book_appointment_screen.dart:33). نقاط التعديل: constructor بعد `this.consultationFee` (~88)، fromJson بعد سطر 173، الحقل بجوار `final double? consultationFee;` (323)، toJson (كتلة 383)، copyWith (429)
- Modify: `lib/shared/models/appointment_model.dart` (سطور 87-88، 154-155، 307، 310، 363-364 + copyWith)
- Modify: `lib/core/constants/currency_constants.dart`
- Modify: `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart` (204-208، 780)
- Modify: `lib/features/patient/appointments/presentation/screens/payment_status_screen.dart:408`
- Modify: `lib/features/patient/appointments/presentation/widgets/payment_success_dialog.dart:115`
- Modify: `lib/features/doctor/profile/presentation/screens/doctor_profile_screen.dart:321` (فات بالمرة)
- Modify: `lib/features/admin/presentation/screens/admin_doctor_detail_screen.dart:862` (فات بالمرة — عرض فقط)
- Test (Create): `test/unit/shared/currency_constants_test.dart`

**Interfaces:**
- Produces: `CurrencyConstants.codeFor(String?) → String` (افتراضي 'SAR') و `CurrencyConstants.labelFor(String?) → String` (افتراضي 'ريال سعودي')؛ `UserModel.currency: String?` و `AppointmentModel.currency: String?`.

- [ ] **Step 1: اكتب الاختبار الفاشل**

```dart
// test/unit/shared/currency_constants_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:elajtech/core/constants/currency_constants.dart';

void main() {
  group('CurrencyConstants', () {
    test('codeFor: null/empty/unknown falls back to SAR', () {
      expect(CurrencyConstants.codeFor(null), 'SAR');
      expect(CurrencyConstants.codeFor(''), 'SAR');
      expect(CurrencyConstants.codeFor('usd'), 'USD'); // يمرَّر كما هو بحروف كبيرة
    });
    test('codeFor keeps explicit doctor currency', () {
      expect(CurrencyConstants.codeFor('EGP'), 'EGP');
      expect(CurrencyConstants.codeFor('sar'), 'SAR');
    });
    test('labelFor maps known codes and defaults to Saudi Riyal', () {
      expect(CurrencyConstants.labelFor('EGP'), 'جنية مصري');
      expect(CurrencyConstants.labelFor('SAR'), 'ريال سعودي');
      expect(CurrencyConstants.labelFor(null), 'ريال سعودي');
      expect(CurrencyConstants.labelFor(''), 'ريال سعودي');
    });
  });
}
```

ملاحظة: اسم الحزمة في import يجب مطابقته لـ `name:` في `pubspec.yaml` (تحقق وقت التنفيذ؛ إن كان مختلفاً استخدم المسار النسبي `package:<name>/core/constants/currency_constants.dart`).

- [ ] **Step 2: شغّله — يتوقع فشل**

Run: `flutter test test/unit/shared/currency_constants_test.dart`
Expected: FAIL — `codeFor`/`labelFor` غير معرفة.

- [ ] **Step 3: أضف المساعدات إلى currency_constants.dart**

```dart
  /// Normalizes a stored currency code; anything empty/null becomes SAR.
  static String codeFor(String? code) {
    final c = code?.trim().toUpperCase() ?? '';
    return c.isEmpty ? defaultCurrency : c;
  }

  /// Arabic display label for a stored currency code (defaults to SAR).
  static String labelFor(String? code) {
    switch (codeFor(code)) {
      case egp:
        return egpArabic;
      case sar:
      default:
        return sarArabic;
    }
  }
```

- [ ] **Step 4: شغّل الاختبار ليَمُرّ**

Run: `flutter test test/unit/shared/currency_constants_test.dart`
Expected: PASS

- [ ] **Step 5: أضف حقل currency للموديلين (UserModel أولاً — هو المعروض في شاشة الحجز)**

في `user_model.dart` — constructor (بجوار `this.consultationFee` سطر 88):

```dart
    this.currency,
```

fromJson (بعد سطر 173):

```dart
      consultationFee: (json['consultationFee'] as num?)?.toDouble(),
      currency: json['currency'] as String?,
```

الحقل (بجوار سطر 323):

```dart
  /// عملة رسوم الكشف كما في مستند المستخدم/الطبيب (null يعني SAR افتراضياً).
  final String? currency;
```

toJson (كتلة 383، بجوار consultationFee):

```dart
      'consultationFee': consultationFee,
      'currency': currency,
```

copyWith (من 429): أضف `String? currency,` للباراميترات و `currency: currency ?? this.currency,` للنسخ (اتبع نمط الحقول القائمة nullable في نفس الدالة).

في `appointment_model.dart` بنفس النمط: constructor بعد `this.paymentInvoiceId` (سطر 88)، fromJson بعد سطر 155 (`currency: json['currency'] as String?,`)، الحقل بعد سطر 310، toJson بعد سطر 364، وتحديث copyWith إن وُجد (فحص `grep -n "copyWith" lib/shared/models/appointment_model.dart`).

- [ ] **Step 6: وصّل العرض في شاشات الحجز والدفع**

`book_appointment_screen.dart` سطرا 204-208 — استبدال كتلة استنتاج الهاتف (`docCurrency`):

```dart
      // العملة من مستند الطبيب (المصدر الموحد) — أُلغي الاستنتاج من مقدمة الهاتف
      // لأنه كان يرسل EGP لأطباء اختبار مصريين رغم أن النظام بالريال السعودي.
      final docCurrency = CurrencyConstants.codeFor(widget.doctor.currency);
```

مع إضافة الاستيراد `import 'package:elajtech/core/constants/currency_constants.dart';` (إن لم يوجد). مرر `currency: docCurrency` في نداء `initiatePayment` كما هو.

سطر 780 — استبدل:

```dart
                      '${widget.doctor.consultationFee ?? 0.0} ريال',
```

بـ:

```dart
                      '${widget.doctor.consultationFee ?? 0.0} ${CurrencyConstants.labelFor(widget.doctor.currency)}',
```

`payment_status_screen.dart:408` — استبدل:

```dart
                                        _buildSummaryRow(context, 'قيمة الرسوم:', '${widget.fee} ريال'),
```

بـ:

```dart
                                        _buildSummaryRow(context, 'قيمة الرسوم:', '${widget.fee} ${CurrencyConstants.labelFor(widget.currency)}'),
```

مع إضافة `final String? currency;` و `this.currency,` لباراميترات الودجت وتمرير `currency: appointment.currency` من مواضع الإنشاء (بحث `grep -rn "PaymentStatusScreen(" lib`)، أو — أبسط — استخدام عملة الموعد من الستريم داخلياً إن كان الودجت يستقبل `appointmentId` فقط (فحص وقت التنفيذ ويُعتمد الخيار الأقل تغييراً).

`payment_success_dialog.dart:115` — نفس الفكرة:

```dart
                    _buildDetailRow(context, 'المبلغ المدفوع:', '$fee ${CurrencyConstants.labelFor(currency)}'),
```

مع تمرير `currency` من الموعد في موضع الاستدعاء `_showSuccessDialogOnce(appointment)`.

`doctor_profile_screen.dart:321` (فاتت v1 — عرض لرسوم الطبيب في بروفايله):

```dart
              value: '${user?.consultationFee ?? 0} ${CurrencyConstants.labelFor(user?.currency)}',
```

`admin_doctor_detail_screen.dart:862` (`label: 'سعر الكشف (ريال)'`): **تُترك عمداً** — نموذج إدخال المسؤول يظل بالريال السعودي سياسةً بعد توحيد العملة (وثّق القرار في رسالة الـ commit).

- [ ] **Step 7: تحقق من التحليل والاختبارات المستهدفة**

Run: `flutter analyze lib/shared/models lib/core/constants lib/features/patient/appointments 2>&1 | tail -5` ثم `flutter test test/unit/shared/currency_constants_test.dart test/unit/shared/payment_settings_test.dart`
Expected: `No issues found!` (أو لا أخطاء جديدة) و PASS.

- [ ] **Step 8: Commit**

```bash
git add lib/shared/models/doctor_model.dart lib/shared/models/appointment_model.dart lib/core/constants/currency_constants.dart lib/features/patient/appointments lib/../..
git commit -m "feat(payments): real currency end-to-end in models and booking/payment UI (SAR default)"
```

---

### Task 5: تحديث فوري — دورة تحقق خادمية دورية + عند العودة للتبويب

**Files:**
- Modify: `lib/features/patient/appointments/presentation/screens/payment_status_screen.dart:60` (+didChangeAppLifecycleState)

**Interfaces:**
- Consumes: `verifyAppointmentFawaterkPayment` CF (منشورة، europe-west1).

- [ ] **Step 1: اجعل المؤقت الدوري يستدعي التحقق الخادمي**

سطر 60 — استبدل:

```dart
    // Automatically check status every 5 seconds to ensure we catch updates if stream has any latency
    _statusCheckTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkStatusManually());
```

بـ:

```dart
    // الويب هوك قد يتأخر أو يفشل: استعلم فواتيرك مباشرة كل 10 ثوان (سحبياً)
    // حتى يتحول الموعد إلى paid خلال ثوانٍ من الدفع حتى لو فاتنا الويب هوك.
    _statusCheckTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _checkStatusManually(forceVerify: true),
    );
```

- [ ] **Step 2: أضف الاستئناف عند العودة للتبويب (web tab focus)**

الصنف يستخدم `State` — اجعله `WidgetsBindingObserver`:

```dart
class _PaymentStatusScreenState extends State<PaymentStatusScreen>
    with WidgetsBindingObserver {
  // ... الحقول القائمة كما هي

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // ... الكود القائم
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // ... الكود القائم
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عودة المستخدم من تبويب الدفع الخارجي: تحقق فوراً من فواتيرك
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkStatusManually(forceVerify: true));
    }
  }
```

- [ ] **Step 3: تحليل + اختبار**

Run: `flutter analyze lib/features/patient/appointments/presentation/screens/payment_status_screen.dart`
Expected: لا أخطاء جديدة.

- [ ] **Step 4: Commit**

```bash
git add lib/features/patient/appointments/presentation/screens/payment_status_screen.dart
git commit -m "feat(payments): server-side pull verification every 10s and on tab resume"
```

---

### Task 6: شريط الأخطاء — تجميع في كبسولة غير مزعجة + تشخيص الأخطاء الفعلية

**Files:**
- Modify: `lib/core/debug/web_error_reporter.dart` (إعادة كتابة العرض فقط)
- (فحص حي بالمتصفح — بلا تعديل ملفات إضافية)

**Interfaces:**
- Produces: نفس واجهة `installWebErrorReporter()` بلا تغيير — الاستدعاء في app_bootstrapper.dart:85 يبقى كما هو.

- [ ] **Step 1: أعد كتابة العرض كبسولة قابلة للتوسيع**

السلوك الجديد: كبسولة صغيرة أسفل-البداية (عداد أحمر + عدّاد الأخطاء) تظهر فقط بعد أول خطأ؛ النقر يوسّع/يطوي قائمة آخر 20 خطأً؛ بارامتر `?debug=1` يوسّعها تلقائياً؛ تبقى الأخطاء تُطبع في console كالسابق. الاستثناء: `pointerEvents` تصبح `'auto'` على الكبسولة فقط (ولا تغطي إلا مساحتها الصغيرة).

```dart
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Surfaces uncaught errors on the web build as a small collapsible pill.
///
/// Release-web builds only print errors to the browser console, which is
/// unreachable from a patient's phone — production failures were reported
/// as silent freezes. Collapsed by default so it never covers UI; expand by
/// tapping the pill, or append ?debug=1 to the URL to auto-expand.
void installWebErrorReporter() {
  final pill = web.HTMLButtonElement()
    ..id = 'web-error-reporter'
    ..style.position = 'fixed'
    ..style.bottom = '8px'
    ..style.left = '8px'
    ..style.zIndex = '2147483647'
    ..style.background = 'rgba(60,0,0,0.92)'
    ..style.color = '#ffd7d7'
    ..style.font = '12px/1.4 monospace'
    ..style.padding = '6px 10px'
    ..style.border = '1px solid rgba(255,120,120,0.5)'
    ..style.borderRadius = '16px'
    ..style.direction = 'ltr'
    ..style.display = 'none'
    ..textContent = '⛔ 0';
  final list = web.HTMLDivElement()
    ..id = 'web-error-reporter-list'
    ..style.position = 'fixed'
    ..style.bottom = '44px'
    ..style.left = '8px'
    ..style.right = '8px'
    ..style.maxHeight = '32%'
    ..style.overflowY = 'auto'
    ..style.zIndex = '2147483647'
    ..style.background = 'rgba(60,0,0,0.92)'
    ..style.color = '#ffd7d7'
    ..style.font = '11px/1.4 monospace'
    ..style.padding = '6px 10px'
    ..style.whiteSpace = 'pre-wrap'
    ..style.direction = 'ltr'
    ..style.display = 'none';
  web.document.body?.append(pill);
  web.document.body?.append(list);
  var count = 0;
  final entries = <String>[];

  void render() {
    pill.style.display = 'block';
    pill.textContent = '⛔ $count';
    list.childNodes.toDart.forEach(list.removeChild);
    for (final e in entries) {
      final item = web.HTMLDivElement()
        ..style.borderTop = '1px solid rgba(255,255,255,0.25)'
        ..style.padding = '4px 0'
        ..textContent = e;
      list.appendChild(item);
    }
    list.scrollTop = list.scrollHeight;
  }

  void push(String label, Object? error, [StackTrace? stack]) {
    count += 1;
    entries.add('#$count [$label] $error'
        '${stack == null ? '' : '\n$stack'}');
    while (entries.length > 20) {
      entries.removeAt(0);
    }
    render();
  }

  pill.addEventListener('click', (() {
    list.style.display = list.style.display == 'none' ? 'block' : 'none';
  }).toJS);
  // ?debug=1 يوسّع السجل تلقائياً لجلسات التشخيص الحي
  if (web.window.location.search.contains('debug=1')) {
    list.style.display = 'block';
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    push('flutter', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    push('platform', error, stack);
    return false; // let the default console dump happen too
  };
  web.window.addEventListener(
    'error',
    ((web.ErrorEvent event) {
      if (event.message.isNotEmpty) {
        push('window', event.message);
      }
    }).toJS,
  );
  web.window.addEventListener(
    'unhandledrejection',
    ((web.PromiseRejectionEvent event) {
      push('promise', event.reason.dartify());
    }).toJS,
  );
}
```

ملاحظتان من المناقشة (مدمجتان): (1) **الإقلاع قبل runApp** — أي استثناء في المُثبِّت يسقط التطبيق بالكامل، لذا في `app_bootstrapper.dart:85` يُلف الاستدعاء:

```dart
  if (kIsWeb) {
    try {
      installWebErrorReporter();
    } catch (_) {
      // فشل المراقب لا يجوز أن يمنع إقلاع التطبيق — الأخطاء تبقى في console.
    }
  }
```

(2) **تنظيف القائمة**: يُبقى النمط اليدوي المجرَّب الموجود في الملف الحالي بدل `childNodes.toDart` غير المؤكد على إصدار package:web المثبّت:

```dart
    while (list.firstChild != null) {
      list.removeChild(list.firstChild!);
    }
```

- [ ] **Step 2: تحليل**

Run: `flutter analyze lib/core/debug/web_error_reporter.dart lib/app/app_bootstrapper.dart`
Expected: No issues.

- [ ] **Step 3: Commit (البناء والنشر مع Task 8)**

```bash
git add lib/core/debug/web_error_reporter.dart lib/app/app_bootstrapper.dart
git commit -m "feat(web): collapse error reporter into non-intrusive pill with ?debug=1 auto-expand"
```

- [ ] **Step 4: شخّص الأخطاء الفعلية (بعد النشر في Task 8) عبر المتصفح**

افتح `https://androcare360.web.app/?debug=1` في متصفح الأتمتة (browser-use)، سجّل دخول بحساب `انظر info.txt`، تنقل (رئيسية → حجز → مواعيد)، ثم اقرأ `document.querySelector('#web-error-reporter-list').innerText` عبر evaluate. وثّق رسائل الأخطاء الحقيقية:
- إن كان الإصلاح بسيطاً (null-check / استثناء متوقع) → أصلحه في نفس الجلسة وcommit منفصل.
- إن كان معقداً → سجّله في التقرير النهائي كقسمة متابعة مع النص الكامل.

---

### Task 7: بناء ونشر PWA عبر السكربت الحامي

- [ ] **Step 0: نقطة تراجع (مطلوبة من المناقشة)** — قبل نشر الويب سجّل حالة ما بعد نشر الدوال: `git log --oneline -5` و`firebase functions:list --project elajtech-fc804 | grep -i fawaterk`. عند أي خلل لاحق: التراجع عن الدوال = إعادة نشر commit السابق (`git revert` ثم `firebase deploy --only functions`), والتراجع عن الويب = إعادة نشر hosting من commit سابق.

- [ ] **Step 1: بناء + فحص المفتاح + نشر**

Run: `powershell -ExecutionPolicy Bypass -File build_web.ps1`
Expected: البناء ينجح والفحص يجد `6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c` داخل build\web\main.dart.js ثم `firebase deploy --only hosting`.

- [ ] **Step 2: تجاوز كاش 3600 في متصفح الأتمتة**

عبر evaluate على الصفحة:
```js
await fetch('/', {cache: 'reload'});
await fetch('/main.dart.js', {cache: 'reload'});
if (window.caches) { const keys = await caches.keys(); await Promise.all(keys.map(k => caches.delete(k))); }
location.reload();
```

---

### Task 8: اختبار E2E حي كامل ببطاقة فواتيرك التجريبية + تنظيف وتوثيق

- [ ] **Step 1: مسار الحجز حتى صفحة فواتيرك** (متصفح الأتمتة على `https://androcare360.web.app/`)

دخول `انظر info.txt` → اختيار طبيب **عبد الرحمن محمد** → موعد متاح → التأكد أن ملخص الرسوم يعرض **«100 ريال سعودي»** → «تأكيد الحجز».

Expected: صفحة فواتيرك تفتح والمجموع **100 SAR** (وليس EGP) — قرار Task 3.

- [ ] **Step 2: الدفع بالبطاقة التجريبية**

`انظر info.txt` (بطاقة فواتيرك test). اختر «البطاقة الائتمانية» وأكمل.

Expected: نجاح الدفع، redirect لصفحة النجاح.

- [ ] **Step 3: التحقق من التحديث الفوري**

عد لتبويب التطبيق (شاشة انتظار الدفع ما زالت مفتوحة).
Expected: خلال ≤ 10 ثوان تظهر رسالة نجاح الدفع (دورة التحقق السحبي)، وحالة الموعد في Firestore `paid`، ويوجد مستند `payment_webhook_logs/` للفاتورة الجديدة (الويب هوك بقى حياً هذه المرة).

- [ ] **Step 4: تبويب المواعيد**

Expected: الموعد يظهر بحالة مؤكد/مدفوع دون أي pull-to-refresh.

- [ ] **Step 5: قراءة سجل أخطاء الكبسولة (استكمال Task 6 Step 4)**

`?debug=1` أثناء المسار كله، وثّق أي أخطاء جديدة ظهرت وأصلح البسيط منها.

- [ ] **Step 6: تنظيف البيانات المؤقتة**

- حذف موعد/مواعيد الـ E2E الجديدة إن طلب المستخدم (أو تركها كأدلة).
- **حذف `.tmp-diagnostics/` بالكامل (يحتوي توكن owner في `at.txt` وأك `/ak.txt`) قبل أي `git add -A` أو commit يلمس ملفات غير مقصودة** — تحقق بـ `git status --short | grep tmp-diagnostics` أنه غير متتبَّع ثم `rm -rf .tmp-diagnostics`.
- تأكيد من المستخدم بشأن الموعد الملغى المدفوع `Sn9ojgNPGLKLTiyRnvNV` (استرداد staging محتمل).

- [ ] **Step 7: توثيق + ذاكرة**

- تحديث `docs/pwa-web-build.md` (ملاحظة توقيع فواتيرك بمفتاح API).
- تحديث ملف الذاكرة الدائمة بنتائج E2E.
- Commit نهائي:

```bash
git add docs/pwa-web-build.md
git commit -m "docs: Fawaterak signs webhooks with API key (staging) — documented"
```

---

## Self-Review

- **Spec coverage**: (1) العملة EGP→SAR: Tasks 3+4 ✅ (2) عدم تحديث الموعد: Task 1 (جذر الويب هوك) + Task 2 (إصلاح العالق) + Task 5 (تحديث فوري) ✅ (3) شريط الأخطاء: Task 6 ✅ (4) اختبار مسار الحجز ببطاقة المستخدم: Task 8 ✅.
- **Placeholder scan**: لا يوجد TBD/TODO؛ كل الخطوات بكود/أوامر كاملة. الموضعان المعلّمان على فحص وقت التنفيذ (import package name، تمرير currency للـ dialog) محددان ببديل واضح لا يوقف التنفيذ.
- **Type consistency**: `codeFor/labelFor` مستخدمة بنفس التواقيع في Task 4؛ `isWebhookHashValid(hashKey, invoiceId, invoiceKey, paymentMethod, secrets)` بنفس الترتيب في الوحدة والاختبار والاستدعاء؛ حقلي `currency: String?` في الموديلين متسقان مع `CurrencyConstants.codeFor(widget.doctor.currency)`.
