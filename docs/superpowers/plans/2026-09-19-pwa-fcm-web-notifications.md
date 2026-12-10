# المرحلة 2: إشعارات FCM على الويب (VAPID + SW) + بديل التذكيرات المحلية + زر التثبيت — خطة التنفيذ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** تفعيل إشعارات Push حقيقية على PWA الويب (androcare360.web.app) عبر توكن ويب منفصل `fcmTokenWeb` وإرسال مزدوج من الخادم، مع اعتماد تذكير الخادم بديلاً عن الجدولة المحلية على الويب، وإضافة زر تثبيت PWA وبانرات تفعيل غير مزعجة.

**Architecture:** دالة خادمية موحدة `sendToUser` ترسل لحقلي التوكن (جوال + ويب) وتنظف الميت؛ مسار ويب مستقل داخل `FCMService` خلف `kIsWeb` (إذن/توكن VAPID/إصغاء/حفظ)؛ Service Worker مستقل `firebase-messaging-sw.js` (Firebase JS 11.9.1 compat) يعرض إشعارات الخلفية ويرفض أنواع المكالمات؛ خدمات واجهة: `PwaInstallService` (js_interop) + بانرات في شاشة المريض الرئيسية وبطاقة دائمة في شاشة الإشعارات.

**Tech Stack:** Flutter 3.47.4 / Dart 3.13.3، `firebase_messaging: ^15.2.10`، `dart:js_interop` + `package:web` (موجودة ^1.1.1)، `shared_preferences`، Cloud Functions (Node, index.js أحادي، jest)، Firebase Hosting target `pwa`.

**المواصفة:** `docs/superpowers/specs/2026-09-19-pwa-fcm-web-notifications-design.md`

## Global Constraints

- لا تكسر الجوال: كل تغيير Flutter إما خلف `if (kIsWeb)` أو إضافي بحت؛ الـ 139 اختباراً و`flutter analyze` يجب أن تمر.
- مواضع المكالمات الخادمية الأربعة (`sendMissedCallNotification:476`, `sendCallDeclinedNotification:514`, إشعار `incoming_call:1718`, `call_ended:1954`) **لا تُلمس إطلاقاً**.
- نسخ Firestone rules النشطتان (`firestore.rules` و`firebase_backend/firestore.rules`): **لا تحتاجان تغييراً** — حقل `fcmTokenWeb` ليس ضمن قائمة `adminOnly` في `writesAdminOnlyDoctorFields()` وقاعدة `isOwner(userId)` تسمح للمالك بكتابته في مستنده (متحقق، القسم 42-52 في كلا الملفين). إن احتاج أي تعديل قواعد لأي سبب: عدّل **النسختين معاً** دائماً.
- Service Worker مثبت على الإصدار `11.9.1` (مطابق للحزمة الحية `build/web/main.dart.js`).
- النشر عبر `.\build_web.ps1` فقط — يمنع النشر بلا مفتاح App Check (حادثة 2026-09-18) وبلا VAPID بعد هذه المرحلة.
- ترتيب النشر: **Functions أولاً ثم الويب** (الاتجاهان آمنان، لكن هذا هو المعتمد).
- كل نصوص الواجهة عربية RTL. المفاتيح العامة فقط (VAPID/web config) — لا أسرار في الكود.
- اختبارات functions الجديدة تعمل **دون محاكيات** عبر محاكاة `firebase-admin` كاملة، وتُشغَّل **حصراً** عبر `jest.config.standalone.js` (الموسَّع في Task 1 ليشمل الملفات الأربعة). الإعداد الرئيسي `jest.config.js` غير قابل للاستخدام هنا إطلاقاً: `setupFilesAfterEnv → test/setup.js` يرمي في `beforeAll` إذا لم تكن المحاكيات تعمل (`ensureEmulatorsAvailable`)، ويضبط `FUNCTIONS_EMULATOR='true'` عالمياً (يُبطل إرسال الإشعارات في الاختبار)، ويعتمد `service-account-key.json` غير الموجود في المستودع. بوابة الاختبار المعتمدة: `cd functions && npm test`.
- الحساب التجريبي: `انظر info.txt`.

---

### Task 1: خادم — دالة `sendToUser` (إرسال مزدوج + تنظيف التوكن الميت)

**Files:**
- Modify: `functions/index.js` (أضف الدالة بعد `logNotificationEvent` حوالي السطر 2790؛ وأضف `sendToUser,` إلى كتلة `module.exports` الاختبارية عند نهاية الملف)
- Modify: `functions/jest.config.standalone.js` (توسيع `testMatch` ليشمل ملفات الاختبار الأربعة الجديدة — إلزامي: الإعداد الرئيسي `jest.config.js` يحمّل `test/setup.js` الذي يرمي بلا محاكيات ويضبط `FUNCTIONS_EMULATOR='true'`)
- Test: `functions/test/send-to-user.test.js`

**Interfaces:**
- Produces: `async function sendToUser(userId, { title, body, data = {}, androidChannel = 'main_channel', androidSound = null, apns = null })` ترجع `{ mobile, web }` حيث كل قيمة إما `{ ok: true, messageId }` أو إحدى السلاسل: `'no_token'` | `'no_user'` | `'dead_token_cleaned'` | `'error'`. تستهلكها Tasks 2-4 (الباراميتران `androidSound`/`apns` يستهلكهما `sendMedicalRecordNotification` في Task 4).

- [ ] **Step 1: وسّع الإعداد المستقل واكتب الاختبار الفاشل**

أولاً — في `functions/jest.config.standalone.js` استبدل سطر `testMatch` بـ:

```js
  testMatch: [
    '**/test/env-vars.test.js',
    '**/test/payment_hash_utils.test.js',
    '**/test/send-to-user.test.js',
    '**/test/doctor-booking-notifications.test.js',
    '**/test/appointment-reminder-dual.test.js',
    '**/test/record-outcome-notifications.test.js',
  ],
```

ثم أنشئ `functions/test/send-to-user.test.js` كاملاً:

```js
/**
 * اختبارات sendToUser — الإرسال المزدوج (جوال fcmToken + ويب fcmTokenWeb)
 * تعمل بمحاكاة كاملة لـ firebase-admin دون محاكيات Emulator.
 */

// يلغي تخطي الإرسال في shouldSkipPushNotifications (jest يضبط NODE_ENV='test'
// وقد يحمل FUNCTIONS_EMULATOR='true' من ملف سابق في نفس العملية المتسلسلة) —
// ويُستعاد بعد انتهاء الملف. NODE_ENV يبقى 'test' فتُسجَّل كتلة تصدير الاختبارات.
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

const mockMessagingSend = jest.fn();
const deletedFieldUpdates = [];
const addedLogDocs = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: {
      fromDate: (d) => d,
      fromMillis: (m) => m,
    },
    FieldValue: {
      delete: () => '__FIELD_DELETED__',
      serverTimestamp: () => '__SERVER_TS__',
    },
  },
}));

const mockDb = {
  collection: jest.fn(),
  _settings: { databaseId: 'elajtech' }, // يمنع ضجيج verifyDatabaseConfig (لا تؤثر على النتيجة)
};

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setUserDoc(id, data) {
  const doc = {
    id,
    exists: data !== null,
    data: () => data,
    ref: {
      update: jest.fn(async (u) => {
        deletedFieldUpdates.push(u);
      }),
    },
  };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') {
      return { doc: jest.fn(() => doc) };
    }
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => { addedLogDocs.push(d); }) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
  return doc;
}

describe('sendToUser', () => {
  let sendToUser;

  beforeAll(() => {
    sendToUser = require('../index').sendToUser;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    deletedFieldUpdates.length = 0;
    addedLogDocs.length = 0;
  });

  test('يرسل لكل من fcmToken و fcmTokenWeb', async () => {
    setUserDoc('u1', { fcmToken: 'tok-mobile', fcmTokenWeb: 'tok-web' });
    mockMessagingSend.mockResolvedValue('projects/elajtech-fc804/messages/m1');

    const res = await sendToUser('u1', {
      title: 'تذكير بالموعد',
      body: 'موعدك بعد 30 دقيقة',
      data: { type: 'appointment_reminder_patient', appointmentId: 'a1' },
    });

    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    const tokens = mockMessagingSend.mock.calls.map((c) => c[0].token);
    expect(tokens).toEqual(expect.arrayContaining(['tok-mobile', 'tok-web']));
    expect(mockMessagingSend.mock.calls[0][0].notification).toEqual({
      title: 'تذكير بالموعد',
      body: 'موعدك بعد 30 دقيقة',
    });
    expect(res.mobile.ok).toBe(true);
    expect(res.web.ok).toBe(true);
  });

  test('يتخطى توكن الويب المفقود دون فشل', async () => {
    setUserDoc('u2', { fcmToken: 'tok-mobile' });
    mockMessagingSend.mockResolvedValue('msg-id');

    const res = await sendToUser('u2', { title: 'عنوان', body: 'نص' });

    expect(mockMessagingSend).toHaveBeenCalledTimes(1);
    expect(res.mobile.ok).toBe(true);
    expect(res.web).toBe('no_token');
  });

  test('ينظف التوكن الميت ويكمل بالتوكن الآخر', async () => {
    setUserDoc('u3', { fcmToken: 'tok-m', fcmTokenWeb: 'tok-dead' });
    mockMessagingSend.mockImplementation(async (m) => {
      if (m.token === 'tok-dead') {
        const err = new Error('Requested entity was not found.');
        err.code = 'messaging/registration-token-not-registered';
        throw err;
      }
      return 'ok-id';
    });

    const res = await sendToUser('u3', { title: 'عنوان', body: 'نص' });

    expect(res.mobile.ok).toBe(true);
    expect(res.web).toBe('dead_token_cleaned');
    expect(deletedFieldUpdates).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ fcmTokenWeb: '__FIELD_DELETED__' }),
      ]),
    );
  });

  test('يرجع no_user لمستخدم غير موجود ولا يرسل', async () => {
    setUserDoc('u4', null);
    const res = await sendToUser('u4', { title: 'عنوان', body: 'نص' });
    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(res.mobile).toBe('no_user');
    expect(res.web).toBe('no_user');
  });

  test('لا يرمي عند فشل إرسال عادي ويسجل error', async () => {
    setUserDoc('u5', { fcmToken: 'tok-x' });
    mockMessagingSend.mockRejectedValue(new Error('backend down'));
    const res = await sendToUser('u5', { title: 'عنوان', body: 'نص' });
    expect(res.mobile).toBe('error');
  });
});
```

- [ ] **Step 2: شغّل الاختبار وتأكد أنه يفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js`
Expected: FAIL — `sendToUser is not a function` (الدالة غير موجودة بعد). لا يجوز تشغيل الملف بلا `--config jest.config.standalone.js` وإلا التقط jest الإعداد الرئيسي ورمى «Firebase emulators are not running».

- [ ] **Step 3: نفّذ الدالة**

في `functions/index.js`، بعد نهاية `logNotificationEvent` مباشرة (قبل تعليق «Cloud Function: إشعار فوري للطبيب عند حجز موعد»)، أضف:

```js
/**
 * يرسل إشعار FCM لجميع أجهزة المستخدم: الجوال (fcmToken) + الويب (fcmTokenWeb).
 *
 * - لا تُستدعى لأنواع المكالمات الحية (incoming_call / call_ended / missed_call /
 *   call_declined) — تلك تبقى مخصصة للجوال عبر مواضعها الحالية.
 * - ينظف التوكن الميت (registration-token-not-registered) بحذف الحقل.
 * - لا ترمي أبداً: فشل قناة لا يمنع القناة الأخرى؛ النتيجة ترجع للمستدعي.
 * - androidSound/apns: اختياريان — يمررهما sendMedicalRecordNotification للحفاظ
 *   على سلوك الصوت الحالي للإشعارات الطبية (android.notification.sound + apns.aps.sound).
 * ملاحظة: لا تستدعِ verifyDatabaseConfig هنا — المستدعي (الدوال المحوّلة) يفعلها.
 *
 * @returns {{mobile: *, web: *}} حالة كل قناة:
 *   {ok:true,messageId} | 'no_token' | 'no_user' | 'dead_token_cleaned' | 'error'
 */
