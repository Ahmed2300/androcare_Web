# إصلاح وصول إشعارات الويب (PWA) — خطة تنفيذية v3 (بعد جولتي مراجعة §15.3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** وصول كل الإشعارات الخادمية (مكالمة واردة، تذكير 30 دقيقة، حجز، سجلات طبية، رفض مكالمة) إلى لوحة إشعارات النظام على جهاز مريض الـ PWA حتى وهو في الخلفية، عبر كسر الحارسين الخادميين الذين يسكتان مسار الويب، وإصلاح دورة حياة `fcmTokenWeb` (تسجيل/شفاء ذاتي/تشخيص/مؤشر صحة).

**Architecture:** الإرسال الخادم للتذكيرات/الحجوزات سليم ومثبت حياً — `sendToUser` (functions/index.js:3005) يرسل لقناتين (`fcmToken` جوال + `fcmTokenWeb` ويب) والـ Service Worker يعرض كل شيء. المشكلتان المثبتتان: **(أ) حارسان خادميان يقتلان مسار ويب المكالمات** — `sendVoIPNotification` (functions/index.js:1555) يرجع مبكراً عند غياب `fcmToken`/`voipToken` قبل الوصول إلى `sendWebCallMessage` (المستدعاة في ~1746)، ونفس النمط في `sendMissedCallNotification` (functions/index.js:455)؛ فمريض PWA-only أو من نُظِّف توكن جواله الميت لا تصله المكالمة إطلاقاً. **(ب) دورة حياة توكن الويب** — يموت بصمت، يُنظَّف خادمياً بلا أثر تشخيصي وبطابع زمني يتيم، ولا يُعاد تسجيله إلا بفتح الـ PWA مع صلاحية ممنوحة وبلا أي مؤشر للمستخدم أو الطبيب. الخطة تعالج الاثنين: مهمتان خادميتان (كسر الحارسين + تشخيص/تنظيف نظيف)، ثم شفاء ذاتي عند عودة التبويب، مؤشر صحة، بانر مشترك مريض+طبيب، تقوية رنين الـ SW، وتحقق E2E حي.

**Tech Stack:** Firebase Cloud Functions (Node 18, `functions/index.js`), Firebase Admin Messaging (Web Push data-only للمكالمات + notification messages لغيرها), Flutter 3.47.4 web (`firebase_messaging` compat SW 11.9.1), Firestore (database `elajtech`), Jest standalone (بلا محاكيات), flutter_test.

## Global Constraints

- الإشعارات الويبية للمكالمات data-only (لا `notification` payload) — الـ SW هو من يعرضها؛ رسائل التذكير/الحجز تبقى بحقول `notification` (تُعرض آلياً على أندرويد) — لا تحويل data-only.
- نشر الويب حصراً عبر `.\build_web.ps1` (VAPID + RECAPTCHA مع تحقق ما قبل النشر) — يمنع حادثة 2026-09-18.
- اختبارات functions حصراً عبر `npx jest --config jest.config.standalone.js` من مجلد `functions/` — الملف الجديد يُضاف يدوياً إلى قائمة `testMatch` السماحية (11 ملفاً قائماً).
- اختبارات مصفوفات JS: استخدم `.find()` — لا `firstWhere` (صياغة Dart غير موجودة في JS).
- معالجات `catchError` على `Future<T>` يجب أن ترجع قيمة من نوع T وإلا كسر المحلل (`body_might_complete_normally_catch_error`).
- **اختبارات الإرسال الحي في functions:** `shouldSkipPushNotifications()` (functions/index.js:407-409) يتخطى الإرسال عندما `NODE_ENV === 'test'` (jest يضبطه آلياً). النمط الإلزامي (من `test/record-outcome-notifications.test.js:5-10,69-73`): بعد `require('../index')` داخل `beforeAll` اضبط `process.env.NODE_ENV = 'test-live-push'` واستعده في `afterAll`.
- `FieldValue.serverTimestamp()` لا `Timestamp` في كتابات Firestore من الدوال.
- نشر الدوال يُتبع بتحقق سجلات حية — نشر ناقص يترك 401 (درس 2026-09-21)؛ على هذه الآلة: `$env:FUNCTIONS_DISCOVERY_TIMEOUT=120` (PowerShell).
- نسخ قواعد Firestore مكررة (جذر + `firebase_backend/`) — لا تعديل قواعد في هذه الخطة.
- لغة الواجهة عربية؛ `debugPrint` بلا حارس `kDebugMode` مخالفة (§7.1) — لا تُنسخ من الكود القائم.
- قواعد §15: بعد كل تعديل كود `clean-code-guard`، وبعد كل تعديل اختبارات `test-guard`، قبل كل commit.

## ملخص التشخيص (الأدلة الحية — 2026-09-26 + جولتا مراجعة §15.3)

**السبب الجذري (أ) — حارس خادمي يقتل ويب المكالمات:** `sendVoIPNotification` (functions/index.js:1598-1619) يرجع مبكراً عند `!fcmToken && !voipToken` **قبل** `sendWebCallMessage` في ~1746، ويسجّل `call_error/fcm_token_missing`. كذلك `sendMissedCallNotification` (functions/index.js:465-467) يرجع عند `!fcmToken` قبل نداء الويب. والنمط الصحيح موجود في `endAgoraCall` (functions/index.js:1962) حيث نداء الويب خارج حارس التوكن. **وفجوة شقيقة:** `sendCallDeclinedNotification` (functions/index.js:500-529) بلا قناة ويب إطلاقاً — بعد Task 6 سيملك أطباء الويب توكنات فلن يصلهم رفض المريض للمكالمة.

**السبب الجذري (ب) — موت توكن الويب بصمت:** `fcmTokenWeb` للمريض ميت/محذوف، فتفشل إرساليات قناة الويب بصمت (`no_token`/تنظيف تلقائي)، ويبقى الإشعار الداخلي فقط (مرآة `notifications`).

الأدلة من الإنتاج:
1. مستند `as@gmail.com` (مريض): `fcmTokenWeb` **غائب** مع `fcmTokenWebUpdatedAt = 2026-09-23T05:07` — طابع يتيم يثبت نمط التنظيف الناقص في `sendToUser.sendToOne` (functions/index.js:3059-3065 يحذف التوكن وحده؛ كل مواضع التنظيف الأخرى تحذف الحقلين معاً: functions/index.js:3107-3110، fcm_service.dart:802-803، fcm_service.dart:1015-1018).
2. `notification_logs`: الويب سُلِّمت بنجاح `{"ok":true}` يومي 09-22/09-23 (تذكير + حجز) → مسار `sendToUser` يعمل عند حياة التوكن. توكن الجوال للمريض نُظِّف كميت مرتين (`dead_token_cleaned`).
3. `call_logs` يوم 2026-09-22 07:56: `call_attempt` → `call_timeout` (120 ث) **بلا** `incoming_call_received` ولا `fcm_web_delivered_incoming_call` — تفسيرها المزدوج: توكن الجوال الميتُنظَّف فعلّ الحارس (أ) فلم يُحاول الويب أصلاً، ولو حُاول لفشل بلا توكن ويب (ب).
4. الطبيب `qwz@gmail.com`: `web:"no_token"` دائماً — لا يوجد بانر تفعيل إشعارات ويب للأطباء إطلاقاً.

**تحليل النمط:** التذكير نجح للويب يوم 09-23 بنفس `sendToUser` الحالي — الفرق الوحيد حالة التوكن؛ والمكالمة فشلت بالحارس (أ) قبل أي محاولة ويب. الإصلاح = معالجة الحارسين + إدارة دورة حياة التوكن، لا إعادة هندسة الإرسال.

**قيود منصة (توثيق):** iOS: Web Push يتطلب iOS 16.4+ والتطبيق مضافاً للشاشة الرئيسية. أندرويد كروم/ديسكتوب: الرنين إشعار `requireInteraction` + صوت النظام + اهتزاز (Task 7).

---

### Task 1: تشخيص خادمي لغياب توكن الويب في مسار المكالمات + تنظيف نظيف للتوكن الميت

**Files:**
- Modify: `functions/index.js` — الدوال: `sendToUser` (سطر 3005؛ كتلة التنظيف 3059-3065)، `sendWebCallMessage` (سطر 3091؛ الحارس 3094-3095)، قائمة تصدير الاختبارات (سطر 5145؛ `sendToUser` مصدَّرة في 5155)
- Test: `functions/test/send-to-user.test.js` (تعديل اختبار قائم)، `functions/test/web-call-no-token.test.js` (جديد)
- Modify: `functions/jest.config.standalone.js` (إضافة إلى `testMatch`)

**Interfaces:**
- Produces: `sendWebCallMessage(uid, data, contextTag)` يكتب حدث `call_logs` بنوع `fcm_web_no_token` عند غياب التوكن **لأنواع المكالمات الفعلية فقط** (`incoming_call`/`missed_call` — لا مسارات مسح الرنين عالية التكرار) ويرجع `false` كما هو.
- Produces: `sendToUser` عند موت أي توكن (`registration-token-not-registered`/`invalid-registration-token`) يحذف الحقل وطابعه معاً (`fcmToken`+`fcmTokenUpdatedAt` أو `fcmTokenWeb`+`fcmTokenWebUpdatedAt`).
- Produces: `sendWebCallMessage` متاحة عبر كتلة تصدير `NODE_ENV==='test'`.
- ملاحظة: `UserModel.fcmTokenUpdatedAt` اختياري (lib/shared/models/user_model.dart:367) — حذف الحقلين لا يكسر قراءات الموديل.

- [ ] **Step 1: عدّل الاختبار القائم ليطابق التنظيف المزدوج (فشل أولاً)**

في `functions/test/send-to-user.test.js`، اختبار `dead_token_cleaned` القائم (`setUserDoc('u3', { fcmToken: 'tok-m', fcmTokenWeb: 'tok-dead' })`) — أضف بعد الـ `expect` القائم على `objectContaining({ fcmTokenWeb: '__FIELD_DELETED__' })`:

```js
    // التنظيف النظيف: الطابع الزمني اليتيم يُحذف مع التوكن (تشخيص 2026-09-26)
    expect(deletedFieldUpdates[0]).toEqual(
        expect.objectContaining({fcmTokenWebUpdatedAt: '__FIELD_DELETED__'}),);
```

- [ ] **Step 2: شغّل الاختبار وتحقق من فشله**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js`
Expected: FAIL — `fcmTokenWebUpdatedAt` غير موجود في `deletedFieldUpdates[0]`.

- [ ] **Step 3: اكتب ملف اختبار مسار no-token الجديد**

أنشئ `functions/test/web-call-no-token.test.js`:

```js
/**
 * مسار sendWebCallMessage عند غياب fcmTokenWeb — يجب أن يُسجَّل حدث
 * fcm_web_no_token في call_logs (تشخيص 2026-09-26) ويرجع false بلا رمي.
 * sendWebCallMessage نفسها بلا حارس shouldSkipPushNotifications (الحارس في
 * المستدعين) — فلا حاجة لنمط test-live-push هنا.
 */
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

const mockMessagingSend = jest.fn();
const addedCallLogs = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: {
      delete: () => '__FIELD_DELETED__',
      serverTimestamp: () => '__SERVER_TS__',
    },
  },
}));