async function sendToUser(userId, {
  title,
  body,
  data = {},
  androidChannel = 'main_channel',
  androidSound = null,
  apns = null,
}) {
  let userDoc;
  try {
    userDoc = await db.collection('users').doc(userId).get();
  } catch (e) {
    console.error(`❌ [sendToUser] Failed to read user ${userId}:`, e);
    return { mobile: 'error', web: 'error' };
  }

  if (!userDoc.exists) {
    console.warn(`⚠️ [sendToUser] User not found: ${userId}`);
    return { mobile: 'no_user', web: 'no_user' };
  }

  const userData = userDoc.data();

  const sendToOne = async (tokenField) => {
    const token = userData[tokenField];
    if (!token) return 'no_token';

    const message = {
      token,
      notification: { title, body },
      data,
      android: {
        priority: 'high',
        notification: {
          channelId: androidChannel,
          priority: 'max',
          ...(androidSound ? { sound: androidSound } : {}),
        },
      },
      ...(apns ? { apns } : {}),
    };

    try {
      const response = await admin.messaging().send(message);
      return { ok: true, messageId: response };
    } catch (e) {
      const code = e && e.code;
      if (
        code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token'
      ) {
        try {
          await userDoc.ref.update({ [tokenField]: admin.firestore.FieldValue.delete() });
          console.warn(`🧹 [sendToUser] Cleaned dead ${tokenField} for user ${userId}`);
        } catch (cleanupErr) {
          console.error(`❌ [sendToUser] Failed to clean dead ${tokenField} for ${userId}:`, cleanupErr);
        }
        return 'dead_token_cleaned';
      }
      console.error(`❌ [sendToUser] Send failed for ${tokenField} of ${userId}:`, e);
      return 'error';
    }
  };

  const mobile = await sendToOne('fcmToken');
  const web = await sendToOne('fcmTokenWeb');
  return { mobile, web };
}
```

ثم أضف داخل كتلة `if (process.env.NODE_ENV === 'test' || process.env.FUNCTIONS_EMULATOR === 'true')` في نهاية الملف، بعد سطر `handleAppointmentReminder,`:

```js
    sendToUser,
```

- [ ] **Step 4: شغّل الاختبار وتأكد أنه ينجح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/send-to-user.test.js`
Expected: PASS — 6 passed.

- [ ] **Step 5: Commit**

```bash
git add functions/index.js functions/jest.config.standalone.js functions/test/send-to-user.test.js
git commit -m "feat(functions): add sendToUser dual-channel helper (mobile fcmToken + web fcmTokenWeb) with dead-token cleanup"
```

---

### Task 2: خادم — تحويل إشعارات الحجز/التأجيل للطبيب إلى `sendToUser`

**Files:**
- Modify: `functions/index.js` (دالتا `sendDoctorAppointmentNotification` حوالي :2810 و`sendDoctorRescheduleNotification` حوالي :2910؛ وأضف اسميهما لكتلة التصدير الاختبارية)
- Test: `functions/test/doctor-booking-notifications.test.js`

**Interfaces:**
- Consumes: `sendToUser` من Task 1.
- Produces: نفس أسماء الدالتين وتوقيعهما `(appointmentId, appointment)` — يستدعيهما `onAppointmentCreated`/`onAppointmentUpdated` الموجودان دون تغيير.

- [ ] **Step 1: اكتب الاختبار الفاشل**

أنشئ `functions/test/doctor-booking-notifications.test.js`:

```js
// يلغي تخطي الإرسال في shouldSkipPushNotifications (jest يضبط NODE_ENV='test'
// وقد يحمل FUNCTIONS_EMULATOR='true' من ملف سابق في نفس العملية المتسلسلة) —
// ويُستعاد بعد انتهاء الملف. NODE_ENV يبقى 'test' فتُسجَّل كتلة تصدير الاختبارات.
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

const mockMessagingSend = jest.fn();
const addedLogDocs = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: { delete: () => '__FIELD_DELETED__', serverTimestamp: () => '__SERVER_TS__' },
  },
}));

const mockDb = { collection: jest.fn(), _settings: { databaseId: 'elajtech' } };

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

let lastNotificationSet = null; // بمستوى الملف — setupCollections تكتب فيه واختبار «طبيب غير موجود» يقرأه

function setupCollections({ userData }) {
  const doc = {
    id: 'doc-1',
    exists: userData !== null,
    data: () => userData,
    ref: { update: jest.fn(async () => {}) },
  };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') return { doc: jest.fn(() => doc) };
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => { addedLogDocs.push(d); }) };
    }
    if (name === 'notifications') {
      const setFn = jest.fn(async () => {});
      lastNotificationSet = setFn;
      return { doc: jest.fn(() => ({ id: 'notif-1', set: setFn })) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('إشعارات الحجز والتأجيل للطبيب — إرسال مزدوج', () => {
  let sendDoctorAppointmentNotification;
  let sendDoctorRescheduleNotification;

  beforeAll(() => {
    const index = require('../index');
    sendDoctorAppointmentNotification = index.sendDoctorAppointmentNotification;
    sendDoctorRescheduleNotification = index.sendDoctorRescheduleNotification;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastNotificationSet = null;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('حجز موعد: يصل لجوال الويب معاً مع type appointment_booked_doctor', async () => {
    setupCollections({ userData: { fcmToken: 'd-tok-m', fcmTokenWeb: 'd-tok-w' } });

    await sendDoctorAppointmentNotification('appt1', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') },
      timeSlot: '10:00 AM',
    });

    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    const types = mockMessagingSend.mock.calls.map((c) => c[0].data.type);
    expect(types.every((t) => t === 'appointment_booked_doctor')).toBe(true);
    const titles = mockMessagingSend.mock.calls.map((c) => c[0].notification.title);
    expect(titles[0]).toBe('موعد جديد محجوز');
  });

  test('حجز موعد بلا أي توكن: يُنشأ إشعار داخلي فقط ولا يفشل', async () => {
    setupCollections({ userData: {} });
    await expect(
      sendDoctorAppointmentNotification('appt2', {
        doctorId: 'doc-1',
        patientName: 'أحمد',
        appointmentDate: { toDate: () => new Date() },
        timeSlot: '11:00 AM',
      }),
    ).resolves.toBeUndefined();
    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(
      addedLogDocs.some((l) => l.eventType === 'appointment_booked_doctor' && l.status === 'partial_success'),
    ).toBe(true);
  });

  test('طبيب غير موجود: لا إشعار داخلي ولا إرسال (سلوك موجود قبل التحويل)', async () => {
    setupCollections({ userData: null });

    await sendDoctorAppointmentNotification('appt-missing', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      appointmentDate: { toDate: () => new Date() },
      timeSlot: '10:00 AM',
    });

    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(lastNotificationSet).toBeNull();
  });

  test('تأجيل موعد: يصل للقناتين مع type appointment_rescheduled', async () => {
    setupCollections({ userData: { fcmToken: 'd-tok-m', fcmTokenWeb: 'd-tok-w' } });

    await sendDoctorRescheduleNotification('appt3', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      appointmentDate: { toDate: () => new Date('2026-09-21T10:00:00Z') },
      timeSlot: '10:00 AM',
    });

    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    expect(mockMessagingSend.mock.calls.every((c) => c[0].data.type === 'appointment_rescheduled')).toBe(true);
  });
});
```