const mockDb = {
  collection: jest.fn(),
  batch: jest.fn(),
  _settings: { databaseId: 'elajtech' },
};

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setUserDoc(id, data) {
  const doc = {
    id,
    exists: data !== null,
    data: () => data,
    get: (field) => (data ? data[field] : undefined),
    ref: { update: jest.fn(async () => {}) },
  };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') {
      return { doc: jest.fn(() => ({ get: jest.fn(async () => doc) })) };
    }
    if (name === 'call_logs') {
      return { add: jest.fn(async (d) => { addedCallLogs.push(d); }) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('sendWebCallMessage — غياب توكن الويب', () => {
  let sendWebCallMessage;

  beforeAll(() => {
    sendWebCallMessage = require('../index').sendWebCallMessage;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedCallLogs.length = 0;
  });

  test('يرجع false ويكتب حدث fcm_web_no_token في call_logs', async () => {
    setUserDoc('u1', { fcmToken: 'tok-mobile' }); // بلا fcmTokenWeb
    const result = await sendWebCallMessage(
        'u1', {type: 'incoming_call', appointmentId: 'appt1'}, 'test',);
    expect(result).toBe(false);
    expect(addedCallLogs).toHaveLength(1);
    expect(addedCallLogs[0].eventType).toBe('fcm_web_no_token');
    expect(addedCallLogs[0].userId).toBe('u1');
    expect(addedCallLogs[0].appointmentId).toBe('appt1');
    expect(mockMessagingSend).not.toHaveBeenCalled();
  });

  test('مسار مسح الرنين (call_ended) بلا توكن: لا كتابة call_logs — ضجيج لا قيمة منه', async () => {
    setUserDoc('u2', {});
    const result = await sendWebCallMessage(
        'u2', {type: 'call_ended', appointmentId: 'appt2'}, 'test',);
    expect(result).toBe(false);
    expect(addedCallLogs).toHaveLength(0);
  });
});
```

(محاكاة المستند تستخدم `get: (field) => …` لأن `sendWebCallMessage` يقرأ `snap.get('fcmTokenWeb')` بينما اختبارات `sendToUser` القائمة تكتفي بـ`data()` — كلاهما صحيح لكل قارئ.)

- [ ] **Step 4: أضف الملف الجديد إلى testMatch**

في `functions/jest.config.standalone.js` أضف إلى `testMatch`:

```js
    '**/test/web-call-no-token.test.js',
```

- [ ] **Step 5: شغّل الاختبار الجديد وتحقق من فشله**

Run: `cd functions && npx jest --config jest.config.standalone.js test/web-call-no-token.test.js`
Expected: FAIL — `require('../index').sendWebCallMessage` يرجع `undefined` (غير مُصدَّر) أو `addedCallLogs` غير مطابقة.

- [ ] **Step 6: نفّذ التعديلات في functions/index.js**

(أ) في `sendWebCallMessage` (الحارس عند 3094-3095) استبدل:

```js
    const webToken = snap.get('fcmTokenWeb');
    if (!webToken) return false;
```

بـ:

```js
    const webToken = snap.get('fcmTokenWeb');
    if (!webToken) {
      // تشخيص 2026-09-26: غياب التوكن كان صامتاً — بلا هذا السجل لا يمكن
      // تمييز «لا توكن» عن «لم يُحاول». التقييد بأنواع المكالمات الفعلية فقط:
      // مسارات مسح الرنين (call_ended/cancel_call) تتكرر لكل مكالمة وكتابة
      // call_logs لكل مستخدم جوال-فقط فيها ضجيج بلا قيمة تشخيصية
      if (data.type === 'incoming_call' || data.type === 'missed_call') {
        await logCallEvent({
          eventType: 'fcm_web_no_token',
          appointmentId: data.appointmentId,
          userId: uid,
          metadata: { contextTag },
        });
      }
      return false;
    }
```

(ب) في `sendToUser.sendToOne` (كتلة التنظيف 3059-3065) استبدل:

```js
        try {
          await userDoc.ref.update({ [tokenField]: admin.firestore.FieldValue.delete() });
          console.warn(`🧹 [sendToUser] Cleaned dead ${tokenField} for user ${userId}`);
        } catch (cleanupErr) {
```

بـ:

```js
        try {
          // التنظيف النظيف: الطابع الزمني اليتيم بلا توكن يضلّل التشخيص
          // (شواهد 2026-09-26: fcmTokenWeb مفقود مع fcmTokenWebUpdatedAt حاضر)
          await userDoc.ref.update({
            [tokenField]: admin.firestore.FieldValue.delete(),
            [`${tokenField}UpdatedAt`]: admin.firestore.FieldValue.delete(),
          });
          console.warn(`🧹 [sendToUser] Cleaned dead ${tokenField} for user ${userId}`);
        } catch (cleanupErr) {
```

(ج) أضف `sendWebCallMessage` إلى قائمة تصدير الاختبارات (بجانب `sendToUser` في 5155):

```js
    sendToUser,
    sendWebCallMessage,
```

- [ ] **Step 7: شغّل كلا الاختبارين وتحقق من نجاحهما**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js test/web-call-no-token.test.js`
Expected: PASS للملفين كاملين.

- [ ] **Step 8: شغّل كامل جناح الاختبارات المستقلة (لا انحدار)**

Run: `cd functions && npx jest --config jest.config.standalone.js`
Expected: كل الأجنحة PASS (11 ملفاً قائماً + الجديد = 12).

- [ ] **Step 9: Commit**

```bash
git add functions/index.js functions/test/send-to-user.test.js functions/test/web-call-no-token.test.js functions/jest.config.standalone.js
git commit -m "feat(notifications): log fcm_web_no_token in call path and clean dead token timestamps"
```

---

### Task 2: كسر الحارسين الثلاثة — إيصال ويب المكالمة والفائتة ورفض المكالمة لمَن لا يملك توكن جوال

**Files:**
- Modify: `functions/index.js` — `sendVoIPNotification` (سطر 1555؛ الحارس 1598-1619؛ كتلة `voipPayload` الحقيقية 1680-1688 بتعليقها `// Shared VoIP payload for direct APNs push (Path B)`؛ نداء Path C ~1746)، `sendMissedCallNotification` (سطر 455؛ الحارس 465-467)، `sendCallDeclinedNotification` (سطر 500-529)، قائمة تصدير الاختبارات (سطر 5145)
- Test: `functions/test/call-web-fallback.test.js` (جديد)
- Modify: `functions/jest.config.standalone.js` (إضافة إلى `testMatch`)

**Interfaces:**
- Consumes: `sendWebCallMessage` و`sendToUser` من Task 1 (مصدَّرتان للاختبارات).
- Produces: `sendVoIPNotification(data)` عند غياب `fcmToken`/`voipToken`: يسجّل `call_error/fcm_token_missing` (كما هو) **ثم يرسل** `sendWebCallMessage(patientId, voipPayload, 'incoming_call')` قبل العودة — الفروع منفصلة فلا إرسال مزدوج.
- Produces: `sendMissedCallNotification({ appointmentId, appointment })` لا يرجع مبكراً عند غياب `fcmToken` — إرسال الجوال مشروط والتوكن ويب مستدعى دائماً.
- Produces: `sendCallDeclinedNotification({ appointmentId, appointment })` يرسل قناة ويب عبر `sendToUser` بـ`channels: { mobile: false, web: true }` (شكل رسالة الجوال القائم لا يُمس).
- Produces: `sendMissedCallNotification` و`sendCallDeclinedNotification` مصدَّرتان للاختبارات (كلاهما غائب عن كتلة 5145 حالياً).

- [ ] **Step 1: اكتب الاختبارات الفاشلة**

أنشئ `functions/test/call-web-fallback.test.js`:

```js
/**
 * كسر الحارسين الخادميين (تشخيص 2026-09-26): مريض بلا توكن جوال (PWA-only
 * أو نُظِّف توكنه الميت) يجب أن يصله Web Push للمكالمة الواردة والمكالمة
 * الفائتة، وطبيب الويب يصله رفض المكالمة.
 *
 * shouldSkipPushNotifications() (index.js:407-409) يتخطى الإرسال عند
 * NODE_ENV==='test' — وjest يضبطه آلياً. النمط المعتمد من
 * record-outcome-notifications.test.js: بعد require نغيّر NODE_ENV إلى
 * 'test-live-push' (الوحدة محمّلة فتظل كتلة التصدير منفَّذة) ونستعيده في afterAll.
 */
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
const ORIGINAL_NODE_ENV = process.env.NODE_ENV;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
  process.env.NODE_ENV = ORIGINAL_NODE_ENV;
});

const mockMessagingSend = jest.fn();
const addedCallLogs = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: {
      delete: () => '__FIELD_DELETED__',
      serverTimestamp: () => '__SERVER_TS__',
    },
  },
}));

const mockDb = {
  collection: jest.fn(),
  batch: jest.fn(),
  _settings: { databaseId: 'elajtech' },
};

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setUserDoc(id, data) {
  const doc = {
    id,
    exists: data !== null,
    data: () => data,
    get: (field) => (data ? data[field] : undefined),
    ref: { update: jest.fn(async () => {}) },
  };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') {
      return { doc: jest.fn(() => ({ get: jest.fn(async () => doc) })) };
    }
    if (name === 'call_logs') {
      return { add: jest.fn(async (d) => { addedCallLogs.push(d); }) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('مسار الويب بلا توكن جوال — كسر الحارسين', () => {
  let sendVoIPNotification;
  let sendMissedCallNotification;
  let sendCallDeclinedNotification;

  beforeAll(() => {
    const index = require('../index');
    sendVoIPNotification = index.sendVoIPNotification;
    sendMissedCallNotification = index.sendMissedCallNotification;
    sendCallDeclinedNotification = index.sendCallDeclinedNotification;
    // التخطي مُقيَّم وقت الاستدعاء لا وقت التحميل — التبديل هنا آمن
    process.env.NODE_ENV = 'test-live-push';
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    mockMessagingSend.mockResolvedValue('msg-id');
    addedCallLogs.length = 0;
  });

  test('sendVoIPNotification: بلا fcmToken/voipToken ومعه توكن ويب ⇒ يُرسل ويب المكالمة', async () => {
    setUserDoc('pwa-only', { fcmTokenWeb: 'tok-web' });
    await sendVoIPNotification({
      patientId: 'pwa-only',
      doctorName: 'د. أحمد',
      appointmentId: 'appt1',
      agoraChannelName: 'ch1',
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(1);
    const sent = mockMessagingSend.mock.calls[0][0];
    expect(sent.token).toBe('tok-web');
    expect(sent.data.type).toBe('incoming_call');
    expect(sent.data.platform).toBe('web');
    // حقيقة غياب توكنات الجوال تبقى مسجّلة تشخيصياً
    expect(addedCallLogs.some((e) => e.eventType === 'call_error')).toBe(true);
  });

  test('sendMissedCallNotification: بلا fcmToken ومعه توكن ويب ⇒ يُرسل ويب الفائتة', async () => {
    setUserDoc('pwa-only2', { fcmTokenWeb: 'tok-web' });
    await sendMissedCallNotification({
      appointmentId: 'appt2',
      appointment: { patientId: 'pwa-only2', doctorName: 'د. أحمد' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(1);
    const sent = mockMessagingSend.mock.calls[0][0];
    expect(sent.token).toBe('tok-web');
    expect(sent.data.type).toBe('missed_call');
    expect(sent.data.platform).toBe('web');
  });

  test('sendCallDeclinedNotification: طبيب ويب-only ⇒ يصله الرفض عبر قناة الويب', async () => {
    setUserDoc('doc-web', { fcmTokenWeb: 'tok-web' });
    await sendCallDeclinedNotification({
      appointmentId: 'appt3',
      appointment: { doctorId: 'doc-web', patientName: 'أحمد', doctorName: 'د. أحمد' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(1);
    const sent = mockMessagingSend.mock.calls[0][0];
    expect(sent.token).toBe('tok-web');
    expect(sent.notification.title).toBe('تم رفض المكالمة');
    expect(sent.data.type).toBe('call_declined');
  });
});
```

- [ ] **Step 2: أضف الملف إلى testMatch ثم شغّله (فشل متوقع)**

في `functions/jest.config.standalone.js` أضف:

```js
    '**/test/call-web-fallback.test.js',
```

Run: `cd functions && npx jest --config jest.config.standalone.js test/call-web-fallback.test.js`
Expected: FAIL — الاختبارات الثلاثة تفشل: `sendMissedCallNotification`/`sendCallDeclinedNotification` غير معرَّفتين (TypeError على undefined — غير مصدَّرتين)، ونداء الإرسال 0 في اختبار sendVoIPNotification (الحارس يرجع قبله).

- [ ] **Step 3: أصلح الحارس في sendVoIPNotification**

(أ) انقل بناء `voipPayload` إلى فوق الحارس — احذف الكتلة الحالية عند 1680-1688 (`// Shared VoIP payload for direct APNs push (Path B)`) وضعها مباشرة قبل الحارس:

```js
    const patient = patientDoc.data();
    const fcmToken = patient.fcmToken;
    const voipToken = patient.voipToken; // PushKit token for direct APNs VoIP (iOS)

    // Shared VoIP payload (Path B + مسار الويب) — مرفوع فوق الحارس لأن غياب
    // توكنات الجوال لا يعني غياب المكالمة عن قناة الويب (إصلاح 2026-09-26).
    // كل متغيراته مُفكَّكة في أعلى الدالة (1556-1557) فالنقل سليم دلالياً
    const voipPayload = {
      type: 'incoming_call',
      appointmentId: appointmentId,
      doctorName: doctorName,
      callerName: doctorName,
      channelName: channelName,
      agoraChannelName: agoraChannelName,
    };

    if (!fcmToken && !voipToken) {
      const errorMessage = '[DB: elajtech] Both FCM and VoIP tokens missing for patient';
      console.error(`❌ FCM and VoIP tokens both missing`);

      await logCallEvent({
        eventType: 'call_error',
        appointmentId: appointmentId,
        userId: patientId,
        errorCode: 'fcm_token_missing',
        errorMessage: errorMessage,
        metadata: {
          databaseId: 'elajtech',
          hasPatientDocument: true,
          fcmTokenField: 'null or undefined',
          voipTokenField: 'null or undefined',
          patientId: patientId,
        },
      });

      // مريض PWA-only (أو نُظِّف توكن جواله الميت) كان يخسر المكالمة كلياً
      // بسبب هذا الخروج المبكر — الويب مستقل عن توكنات الجوال
      await sendWebCallMessage(patientId, voipPayload, 'incoming_call');
      return;
    }
```

(ب) احذف تعريف `voipPayload` القائم في موضعه القديم (1680-1688) — صار مكرراً (`const` مزدوج = SyntaxError). نداء Path C القائم في النهاية (~1746) يبقى كما هو (الفرعان منفصلان: الحارس يعيد بعد إرسال الويب، والمسار الطبيعي يرسل الجوال/الVoIP ثم الويب).

- [ ] **Step 4: أصلح الحارس في sendMissedCallNotification**

استبدل جسم الدالة من الحارس حتى نداء الويب (465-492) بـ:

```js
    const patientDoc = await db.collection('users').doc(appointment.patientId).get();
    if (!patientDoc.exists) {
      return;
    }

    // إرسال الجوال مشروط بتوكن حاضر — غيابه لا يقتل بقية القنوات (إصلاح 2026-09-26)
    const fcmToken = patientDoc.data()?.fcmToken;
    if (fcmToken) {
      await admin.messaging().send({
        token: fcmToken,
        notification: {
          title: `مكالمة فائتة من ${appointment.doctorName}`,
          body: 'يمكنك فتح المواعيد والانضمام إلى الاجتماع إذا كانت الجلسة لا تزال نشطة',
        },
        data: {
          type: 'missed_call',
          appointmentId,
          doctorName: appointment.doctorName || '',
        },
        android: {
          priority: 'high',
          notification: {
            channelId: 'main_channel',
            priority: 'max',
          },
        },
      });
    }

    // phase3 T1: data-only webpush to fcmTokenWeb — additive, never throws.
    // خارج حارس توكن الجوال الآن: مريض PWA-only يستحق إشعار الفائت
    await sendWebCallMessage(
      appointment.patientId,
      { type: 'missed_call', appointmentId, doctorName: appointment.doctorName || '' },
      'missed_call'
    );
```

- [ ] **Step 5: أضف قناة الويب إلى sendCallDeclinedNotification**

استبدل جسم الدالة (503-529) بـ:

```js
    verifyDatabaseConfig('sendCallDeclinedNotification - doctor query');

    const doctorDoc = await db.collection('users').doc(appointment.doctorId).get();
    if (!doctorDoc.exists) {
      return;
    }

    // إرسال الجوال مشروط بتوكن حاضر — غيابه لا يقتل بقية القنوات (إصلاح 2026-09-26)
    const fcmToken = doctorDoc.data()?.fcmToken;
    if (fcmToken) {
      await admin.messaging().send({
        token: fcmToken,
        notification: {
          title: 'تم رفض المكالمة',
          body: `رفض ${appointment.patientName || 'المريض'} المكالمة الواردة`,
        },
        data: {
          type: 'call_declined',
          appointmentId,
          doctorName: appointment.doctorName || '',
        },
      });
    }

    // قناة الويب كانت غائبة كلياً — طبيب PWA لن يرى رفض المريض للمكالمة.
    // sendToUser فقط لقناة الويب (شكل رسالة الجوال القائم فوق لم يُمس)
    await sendToUser(appointment.doctorId, {
      title: 'تم رفض المكالمة',
      body: `رفض ${appointment.patientName || 'المريض'} المكالمة الواردة`,
      data: {
        type: 'call_declined',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
      channels: { mobile: false, web: true },
    });
```

- [ ] **Step 6: صدِّر الدالتين للاختبارات**

في كتلة التصدير (بجانب `sendWebCallMessage` المضافة في Task 1):

```js
    sendToUser,
    sendWebCallMessage,
    sendMissedCallNotification,
    sendCallDeclinedNotification,
```

- [ ] **Step 7: شغّل اختبار المهمة ثم كامل الجناح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/call-web-fallback.test.js && npx jest --config jest.config.standalone.js`
Expected: PASS للملف الجديد ثم PASS للجناح كاملاً (12 قائم + الجديد = 13) — لا انحدار في اختبارات agora/المكالمات القائمة.

- [ ] **Step 8: Commit**

```bash
git add functions/index.js functions/test/call-web-fallback.test.js functions/jest.config.standalone.js
git commit -m "fix(calls): deliver web push for incoming/missed/declined calls even without mobile tokens"
```

---

### Task 3: رابط نقر وإشعارات ويب قابلة للنقر لكل الرسائل غير المكالمات (TTL للتذكيرات)

**Files:**
- Modify: `functions/index.js` — توقيع `sendToUser` وJSDoc وبناء الرسالة في `sendToOne` (الدالة عند 3005، JSDoc 2991-3004)، استيراد `call_web_push` (سطر 6)، موضع استدعاء التذكير داخل `sendReminderChannelTask` (~3795)
- Test: `functions/test/send-to-user.test.js`

**Interfaces:**
- Consumes: `WEB_ORIGIN` من `functions/call_web_push.js:9` (مُصدَّر فعلاً).
- Produces: `sendToUser(userId, { title, body, data, androidChannel, androidSound, apns, channels, webLink = '/', webTtl = null })` — رسالة قناة الويب تضم `webpush.fcmOptions.link = WEB_ORIGIN + webLink` وحقل `link` في `data`؛ `webTtl` يضيف `webpush.headers` (URGENCY high + TTL).
- Produces: التذكير (مريض/طبيب — النداء نفسه يخدم الاثنين عند 3920/3934) يمرر `webTtl: '600'` — المتأخر >10 دقائق يُهمل بدل أن يصل خاطئ التوقيت.
- تم التحقق: لا مستدٍع قائم يمرر `webLink`/`webTtl` ولا اختبار يقارن شكل الرسالة كاملاً للقناة الويبية (`send-to-user.test.js:94` يقارن `notification` فقط) — لا انحدار. رسائل المكالمات لا تمر عبر `sendToUser` إطلاقاً فلا تعارض مع رابط `?appointment=` في `call_web_push.js`.

- [ ] **Step 1: اكتب الاختبارات الفاشلة**

أضف إلى `functions/test/send-to-user.test.js` داخل `describe('sendToUser')`:

```js
  test('رسالة قناة الويب تضم webpush.fcmOptions.link وحقل link في data', async () => {
    setUserDoc('u7', { fcmToken: 'tok-m', fcmTokenWeb: 'tok-w' });
    mockMessagingSend.mockResolvedValue('msg-id');
    await sendToUser('u7', {
      title: 'تذكير',
      body: 'بعد 30 دقيقة',
      data: { type: 'appointment_reminder_patient', appointmentId: 'appt9' },
      webTtl: '600',
    });
    const calls = mockMessagingSend.mock.calls.map((c) => c[0]);
    const webCall = calls.find((m) => m.token === 'tok-w');
    const mobileCall = calls.find((m) => m.token === 'tok-m');
    expect(webCall.webpush.fcmOptions.link)
        .toBe('https://androcare360.web.app/');
    expect(webCall.data.link).toBe('https://androcare360.web.app/');
    expect(webCall.webpush.headers.TTL).toBe('600');
    expect(webCall.webpush.headers.URGENCY).toBe('high');
    // رسالة الجوال لا تتأثر: لا webpush فيها
    expect(mobileCall.webpush).toBeUndefined();
  });

  test('الافتراضي webLink بلا webTtl: headers غائبة والرابط حاضر', async () => {
    setUserDoc('u8', { fcmTokenWeb: 'tok-w2' });
    mockMessagingSend.mockResolvedValue('msg-id');
    await sendToUser('u8', {title: 'تنبيه', body: 'نص', data: {}});
    const webCall = mockMessagingSend.mock.calls[0][0];
    expect(webCall.webpush.fcmOptions.link)
        .toBe('https://androcare360.web.app/');
    expect(webCall.webpush.headers).toBeUndefined();
  });
```

- [ ] **Step 2: شغّل وتحقق من الفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js`
Expected: FAIL الاختباران الجديدان — `webpush` غير موجود في الرسالة الحالية.

- [ ] **Step 3: نفّذ التعديل**

(أ) سطر 6 في `functions/index.js`:

```js
const { buildWebCallPushConfig, WEB_ORIGIN } = require('./call_web_push');
```

(ب) JSDoc فوق `sendToUser` (2991-3004) — أضف قبل سطر `@returns`:

```js
 * @param {string} [webLink='/'] هدف نقر إشعار الويب (مسار نسبي على WEB_ORIGIN)
 *   — يُطبَّق على قناة الويب فقط عبر webpush.fcmOptions + data.link.
 * @param {string|null} [webTtl=null] TTL اختياري للرسائل الحساسة زمنياً
 *   (التذكيرات '600') — المتأخر يُهمل بدل أن يصل خاطئ التوقيت.
```

(ج) توقيع `sendToUser` — أضف بعد `channels = { mobile: true, web: true },`:

```js
  // هدف نقر إشعار الويب (مسار نسبي على WEB_ORIGIN). الافتراضي '/' يفتح/يركّز
  // التطبيق؛ يُطبَّق على قناة الويب فقط عبر webpush.fcmOptions + data.link.
  webLink = '/',
  // TTL اختياري للرسائل الحساسة زمنياً (التذكيرات '600') — المتأخر يُهمل.
  webTtl = null,
```

(د) بناء الرسالة في `sendToOne` — استبدل كتلة `const message = { ... };` الحالية بـ:

```js
    const webLinkAbs = `${WEB_ORIGIN}${webLink}`;
    const message = {
      token,
      notification: { title, body },
      // حقل link في data يقرؤه notificationclick في الـ SW لفتح/تركيز التطبيق
      data: tokenField === 'fcmTokenWeb'
        ? Object.assign({}, data, { link: webLinkAbs })
        : data,
      android: {
        priority: 'high',
        notification: {
          channelId: androidChannel,
          priority: 'max',
          ...(androidSound ? { sound: androidSound } : {}),
        },
      },
      ...(apns ? { apns } : {}),
      ...(tokenField === 'fcmTokenWeb'
        ? {
            webpush: {
              ...(webTtl
                ? { headers: { URGENCY: 'high', TTL: webTtl } }
                : {}),
              fcmOptions: { link: webLinkAbs },
            },
          }
        : {}),
    };
```

(هـ) في `sendReminderChannelTask` (~3795) أضف `webTtl` إلى خيارات `sendToUser`:

```js
    const result = await sendToUser(userId, {
      title: 'تذكير بالموعد',
      body,
      data: {
        type: eventType,
        appointmentId: appointmentId,
      },
      channels: { mobile: !mobileSettled, web: !webSettled },
      webTtl: '600',
    });
```

- [ ] **Step 4: شغّل الاختبارات ثم كامل الجناح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js && npx jest --config jest.config.standalone.js`
Expected: PASS للملف ثم PASS للجناح كاملاً (اختبار «يرسل لكل من fcmToken و fcmTokenWeb» القائم يبقى أخضر — لا يمرر webLink).

- [ ] **Step 5: Commit**

```bash
git add functions/index.js functions/test/send-to-user.test.js
git commit -m "feat(notifications): clickable web push with origin link and optional TTL for reminders"
```

---

### Task 4: شفاء ذاتي لتوكن الويب عند عودة التبويب (Flutter web)

**Files:**
- Modify: `lib/core/services/fcm_service.dart` — `_initializeWeb` (~931)، `enableWebNotifications` (~915)، `_fetchAndSaveWebToken` (~972)، `didChangeAppLifecycleState` (~845)، `_registerWebListeners` (~953)
- Test: `test/core/services/fcm_service_web_test.dart`

**Interfaces:**
- Produces: `static bool FCMService.shouldRefreshOnResume(DateTime? last, DateTime now)` — قرار الخناق الخارجي (≥5 دقائق) كدالة نقية قابلة للاختبار.
- Produces: `Future<bool> _fetchAndSaveWebToken({bool force = false})` — `force: true` يتخطى خناق الدقيقة الداخلي (975-978) للمسار الذي يبدأه المستخدم؛ `false` (الافتراضي) للمسار الآلي.
- Produces: مراقب دورة الحياة مسجَّل داخل `_registerWebListeners()` — الدالة المشتركة بين مساري الإقلاع (941) والتفعيل من البانر (~925) — وحارسها المبكر `_webListenersRegistered` (954) يمنع التسجيل المزدوج بذاته فلا حاجة لعلم إضافي.

- [ ] **Step 1: اكتب الاختبار الفاشل للدالة النقية**

أضف إلى `test/core/services/fcm_service_web_test.dart` داخل `main()`:

```dart
  group('FCMService.shouldRefreshOnResume', () {
    test('يرجع true عند أول عودة (لا مرجع سابق)', () {
      expect(FCMService.shouldRefreshOnResume(null, DateTime(2026, 9, 26, 12)), isTrue,);
    });
    test('يرجع false داخل أقل من 5 دقائق من آخر تجديد', () {
      final last = DateTime(2026, 9, 26, 12);
      expect(
        FCMService.shouldRefreshOnResume(last, last.add(const Duration(minutes: 4)),),
        isFalse,
      );
    });
    test('يرجع true بعد 5 دقائق أو أكثر', () {
      final last = DateTime(2026, 9, 26, 12);
      expect(
        FCMService.shouldRefreshOnResume(last, last.add(const Duration(minutes: 5)),),
        isTrue,
      );
    });
  });
```

- [ ] **Step 2: شغّل وتحقق من الفشل**

Run: `flutter test test/core/services/fcm_service_web_test.dart`
Expected: FAIL — `shouldRefreshOnResume` غير معرَّف.

- [ ] **Step 3: نفّذ التعديل في fcm_service.dart**

(أ) أضف الدالة النقية بجانب `isCallRelatedMessage` (~887):

```dart
  /// قرار خناق تجديد التوكن عند عودة التطبيق/التبويب — نقية لقابلية الاختبار.
  static bool shouldRefreshOnResume(DateTime? last, DateTime now) {
    return last == null || now.difference(last).inMinutes >= 5;
  }
```

(ب) استبدل جسم `didChangeAppLifecycleState` الحالي كاملاً بـ:

```dart
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;

    final now = DateTime.now();
    if (!FCMService.shouldRefreshOnResume(_lastTokenRefreshTime, now)) return;
    _lastTokenRefreshTime = now;

    if (kIsWeb) {
      // توكن الويب يموت بصمت (إغلاق المتصفح/مسح بيانات الموقع) — محاولة تجديد
      // آلية عند عودة التبويب، خنقها 5 دقائق خارجياً ودقيقة داخل
      // _fetchAndSaveWebToken (المسار الذي يبدأه المستخدم يمرر force: true)
      unawaited(
        _fetchAndSaveWebToken().catchError((Object e) {
          if (kDebugMode) {
            debugPrint('⚠️ [FCMService] Web token refresh on resume failed: $e');
          }
          return false; // catchError على Future<bool> يجب أن يرجع bool
        }),
      );
      return;
    }

    if (kDebugMode) {
      debugPrint('🔄 [FCMService] App resumed — refreshing FCM token...');
    }

    // Fire-and-forget: do not block UI thread
    unawaited(
      _messaging.getToken().then((token) {
        if (token != null) {
          if (kDebugMode) {
            debugPrint(
              '✅ [FCMService] FCM token refreshed on resume: ${token.substring(0, 20)}...',
            );
          }
          _saveFCMToken(token).ignore();
        }
      }).catchError((Object e) {
        if (kDebugMode) {
          debugPrint('⚠️ [FCMService] Token refresh on resume failed: $e');
        }
      }),
    );
  }
```

(ج) في `enableWebNotifications` (~915) استبدل السطر الأخير `_registerWebListeners(); return _fetchAndSaveWebToken();` بـ:

```dart
    _registerWebListeners();
    // force: المستخدم بدأ التفعيل بنفسه — خناق الدقيقة قد يتركه بلا توكن
    // إن جرى حفظ عند الإقلاع قبل ثوانٍ (ضروري لإثبات إعادة التفعيل في E2E)
    return _fetchAndSaveWebToken(force: true);
```

(د) في `_fetchAndSaveWebToken` (~972) عدّل التوقيع والخناق:

```dart
  Future<bool> _fetchAndSaveWebToken({bool force = false}) async {
    // Throttle: لا تجلب التوكن أكثر من مرة كل دقيقة (استدعاءات متتالية من
    // بانر + auth) — إلا في المسار الذي يبدأه المستخدم صراحة (force)
    final now = DateTime.now();
    if (!force &&
        _lastWebTokenSave != null &&
        now.difference(_lastWebTokenSave!).inMinutes < 1) {
      return true;
    }
```

(البقية كما هي.)

(هـ) في `_registerWebListeners()` أضف في نهاية الدالة (قبل الإغلاق) — حارس الدالة المبكر `_webListenersRegistered` (954) يمنع تكرارها كلياً فلا مزدوج:

```dart
    // مراقب دورة الحياة يعمل على الويب (Flutter 3.13+) — يقود الشفاء الذاتي.
    // التسجيل هنا (المشترك بين الإقلاع والتفعيل) لا في _initializeWeb، حتى
    // يحصل عليه مَن يفعّل من البانر في نفس الجلسة قبل أي إعادة تحميل
    WidgetsBinding.instance.addObserver(this);
```

ملاحظة صريحة (نطاق الاختبار): مسار المراقب و`_fetchAndSaveWebToken` لا يُغطيان بunittest لأن `FirebaseMessaging.instance` يُهيَّأ في مُهيِّئ حقل الصنف ويستلزم Firebase مصدراً — الغلاف الحي E2E (Task 8) هو إثباتهما.

- [ ] **Step 4: شغّل الاختبار ثم المحلل**

Run: `flutter test test/core/services/fcm_service_web_test.dart && flutter analyze lib/core/services/fcm_service.dart`
Expected: PASS ثم No issues found.

- [ ] **Step 5: Commit**

```bash
git add lib/core/services/fcm_service.dart test/core/services/fcm_service_web_test.dart
git commit -m "feat(web-fcm): self-heal web token on tab resume via lifecycle observer"
```

---

### Task 5: مؤشر صحة التوكن في بطاقة الإعدادات + كشف التوكن المفقود بمنطق ثلاثي

**Files:**
- Modify: `lib/core/services/fcm_service.dart` — إضافة `isWebTokenRegistered()` بعد `getWebNotificationStatus` (~910)
- Modify: `lib/features/patient/notifications/presentation/widgets/notification_settings_card.dart`

**Interfaces:**
- Produces: `Future<bool?> FCMService.isWebTokenRegistered()` — `true` عندما `users/{uid}.fcmTokenWeb` سلسلة غير فارغة؛ `false` عند الحضور الفارغ؛ **`null` عند عدم اليقين** (لا مستخدم مسجَّل — إطار استعادة جلسة المصادقة على الويب، أو فشل قراءة) — المنادون لا يُنذرون على `null`.

- [ ] **Step 1: أضف الدالة إلى FCMService**

```dart
  /// هل توكن الويب مسجَّل فعلاً في users/{uid}؟ الصلاحية وحدها لا تكفي —
  /// التوكن قد يكون مات وحُذف تنظيفاً خادمياً فتصمت كل الإشعارات (تشخيص 2026-09-26).
  /// `null` = غير معروف (لا مستخدم بعد — جلسة المصادقة قد تكون قيد الاستعادة).
  Future<bool?> isWebTokenRegistered() async {
    try {
      final userId = _auth.currentUser?.uid;
      if (userId == null) return null;
      final snap = await _firestore.collection('users').doc(userId).get();
      final data = snap.data();
      final token = data?['fcmTokenWeb'];
      if (token is String && token.isNotEmpty) return true;
      return false;
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('⚠️ [FCMService] isWebTokenRegistered failed: $e');
      return null;
    }
  }
```

- [ ] **Step 2: اربط الحالة في بطاقة الإعدادات**

في `notification_settings_card.dart`:

(أ) أضف حقلاً: `bool _tokenMissing = false;`

(ب) استبدل `_refresh()`:

```dart
  Future<void> _refresh() async {
    if (!kIsWeb) return; // build يُرجع shrink على غير الويب — لا قراءة Firestore بلا فائدة
    final fcmService = GetIt.I<FCMService>();
    final status = await fcmService.getWebNotificationStatus();
    final registered = status == fcm.AuthorizationStatus.authorized
        ? await fcmService.isWebTokenRegistered()
        : true;
    if (mounted) {
      setState(() {
        _status = status;
        // null (غير معروف) لا يُعد انقطاعاً — لا إنذار كاذب قبل استعادة الجلسة
        _tokenMissing = registered == false;
      });
    }
  }
```

(ج) في `build` — حوّل التصريح إلى `var` وأضف حالة التعارض بعده مباشرة:

```dart
    var (icon, text, color) = switch (_status) { /* الحالي كما هو دون تغيير */ };
    // تسجيل الجهاز انقطع (توكن ميت نُظِّف خادمياً) — الإشعارات صامتة رغم الصلاحية
    if (_status == fcm.AuthorizationStatus.authorized && _tokenMissing) {
      (icon, text, color) = (
        Icons.warning_amber_rounded,
        'تسجيل هذا الجهاز للإشعارات انقطع — أعد التفعيل لاستئنافها',
        Colors.orange,
      );
    }
    final showEnable = (_status != fcm.AuthorizationStatus.authorized &&
            _status != fcm.AuthorizationStatus.denied) ||
        (_status == fcm.AuthorizationStatus.authorized && _tokenMissing);
```

واستبدل شرط ظهور الزر `if (_status != ... && _status != ...)` بـ `if (showEnable)`.

- [ ] **Step 3: تحقق بالمحلل**

Run: `flutter analyze lib/features/patient/notifications lib/core/services/fcm_service.dart`
Expected: No issues found.

- [ ] **Step 4: Commit**

```bash
git add lib/core/services/fcm_service.dart lib/features/patient/notifications/presentation/widgets/notification_settings_card.dart
git commit -m "feat(web-notifications): token health indicator with tri-state unknown handling in settings card"
```

---

### Task 6: بانر تفعيل إشعارات الويب المشترك (مريض + طبيب) بشرط صحة التوكن

**Files:**
- Move: `lib/features/patient/home/presentation/widgets/enable_notifications_banner.dart` → `lib/core/widgets/enable_notifications_banner.dart` (core لا يستورد من features؛ المستورد الوحيد حالياً `patient_home_screen.dart:22` — تم التحقق، لا شيء في `test/`)
- Create: `lib/core/widgets/web_notify_banner.dart`
- Modify: `lib/features/patient/home/presentation/screens/patient_home_screen.dart` (الاستيراد + استبدال المنطق المكرر)
- Modify: `lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart` (الاستيراد + إضافة البانر عند ~202)

**Interfaces:**
- Consumes: `EnableNotificationsBanner` (بعد نقله وإضافة بارامترَي نص اختياريين)، `FCMService.enableWebNotifications/getWebNotificationStatus/isWebTokenRegistered`.
- Produces: `EnableNotificationsBanner({VoidCallback onEnable, VoidCallback onDismiss, bool busy, String? title, String? subtitle})` — النصان الافتراضيان هما نصا المريض الحاليان؛ البانر الطبيب يمرر نصاً محيّداً (النص الحالي في 38 مريضي: «تذكيرات مواعيدك ونتائجك الطبية»).
- Produces: `WebNotifyBanner({String dismissPrefsKey = 'pwa_notify_banner_dismissed'})` — `SizedBox.shrink` على غير الويب، أو بعد إخفاء المستخدم، أو عندما `status == authorized && registered != false` (القاعدة: **يظهر البانر عند `status != authorized || registered == false` فقط** — `null` غير معروف لا يُظهره منعاً للإنذار الكاذب).

- [ ] **Step 1: انقل ودجت البانر العرضي إلى core وحدّث مستورده الوحيد**

```bash
git mv "lib/features/patient/home/presentation/widgets/enable_notifications_banner.dart" lib/core/widgets/enable_notifications_banner.dart
```

ثم عدّل سطر الاستيراد في `patient_home_screen.dart:22` (المستورد الوحيد):

```dart
import 'package:elajtech/core/widgets/enable_notifications_banner.dart';
```

- [ ] **Step 2: أضف نصاً اختيارياً للبانر العرضي**

في `enable_notifications_banner.dart` أضف بارامترين اختياريين في المُنشئ:

```dart
  const EnableNotificationsBanner({
    super.key,
    required this.onEnable,
    required this.onDismiss,
    this.busy = false,
    this.title,
    this.subtitle,
  });
```

مع حقلي `final String? title; final String? subtitle;` واستخدامهما في ودجتات النص الداخلية بدل النصين الثابتين (القيم الافتراضية هي النصوص القائمة — أي استخدام `title ?? 'النص الحالي'` في موضع النص). اقرأ الملف عند التنفيذ وطابق أسماء ودجتات النص القائمة.

- [ ] **Step 3: أنشئ الودجت المشترك**

`lib/core/widgets/web_notify_banner.dart`:

```dart
import 'dart:async';

import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/widgets/enable_notifications_banner.dart';
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بانر تفعيل إشعارات الويب — منطق مشترك (مريض/طبيب).
///
/// قاعدة الظهور (للاطلاع لا الإنذار الكاذب): يظهر عند `status != authorized`
/// أو `registered == false` (توكن ميت نُظِّف خادمياً — تشخيص 2026-09-26).
/// `registered == null` (غير معروف — كأثناء استعادة جلسة المصادقة) **لا يُظهر**
/// البانر. يُخفى نهائياً بإخفاء المستخدم عبر [dismissPrefsKey].
class WebNotifyBanner extends StatefulWidget {
  const WebNotifyBanner({
    super.key,
    this.dismissPrefsKey = 'pwa_notify_banner_dismissed',
    this.title,
    this.subtitle,
  });

  final String dismissPrefsKey;
  final String? title;
  final String? subtitle;

  @override
  State<WebNotifyBanner> createState() => _WebNotifyBannerState();
}

class _WebNotifyBannerState extends State<WebNotifyBanner> {
  bool _show = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVisibility());
  }

  Future<void> _loadVisibility() async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(widget.dismissPrefsKey) ?? false) return;
      final fcmService = GetIt.I<FCMService>();
      final status = await fcmService.getWebNotificationStatus();
      final registered = await fcmService.isWebTokenRegistered();
      // صيغة الاحتياج لا صيغة الصحة: null غير معروف لا يفعّل البانر
      final needsBanner = status != fcm.AuthorizationStatus.authorized ||
          registered == false;
      if (!mounted) return;
      setState(() => _show = needsBanner);
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('⚠️ WebNotifyBanner visibility check failed: $e');
    }
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    try {
      final granted = await GetIt.I<FCMService>().enableWebNotifications();
      if (!mounted) return;
      if (granted) {
        setState(() => _show = false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لم تُمنح صلاحية الإشعارات — يمكنك تفعيلها لاحقاً من شاشة الإشعارات أو إعدادات المتصفح',
            ),
          ),
        );
        setState(() => _show = false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(widget.dismissPrefsKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !_show) return const SizedBox.shrink();
    return EnableNotificationsBanner(
      onEnable: _enable,
      onDismiss: _dismiss,
      busy: _busy,
      title: widget.title,
      subtitle: widget.subtitle,
    );
  }
}
```

- [ ] **Step 4: استبدل المنطق المكرر في شاشة المريض**

في `patient_home_screen.dart`:
(أ) أضف الاستيراد `import 'package:elajtech/core/widgets/web_notify_banner.dart';`
(ب) احذف الحقلين `_showNotifyBanner` و`_notifyBusy` (51-52) والدوال `_loadNotifyBannerVisibility` و`_enableNotifications` و`_dismissNotifyBanner` (تبدأ من ~74).
(ج) استبدل كتلة الاستخدام في `build` (392-397):

```dart
              if (kIsWeb && _showNotifyBanner)
                EnableNotificationsBanner(
                  onEnable: _enableNotifications,
                  onDismiss: _dismissNotifyBanner,
                  busy: _notifyBusy,
                ),