- [ ] **Step 2: شغّل وتأكد الفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/doctor-booking-notifications.test.js`
Expected: FAIL — `sendDoctorAppointmentNotification` undefined (غير مُصدَّرة) / عدد الاستدعاءات 1 وليس 2.

- [ ] **Step 3: حوّل `sendDoctorAppointmentNotification`**

استبدل جسم الدالة (من بداية try حتى نهايتها) بهذا — تبقى توقيع الدالة وموضعها كما هما:

```js
async function sendDoctorAppointmentNotification(appointmentId, appointment) {
  try {
    verifyDatabaseConfig('sendDoctorAppointmentNotification');
    const doctorId = appointment.doctorId;

    // سلوك موجود قبل التحويل (لا يحذف): طبيب غير موجود ⇒ لا إشعار داخلي ولا إرسال إطلاقاً
    const doctorDoc = await db.collection('users').doc(doctorId).get();
    if (!doctorDoc.exists) {
      console.error(`❌ Doctor not found: ${doctorId}`);
      return;
    }

    // Format the date nicely for the notification body (DD/MM/YYYY)
    let formattedDate = '';
    if (appointment.appointmentDate) {
      try {
        const dateObj = typeof appointment.appointmentDate.toDate === 'function'
          ? appointment.appointmentDate.toDate()
          : new Date(appointment.appointmentDate);
        formattedDate = `${dateObj.getDate()}/${dateObj.getMonth() + 1}/${dateObj.getFullYear()}`;
      } catch (e) {
        formattedDate = String(appointment.appointmentDate);
      }
    }

    const title = 'موعد جديد محجوز';
    const body = `قام المريض ${appointment.patientName || 'المريض'} بحجز موعد معك بتاريخ ${formattedDate} في الساعة ${appointment.timeSlot}`;

    // 1. Create In-App Notification in Firestore
    const notificationRef = db.collection('notifications').doc();
    await notificationRef.set({
      id: notificationRef.id,
      userId: doctorId,
      title: title,
      body: body,
      type: 'appointment',
      isRead: false,
      createdAt: new Date().toISOString(),
      data: {
        appointmentId: appointmentId,
      }
    });

    console.log(`✅ In-app notification created for doctor ${doctorId} in Firestore`);

    // 2. FCM push لكل أجهزة الطبيب (جوال + ويب)
    const result = await sendToUser(doctorId, {
      title,
      body,
      data: {
        type: 'appointment_booked_doctor',
        appointmentId: appointmentId,
      },
    });

    const delivered = isChannelDelivered(result.mobile) || isChannelDelivered(result.web);
    if (!delivered && (result.mobile === 'no_token' && result.web === 'no_token')) {
      console.warn(`⚠️ FCM tokens missing for doctor: ${doctorId}`);
      await logNotificationEvent({
        appointmentId: appointmentId,
        userId: doctorId,
        eventType: 'appointment_booked_doctor',
        status: 'partial_success',
        errorMessage: 'FCM tokens missing, but in-app notification created',
      });
      return;
    }

    await logNotificationEvent({
      appointmentId: appointmentId,
      userId: doctorId,
      eventType: 'appointment_booked_doctor',
      status: delivered ? 'success' : 'partial_success',
      metadata: { sendToUser: result },
    });

    console.log(`✅ Immediate booking notification sent to doctor: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error in sendDoctorAppointmentNotification:', error);
  }
}
```

وأضف هذه الدالة المساعدة الصغيرة مرة واحدة (بجوار `sendToUser` من Task 1):

```js
/**
 * هل سلّمت القناة فعلاً؟ (no_token/dead_token_cleaned تعني "لا يوجد مستلم" لا "فشل")
 */
function isChannelDelivered(result) {
  return Boolean(result && typeof result === 'object' && result.ok === true);
}
```

- [ ] **Step 4: حوّل `sendDoctorRescheduleNotification` بنفس النمط**

استبدل جسم try بالكامل:

```js
async function sendDoctorRescheduleNotification(appointmentId, appointment) {
  try {
    verifyDatabaseConfig('sendDoctorRescheduleNotification');
    const doctorId = appointment.doctorId;

    // Format the date nicely for the notification body (DD/MM/YYYY)
    let formattedDate = '';
    if (appointment.appointmentDate) {
      try {
        const dateObj = typeof appointment.appointmentDate.toDate === 'function'
          ? appointment.appointmentDate.toDate()
          : new Date(appointment.appointmentDate);
        formattedDate = `${dateObj.getDate()}/${dateObj.getMonth() + 1}/${dateObj.getFullYear()}`;
      } catch (e) {
        formattedDate = String(appointment.appointmentDate);
      }
    }

    const title = 'تم تأجيل موعد';
    const body = `قام المريض ${appointment.patientName || 'المريض'} بتأجيل موعدك إلى تاريخ ${formattedDate} في الساعة ${appointment.timeSlot}`;

    const result = await sendToUser(doctorId, {
      title,
      body,
      data: {
        type: 'appointment_rescheduled',
        appointmentId: appointmentId,
      },
    });

    const delivered = isChannelDelivered(result.mobile) || isChannelDelivered(result.web);
    await logNotificationEvent({
      appointmentId: appointmentId,
      userId: doctorId,
      eventType: 'appointment_rescheduled',
      status: delivered ? 'success' : 'partial_success',
      errorMessage: delivered ? null : `mobile=${result.mobile}, web=${result.web}`,
      metadata: { sendToUser: result },
    });

    console.log(`✅ Reschedule notification sent to doctor: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error in sendDoctorRescheduleNotification:', error);
  }
}
```

وأضف إلى كتلة التصدير الاختبارية في نهاية الملف (بعد `handleAppointmentReminder,`):

```js
    sendDoctorAppointmentNotification,
    sendDoctorRescheduleNotification,
```

- [ ] **Step 5: شغّل الاختبار**

Run: `cd functions && npx jest --config jest.config.standalone.js test/doctor-booking-notifications.test.js test/send-to-user.test.js`
Expected: PASS — 4 passed + 6 passed من Task 1 (التأكد من عدم كسره).

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/doctor-booking-notifications.test.js
git commit -m "feat(functions): dual-send doctor booking/reschedule notifications via sendToUser (fcmToken + fcmTokenWeb)"
```

---

### Task 3: خادم — تحويل تذكير المريض والطبيب (بديل التذكيرات المحلية للويب)

**Files:**
- Modify: `functions/index.js` (`handleAppointmentReminder` حوالي :3372)
- Test: `functions/test/appointment-reminder-dual.test.js`

**Interfaces:**
- Consumes: `sendToUser` + `isChannelDelivered`.
- Produces: نفس توقيع `handleAppointmentReminder(doc)` — يستدعيه `checkAppointmentReminders` دون تغيير. **هذه هي القناة التي يصل بها تذكير الـ30 دقيقة لويب المريض.**

- [ ] **Step 1: اكتب الاختبار الفاشل**

أنشئ `functions/test/appointment-reminder-dual.test.js`:

```js
// يلغي تخطي الإرسال في shouldSkipPushNotifications (jest يضبط NODE_ENV='test'
// وقد يحمل FUNCTIONS_EMULATOR='true' من ملف سابق في نفس العملية المتسلسلة) —
// ويُستعاد بعد انتهاء الملف. NODE_ENV يبقى 'test' فتُسجَّل كتلة تصدير الاختبارات.
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

const mockMessagingSend = jest.fn();
const addedLogDocs = [];
const docUpdates = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: { delete: () => '__FIELD_DELETED__', serverTimestamp: () => '__SERVER_TS__' },
  },
}));

const mockDb = { collection: jest.fn(), _settings: { databaseId: 'elajtech' } };

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setupReminderTest({ doctorData, patientData }) {
  const makeDoc = (id, data) => ({
    id,
    exists: data !== null,
    data: () => data,
    ref: {
      update: jest.fn(async (u) => docUpdates.push({ id, u })),
    },
  });
  const doctorDoc = makeDoc('doc-1', doctorData);
  const patientDoc = makeDoc('pat-1', patientData);

  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') {
      return {
        doc: jest.fn((id) => (id === 'doc-1' ? doctorDoc : patientDoc)),
      };
    }
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => addedLogDocs.push(d)) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });

  const appointmentDoc = makeDoc('appt-9', {
    doctorId: 'doc-1',
    patientId: 'pat-1',
    patientName: 'أحمد',
    doctorName: 'خالد',
  });
  return appointmentDoc;
}

describe('handleAppointmentReminder — إرسال مزدوج', () => {
  let handleAppointmentReminder;

  beforeAll(() => {
    handleAppointmentReminder = require('../index').handleAppointmentReminder;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    docUpdates.length = 0;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('يرسل تذكير الطبيب والمريض لكل قناتهما مع أعلام الإرسال', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
    });

    await handleAppointmentReminder(appt);

    expect(mockMessagingSend).toHaveBeenCalledTimes(4);
    const byType = {};
    for (const call of mockMessagingSend.mock.calls) {
      byType[call[0].data.type] = byType[call[0].data.type] || [];
      byType[call[0].data.type].push(call[0].token);
    }
    expect(byType.appointment_reminder_doctor).toEqual(expect.arrayContaining(['d-m', 'd-w']));
    expect(byType.appointment_reminder_patient).toEqual(expect.arrayContaining(['p-m', 'p-w']));
    expect(docUpdates).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ id: 'appt-9', u: { doctorReminderSent: true } }),
        expect.objectContaining({ id: 'appt-9', u: { patientReminderSent: true } }),
      ]),
    );
  });

  test('لا يعيد الإرسال إذا كان العلام قد أُرسل سابقاً', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m' },
      patientData: { fcmToken: 'p-m' },
    });
    appt.data = () => ({
      doctorId: 'doc-1',
      patientId: 'pat-1',
      patientName: 'أحمد',
      doctorName: 'خالد',
      doctorReminderSent: true,
      patientReminderSent: true,
    });

    await handleAppointmentReminder(appt);
    expect(mockMessagingSend).not.toHaveBeenCalled();
  });
});
```

- [ ] **Step 2: شغّل وتأكد الفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/appointment-reminder-dual.test.js`
Expected: FAIL — عدد الإرسالات 2 (لكل قناة توكن واحد) بدل 4.

- [ ] **Step 3: استبدل `handleAppointmentReminder` كاملة**

```js
async function handleAppointmentReminder(doc) {
  const appointmentId = doc.id;
  const appointment = doc.data();

  const doctorTask = (async () => {
    if (appointment.doctorReminderSent) return;

    try {
      const result = await sendToUser(appointment.doctorId, {
        title: 'تذكير بالموعد',
        body: `لديك موعد مع ${appointment.patientName} بعد 30 دقيقة`,
        data: {
          type: 'appointment_reminder_doctor',
          appointmentId: appointmentId,
        },
      });

      // يُعلَّم المُرسَل ما لم يكن فشلاً فعلياً (error) — حتى لا يُعاد الإرسال كل 5 دقائق
      if (result.mobile !== 'error' && result.web !== 'error') {
        await doc.ref.update({ doctorReminderSent: true });
      }
      await logNotificationEvent({
        appointmentId,
        userId: appointment.doctorId,
        eventType: 'appointment_reminder_doctor',
        status: isChannelDelivered(result.mobile) || isChannelDelivered(result.web) ? 'success' : 'partial_success',
        metadata: { sendToUser: result },
      });
    } catch (e) {
      console.error(`❌ Error sending doctor reminder for ${appointmentId}:`, e);
    }
  })();

  const patientTask = (async () => {
    if (appointment.patientReminderSent) return;

    try {
      // هذا هو بديل التذكيرات المحلية لمريض الويب (PWA) — يصل عبر fcmTokenWeb
      const result = await sendToUser(appointment.patientId, {
        title: 'تذكير بالموعد',
        body: `موعدك مع د. ${appointment.doctorName} غداً بعد 30 دقيقة`,
        data: {
          type: 'appointment_reminder_patient',
          appointmentId: appointmentId,
        },
      });

      if (result.mobile !== 'error' && result.web !== 'error') {
        await doc.ref.update({ patientReminderSent: true });
      }
      await logNotificationEvent({
        appointmentId,
        userId: appointment.patientId,
        eventType: 'appointment_reminder_patient',
        status: isChannelDelivered(result.mobile) || isChannelDelivered(result.web) ? 'success' : 'partial_success',
        metadata: { sendToUser: result },
      });
    } catch (e) {
      console.error(`❌ Error sending patient reminder for ${appointmentId}:`, e);
    }
  })();

  await Promise.all([doctorTask, patientTask]);
}
```

> ملاحظة سلوكية مقصودة: رسالتا التذكير الحاليتان لا تحتويان كتلة `android` — `sendToUser` تضيف تلقائياً `channelId: 'main_channel'` (توصية توحيديّة غير مكسورة لأندرويد، ويقفل FCM على تجاهلها لرموز الويب).

- [ ] **Step 4: شغّل الاختبار**

Run: `cd functions && npx jest --config jest.config.standalone.js test/appointment-reminder-dual.test.js`
Expected: PASS — 2 passed.

- [ ] **Step 5: Commit**

```bash
git add functions/index.js functions/test/appointment-reminder-dual.test.js
git commit -m "feat(functions): dual-send appointment reminders (doctor+patient) — enables web PWA 30-min reminder"
```

---

### Task 4: خادم — تحويل نتيجة الموعد + انتهاء التأكيد + السجلات الطبية

**Files:**
- Modify: `functions/index.js` (`sendAppointmentOutcomeNotification` حوالي :415، `sendConfirmationExpiredNotifications` حوالي :540، `sendMedicalRecordNotification` حوالي :4450؛ وأضف الأول والثالث لكتلة التصدير الاختبارية)
- Test: `functions/test/record-outcome-notifications.test.js`

**Interfaces:**
- Consumes: `sendToUser` + `isChannelDelivered`.
- Produces: نفس التواقيع الحالية — تستدعى من مواضعها القائمة (`completeAppointment`, `confirmAppointmentCompletion`, `autoCompleteExpiredConfirmations`, `onPrescriptionCreated` وأخواتها) دون تغيير.

- [ ] **Step 1: اكتب الاختبار الفاشل**

أنشئ `functions/test/record-outcome-notifications.test.js`:

```js
// يلغي تخطي الإرسال في shouldSkipPushNotifications (jest يضبط NODE_ENV='test'
// وقد يحمل FUNCTIONS_EMULATOR='true' من ملف سابق في نفس العملية المتسلسلة) —
// ويُستعاد بعد انتهاء الملف. NODE_ENV يبقى 'test' فتُسجَّل كتلة تصدير الاختبارات.
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

const mockMessagingSend = jest.fn();
const addedLogDocs = [];

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: mockMessagingSend })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: { delete: () => '__FIELD_DELETED__', serverTimestamp: () => '__SERVER_TS__' },
  },
}));