```

بـ:

```dart
              const WebNotifyBanner(),
```

(د) نظّف الاستيرادات الميتة الناتجة (fcm/SharedPreferences/EnableNotificationsBanner إن انتهى استخدامها في الملف).

- [ ] **Step 5: أضف البانر لداشبورد الطبيب**

في `doctor_dashboard_screen.dart`:
(أ) أضف الاستيراد:

```dart
import 'package:elajtech/core/widgets/web_notify_banner.dart';
```

(ب) أضف أعلى عمود محتوى الداشبورد (~202) بنص محيّد غير مريضي:

```dart
              const WebNotifyBanner(
                dismissPrefsKey: 'pwa_notify_banner_dismissed_doctor',
                title: 'فعّل إشعارات المواعيد والمكالمات',
                subtitle: 'ليصلك إشعار الحجوزات الجديدة والمكالمات الواردة حتى في الخلفية',
              ),
```

(مفتاح إخفاء مستقل — قرار إخفاء دور لا يتسرب للدور الآخر على نفس الجهاز.)

- [ ] **Step 6: المحلل + اختبارات الأثر**

Run: `flutter analyze lib/core/widgets lib/features/patient/home lib/features/doctor/dashboard && flutter test test/core/services/fcm_service_web_test.dart`
Expected: No issues + PASS. (اختبار ودجت كامل يستلزم تهيئة Firebase مصدرية — التغطية عبر E2E الحي Task 8.)

- [ ] **Step 7: Commit**

```bash
git add lib/core/widgets/web_notify_banner.dart lib/core/widgets/enable_notifications_banner.dart lib/features/patient/home/presentation/screens/patient_home_screen.dart lib/features/doctor/dashboard/presentation/screens/doctor_dashboard_screen.dart
git commit -m "feat(notifications): shared WebNotifyBanner with token-health condition for patient and doctor web"
```

---

### Task 7: تقوية إشعار الرنين في الـ Service Worker (اهتزاز + إعادة تنبيه)

**Files:**
- Modify: `web/firebase-messaging-sw.js` — خيارات `showNotification` للمكالمة الواردة (~51)

**Interfaces:**
- لا تغيير في العقود — خيارات عرض فقط. `renotify: true` شرطه وجود `tag` (حاضر: `RING_TAG` سطر 57).

- [ ] **Step 1: عدّل خيارات إشعار incoming_call**

استبدل كتلة `showNotification` داخل فرع `INCOMING_CALL_TYPE`:

```js
    return self.registration.showNotification('مكالمة واردة', {
      body: `${data.callerName || 'طبيبك'} — مكالمة فيديو طبية. انقر للفتح`,
      icon: '/icons/Icon-192.png',
      badge: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: RING_TAG,
      requireInteraction: true,
      // رنين محسوس: اهتزاز + إعادة تنبيه عند وصول مكالمة بنفس الوسم مجدداً.
      // الصوت: افتراضي النظام (Chrome أندرويد) — خيار sound غير مدعوم في Web Notification.
      renotify: true,
      vibrate: [400, 200, 400, 200, 400],
      data,
    });