const mockDb = { collection: jest.fn(), _settings: { databaseId: 'elajtech' } };

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setupCollections({ userData }) {
  const doc = {
    id: 'uid-1',
    exists: userData !== null,
    data: () => userData,
    ref: { update: jest.fn(async () => {}) },
  };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') return { doc: jest.fn(() => doc) };
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => addedLogDocs.push(d)) };
    }
    if (name === 'notifications') {
      return { doc: jest.fn(() => ({ id: 'n1', set: jest.fn(async () => {}) })) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('نتيجة الموعد والسجلات الطبية — إرسال مزدوج', () => {
  let sendAppointmentOutcomeNotification;
  let sendConfirmationExpiredNotifications;
  let sendMedicalRecordNotification;

  beforeAll(() => {
    const index = require('../index');
    sendAppointmentOutcomeNotification = index.sendAppointmentOutcomeNotification;
    sendConfirmationExpiredNotifications = index.sendConfirmationExpiredNotifications;
    sendMedicalRecordNotification = index.sendMedicalRecordNotification;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('نتيجة موعد مكتمل: تصل للمريض على القناتين', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' } });
    await sendAppointmentOutcomeNotification({
      appointmentId: 'a1',
      appointment: { patientId: 'uid-1' },
      completed: true,
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    expect(
      mockMessagingSend.mock.calls.every((c) => c[0].data.type === 'appointment_completed'),
    ).toBe(true);
  });

  test('انتهاء تأكيد: يصل للمريض والطبيب (4 إرسالات)', async () => {
    setupCollections({ userData: { fcmToken: 'u-m', fcmTokenWeb: 'u-w' } });
    await sendConfirmationExpiredNotifications({
      appointmentId: 'a2',
      appointment: { patientId: 'uid-1', doctorId: 'uid-1' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(4);
  });

  test('سجل طبي (وصفة): يصل للمريض على القناتين مع الصوت الأصلي', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' } });
    await sendMedicalRecordNotification('uid-1', 'doc-1', 'prescription', 'rec1', 'prescription_created');
    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    expect(
      mockMessagingSend.mock.calls.every((c) => c[0].data.type === 'prescription_created'),
    ).toBe(true);
    // الحفاظ على سلوك الصوت الحالي (android + apns) الذي كان في الرسالة القديمة
    expect(
      mockMessagingSend.mock.calls.every((c) => c[0].android.notification.sound === 'default'),
    ).toBe(true);
    expect(
      mockMessagingSend.mock.calls.every((c) => c[0].android.notification.channelId === 'high_importance_channel'),
    ).toBe(true);
    expect(
      mockMessagingSend.mock.calls.every((c) => c[0].apns.payload.aps.sound === 'default'),
    ).toBe(true);
  });
});
```

- [ ] **Step 2: شغّل وتأكد الفشل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/record-outcome-notifications.test.js`
Expected: FAIL — `sendAppointmentOutcomeNotification`/`sendMedicalRecordNotification` غير مُصدَّرتين؛ وعدد الإرسالات 1 بدل 2 في الاختبار الأول.

- [ ] **Step 3: حوّل الدوال الثلاث (الكود أدناه منقول حرفياً من نصوص الدوال الحالية)**

**تنبيه بيئة الاختبار:** الدالتان `sendAppointmentOutcomeNotification` و`sendConfirmationExpiredNotifications` تبدآن بـ `shouldSkipPushNotifications()` التي ترجع true عندما `NODE_ENV === 'test'` **أو** `FUNCTIONS_EMULATOR === 'true'`. مهيّئ `FUNCTIONS_EMULATOR = 'false'` الموجود أعلى ملف الاختبار (نمط Task 1) يلغي التخطي، والملف يعمل حصراً تحت `jest.config.standalone.js` فلا يُحمَّل `setup.js` الذي كان سيضبط `FUNCTIONS_EMULATOR='true'`. لا تستخدم حيلة `NODE_ENV = 'production'` هنا — قد تُلوّث ملفات اختبار لاحقة في نفس عملية jest المتسلسلة.

**3أ — `sendAppointmentOutcomeNotification`:** تستبدل كتلة قراءة المريض + بناء الرسالة + `admin.messaging().send(message)` (كل ما داخل try بعد `verifyDatabaseConfig`) بهذا:

```js
    const result = await sendToUser(appointment.patientId, {
      title: completed ? 'تم تأكيد الجلسة' : 'تم تحديث حالة الجلسة',
      body: completed
        ? `أكد د. ${appointment.doctorName} اكتمال الجلسة الطبية`
        : `قام د. ${appointment.doctorName} بتسجيل الجلسة كغير مكتملة`,
      data: {
        type: completed ? 'appointment_completed' : 'appointment_not_completed',
        appointmentId,
      },
    });
    console.log(`✅ Appointment outcome notification sent: ${JSON.stringify(result)}`);
```

(لا إشعار داخلي ولا `notification_logs` في هذه الدالة حالياً — لا نضيف سلوكاً جديداً.) ثم أضف `sendAppointmentOutcomeNotification,` إلى كتلة التصدير الاختبارية.

**3ب — `sendConfirmationExpiredNotifications`:** تستبدل كتلة قراءة المستخدمين + مصفوفة tasks كاملة (من `const [patientDoc, doctorDoc] = await Promise.all([` حتى `await Promise.allSettled(tasks);`) بهذا:

```js
    const patientResult = await sendToUser(appointment.patientId, {
      title: 'تم تسجيل الجلسة كغير مكتملة',
      body: 'تم تسجيل جلستك الطبية كغير مكتملة بعد انتهاء مهلة التأكيد',
      data: {
        type: 'appointment_not_completed',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
    });

    const doctorResult = await sendToUser(appointment.doctorId, {
      title: 'انتهت مهلة التأكيد',
      body: 'انتهت نافذة تأكيد الموعد وتم تسجيل الجلسة كغير مكتملة',
      data: {
        type: 'confirmation_expired',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
    });

    console.log(`✅ Confirmation expired notifications sent: patient=${JSON.stringify(patientResult)}, doctor=${JSON.stringify(doctorResult)}`);
```

**3ج — `sendMedicalRecordNotification`:** تستبدل قسم الإرسال (2. Send FCM Push Notification — من `if (fcmToken) {` حتى نهاية `else {...}`) بهذا — **مع الإبقاء على كتلة إنشاء الإشعار الداخلي (1. Create In-App Notification) كما هي تماماً**:

```js
    // 2. Send FCM Push Notification لكل أجهزة المريض (جوال + ويب)
    const result = await sendToUser(patientId, {
      title: title,
      body: body,
      androidChannel: 'high_importance_channel',
      androidSound: 'default',
      apns: { payload: { aps: { sound: 'default' } } },
      data: {
        type: notificationType,
        recordId: documentId,
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
    });
    console.log(`✅ FCM sent for ${recordType} to patient ${patientId}: ${JSON.stringify(result)}`);
```

ثم أضف `sendMedicalRecordNotification,` إلى كتلة التصدير الاختبارية. (المتغيران `title`/`body` والحسابات أعلاههما — `doctorName` من مستند الطبيب وكتلة الإشعار الداخلي — تبقيان كما هما حرفياً في الكود الحالي.)

- [ ] **Step 4: شغّل كل اختبارات functions**

Run: `cd functions && npm test`
Expected: كل اختبارات الحزمة المستقلة تمر — الملفان المستقلان القديمان (env-vars، payment_hash_utils) + ملفاتنا الأربعة. (حزمة المحاكيات `npm run test:emulator` منفصلة وتتطلب محاكيات + مفتاح خدمة غير موجود في المستودع — خارج نطاق هذه الخطة. إن فشل اختبار قديم ضمن المستقلة كان يعتمد على سلوك إرسال قديم، حدّث توقعه ليتوافق مع الإرسال المزدوج — ولا تعدّل منطق المكالمات.)

- [ ] **Step 5: Commit**

```bash
git add functions/index.js functions/test/record-outcome-notifications.test.js
git commit -m "feat(functions): dual-send outcome/confirmation-expired/medical-record notifications via sendToUser"
```

---

### Task 5: Service Worker — `web/firebase-messaging-sw.js`

**Files:**
- Create: `web/firebase-messaging-sw.js`

**Interfaces:**
- Consumes: رسائل FCM من الخادم (Task 2-4) بحقل `data.type`.
- Produces: نطاق SW على جذر الموقع — شرط عمل `getToken(vapidKey:)` في Task 6. يعرض إشعارات الخلفية ويرفض أنواع المكالمات.

- [ ] **Step 1: أنشئ الملف كاملاً**

`web/firebase-messaging-sw.js`:

```js
/* firebase-messaging-sw.js — AndroCare360 PWA (المرحلة 2)
 * إصدار Firebase JS مثبّت على 11.9.1 مطابقاً لإصدار الحزمة المبنية
 * (تحقق عند ترقية firebase_messaging من pubspec.lock وحدّث الإصدارين معاً).
 */
importScripts('https://www.gstatic.com/firebasejs/11.9.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.9.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCCAvjopqHF0_1e3_NuoH6wNJCof8ReptU',
  appId: '1:375824242048:web:8bbdea84f709a608ea5d65',
  messagingSenderId: '375824242048',
  projectId: 'elajtech-fc804',
  authDomain: 'elajtech-fc804.firebaseapp.com',
  storageBucket: 'elajtech-fc804.firebasestorage.app',
});

// أنواع المكالمات لا تُعرض على الويب (الواجهة غير موجودة) — طبقة ثانية فوق فلترة الخادم
const CALL_RELATED_TYPES = [
  'incoming_call',
  'call_ended',
  'cancel_call',
  'missed_call',
  'call_declined',
];

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const type = payload.data && payload.data.type;
  const action = payload.data && payload.data.action;
  if (action === 'end_call' || (type && CALL_RELATED_TYPES.indexOf(type) !== -1)) {
    return;
  }

  const title = (payload.notification && payload.notification.title) || 'إشعار جديد';
  const body = (payload.notification && payload.notification.body) || '';

  self.registration.showNotification(title, {
    body: body,
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    lang: 'ar',
    dir: 'rtl',
    tag: 'androcare360-' + (type || 'general'),
    data: payload.data || {},
  });
});

// النقر على الإشعار: ركّز نافذة PWA المفتوحة أو افتحها
// ⚠️ قيد معروف (موثق): نقر إشعار الخلفية يفتح/يركّز جذر التطبيق فقط — الانتقال
// التلقائي لتفاصيل الموعد من نقر إشعار الخلفية غير مضمون على الويب (آلية
// onMessageOpenedApp الخاصة بـ FlutterFire لا تعتمد على هذا المعالج المخصص).
// المستخدم يصل للتطبيق والمواعيد ظاهرة من الرئيسية؛ deep-link من الخلفية تحسين لاحق.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const link = event.notification.data && event.notification.data.link;
  const urlToOpen = new URL(link || '/', self.location.origin).href;

  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (let i = 0; i < clientList.length; i++) {
        const client = clientList[i];
        if (client.url.indexOf(self.location.origin) === 0 && 'focus' in client) {
          return client.focus();
        }
      }
      return self.clients.openWindow(urlToOpen);
    })
  );
});
```

- [ ] **Step 2: تحقق من نجاح التصريف ونسخ الملف إلى build/web**

Run:
```bash
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c
ls build/web/firebase-messaging-sw.js
```
Expected: البناء ينجح (`✓ Built build\web`) والملف موجود في `build/web/`.

- [ ] **Step 3: Commit**

```bash
git add web/firebase-messaging-sw.js
git commit -m "feat(web): add firebase-messaging-sw.js (v11.9.1 compat) with call-type filtering and notificationclick focus"
```

---

### Task 6: العميل — المسار الويبي الكامل في `FCMService`

**Files:**
- Modify: `lib/core/services/fcm_service.dart` (استبدال `if (kIsWeb) return;` في `initialize()` سطر 285؛ إضافات أسفل الكلاس كما هو موضح؛ تعميم `clearFCMTokenOnLogout`)
- Test: `test/core/services/fcm_service_web_test.dart`

**Interfaces:**
- Consumes: `const String.fromEnvironment('VAPID_PUBLIC_KEY')` (Task 12 يمرره)؛ `NotificationType` الموجود؛ `getIt<GlobalKey<NavigatorState>>` الموجود.
- Produces (تستهلكها Task 9 و11):
  - `static bool isCallRelatedMessage(Map<String, Object?> data)`
  - `Future<AuthorizationStatus> getWebNotificationStatus()`
  - `Future<bool> enableWebNotifications()`
  - سلوك `initialize()`: على الويب يفعّل المسار تلقائياً **فقط إذا كانت الصلاحية ممنوحة مسبقاً** — المطالبة لا تُطلق إلا من `enableWebNotifications()` (بانر المستخدم).

- [ ] **Step 1: اكتب الاختبار الفاشل**

أنشئ `test/core/services/fcm_service_web_test.dart`:

```dart
import 'package:elajtech/core/services/fcm_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FCMService.isCallRelatedMessage', () {
    test('يرجع true لأنواع المكالمات كافة', () {
      expect(FCMService.isCallRelatedMessage({'type': 'incoming_call'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'call_ended'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'cancel_call'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'missed_call'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'type': 'call_declined'}), isTrue);
      expect(FCMService.isCallRelatedMessage({'action': 'end_call'}), isTrue);
      expect(
        FCMService.isCallRelatedMessage({'type': 'appointment_reminder', 'action': 'end_call'}),
        isTrue,
      );
    });

    test('يرجع false للإشعارات المعلوماتية والفارغة', () {
      expect(FCMService.isCallRelatedMessage({'type': 'appointment_reminder_patient'}), isFalse);
      expect(FCMService.isCallRelatedMessage({'type': 'appointment_booked_doctor'}), isFalse);
      expect(FCMService.isCallRelatedMessage(<String, String>{}), isFalse);
      expect(FCMService.isCallRelatedMessage({'type': null}), isFalse);
    });
  });
}
```

- [ ] **Step 2: شغّل وتأكد الفشل**

Run: `flutter test test/core/services/fcm_service_web_test.dart`
Expected: FAIL — `isCallRelatedMessage` isn't defined.

- [ ] **Step 3: نفّذ المسار الويبي**

في `lib/core/services/fcm_service.dart`:

**3أ — استبدل سطر `if (kIsWeb) return;` في `initialize()` (سطر 285) بـ:**

```dart
    if (kIsWeb) {
      await _initializeWeb();
      return;
    }
```

**3ب — أضف الأعضاء والطرق التالية داخل الكلاس `FCMService` (قبل `dispose()`):**

```dart
  // ==================== Web (PWA) path — المرحلة 2 ====================

  bool _webListenersRegistered = false;
  DateTime? _lastWebTokenSave;

  /// أنواع المكالمات لا تُعرض على الويب إطلاقاً — فلترة مزدوجة مع الـ SW والخادم
  static bool isCallRelatedMessage(Map<String, Object?> data) {
    if (data['action'] == 'end_call') return true;
    final type = data['type'];
    if (type is! String) return false;
    const callTypes = <String>{
      'incoming_call',
      'call_ended',
      'cancel_call',
      'missed_call',
      'call_declined',
    };
    return callTypes.contains(type);
  }

  /// حالة صلاحية إشعارات الويب الحالية (لبطاقة الإعدادات في شاشة الإشعارات)
  Future<AuthorizationStatus> getWebNotificationStatus() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus;
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('⚠️ [FCMService] getWebNotificationStatus failed: $e');
      return AuthorizationStatus.notDetermined;
    }
  }

  /// تفعيل إشعارات الويب من إجراء المستخدم (بانر الرئيسية / بطاقة الإعدادات).
  /// يطلب الصلاحية، ثم يسجل المستمعين ويجلب التوكن ويحفظه في users/{uid}.fcmTokenWeb.
  /// Returns: هل مُنحت الصلاحية وحُفظ التوكن.
  Future<bool> enableWebNotifications() async {
    final settings = await _messaging.requestPermission();
    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    if (!granted) {
      if (kDebugMode) debugPrint('❌ [FCMService] Web notification permission denied');
      return false;
    }

    _registerWebListeners();
    return _fetchAndSaveWebToken();
  }

  /// المسار الويبي عند الإقلاع: يفعّل فقط إذا كانت الصلاحية ممنوحة سابقاً —
  /// لا مطالبة تلقائية أبداً (المطالبة من البانر/الإعدادات فقط).
  Future<void> _initializeWeb() async {
    try {
      final status = await getWebNotificationStatus();
      if (status != AuthorizationStatus.authorized &&
          status != AuthorizationStatus.provisional) {
        if (kDebugMode) {
          debugPrint('ℹ️ [FCMService] Web notifications not granted yet ($status) — بانر التفعيل يتولى الطلب');
        }
        return;
      }
      _registerWebListeners();
      await _fetchAndSaveWebToken();
      final initial = await _messaging.getInitialMessage();
      if (initial != null) {
        _handleWebMessageOpenedApp(initial);
      }
      if (kDebugMode) debugPrint('✅ FCM Service initialized (web)');
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Web init failed: $e');
    }
  }

  void _registerWebListeners() {
    if (_webListenersRegistered) return;
    _webListenersRegistered = true;
    _onMessageSub = FirebaseMessaging.onMessage.listen(_handleWebForegroundMessage);
    _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleWebMessageOpenedApp,
    );
    _messaging.onTokenRefresh.listen((newToken) {
      _saveWebFCMToken(newToken).ignore();
    });
    // الاشتراك غير محفوظ عمداً — FCMService @LazySingleton يعيش عمر التطبيق
    // (نفس نمط المسار الجوال أعلاه؛ لا حاجة للإلغاء في dispose)
    _auth.authStateChanges().listen((user) {
      if (user != null) {
        _fetchAndSaveWebToken().ignore();
      }
    });
  }

  Future<bool> _fetchAndSaveWebToken() async {
    // Throttle: لا تجلب التوكن أكثر من مرة كل دقيقة (استدعاءات متتالية من بانر + auth)
    final now = DateTime.now();
    if (_lastWebTokenSave != null &&
        now.difference(_lastWebTokenSave!).inMinutes < 1) {
      return true;
    }
    try {
      final vapidKey = const String.fromEnvironment('VAPID_PUBLIC_KEY');
      if (vapidKey.isEmpty) {
        if (kDebugMode) {
          debugPrint('⚠️ [FCMService] VAPID_PUBLIC_KEY مفقود — إشعارات الويب معطلة');
        }
        return false;
      }
      final token = await _messaging.getToken(vapidKey: vapidKey);
      if (token == null) return false;
      _lastWebTokenSave = now;
      await _saveWebFCMToken(token);
      return true;
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Web getToken failed: $e');
      return false;
    }
  }

  /// حفظ توكن الويب في users/{uid}.fcmTokenWeb — مع فك ارتباطه من أي مستند
  /// مستخدم آخر (نفس منطق _saveFCMToken للجوال) لمنع تسرب الإشعارات بين الحسابات.
  Future<void> _saveWebFCMToken(String token) async {
    try {
      final userId = _auth.currentUser?.uid;
      if (userId == null) {
        if (kDebugMode) debugPrint('❌ [FCMService] Cannot save web token: not signed in');
        return;
      }

      try {
        final existing = await _firestore
            .collection('users')
            .where('fcmTokenWeb', isEqualTo: token)
            .get();
        for (final doc in existing.docs) {
          if (doc.id != userId) {
            await doc.reference.update({
              'fcmTokenWeb': FieldValue.delete(),
              'fcmTokenWebUpdatedAt': FieldValue.delete(),
            });
            if (kDebugMode) {
              debugPrint('🧹 Disassociated web token from previous user: ${doc.id}');
            }
          }
        }
      } on Exception catch (e) {
        if (kDebugMode) debugPrint('⚠️ [FCMService] Web token disassociate warning: $e');
      }

      await _firestore.collection('users').doc(userId).set({
        'fcmTokenWeb': token,
        'fcmTokenWebUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (kDebugMode) debugPrint('✅ Web FCM token saved for user: $userId');
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('❌ [FCMService] Error saving web token: $e');
    }
  }

  /// رسالة أثناء فتح التبويب: أنواع المكالمات تُتجاهل، والباقي بانر داخلي
  void _handleWebForegroundMessage(RemoteMessage message) {
    if (isCallRelatedMessage(message.data)) return;
    _showWebForegroundBanner(message);
  }

  void _showWebForegroundBanner(RemoteMessage message) {
    final navigatorKey = getIt<GlobalKey<NavigatorState>>();
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final title =
        message.notification?.title ??
        message.data['title'] as String? ??
        'إشعار جديد';
    final body =
        message.notification?.body ?? message.data['body'] as String? ?? '';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(title == body || body.isEmpty ? title : '$title\n$body'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'عرض',
          onPressed: () => _handleWebMessageOpenedApp(message),
        ),
      ),
    );
  }

  /// فتح التطبيق من إشعار على الويب — نفس توجيه الجوال عدا مسارات المكالمات/VoIP
  void _handleWebMessageOpenedApp(RemoteMessage message) {
    if (kDebugMode) {
      debugPrint('📨 [Web] Notification opened: ${message.data['type']}');
    }
    if (isCallRelatedMessage(message.data)) return;

    final type = NotificationType.fromString(message.data['type'] as String?);
    if (type == NotificationType.appointmentBookedDoctor ||
        type == NotificationType.appointmentReminderDoctor ||
        type == NotificationType.appointmentReminderPatient ||
        type == NotificationType.appointmentRescheduled ||
        type == NotificationType.appointmentCompleted ||
        type == NotificationType.appointmentNotCompleted ||
        type == NotificationType.confirmationExpired ||
        type == NotificationType.missedCall) {
      final appointmentId = message.data['appointmentId'] as String?;
      if (appointmentId != null && appointmentId.isNotEmpty) {
        _navigateToAppointmentDetails(appointmentId);
      }
    }
  }
```

**3ج — عمّم `clearFCMTokenOnLogout` للويب:** أضف في بداية الدالة الحالية (قبل `try`):

```dart
    if (kIsWeb) {
      try {
        final userId = explicitUserId ?? _auth.currentUser?.uid;
        if (userId != null) {
          await _firestore.collection('users').doc(userId).update({
            'fcmTokenWeb': FieldValue.delete(),
            'fcmTokenWebUpdatedAt': FieldValue.delete(),
          });
        }
        await _messaging.deleteToken();
        if (kDebugMode) debugPrint('✅ Web FCM token cleared on logout');
      } on Exception catch (e) {
        if (kDebugMode) debugPrint('❌ Error clearing web FCM token: $e');
      }
      return;
    }
```

**3د — نظّف في `dispose()`:** أضف قبل `_onMessageSub = null;`:

```dart
    _webListenersRegistered = false;
```

- [ ] **Step 4: شغّل الاختبار والتحليل**

Run:
```bash
flutter test test/core/services/fcm_service_web_test.dart
flutter analyze
```
Expected: الاختبار PASS؛ `flutter analyze` بلا أخطاء جديدة (تحذيرات سابقة معروفة فقط). إن شكك المحلل في `ScaffoldMessenger` استيراداً: أضف `import 'package:flutter/material.dart';` (موجود غالباً في الملف).

- [ ] **Step 5: Commit**

```bash
git add lib/core/services/fcm_service.dart test/core/services/fcm_service_web_test.dart
git commit -m "feat(web): FCMService web path — VAPID token to fcmTokenWeb, foreground banner, web-safe deep linking"
```

---

### Task 7: بديل التذكيرات المحلية — حارس الويب عند الحجز

**Files:**
- Modify: `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart` (كتلة `// Schedule Local Notification` حوالي :253)

**Interfaces:**
- Consumes: لا شيء جديد.
- Produces: على الويب لا تُجدول إشعارات محلية — التذكير يأتي خادمياً (Task 3) عبر `appointment_reminder_patient`.

- [ ] **Step 1: أضف الاستيراد إن لم يكن موجوداً**

في أعلى الملف تأكد من وجود:

```dart
import 'package:flutter/foundation.dart' show kIsWeb;
```

إن كان الملف يستورد `foundation.dart` بدون `show` فلا حاجة لتغيير شيء.

- [ ] **Step 2: لف كتلة الجدولة المحلية**

استبدل:

```dart
      // Schedule Local Notification
      try {
```

وكل الكتلة حتى `      } on Exception catch (e) { debugPrint('Error scheduling notification: $e'); }` بالكامل، بهذا:

```dart
      // Schedule Local Notification (mobile only).
      // على الويب: لا جدولة محلية — تذكير الـ30 دقيقة يصل خادمياً عبر FCM
      // (checkAppointmentReminders → appointment_reminder_patient → fcmTokenWeb)
      // حتى والتبويب مغلق، عبر firebase-messaging-sw.js.
      if (!kIsWeb) {
        try {
          final timeParts = _selectedTimeSlot!.split(' ');
          final clockParts = timeParts[0].split(':');
          var hour = int.parse(clockParts[0]);
          final minute = int.parse(clockParts[1]);
          final period = timeParts[1];

          if (period == 'م' && hour != 12) hour += 12;
          if (period == 'ص' && hour == 12) hour = 0;

          final riyadhTimezone = tz.getLocation('Asia/Riyadh');
          final appointmentRiyadh = tz.TZDateTime(
            riyadhTimezone,
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            hour,
            minute,
          );
          final appointmentDateTime = appointmentRiyadh.toLocal();

          final reminderTime = appointmentDateTime.subtract(
            const Duration(minutes: 30),
          );

          await NotificationService().scheduleNotification(
            id: appointmentId.hashCode,
            title: 'تذكير بموعد',
            body:
                'لديك موعد مع د. ${widget.doctor.fullName} بعد 30 دقيقة في الساعة $_selectedTimeSlot',
            scheduledDate: reminderTime,
          );
        } on Exception catch (e) {
          debugPrint('Error scheduling notification: $e');
        }
      }
```

**مهم:** الكود الداخلي أعلاه منسوخ من الكتلة الحالية حرفياً — إن وجدت اختلافاً بين ما في الملف وما أعلاه (فرع منطق الفترة مثلاً)، الكود الموجود في الملف هو المرجع؛ لفّه كما هو بـ `if (!kIsWeb) { ... }` دون تغيير منطقه.

- [ ] **Step 3: تحقق**

Run:
```bash
flutter analyze
flutter test
```
Expected: صفر أخطاء جديدة؛ الاختبارات الـ139 تمر.

- [ ] **Step 4: Commit**

```bash
git add lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart
git commit -m "feat(web): skip local reminder scheduling on web — server FCM reminder is the replacement"
```

---

### Task 8: العميل — `PwaInstallService` (js_interop)

**Files:**
- Create: `lib/core/services/pwa_install_service.dart`
- Test: `test/core/services/pwa_install_service_test.dart`

**Interfaces:**
- Consumes: `package:web` (^1.1.1 موجود)، `dart:js_interop`.
- Produces (تستهلكها Task 9 و10 و11): `PwaInstallService.instance` مع `init()`، `canInstall`، `isInstalled`، `isIos`، `iosPushCapable`، `needsIosManualInstall`، `stateStream`، `promptInstall()`، وstatic `parseIosUserAgent(String)`.

- [ ] **Step 1: اكتب الاختبار الفاشل**

أنشئ `test/core/services/pwa_install_service_test.dart`:

```dart
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PwaInstallService.parseIosUserAgent', () {
    test('iPhone iOS 17 يُكتشف ويستحق الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15',
      );
      expect(r.isIos, isTrue);
      expect(r.major, 17);
      expect(r.pushCapable, isTrue);
    });

    test('iPhone iOS 16.4 بالحد الأدنى يستحق الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 16_4 like Mac OS X)',
      );
      expect(r.isIos, isTrue);
      expect(r.pushCapable, isTrue);
    });

    test('iPhone iOS 15 لا يدعم الـ push', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 15_6 like Mac OS X)',
      );
      expect(r.isIos, isTrue);
      expect(r.pushCapable, isFalse);
    });

    test('iPadOS 13+ (يتموه كـ Macintosh + Mobile) يُكتشف', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/17.0 Mobile/15E148 Safari',
      );
      expect(r.isIos, isTrue);
    });

    test('Chrome سطح مكتب ليس iOS', () {
      final r = PwaInstallService.parseIosUserAgent(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0.0.0 Safari/537.36',
      );
      expect(r.isIos, isFalse);
      expect(r.pushCapable, isFalse);
    });
  });
}
```

- [ ] **Step 2: شغّل وتأكد الفشل**

Run: `flutter test test/core/services/pwa_install_service_test.dart`
Expected: FAIL — الملف غير موجود.

- [ ] **Step 3: أنشئ الخدمة كاملة**

`lib/core/services/pwa_install_service.dart`:

```dart
// PwaInstallService — التقاط beforeinstallprompt وإدارة حالة تثبيت الـ PWA.
// مهّد عبر js_interop؛ المنطق القابل للاختبار معزول في parseIosUserAgent.
// ignore_for_file: unreachable_from_main

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:web/web.dart' as web;

/// حدث beforeinstallprompt كما يعرّفه Chrome (غير قياسي)
@JS('BeforeInstallPromptEvent')
extension type _BeforeInstallPromptEvent._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
}

enum PwaInstallState { unknown, installable, installed }

class PwaInstallService {
  PwaInstallService._internal();
  static final PwaInstallService instance = PwaInstallService._internal();

  _BeforeInstallPromptEvent? _deferredPrompt;
  final StreamController<PwaInstallState> _stateController =
      StreamController<PwaInstallState>.broadcast();
  PwaInstallState _state = PwaInstallState.unknown;
  bool _initialized = false;

  PwaInstallState get state => _state;
  Stream<PwaInstallState> get stateStream => _stateController.stream;

  /// جاهز لإظهار زر التثبيت الأصلي (قبلإينستول برومبت مُلتقط ولم يُستهلك)
  bool get canInstall => _state == PwaInstallState.installable;

  /// يعمل كتطبيق مثبت حالياً (standalone)
  bool get isInstalled =>
      _state == PwaInstallState.installed ||
      (kIsWeb &&
          web.window.matchMedia('(display-mode: standalone)').matches);

  final ({bool isIos, int major, int minor, bool pushCapable}) ios =
      parseIosUserAgent(kIsWeb ? web.window.navigator.userAgent : '');

  bool get isIos => ios.isIos;

  /// iOS 16.4+ يدعم Web Push لكن فقط للـ PWA المثبتة
  bool get iosPushCapable => ios.pushCapable;

  bool get needsIosManualInstall => isIos && !isInstalled;

  void init() {
    if (!kIsWeb || _initialized) return;
    _initialized = true;

    if (isInstalled) _setState(PwaInstallState.installed);

    web.window.addEventListener(
      'beforeinstallprompt',
      ((web.Event e) {
        e.preventDefault();
        _deferredPrompt = e as _BeforeInstallPromptEvent;
        _setState(PwaInstallState.installable);
      }).toJS,
    );

    web.window.addEventListener(
      'appinstalled',
      ((web.Event e) {
        _deferredPrompt = null;
        _setState(PwaInstallState.installed);
      }).toJS,
    );
  }

  /// استدعاء نافذة التثبيت الأصلية. يرجع false إن لم يكن هناك prompt ملتقطاً
  /// (مثلاً iOS — استخدم needsIosManualInstall لتعليمات "أضف إلى الشاشة الرئيسية").
  Future<bool> promptInstall() async {
    final prompt = _deferredPrompt;
    if (prompt == null) return false;
    try {
      await prompt.prompt().toDart;
      _deferredPrompt = null;
      _setState(PwaInstallState.unknown);
      return true;
    } on Object {
      return false;
    }
  }

  void _setState(PwaInstallState s) {
    if (_state == s) return;
    _state = s;
    if (!_stateController.isClosed) _stateController.add(s);
  }

  /// منطق خالص قابل للاختبار — كشف iOS وإصداره وقدرته على الـ Web Push
  static ({bool isIos, int major, int minor, bool pushCapable}) parseIosUserAgent(
    String ua,
  ) {
    final isIphone = ua.contains('iPhone');
    final isIpad = ua.contains('iPad');
    // iPadOS 13+ يقدّم نفس UA لنظام macOS مع "Mobile"
    final isIpadOsMac = ua.contains('Macintosh') && ua.contains('Mobile');
    final isIos = isIphone || isIpad || isIpadOsMac;

    var major = 0;
    var minor = 0;
    final match = RegExp(r'OS (\d+)_(\d+)').firstMatch(ua);
    if (match != null) {
      major = int.parse(match.group(1)!);
      minor = int.parse(match.group(2)!);
    }

    final pushCapable = isIos && (major > 16 || (major == 16 && minor >= 4));
    return (isIos: isIos, major: major, minor: minor, pushCapable: pushCapable);
  }
}
```

- [ ] **Step 4: شغّل الاختبار والتحليل**

Run:
```bash
flutter test test/core/services/pwa_install_service_test.dart
flutter analyze
```
Expected: 5 passed؛ لا أخطاء تحليل جديدة. (ملاحظة تنفيذية: إن اعترض المحلل على `e as _BeforeInstallPromptEvent` استخدم `(_BeforeInstallPromptEvent e as JSObject)` أي `e as JSObject as _BeforeInstallPromptEvent` — النمطان متكافئان اختر ما يجتاز المحلل.)

- [ ] **Step 5: Commit**

```bash
git add lib/core/services/pwa_install_service.dart test/core/services/pwa_install_service_test.dart
git commit -m "feat(web): PwaInstallService — beforeinstallprompt capture, standalone detection, iOS capability parsing"
```

---

### Task 9: بانر «تفعيل الإشعارات» بعد تسجيل الدخول (الرئيسية)

**Files:**
- Create: `lib/features/patient/home/presentation/widgets/enable_notifications_banner.dart`
- Modify: `lib/features/patient/home/presentation/screens/patient_home_screen.dart` (state + بناء البانر بعد قسم الترحيب)

**Interfaces:**
- Consumes: `FCMService.enableWebNotifications()` و`getWebNotificationStatus()` (Task 6)؛ `shared_preferences` (موجودة).
- Produces: مفتاح `SharedPreferences` باسم `'pwa_notify_banner_dismissed'` (bool).

- [ ] **Step 1: أنشئ ويدجت البانر**

`lib/features/patient/home/presentation/widgets/enable_notifications_banner.dart`:

```dart
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// بانر «تفعيل الإشعارات» — يظهر على الويب فقط للمستخدم الذي لم يمنح الصلاحية
/// ولم يرفض البانر. الإخفاء الدائم يتم من شاشة الإشعارات (بطاقة الإعدادات).
class EnableNotificationsBanner extends StatelessWidget {
  const EnableNotificationsBanner({
    super.key,
    required this.onEnable,
    required this.onDismiss,
    this.busy = false,
  });

  final VoidCallback onEnable;
  final VoidCallback onDismiss;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active,
                    color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'فعّل الإشعارات لتصلك تذكيرات مواعيدك ونتائجك الطبية',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'إخفاء',
                  onPressed: busy ? null : onDismiss,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : onDismiss,
                  child: const Text('لاحقاً'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: busy ? null : onEnable,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.notifications_on, size: 18),
                  label: const Text('تفعيل الإشعارات'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: اربط البانر في `patient_home_screen.dart`**

**2أ — الاستيرادات** (أضف ما ينقص فقط — `get_it` مستورد مسبقاً في هذا الملف عند السطر 3 فلا تكرره لتفادي `duplicate_import` في بوابة `flutter analyze`):

```dart
import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/enable_notifications_banner.dart';
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
```

**2ب — الحالة:** داخل `_PatientHomeScreenState` أضف الحقول، وداخل `initState()` بعد `_scrollController.addListener(_handleScroll);` أضف:

```dart
    _loadNotifyBannerVisibility();
```

وطرق الحالة الجديدة:

```dart
  bool _showNotifyBanner = false;
  bool _notifyBusy = false;

  Future<void> _loadNotifyBannerVisibility() async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('pwa_notify_banner_dismissed') == true) return;
      final status = await GetIt.I<FCMService>().getWebNotificationStatus();
      if (!mounted) return;
      setState(() {
        _showNotifyBanner = status != fcm.AuthorizationStatus.authorized;
      });
    } on Exception catch (e) {
      debugPrint('⚠️ notify banner visibility check failed: $e');
    }
  }

  Future<void> _enableNotifications() async {
    setState(() => _notifyBusy = true);
    try {
      final granted = await GetIt.I<FCMService>().enableWebNotifications();
      if (!mounted) return;
      if (granted) {
        setState(() => _showNotifyBanner = false);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لم تُمنح صلاحية الإشعارات — يمكنك تفعيلها لاحقاً من شاشة الإشعارات أو إعدادات المتصفح',
            ),
          ),
        );
        setState(() => _showNotifyBanner = false);
      }
    } finally {
      if (mounted) setState(() => _notifyBusy = false);
    }
  }

  Future<void> _dismissNotifyBanner() async {
    setState(() => _showNotifyBanner = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pwa_notify_banner_dismissed', true);
  }
```

(الاستيراد `as fcm` من قائمة 2أ هو ما يغطي `fcm.AuthorizationStatus` في الكود أعلاه — الويب لا يمنح `provisional` إلا عبر `requestPermission` في كودنا نفسه، فمقارنة `authorized` كافية للبانر.)

**2ج — البناء:** في `build()` داخل `Column` الأبناء — **تحذير مرساة (مهم):** `Container` قسم الترحيب يبدأ عند `patient_home_screen.dart:94`، ونص `borderRadius: BorderRadius.only(...bottomRight...)` الذي ستراه عند الأسطر 108-111 هو جزء من خاصية `decoration:` **وليس نهاية الـ Container**؛ الـ Container لا يُغلق فعلياً إلا عند السطر 249 (`),` بعد انتهاء `child: Column(...)` الداخلي). أدرج الكود التالي **مباشرة قبل** `const SizedBox(height: 24),` التي تسبق تعليق `// Quick Actions` (حوالي السطر 251):

```dart
              if (kIsWeb && _showNotifyBanner)
                EnableNotificationsBanner(
                  onEnable: _enableNotifications,
                  onDismiss: _dismissNotifyBanner,
                  busy: _notifyBusy,
                ),
```

- [ ] **Step 3: تحقق**

Run:
```bash
flutter analyze
flutter test
```
Expected: لا أخطاء جديدة؛ الـ139 تمر.

- [ ] **Step 4: Commit**

```bash
git add lib/features/patient/home/presentation/widgets/enable_notifications_banner.dart lib/features/patient/home/presentation/screens/patient_home_screen.dart
git commit -m "feat(web): dismissible enable-notifications banner on patient home (web only)"
```

---

### Task 10: بانر «تثبيت التطبيق» + تعليمات iOS (الرئيسية)

**Files:**
- Create: `lib/features/patient/home/presentation/widgets/install_app_banner.dart`
- Modify: `lib/features/patient/home/presentation/screens/patient_home_screen.dart`

**Interfaces:**
- Consumes: `PwaInstallService` (Task 8)؛ مفتاح `'pwa_install_banner_dismissed'`.
- Produces: `showIosInstallInstructions(BuildContext)` — حوار تعليمات iOS (يعاد استخدامه في Task 11).

- [ ] **Step 1: أنشئ ويدجت البانر + حوار iOS**

`lib/features/patient/home/presentation/widgets/install_app_banner.dart`:

```dart
import 'package:elajtech/core/constants/app_colors.dart';
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:flutter/material.dart';

/// حوار تعليمات «أضف إلى الشاشة الرئيسية» — iOS لا يدعم beforeinstallprompt
Future<void> showIosInstallInstructions(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('تثبيت AndroCare360 على iOS'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _step(context, '1', 'افتح موقع AndroCare360 في Safari'),
          _step(context, '2', 'اضغط زر المشاركة (المربع مع السهم لأعلى)'),
          _step(context, '3', 'اختر «إضافة إلى الشاشة الرئيسية»'),
          _step(context, '4', 'اضغط «إضافة» — سيظهر التطبيق كأيقونة على جهازك'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('فهمت'),
        ),
      ],
    ),
  );
}

Widget _step(BuildContext context, String number, String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppColors.primary,
          child: Text(number, style: const TextStyle(fontSize: 12, color: Colors.white)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    ),
  );
}

/// بانر «ثبّت التطبيق» — يظهر فقط لمن يمكن تثبيت الـ PWA ولم يثبتها ولم يرفض البانر
class InstallAppBanner extends StatelessWidget {
  const InstallAppBanner({
    super.key,
    required this.onInstall,
    required this.onDismiss,
    this.isIos = false,
  });

  final VoidCallback onInstall;
  final VoidCallback onDismiss;
  final bool isIos;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.install_mobile, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'ثبّت AndroCare360 على جهازك لوصول أسرع وتجربة أفضل',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: 'إخفاء',
              onPressed: onDismiss,
            ),
            FilledButton.tonal(
              onPressed: onInstall,
              child: Text(isIos ? 'كيف؟' : 'تثبيت'),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: اربطه في شاشة الرئيسية**

**2أ — استيرادات** (أضف ما ينقص — لا تكرر الموجود):

```dart
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/install_app_banner.dart';
```

**2ب — الحالة:** حقول جديدة:

```dart
  bool _showInstallBanner = false;
  StreamSubscription<dynamic>? _installStateSub;
```

(أضف `import 'dart:async';` إن لم يكن موجوداً.)

داخل `initState()` بعد سطر `initState` السابق أضف:

```dart
    _initInstallBanner();
```

والطرق:

```dart
  Future<void> _initInstallBanner() async {
    if (!kIsWeb) return;
    try {
      final service = PwaInstallService.instance;
      service.init();
      _installStateSub = service.stateStream.listen((_) {
        if (mounted) setState(() => _showInstallBanner = _shouldShowInstallBanner());
      });
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _showInstallBanner = _shouldShowInstallBanner(prefsDismissed: prefs.getBool('pwa_install_banner_dismissed') == true);
      });
    } on Exception catch (e) {
      debugPrint('⚠️ install banner init failed: $e');
    }
  }

  bool _shouldShowInstallBanner({bool prefsDismissed = false}) {
    final service = PwaInstallService.instance;
    if (prefsDismissed || service.isInstalled) return false;
    if (!service.isIos) return service.canInstall;
    return service.iosPushCapable; // على iOS: نعرض تعليمات فقط لأجهزة 16.4+ (شرط الإشعارات)
  }

  Future<void> _onInstallPressed() async {
    final service = PwaInstallService.instance;
    if (service.isIos) {
      await showIosInstallInstructions(context);
      return;
    }
    final ok = await service.promptInstall();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح نافذة التثبيت الآن — حاول لاحقاً')),
      );
    }
  }

  Future<void> _dismissInstallBanner() async {
    setState(() => _showInstallBanner = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pwa_install_banner_dismissed', true);
  }
```

**2ج — البناء:** مباشرة بعد كتلة `if (kIsWeb && _showNotifyBanner) ... EnableNotificationsBanner(...)` المضافة في Task 9 (بنفس الموضع الموصوف بدقة في Task 9 Step 2ج) داخل `Column` أضف:

```dart
              if (kIsWeb && _showInstallBanner)
                InstallAppBanner(
                  isIos: PwaInstallService.instance.isIos,
                  onInstall: _onInstallPressed,
                  onDismiss: _dismissInstallBanner,
                ),
```

**2د — التنظيف:** في `dispose()` قبل `super.dispose()` أضف:

```dart
    unawaited(_installStateSub?.cancel());
    _installStateSub = null;
```

- [ ] **Step 3: تحقق**

Run:
```bash
flutter analyze
flutter test
```
Expected: لا أخطاء جديدة؛ الـ139 تمر.

- [ ] **Step 4: Commit**

```bash
git add lib/features/patient/home/presentation/widgets/install_app_banner.dart lib/features/patient/home/presentation/screens/patient_home_screen.dart
git commit -m "feat(web): install-app banner on patient home with iOS manual instructions (16.4+ only)"
```

---

### Task 11: بطاقة الإعدادات الدائمة في شاشة الإشعارات

**Files:**
- Create: `lib/features/patient/notifications/presentation/widgets/notification_settings_card.dart`
- Modify: `lib/features/patient/notifications/presentation/screens/notifications_screen.dart` (body: Column + البطاقة فوق StreamBuilder)

**Interfaces:**
- Consumes: `FCMService.getWebNotificationStatus/enableWebNotifications`، `PwaInstallService`، `showIosInstallInstructions` (Tasks 6/8/10).
- Produces: المدخل الدائم لتذكير المستخدم بالتثبيت/التفعيل بعد إخفاء البانرات.

- [ ] **Step 1: أنشئ البطاقة**

`lib/features/patient/notifications/presentation/widgets/notification_settings_card.dart`:

```dart
import 'package:elajtech/core/services/fcm_service.dart';
import 'package:elajtech/core/services/pwa_install_service.dart';
import 'package:elajtech/features/patient/home/presentation/widgets/install_app_banner.dart'
    show showIosInstallInstructions;
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

/// بطاقة إعدادات إشعارات/تثبيت الويب — تظهر أعلى شاشة الإشعارات على الويب فقط
class NotificationSettingsCard extends StatefulWidget {
  const NotificationSettingsCard({super.key});

  @override
  State<NotificationSettingsCard> createState() =>
      _NotificationSettingsCardState();
}

class _NotificationSettingsCardState extends State<NotificationSettingsCard> {
  fcm.AuthorizationStatus _status = fcm.AuthorizationStatus.notDetermined;
  bool _busy = false;
  bool _installable = false;
  bool _installed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    if (kIsWeb) {
      final service = PwaInstallService.instance;
      service.init();
      _installed = service.isInstalled;
      _installable = service.canInstall;
      service.stateStream.listen((_) {
        if (mounted) {
          setState(() {
            _installed = service.isInstalled;
            _installable = service.canInstall;
          });
        }
      });
    }
  }

  Future<void> _refresh() async {
    final status = await GetIt.I<FCMService>().getWebNotificationStatus();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    try {
      final granted = await GetIt.I<FCMService>().enableWebNotifications();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(granted
              ? 'تم تفعيل الإشعارات على هذا الجهاز ✅'
              : 'لم تُمنح الصلاحية — عدّلها من إعدادات المتصفح لهذا الموقع'),
        ),
      );
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();

    final (icon, text, color) = switch (_status) {
      fcm.AuthorizationStatus.authorized => (
          Icons.check_circle,
          'الإشعارات مفعّلة على هذا الجهاز',
          Colors.green,
        ),
      fcm.AuthorizationStatus.denied => (
          Icons.block,
          'الإشعارات مرفوضة — عدّل الإذن من إعدادات المتصفح لهذا الموقع',
          Colors.red,
        ),
      _ => (
          Icons.notifications_off,
          'الإشعارات غير مفعّلة على هذا الجهاز',
          Colors.orange,
        ),
    };

    return Card(
      margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الإعدادات', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 10),
                Expanded(child: Text(text)),
                if (_status != fcm.AuthorizationStatus.authorized &&
                    _status != fcm.AuthorizationStatus.denied)
                  FilledButton(
                    onPressed: _busy ? null : _enable,
                    child: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('تفعيل'),
                  ),
              ],
            ),
            if (_installable || (!_installed && PwaInstallService.instance.isIos))
              const Divider(height: 24),
            if (_installable)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.install_mobile),
                title: const Text('تثبيت التطبيق على هذا الجهاز'),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    final ok = await PwaInstallService.instance.promptInstall();
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تعذر فتح نافذة التثبيت الآن')),
                      );
                    }
                  },
                  child: const Text('تثبيت'),
                ),
              )
            else if (!_installed && PwaInstallService.instance.isIos)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_iphone),
                title: const Text('تثبيت التطبيق على iPhone/iPad'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => showIosInstallInstructions(context),
              ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: أدخلها في شاشة الإشعارات**

في `notifications_screen.dart` أضف الاستيراد:

```dart
import 'package:elajtech/features/patient/notifications/presentation/widgets/notification_settings_card.dart';
```

وفي `body:` غيّر من `body: StreamBuilder<List<NotificationModel>>(...)` إلى:

```dart
      body: Column(
        children: [
          const NotificationSettingsCard(),
          Expanded(
            child: StreamBuilder<List<NotificationModel>>(
              // ... نفس StreamBuilder الحالي دون أي تغيير داخله ...
```

**تطبيقياً:** لفّ الـ StreamBuilder الحالي كاملاً بـ `Expanded(child: ...)` وأضف `const NotificationSettingsCard()` فوقه داخل `Column`. لا تغيّر أي شيء داخل منطق الـ StreamBuilder.

- [ ] **Step 3: تحقق**

Run:
```bash
flutter analyze
flutter test
```
Expected: لا أخطاء جديدة؛ الـ139 تمر.

- [ ] **Step 4: Commit**

```bash
git add lib/features/patient/notifications/presentation/widgets/notification_settings_card.dart lib/features/patient/notifications/presentation/screens/notifications_screen.dart
git commit -m "feat(web): permanent notifications/install settings card on notifications screen"
```

---

### Task 12: خط أنبوب البناء — VAPID إلزامي + فحص SW + التوثيق

**Files:**
- Modify: `build_web.ps1`
- Modify: `docs/pwa-web-build.md`

**Interfaces:**
- Consumes: `web/firebase-messaging-sw.js` (Task 5).
- Produces: `--dart-define=VAPID_PUBLIC_KEY=<key>` يستهلكه `FCMService` (Task 6)؛ رفض النشر بلا مفتاح.

- [ ] **Step 1: خطوة يدوية للمستخدم (لا تُتخطى)**

اطلب من المستخدم توليد المفتاح: Firebase Console → ⚙️ Project settings → **Cloud Messaging** → تبويب **Web Push certificates** → **Generate key pair** — وانسخ المفتاح (يبدأ بـ `BB...` بطول ~87 حرفاً). هذا مفتاح عام غير سري.

- [ ] **Step 2: عدّل `build_web.ps1`**

أضف بعد تعريف `$RecaptchaSiteKey` مباشرة:

```powershell
# مفتاح Web Push (VAPID) العام — من Firebase Console → Cloud Messaging → Web Push certificates
# إشعارات الويب (المرحلة 2) لن تعمل بدونه — النشر يُرفض آلياً إن بقي placeholder
$VapidPublicKey = "VAPID_PUBLIC_KEY_NOT_SET"
```

وعدّل أمر البناء ليصبح:

```powershell
if ($VapidPublicKey -eq "VAPID_PUBLIC_KEY_NOT_SET") {
    throw "VAPID key غير مضبوط — ضع المفتاح من Firebase Console → Cloud Messaging → Web Push certificates في متغير `$VapidPublicKey داخل build_web.ps1 (خطوة يدوية مرة واحدة)"
}

Write-Host "==> flutter build web --release (مع RECAPTCHA_V3_SITE_KEY و VAPID_PUBLIC_KEY)" -ForegroundColor Cyan
flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=$RecaptchaSiteKey --dart-define=VAPID_PUBLIC_KEY=$VapidPublicKey
if ($LASTEXITCODE -ne 0) { throw "فشل بناء الويب" }
```

وبعد تحقق main.dart.js أضف فحصين:

```powershell
# تحقق مضمون: مفتاح VAPID يجب أن يكون داخل الحزمة
if (-not (Select-String -Path $mainJs -Pattern ([regex]::Escape($VapidPublicKey)) -Quiet)) {
    throw "main.dart.js لا يحتوي مفتاح VAPID — أوقف النشر"
}

# تحقق مضمون: Service Worker الخاص بإشعارات FCM يجب أن يكون في جذر النشر
if (-not (Test-Path (Join-Path $PSScriptRoot "build\web\firebase-messaging-sw.js"))) {
    throw "firebase-messaging-sw.js غير موجود في build/web — أوقف النشر (إشعارات الويب لن تعمل)"
}
```

- [ ] **Step 3: ضع المفتاح الحقيقي في السكربت**

استبدل قيمة `$VapidPublicKey` بالمفتاح الفعلي من Step 1. (المفتاح عام بطبيعته — نفس وضع مفتاح reCAPTCHA في السكربت.)

- [ ] **Step 4: حدّث `docs/pwa-web-build.md`**

أضف قسماً جديداً بعد قسم «البناء المحلي»:

```markdown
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
```

وفي قسم «القيود المعروفة فى هذا الإصدار (المرحلة 1)» احذف السطر:
`- لا توجد إشعارات Push حقيقية على الويب — مؤجّلة للمرحلة 2 (FCM Web + Service Worker).`
واستبدله بـ:
`- ~~لا توجد إشعارات Push حقيقية على الويب~~ — منفذة في المرحلة 2 (انظر قسم إشعارات الويب أعلاه).`

- [ ] **Step 5: تحقق من منع النشر بلا مفتاح**

أرجع `$VapidPublicKey` مؤقتاً إلى القيمة `"VAPID_PUBLIC_KEY_NOT_SET"` وشغّل:

Run: `.\build_web.ps1 -NoDeploy`
Expected: **يفشل فوراً** برسالة VAPID. ثم أعد المفتاح الحقيقي وشغّل `.\build_web.ps1 -NoDeploy` — Expected: يكتمل البناء والتحققات ويطبع «بناء فقط — لم يُنفّذ النشر.».

- [ ] **Step 6: Commit**

```bash
git add build_web.ps1 docs/pwa-web-build.md
git commit -m "build(web): enforce VAPID key + firebase-messaging-sw.js presence before deploy; document phase-2 notifications"
```

---

### Task 13: النشر والتحقق E2E الشامل

**Files:**
- Deploy: `functions/index.js` (Tasks 1-4) ثم `build/web` (Tasks 5-12)

**Interfaces:**
- Consumes: كل المهام السابقة مكتملة ومُودعة.

- [ ] **Step 1: الاختبارات النهائية قبل النشر**

Run:
```bash
flutter analyze
flutter test
cd functions && npm test && cd ..
```
Expected: كلها تمر بالكامل.

- [ ] **Step 2: انشر Functions أولاً**

Run: `firebase deploy --only functions --project elajtech-fc804`
Expected: `✔ Deploy complete!` — الدوال المحدثة (لا دوال جديدة تُنشر؛ `sendToUser` داخلية).

- [ ] **Step 3: انشر الويب**

Run: `.\build_web.ps1`
Expected: البناء + التحقق من المفتاحين + `✔ اكتمل النشر: https://androcare360.web.app`.