```

- [ ] **Step 2: تحقق ثابت (لا اختبار آلي للـ SW)**

Run: `node --check web/firebase-messaging-sw.js`
Expected: لا خطأ صياغة.

- [ ] **Step 3: Commit**

```bash
git add web/firebase-messaging-sw.js
git commit -m "feat(sw): stronger incoming-call ring via vibrate and renotify"
```

---

### Task 8: أدوات تشخيص قياسية + نشر حي + تحقق E2E بمصفوفة أجهزة

**Files:**
- Create: `scripts/notif_diag.js` (ترقية `scratch/notif_diag.js` **بعد تنظيفه** — انظر Step 1)

**Interfaces:**
- Produces: `node scripts/notif_diag.js <user|calllogs|notiflogs|logging>` — قراءة حية من Firestore/Cloud Logging عبر جلسة firebase CLI (`~/.config/configstore/firebase-tools.json`؛ إن انتهى التوكن شغّل أي أمر firebase أولاً). للقراءة فقط، بلا أسرار ولا PII كامل، لا يعمل في CI.

- [ ] **Step 1: نظّف الأداة ثم رقّها (PowerShell)**

النسخة الحالية في `scratch/` كتبت أثناء التشخيص وفيها مخالفات تمنع تتبعها (§7.3 PII و§12 صيغة سر) — نظّفها **قبل** النقل:

1. احذف السطور الميتة: `const crypto = require('crypto');`، `const SA = null;`، ثابتا `FT_CLIENT_ID`/`FT_CLIENT_SECRET` (قيمة السر فيها حرفية ميتة وغير مستخدمة — ممنوع بقاؤها في ملف متتبَّع).
2. في `modeUser` استبدل سطر الطباعة:

```js
    console.log('  email:', maskToken(f.email), '| userType:', f.userType);