- [ ] **Step 4: E2E — Chrome سطح مكتب**

1. افتح [https://androcare360.web.app](https://androcare360.web.app) — سجّل دخول `انظر info.txt`.
2. Expected: بانر «فعّل الإشعارات» يظهر. اضغط «تفعيل الإشعارات» → اسمح للمتصفح.
3. تحقق في Firebase Console → Firestore → `users/{uid}`: ظهور `fcmTokenWeb` **بجانب** `fcmToken` إن وُجد (كلاهما معاً = الجوال لم يُمس).
4. بانر «ثبّت التطبيق» يظهر في الرئيسية (أو زر تثبيت متصفح).
5. شاشة الإشعارات: بطاقة «الإعدادات» تعرض «الإشعارات مفعّلة» + بند التثبيت.

- [ ] **Step 5: E2E — تذكير 30 دقيقة مع التبويب مغلق**

1. احجز موعداً بعد ~35 دقيقة مع طبيب (أي طبيب برسوم تجريبية)، أكمل الدفع.
2. **أغلق تبويب الـ PWA** (المتصفح يعمل).
  3. Expected قبل الموعد بـ30 دقيقة: إشعار نظام «تذكير بالموعد — موعدك مع د. ... بعد 30 دقيقة» من الـ SW.
  4. اضغط الإشعار → Expected: يفتح/يركّز الـ PWA. (ملاحظة: الانتقال التلقائي لتفاصيل الموعد بعد نقر إشعار الخلفية غير مضمون على الويب — قيد موثق في Task 5؛ يكفي وصول المستخدم للتطبيق، والمواعيد ظاهرة من الرئيسية. إن عمل الانتقال فخير زائد.)
5. نظّف الموعد التجريبي لاحقاً (نمط الموعد `4zY3YkWk7L1wmhyqnNme` سابق — احجز واحذف يدوياً).

- [ ] **Step 6: E2E — الرسائل الأمامية + الجوال لم يتأثر**

1. بتبويب نشط: أرسل من حساب طبيب وصفة/نتيجة → Expected: بانر SnackBar داخلي (لا إشعار نظام) وزر «عرض».
2. على جوال Android بتطبيق الأصلي (نفس الحساب): تأكد أن إشعاراته ما زالت تعمل (حجز موعد جديد → إشعار الجوال يصل) — دليل عدم كسر `fcmToken`.
3. من الطبيب: ابدأ مكالمة فيديو → Expected: **لا** إشعار مكالمة على الويب (فلترة مزدوجة)، والجوال يرن كالمعتاد.

- [ ] **Step 7: E2E — Android Chrome + iOS Safari**

1. Android Chrome: نفس سيناريو Step 4/5 (البانر + التثبيت من البانر + تذكير مغلق التبويب).
2. iOS Safari 16.4+: بانر التثبيت يعرض «كيف؟» → اتبع التعليمات → ثبّت → افتح الـ PWA المثبتة → فعّل الإشعارات → تذكير يصل والمتصفح مغلق.
3. وثّق أي فشل في `docs/pwa-web-build.md` تحت قسم إشعارات الويب.

- [ ] **Step 8: Commit التوثيق النهائي (إن وُجدت إضافات) + إغلاق**

```bash
git add docs/pwa-web-build.md
git commit -m "docs(web): record phase-2 notifications E2E verification results"
```

معيار الإغلاق: Steps 4-7 كلها ناجحة، وقيود المرحلة 1 المحدثة في `docs/pwa-web-build.md` تعكس الواقع الجديد.