```

(احذف طباعة `fullName` كاملة — §7.3 — وقنّع البريد بدالة `maskToken` الموجودة.)

3. استبدل الترويسة القائمة (سطور 1-5) كاملةً بهذه — لا تضف فوقها:

```js
/* scripts/notif_diag.js — تشخيص حي لقنوات الإشعارات (جوال/ويب) من Firestore وCloud Logging.
 * الاستخدام: node scripts/notif_diag.js <user|calllogs|notiflogs|logging>
 * المتطلب: جلسة firebase CLI نشطة (التوكن من configstore — شغّل أي أمر firebase لتحديثه).
 * للقراءة فقط — لا يعدل بيانات، لا أسرار، PII مقنَّع. لا يُشغَّل في CI.
 */
```

4. ثم:

```powershell
Copy-Item scratch/notif_diag.js scripts/notif_diag.js
Remove-Item scratch/notif_diag.js
node scripts/notif_diag.js user
```

Expected: يطبع `fcmToken`/`fcmTokenWeb` مقنَّعة والبريد مقنَّعاً.

- [ ] **Step 2: اختبارات كاملة قبل النشر**

Run: `cd functions && npx jest --config jest.config.standalone.js && cd .. && flutter test test/core/services/fcm_service_web_test.dart && flutter analyze`
Expected: كل شيء PASS / No issues.

- [ ] **Step 3: انشر الدوال وتحقق حياً (PowerShell)**

```powershell
$env:FUNCTIONS_DISCOVERY_TIMEOUT = "120"
firebase deploy --only functions --project elajtech-fc804
firebase functions:log --project elajtech-fc804 --only checkAppointmentReminders --lines 6
```

Expected: دورة جدولة جديدة بمقدمة `⏰ Running checkAppointmentReminders` بلا أخطاء.

- [ ] **Step 4: انشر الويب عبر build_web.ps1**

```powershell
.\build_web.ps1
```

Expected: بناء ناجح + تحقق المفاتيح داخل main.dart.js + نشر مكتمل على https://androcare360.web.app

- [ ] **Step 5: تحقق E2E حي — مصفوفة الأجهزة**

(المتطلب: حساب المريض الاختباري as@gmail.com / 321654، وطبيب اختباري بموبايل مثبَّت.)

1. **مريض PWA-only بلا تطبيق جوال (إثبات Task 2 — الحارس المكسور):** احذف `fcmToken` و`voipToken` من مستند المريض مؤقتاً (REST) مع توكن ويب حاضر → من موبايل الطبيب ابدأ مكالمة.
   Expected: يصل إشعار «مكالمة واردة» لجهاز الويب رغم غياب توكنات الجوال؛ `calllogs` يُظهر `call_error/fcm_token_missing` **ثم** `fcm_web_delivered_incoming_call`. أعِد الحذف إن كان قاصداً (المريض الفعلي PWA-only يبقى كما هو).
2. **أندرويد كروم — PWA خلفية (السيناريو الأساسي):** افتح الـ PWA كسجل المريض → فعّل الإشعارات من البانر → `node scripts/notif_diag.js user` يُظهر `fcmTokenWeb` حاضراً → ضع كروم في الخلفية → مكالمة من موبايل الطبيب.
   Expected: اهتزاز + إشعار «مكالمة واردة — انقر للفتح» في لوحة النظام (requireInteraction)؛ `calllogs`: `notification_dispatched` ثم `fcm_web_delivered_incoming_call`.
3. **قبول من الإشعار:** انقر الإشعار → يتركز التطبيق وواجهة الرنين/الانضمام تعمل.
4. **تذكير 30 دقيقة + قرار التكرار الحاسم:** أنشئ موعداً بعد ~35 دقيقة → انتظر نافذة التذكير مع PWA في الخلفية → **عُدّ الإشعارات الظاهرة في لوحة النظام**:
   - **إشعار واحد** (المتوقع: SDK عند تسجيل `onBackgroundMessage` لا يعرض تلقائياً والـ SW هو العارض الوحيد) → لا تعديل SW؛ سجّل النتيجة وانتهى.
   - **إشعاران** (إن ظهر سلوك العرض التلقائي + المعالج معاً) → طبّق هذا التعديل المصغّر في `web/firebase-messaging-sw.js` الفرع الأخير (77-88) — أضف في أول الفرع قبل `showNotification`:

     ```js
       // العرض التلقائي للـ SDK تولّى payload.notification — التكرار هنا ممنوع
       if (payload.notification) return;
         ```

     ثم `node --check web/firebase-messaging-sw.js` وcommit منفصل:

     ```bash
     git add web/firebase-messaging-sw.js
     git commit -m "fix(sw): suppress duplicate notification for notification-payload messages"
     ```
   - تحقق أيضاً أن النقر على إشعار التذكير يفتح/يركّز التطبيق (رابط Task 3 عبر `data.link`).
   - `notiflogs` يُظهر `web:{"ok":true}`؛ بعد 10 دقائق من الإرسال لا يصل نسخة متأخرة (TTL).
5. **الشفاء الذاتي:** امسح `fcmTokenWeb` يدوياً من مستند المريض → **انتظر أكثر من 60 ثانية** (خناق الدقيقة داخل `_fetchAndSaveWebToken` يرجع `true` بلا كتابة إن جرى حفظ قبل أقل من دقيقة) → أعد التركيز/افتح تبويب الـ PWA → `user` يُظهر التوكن عاداً.
6. **مؤشر الصحة:** مع التوكن محذوفاً (قبل خطوة 5) افتح شاشة الإشعارات في الـ PWA.
   Expected: البطاقة برتقالية «تسجيل هذا الجهاز للإشعارات انقطع — أعد التفعيل» مع زر؛ زر «تفعيل» في البطاقة يعيد التسجيل فوراً (تمرير `force: true` في Task 4 يتخطى الخناق)؛ ولا بانر/تحذير قبل تسجيل الدخول (حالة `null`).
7. **طبيب على الويب:** سجّل دخول الطبيب على الويب → بانر التفعيل يظهر بنصه المحيّد (مفتاح طبيب مستقل) → فعّل ثم `user` على uid الطبيب يُظهر `fcmTokenWeb` → اختبر رفض مكالمة من المريض وتحقق وصول إشعار الرفض للطبيب الويبي (إثبات Task 2/القناة الثالثة).
8. **ديسكتوب كروم + iOS:** كرر (2) على كروم ديسكتوب (إشعار دائم في المركز). على iPhone: يتطلب iOS 16.4+ وتثبيت الـ PWA للشاشة الرئيسية — وثّق النتيجة الفعلية في تقرير المهمة (قيد منصة لا عيب كود).

- [ ] **Step 6: حرسا §15 قبل كل commit أعلاه**

بعد أي تعديل كود: `clean-code-guard` على الملفات المتغيرة؛ وبعد أي تعديل اختبارات: `test-guard` — أصلح كل ما يرفعانه قبل الـ commit.

- [ ] **Step 7: Commit أداة التشخيص**

```bash
git add scripts/notif_diag.js
git commit -m "chore(scripts): promote notif_diag live diagnostics tool from scratch"
```

---

## سجل دمج مراجعتي §15.3 (جولة 1: 16 ملاحظة — APPROVE-WITH-FIXES؛ جولة 2: 16 ملاحظة — APPROVE-WITH-FIXES)

**مخطط دمج جولة 1 (كل الـ16):** #1 حارس المكالمة → Task 2 كاملة. #2 catchError يرجع false → Task 4/3(ب). #3 `.find()` بدل firstWhere → Task 3/Step 1. #4 أرقام الأسطر صُححت بالتحقق (sendToUser 3005، sendWebCallMessage 3091، logCallEvent 934، التصدير 5145/5155، voipPayload 1680-1688، sendReminderChannelTask 3795) أو استُبدلت بأسماء الدوال. #5 تسجيل المراقب في `_registerWebListeners` → Task 4/3(هـ). #6 ثلاثية الحالة → Task 5/6. #7 بانر الطبيب → Task 6/Step 5. #8 نقل الودجت إلى core → Task 6/Step 1. #9 فحص التكرار → Task 8/Step 5.4 (بقرار حاسم بكودين جاهزين). #10 debugPrint محروس → WebNotifyBanner. #11 مفتاح إخفاء مستقل → Task 6. #12 PowerShell سليم → Task 8. #13 فقرة Task 4(د) المتناقضة حُذفت (أُعيد تصميم المهمة). #14 أسطر المريض 74 → Task 6/Step 4. #15 iOS وpushsubscriptionchange → قيود المنصة + «ما لا تغطيه». #16 نمط live-push أصلاً جزء من Task 2 (انظر الجولة 2).

**مخطط دمج جولة 2 (كل الـ16):** P0-1 تصدير sendMissedCallNotification → Task 2/Step 6 + Files. P0-2 نمط `NODE_ENV='test-live-push'` (منسوخ من record-outcome-notifications.test.js:69-73 — تحقق حي بالكود) → Global Constraints + Task 2/Step 1. P1-3 منطق البانر بصيغة الاحتياج `needsBanner` → Task 6/Step 3. P1-4 تنظيف notif_diag.js قبل الترقية (سر ميت + PII + ترويسة) → Task 8/Step 1. P1-5 قرار التكرار الحاسم بكودين جاهزين بدل خطوة مشروطة بلا كود → Task 8/Step 5.4، **مع ردّ صريح جزئي أدناه**. P2-6 موضع voipPayload 1680-1688 → Task 2/Files+Step 3. P2-7 تقييد fcm_web_no_token بأنواع المكالمات الفعلية → Task 1/Step 6(أ) + اختبار سلب. P2-8 `force: true` للمسار البشري + انتظار >60ث في E2E → Task 4/3(ج،د) + Task 8/5.5-5.6. P2-9 حذف العلم الميت `_webObserverRegistered` (حارس الدالة المبكر يكفي) → Task 4/3(هـ). P2-10 `if (!kIsWeb) return` في _refresh → Task 5/Step 2(ب). P2-11 نص طبيب محيّد (بارامترا title/subtitle) → Task 6/Step 2+5. P2-12 git mv + تعديل مستورد واحد (المستورد الوحيد :22 — تحقق حي) → Task 6/Step 1. P2-13 خطوات الاستيراد صريحة → Task 6/Steps 4(أ)، 5(أ). P2-14 سطرا JSDoc → Task 3/Step 3(ب). P2-15 هذا السجل نفسه يستوفي العد الكامل. P2-16 قناة ويب لرفض المكالمة → Task 2/Step 5 + اختبار ثالث.

**ردّ صريح (مُبرَّر) على جزء من P1-5:** المراجعة اقترحت جعل `if (payload.notification) return;` في الـSW تعديلاً غير مشروط فوراً في Task 3. **مرفوض جزئياً** لأن سلوك firebase-js-sdk compat 11.9.1 الموثق معاكساً للفرضية: عند تسجيل `onBackgroundMessage` لا يعرض الـSDK رسائل `notification` تلقائياً (المعالج هو العارض الوحيد) — التطبيق غير المشروط هنا سيمنع التذكيرات من الظهور كلياً (انحدار P0). القرار: إبقاء الإدراج كفحص حاسم في E2E بعدّ الإشعارات، مع **التعديل المصغّر جاهزاً بالكود والأوامر** في الفرع الذي يثبت التكرار (Task 8/Step 5.4).

## ما لا تغطيه هذه الخطة (خارج النطاق عمداً — بفجوة متبقية معلنة)

- **`pushsubscriptionchange` في الـ SW:** تقرر **عدم** تنفيذه الآن (إعادة الاشتراك داخل SW مع FCM compat تستلزم بنية حفظ إضافية خارج نطاق المرحلة). **الفجوة المتبقية المعلنة:** إن مات التوكن والتبويب مغلقاً، يبقى الانقطاع حتى أول عودة للتبويب (الشفاء الذاتي Task 4) — المكالمة الواردة في نافذة انقطاع كامل لن تصل. توثيقاً لا كوداً.
- رنين صوتي مخصص للويب (Web Notification لا يدعم `sound`؛ صوت النظام + الاهتزاز هو السقف المتاح بلا نافذة مفتوحة).
- VoIP native على iOS للـ PWA (مستحيل تقنياً على الويب — CallKit للموبايل فقط).
- deep-link من نقر إشعار الخلفية لتفاصيل موعد محدد (قيد معروف موثق في الـ SW — تحسين لاحق مستقل).
