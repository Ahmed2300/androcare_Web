# إشعارات البريد الإلكتروني (طابور mail + دالة إرسال خاصة) — خطة التنفيذ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**الهدف:** بريد إلكتروني إضافي (لا بديل) للأحداث الستة المعتمدة — تأكيد الحجز (مريض+طبيب)، تذكير 30 دقيقة (مريض+طبيب، مرة-بالضبط)، السجلات الطبية الخمسة (مريض فقط) — عبر طابور Firestore مجموعة `mail` على قاعدة `elajtech` ودالة إرسال خاصة بـ nodemailer.

**المعمارية:** نقاط الربط القائمة تكتب مستند `mail/{id}` (أو تُدرجه في نفس `db.batch()` للتذكير)، و`processMailQueue` (onCreate trigger) يرسله عبر SMTP ويحدّث `delivery` ويسجل في `notification_logs`. المواصفة: `docs/superpowers/specs/2026-09-20-email-notifications-design.md` (مودعة 35f67d9).

**الحزمة التقنية:** Node 22، firebase-admin ^12، firebase-functions ^5 (نمط v1 API)، nodemailer (يُضاف)، jest standalone.

## Global Constraints (تسري على كل مهمة)

- **لا سر في المستودع/اللوغات أبداً**: كلمة سر SMTP عبر `firebase functions:secrets:set SMTP_CONNECTION_URI` فقط. اللوغات تضم `mailId`/`userId` لا عناوين بريد.
- **البريد إضافة**: أي فشل بريدي لا يرمي ولا يؤخر ولا يمنع push/الإشعارات الداخلية.
- **القواعد بالتزامن**: أي تعديل قواعد يُطبق حرفياً في `firestore.rules` و`firebase_backend/firestore.rules` — دون لمس الفروق القائمة بينهما.
- **لا تعديل**: مواضع إشعارات المكالمات الأربعة، سلوك push/داخلي قائم، أي ملف Dart أو ويب ⇒ **لا نشر ويب**.
- **الاختبارات**: `npx jest --config jest.config.standalone.js --runInBand` حصراً (config الرئيسي يرمي بلا محاكيات). كل ملف اختبار جديد **يُضاف إلى `testMatch`** في `functions/jest.config.standalone.js` وإلا لن يُنفَّذ.
- **أنماط jest الإلزامية**: بادئة `mock` للمتغيرات داخل مصانع `jest.mock`؛ تمهيد `FUNCTIONS_EMULATOR='false'` مع استعادة afterAll؛ `NODE_ENV='test-live-push'` (بعد require، يُستعاد في afterAll) لتفعيل مسارات push؛ `_settings:{databaseId:'elajtech'}` على mockDb؛ محاكاة `firebase-admin` و`firebase-admin/firestore` كما في الملفات القائمة؛ فروع `mockDb.collection` ترمي على أي مجموعة غير متوقعة — أضف فرع `mail` عند الحاجة.
- **المنطقة**: `europe-west1` لكل شيء. القاعدة: `elajtech` حصراً (نمط `.firestore.database('elajtech')`).
- **نسق التاريخ**: `DD/MM/YYYY` عبر النمط المنزلي (`toDate()`/`new Date` مع try/catch).
- كل commit يمر أولاً ببوابات §15 (clean-code-guard على كود functions، test-guard على ملفات الاختبار) عند اكتمال مهمة كود+اختبار.

---

### Task 1: وحدة القوالب العربية RTL (`functions/email_templates.js`)

**Files:**
- Create: `functions/email_templates.js`
- Test: `functions/test/email-templates.test.js`
- Modify: `functions/jest.config.standalone.js` (إضافة إلى testMatch)

**Interfaces:**
- Produces (تستهلكها المهام 4–6): `bookingConfirmationPatientEmail({patientName, doctorName, dateStr, timeSlot})`، `bookingConfirmationDoctorEmail({doctorName, patientName, dateStr, timeSlot})`، `reminderPatientEmail({patientName, doctorName, dateStr, timeSlot, minutesLeft})`، `reminderDoctorEmail({doctorName, patientName, dateStr, timeSlot, minutesLeft})`، `medicalRecordEmail({patientName, doctorName, recordTypeLabel})` — كلها ترجع `{subject, html}`.

- [ ] **Step 1: اكتب الاختبار الفاشل** — أنشئ `functions/test/email-templates.test.js` (ملف نقي — بلا محاكيات firebase):

```js
const {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
} = require('../email_templates');

const ALL_BUILDERS = [
  ['bookingConfirmationPatientEmail', bookingConfirmationPatientEmail],
  ['bookingConfirmationDoctorEmail', bookingConfirmationDoctorEmail],
  ['reminderPatientEmail', reminderPatientEmail],
  ['reminderDoctorEmail', reminderDoctorEmail],
  ['medicalRecordEmail', medicalRecordEmail],
];

describe('قوالب البريد العربية RTL', () => {
  test.each(ALL_BUILDERS)('%s يرجع subject وhtml غير فارغين', (_name, fn) => {
    const out = fn({
      patientName: 'أحمد',
      doctorName: 'د. خالد',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(typeof out.subject).toBe('string');
    expect(out.subject.length).toBeGreaterThan(5);
    expect(typeof out.html).toBe('string');
    expect(out.html).toContain('dir="rtl"');
    expect(out.html).toContain('lang="ar"');
    expect(out.html).toContain('AndroCare360');
    expect(out.html).toContain('https://androcare360.web.app');
    expect(out.html).toContain('رسالة آلية من AndroCare360');
  });

  test.each(ALL_BUILDERS)('%s خالٍ من أي بيانات حساسة (حرس §7.3)', (_name, fn) => {
    const out = fn({
      patientName: 'أحمد',
      doctorName: 'د. خالد',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(out.html).not.toMatch(/token|fcm|password|smtp/i);
    expect(out.subject).not.toMatch(/token|fcm|password|smtp/i);
  });

  test.each(ALL_BUILDERS)('%s يهرّب HTML في القيم (anti-injection)', (_name, fn) => {
    const out = fn({
      patientName: 'أ <script>alert(1)</script>',
      doctorName: 'د. "خالد" & شركاه',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(out.html).not.toContain('<script>');
    expect(out.html).toContain('&lt;script&gt;');
    expect(out.html).toContain('&quot;خالد&quot; &amp; شركاه');
  });

  test('موضوعات ذات معنى عربي لكل حدث', () => {
    expect(bookingConfirmationPatientEmail({}).subject).toContain('تأكيد حجز');
    expect(bookingConfirmationDoctorEmail({}).subject).toContain('حجز جديد');
    expect(reminderPatientEmail({ minutesLeft: 28 }).subject).toContain('تذكير');
    expect(reminderDoctorEmail({ minutesLeft: 28 }).subject).toContain('تذكير');
    expect(medicalRecordEmail({}).subject).toContain('سجل طبي');
  });
});
```

- [ ] **Step 2: شغّله للتأكد من فشله**

Run: `cd functions && npx jest --config jest.config.standalone.js test/email-templates.test.js --runInBand`
Expected: FAIL — `Cannot find module '../email_templates'`

- [ ] **Step 3: اكتب الوحدة** — أنشئ `functions/email_templates.js`:

```js
/**
 * قوالب البريد الإلكتروني العربية RTL — دوال نقية بلا تبعيات ولا وصول بيانات.
 * لا توكنات ولا بيانات حساسة في أي قالب (قواعد المهمة §7.3) — الهوية والتفاصيل فقط.
 * كل باني يرجع { subject, html }.
 */

const APP_NAME = 'AndroCare360';
const APP_URL = 'https://androcare360.web.app';

function esc(value) {
  return String(value == null ? '' : value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function row(label, value) {
  return `<tr>
    <td style="padding:8px 0;color:#475569;font-size:14px;">${esc(label)}</td>
    <td style="padding:8px 0;color:#0f172a;font-size:14px;font-weight:bold;text-align:left;">${esc(value)}</td>
  </tr>`;
}

function wrapEmail(heading, rowsHtml) {
  return `<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:0;background:#f4f6f8;font-family:'Segoe UI',Tahoma,Arial,sans-serif;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f6f8;padding:24px 0;">
    <tr><td align="center">
      <table role="presentation" width="600" cellpadding="0" cellspacing="0" style="background:#ffffff;border-radius:12px;overflow:hidden;max-width:600px;">
        <tr><td style="background:#0e7490;padding:20px 28px;color:#ffffff;font-size:20px;font-weight:bold;">${APP_NAME}</td></tr>
        <tr><td style="padding:28px;">
          <h2 style="margin:0 0 16px;color:#0f172a;font-size:18px;">${esc(heading)}</h2>
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0">${rowsHtml}</table>
        </td></tr>
        <tr><td style="padding:16px 28px;background:#f8fafc;color:#64748b;font-size:12px;text-align:center;">
          رسالة آلية من ${APP_NAME} — لا ترد على هذا البريد<br/>
          <a href="${APP_URL}" style="color:#0e7490;">androcare360.web.app</a>
        </td></tr>
      </table>
    </td></tr>
  </table>
</body>
</html>`;
}

function bookingConfirmationPatientEmail({ patientName, doctorName, dateStr, timeSlot } = {}) {
  return {
    subject: `تأكيد حجز موعدك ✅ — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، تم تأكيد حجزك`,
      row('الطبيب', doctorName || 'الطبيب') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—')
    ),
  };
}

function bookingConfirmationDoctorEmail({ doctorName, patientName, dateStr, timeSlot } = {}) {
  return {
    subject: `حجز جديد لموعد — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${doctorName || 'الطبيب'}، لديك حجز جديد`,
      row('المريض', patientName || 'المريض') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—')
    ),
  };
}

function reminderPatientEmail({ patientName, doctorName, dateStr, timeSlot, minutesLeft } = {}) {
  const mins = Number.isFinite(minutesLeft) ? minutesLeft : 30;
  return {
    subject: `تذكير: موعدك بعد ${mins} دقيقة — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، تذكير بموعدك القريب`,
      row('الطبيب', doctorName || 'الطبيب') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—') +
        row('يبدأ بعد', `${mins} دقيقة تقريباً`)
    ),
  };
}

function reminderDoctorEmail({ doctorName, patientName, dateStr, timeSlot, minutesLeft } = {}) {
  const mins = Number.isFinite(minutesLeft) ? minutesLeft : 30;
  return {
    subject: `تذكير: موعد مع ${patientName || 'المريض'} بعد ${mins} دقيقة — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${doctorName || 'الطبيب'}، تذكير بموعد قريب`,
      row('المريض', patientName || 'المريض') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—') +
        row('يبدأ بعد', `${mins} دقيقة تقريباً`)
    ),
  };
}

function medicalRecordEmail({ patientName, doctorName, recordTypeLabel } = {}) {
  return {
    subject: `سجل طبي جديد في ملفك — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، أُضيف سجل جديد لملفك الطبي`,
      row('نوع السجل', recordTypeLabel || 'سجل طبي') +
        row('الطبيب', doctorName || 'طبيبك')
    ),
  };
}

module.exports = {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
};
```

- [ ] **Step 4: شغّله حتى ينجح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/email-templates.test.js --runInBand`
Expected: PASS (كل الاختبارات)

- [ ] **Step 5: أضف الملف إلى testMatch** — في `functions/jest.config.standalone.js` أضف للقائمة:

```js
    '**/test/email-templates.test.js',
```

ثم: `cd functions && npx jest --config jest.config.standalone.js --runInBand` — Expected: PASS (المجموعة كاملة).

- [ ] **Step 6: Commit**

```bash
git add functions/email_templates.js functions/test/email-templates.test.js functions/jest.config.standalone.js
git commit -m "feat(email): Arabic RTL email templates module (pure functions) with privacy/injection tests"
```

---

### Task 2: `buildMailDocument` + `enqueueEmail` + عودة `email` من `sendToUser`

**Files:**
- Modify: `functions/index.js` (بقعة الإدراج: بعد `logNotificationEvent` مباشرة — قبل تعليق `sendToUser` حوالي السطر 2759)
- Modify: `functions/index.js:2851` (سطر return الأخير في `sendToUser`)
- Modify: `functions/index.js` كتلة `module.exports` الاختبارية (حوالي :4775) — أضف `buildMailDocument, enqueueEmail`
- Test: `functions/test/mail-queue.test.js` (جديد — يغطي المهام 2 و3)
- Modify: `functions/jest.config.standalone.js` (testMatch)

**Interfaces:**
- Consumes: `db` (elajtech)، `logNotificationEvent`، `require('./email_templates')` لا يُستهلك هنا.
- Produces: `buildMailDocument({to, subject, html, meta}) → {to, message:{subject, html}, createdAt, expiresAt, meta}` (يرمي عند to ناقص)؛ `enqueueEmail({to, subject, html, meta}) → Promise<{ok:true, mailId}|{ok:false, error}>` (لا يرمي)؛ `sendToUser(...)` يرجع الآن `{mobile, web, email}`.

- [ ] **Step 1: اكتب الاختبار الفاشل** — أنشئ `functions/test/mail-queue.test.js`:

```js
// تمهيد FUNCTIONS_EMULATOR كما في بقية الملفات (يُستعاد في afterAll)
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
const ORIGINAL_NODE_ENV = process.env.NODE_ENV;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
  process.env.NODE_ENV = ORIGINAL_NODE_ENV;
});

const mockMessagingSend = jest.fn();
const mockSendMail = jest.fn();
const mockMailDocUpdate = jest.fn();
const addedLogDocs = [];
let lastMailSet = null;

jest.mock('nodemailer', () => ({
  createTransport: jest.fn(() => ({ sendMail: mockSendMail })),
}));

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

const mockDb = { collection: jest.fn(), batch: jest.fn(), _settings: { databaseId: 'elajtech' } };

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
  const docRef = { get: jest.fn(async () => doc) };
  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') return { doc: jest.fn(() => docRef) };
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => { addedLogDocs.push(d); }) };
    }
    if (name === 'mail') {
      const setFn = jest.fn(async () => {});
      lastMailSet = setFn;
      return { doc: jest.fn(() => ({ id: 'mail-1', set: setFn, update: mockMailDocUpdate })) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('buildMailDocument — بنية المستند', () => {
  let buildMailDocument;
  beforeAll(() => { buildMailDocument = require('../index').buildMailDocument; });

  test('يرجع الشكل المتعاقد عليه', () => {
    const doc = buildMailDocument({
      to: 'a@b.c', subject: 'موضوع', html: '<p>جسم</p>',
      meta: { eventType: 'x', userId: 'u1' },
    });
    expect(doc.to).toBe('a@b.c');
    expect(doc.message).toEqual({ subject: 'موضوع', html: '<p>جسم</p>' });
    expect(typeof doc.createdAt).toBe('string'); // ISO
    expect(doc.expiresAt).toBeDefined();          // Timestamp (مُحاكى)
    expect(doc.meta).toEqual({ eventType: 'x', userId: 'u1' });
  });

  test('يرمي عند to ناقص (خطأ برمجي لا صمت)', () => {
    expect(() => buildMailDocument({ to: '', subject: 's', html: 'h' })).toThrow();
    expect(() => buildMailDocument({ subject: 's', html: 'h' })).toThrow();
  });
});

describe('enqueueEmail — best-effort لا يرمي', () => {
  let enqueueEmail;
  beforeAll(() => { enqueueEmail = require('../index').enqueueEmail; });

  beforeEach(() => { addedLogDocs.length = 0; lastMailSet = null; });

  test('يكتب المستند ويرجع ok + mailId', async () => {
    setupCollections({});
    const r = await enqueueEmail({ to: 'a@b.c', subject: 's', html: 'h', meta: { eventType: 'e' } });
    expect(r).toEqual({ ok: true, mailId: 'mail-1' });
    expect(lastMailSet).not.toBeNull();
    expect(lastMailSet.mock.calls[0][0].to).toBe('a@b.c');
  });

  test('لا يكتب شيئاً عند غياب العنوان ويرجع ok:false', async () => {
    setupCollections({});
    const r = await enqueueEmail({ to: '', subject: 's', html: 'h' });
    expect(r.ok).toBe(false);
    expect(lastMailSet).toBeNull();
  });
});

describe('sendToUser — إرجاع email إضافي', () => {
  let sendToUser;
  beforeAll(() => {
    const index = require('../index');
    sendToUser = index.sendToUser;
    process.env.NODE_ENV = 'test-live-push';
  });

  test('يرجع email من مستند المستخدم', async () => {
    setupCollections({ userData: { fcmToken: 'm', fcmTokenWeb: 'w', email: 'x@y.z' } });
    mockMessagingSend.mockResolvedValue('ok');
    const r = await sendToUser('uid-1', { title: 't', body: 'b' });
    expect(r.email).toBe('x@y.z');
    expect(r.mobile).toEqual({ ok: true, messageId: 'ok' });
  });

  test('مستخدم غير موجود: بلا email', async () => {
    setupCollections({ userData: null });
    const r = await sendToUser('uid-1', { title: 't', body: 'b' });
    expect(r.mobile).toBe('no_user');
    expect(r.email).toBeUndefined();
  });
});
```

- [ ] **Step 2: أضف `'**/test/mail-queue.test.js',` إلى testMatch ثم شغّل**

Run: `cd functions && npx jest --config jest.config.standalone.js test/mail-queue.test.js --runInBand`
Expected: FAIL — `require('../index').buildMailDocument` يرجع undefined

- [ ] **Step 3: طبّق في `functions/index.js`**

(أ) بعد نهاية `logNotificationEvent` مباشرة (قبل تعليق `sendToUser`) أدرج:

```js
/**
 * طابور البريد الإلكتروني — مجموعة mail على قاعدة elajtech (مواصفة 2026-09-20).
 * البريد قناة إضافية: أي فشل هنا لا يمس push/الإشعارات الداخلية إطلاقاً.
 */

/**
 * يبني مستند mail بالشكل المتعاقد عليه: { to, message:{subject,html}, createdAt, expiresAt, meta }.
 * يرمي عند to ناقص (خطأ برمجي) — المستدعي المسؤول عن فحص وجود العنوان قبل الاستدعاء.
 * expiresAt Timestamp يمكّن سياسة TTL اختيارية على المجموعة لاحقاً بلا تغيير مخطط.
 */
function buildMailDocument({ to, subject, html, meta = {} }) {
  if (!to || typeof to !== 'string') {
    throw new Error('buildMailDocument: to is required');
  }
  return {
    to,
    message: { subject, html },
    createdAt: new Date().toISOString(),
    expiresAt: admin.firestore.Timestamp.fromMillis(Date.now() + 30 * 24 * 60 * 60 * 1000),
    meta,
  };
}

/**
 * يكتب مستند mail على elajtech (best-effort — لا يرمي أبداً).
 * يُستدعى فقط بعنوان موجود (المسارات تفحص صراحة) — وإلا يرجع {ok:false} دون كتابة.
 */
async function enqueueEmail({ to, subject, html, meta = {} }) {
  try {
    if (!to) return { ok: false, error: 'no_recipient_email' };
    const mailRef = db.collection('mail').doc();
    await mailRef.set(buildMailDocument({ to, subject, html, meta }));
    console.log(`📧 [enqueueEmail] mail/${mailRef.id} queued (eventType=${meta.eventType || 'unknown'})`);
    return { ok: true, mailId: mailRef.id };
  } catch (e) {
    console.error('❌ [enqueueEmail] Failed to queue email (non-fatal):', e);
    return { ok: false, error: e.message };
  }
}
```

(ب) في نهاية `sendToUser` غيّر السطر الأخير فقط:

```js
  // email إضافي عَّقدي: المستدعون الحاليون يقرؤون mobile/web فقط؛ المسارات البريدية تقرؤه.
  return { mobile, web, email: userData.email || null };
```

(ج) في كتلة `module.exports` الاختبارية أضف تحت `parseRiyadhDateTime,`:

```js
    buildMailDocument,
    enqueueEmail,
```

- [ ] **Step 4: شغّل حتى ينجح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/mail-queue.test.js --runInBand`
Expected: PASS

- [ ] **Step 5: المجموعة كاملة لا تنكسر** (تغيير عقد sendToUser إضافي فقط)

Run: `cd functions && npx jest --config jest.config.standalone.js --runInBand`
Expected: PASS — إن فشل أي اختبار قائم كان يقرأ return كاملاً بـtoEqual فأضف `email: expect.anything()` — لا يُتوقع حدوثه (القائمة تفحص حقولاً منفردة).

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/mail-queue.test.js functions/jest.config.standalone.js
git commit -m "feat(email): mail queue builders (buildMailDocument/enqueueEmail) + sendToUser returns email"
```

---

### Task 3: `processMailQueue` — دالة الإرسال (nodemailer + Secret Manager)

**Files:**
- Modify: `functions/index.js` (الإدراج بعد `enqueueEmail` من Task 2)
- Modify: `functions/index.js` كتلة module.exports الاختبارية — أضف `processMailDocumentInternal, resetMailTransportCache`
- Modify: `functions/package.json` — إضافة nodemailer
- Test: `functions/test/mail-queue.test.js` (إلحاق describe جديد)

**Interfaces:**
- Consumes: `buildMailDocument` لا — يستهلك `db`, `logNotificationEvent`, `nodemailer`, `process.env.SMTP_CONNECTION_URI`.
- Produces: `exports.processMailQueue` (Cloud Function onCreate على `mail/{mailId}`)؛ داخلياً `processMailDocumentInternal(mailId, mailData)` و`resetMailTransportCache()` للاختبار.

- [ ] **Step 1: ثبّت التبعية**

Run: `cd functions && npm install nodemailer && node -e "console.log(require('nodemailer/package.json').version)"`
Expected: رقم إصدار 6.x أو 7.x يُطبع بلا خطأ

- [ ] **Step 2: ألحق الاختبارات الفاشلة** بـ`functions/test/mail-queue.test.js` (بعد آخر describe):

```js
describe('processMailDocumentInternal — الإرسال وحالات delivery', () => {
  let processMailDocumentInternal;
  let resetMailTransportCache;

  beforeAll(() => {
    const index = require('../index');
    processMailDocumentInternal = index.processMailDocumentInternal;
    resetMailTransportCache = index.resetMailTransportCache;
  });

  const MAIL_DOC = {
    to: 'a@b.c',
    message: { subject: 'موضوع', html: '<p>جسم</p>' },
    meta: { eventType: 'appointment_reminder_patient', userId: 'uid-1', appointmentId: 'appt-9' },
  };

  beforeEach(() => {
    addedLogDocs.length = 0;
    mockSendMail.mockReset();
    mockMailDocUpdate.mockReset();
    mockSendMail.mockResolvedValue({ messageId: '<msg-1@androcare.net>' });
  });

  test('نجاح SMTP: delivery SUCCESS + log success بلا عنوان بريد في السجل', async () => {
    setupCollections({});
    process.env.SMTP_CONNECTION_URI = 'smtps://info%40androcare.net:secret@mail.androcare.net:465';
    resetMailTransportCache();

    await processMailDocumentInternal('mail-1', MAIL_DOC);

    expect(mockSendMail).toHaveBeenCalledTimes(1);
    const sent = mockSendMail.mock.calls[0][0];
    expect(sent.to).toBe('a@b.c');
    expect(sent.subject).toBe('موضوع');
    expect(sent.from).toContain('info@androcare.net');
    expect(sent.replyTo).toContain('info@androcare.net');

    expect(mockMailDocUpdate).toHaveBeenCalledTimes(1);
    expect(mockMailDocUpdate.mock.calls[0][0].delivery.state).toBe('SUCCESS');

    const log = addedLogDocs.find((d) => d.eventType === 'appointment_reminder_patient_email');
    expect(log).toBeDefined();
    expect(log.status).toBe('success');
    expect(JSON.stringify(log)).not.toContain('a@b.c');       // لا PII في السجل
    expect(JSON.stringify(log)).not.toContain('secret');      // لا سر في السجل
  });

  test('فشل SMTP: delivery ERROR + log error + لا رمية', async () => {
    setupCollections({});
    process.env.SMTP_CONNECTION_URI = 'smtps://info%40androcare.net:secret@mail.androcare.net:465';
    resetMailTransportCache();
    mockSendMail.mockRejectedValue(new Error('SMTP 550 mailbox unavailable'));

    await expect(processMailDocumentInternal('mail-1', MAIL_DOC)).resolves.toBeUndefined();

    expect(mockMailDocUpdate.mock.calls[0][0].delivery.state).toBe('ERROR');
    const log = addedLogDocs.find((d) => d.eventType.endsWith('_email'));
    expect(log.status).toBe('error');
  });

  test('غياب السر: ERROR بلا محاولة إرسال', async () => {
    setupCollections({});
    delete process.env.SMTP_CONNECTION_URI;
    resetMailTransportCache();

    await expect(processMailDocumentInternal('mail-1', MAIL_DOC)).resolves.toBeUndefined();

    expect(mockSendMail).not.toHaveBeenCalled();
    expect(mockMailDocUpdate.mock.calls[0][0].delivery.state).toBe('ERROR');
    expect(mockMailDocUpdate.mock.calls[0][0].delivery.error).toContain('SMTP_CONNECTION_URI');
  });

  test('مستند ناقص (بلا to): ERROR بلا إرسال', async () => {
    setupCollections({});
    process.env.SMTP_CONNECTION_URI = 'smtps://info%40androcare.net:secret@mail.androcare.net:465';
    resetMailTransportCache();

    await expect(
      processMailDocumentInternal('mail-1', { message: { subject: 's', html: 'h' } })
    ).resolves.toBeUndefined();

    expect(mockSendMail).not.toHaveBeenCalled();
    expect(mockMailDocUpdate.mock.calls[0][0].delivery.state).toBe('ERROR');
  });
});
```

- [ ] **Step 3: شغّل — Expected: FAIL** (`processMailDocumentInternal` undefined)

Run: `cd functions && npx jest --config jest.config.standalone.js test/mail-queue.test.js --runInBand`

- [ ] **Step 4: طبّق** — في `functions/index.js` أضف بعد `enqueueEmail` مباشرة:

```js
// ─── مُرسِل الطابور ───
// الهوية فقط ثوابت كود (ليست أسراراً)؛ كلمة السر تعيش في Secret Manager عبر
// runWith({secrets:['SMTP_CONNECTION_URI']}) وتُقرأ كمتغير بيئة وقت التشغيل.
const EMAIL_FROM = 'AndroCare360 <info@androcare.net>';
const EMAIL_REPLY_TO = 'info@androcare.net';

let cachedMailTransport = null;

function getMailTransport() {
  if (cachedMailTransport) return cachedMailTransport;
  const uri = process.env.SMTP_CONNECTION_URI;
  if (!uri) return null; // لا تُخزَّن null — يُعاد التقييم عند ظهور السر دون إعادة نشر
  cachedMailTransport = nodemailer.createTransport(uri);
  return cachedMailTransport;
}

/** للاختبار فقط — يفكّ ذاكرة transport بين الحالات. */
function resetMailTransportCache() {
  cachedMailTransport = null;
}

/**
 * معالجة مستند mail واحد: إرسال SMTP واحد ثم تدوين delivery على المستند.
 * دلالة مقصودة: محاولة واحدة — لا إعادة محاولة (إعادة المحاولة تعني خطر تكرار بريد).
 * لا يرمي أبداً: كل فشل يُسجَّل على المستند وفي notification_logs.
 */
async function processMailDocumentInternal(mailId, mailData) {
  const meta = mailData.meta || {};
  const eventType = meta.eventType ? `${meta.eventType}_email` : 'email';
  const mailRef = db.collection('mail').doc(mailId);

  const markError = async (error) => {
    const message = String(error).slice(0, 500);
    console.error(`❌ [processMailQueue] mail/${mailId} ERROR:`, message);
    try {
      await mailRef.update({ delivery: { state: 'ERROR', error: message, attemptedAt: new Date().toISOString() } });
    } catch (e) {
      console.error(`❌ [processMailQueue] failed to mark mail/${mailId} as ERROR:`, e);
    }
    await logNotificationEvent({
      userId: meta.userId || null,
      appointmentId: meta.appointmentId || null,
      eventType,
      status: 'error',
      errorMessage: message.slice(0, 200),
      metadata: { mailId },
    });
  };

  const to = mailData.to;
  const subject = mailData.message && mailData.message.subject;
  const html = mailData.message && mailData.message.html;
  if (!to || !subject || !html) {
    await markError('invalid mail document: missing to/subject/html');
    return;
  }

  const transport = getMailTransport();
  if (!transport) {
    await markError('SMTP_CONNECTION_URI not configured');
    return;
  }

  try {
    const info = await transport.sendMail({
      from: EMAIL_FROM,
      replyTo: EMAIL_REPLY_TO,
      to,
      subject,
      html,
    });
    await mailRef.update({ delivery: { state: 'SUCCESS', messageId: info.messageId, sentAt: new Date().toISOString() } });
    console.log(`✅ [processMailQueue] mail/${mailId} sent (eventType=${eventType})`);
    await logNotificationEvent({
      userId: meta.userId || null,
      appointmentId: meta.appointmentId || null,
      eventType,
      status: 'success',
      metadata: { mailId },
    });
  } catch (e) {
    await markError(e);
  }
}

exports.processMailQueue = functions
  .runWith({ secrets: ['SMTP_CONNECTION_URI'] })
  .region('europe-west1')
  .firestore.database('elajtech')
  .document('mail/{mailId}')
  .onCreate(async (snap, context) => {
    try {
      await processMailDocumentInternal(context.params.mailId, snap.data() || {});
    } catch (e) {
      // حارس نهائي: onCreate لا يرمي إطلاقاً (لا retry تلقائي، لا سقوط صامت بعد السجل)
      console.error(`❌ [processMailQueue] unexpected error for mail/${context.params.mailId}:`, e);
    }
  });
```

وفي أعلى `functions/index.js` (مع الـrequires الموجودة):

```js
const nodemailer = require('nodemailer');
```

وفي كتلة module.exports الاختبارية أضف تحت `enqueueEmail,`:

```js
    processMailDocumentInternal,
    resetMailTransportCache,
    processMailQueue: exports.processMailQueue,
```

- [ ] **Step 5: شغّل حتى ينجح**

Run: `cd functions && npx jest --config jest.config.standalone.js test/mail-queue.test.js --runInBand`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/mail-queue.test.js functions/package.json functions/package-lock.json
git commit -m "feat(email): processMailQueue — nodemailer SMTP sender on mail/{id} (elajtech, europe-west1, Secret Manager)"
```

---

### Task 4: ربط التذكيرات — مستند mail داخل نفس `db.batch()` (مرة-بالضبط)

**Files:**
- Modify: `functions/index.js` — `sendReminderChannelTask` (:3468 تقريباً) و`handleAppointmentReminder` (:3548 تقريباً)
- Test: `functions/test/appointment-reminder-dual.test.js` (إلحاق + ملاءمة harness)

**Interfaces:**
- Consumes: من Task 1 `reminderPatientEmail/reminderDoctorEmail` (تُستورد أعلى index.js)، من Task 2 `buildMailDocument`، من Task 2 عقد `sendToUser(...).email`.
- Produces: أعلام `doctorReminderEmailQueued`/`patientReminderEmailQueued` على مستند الموعد + مستند `mail` بـmeta `{eventType, userId, appointmentId}`.

- [ ] **Step 1: ملاءمة harness** — في `functions/test/appointment-reminder-dual.test.js`:

(أ) بجانب `let mirrorDocCounter = 0;` أضف:

```js
let mailDocCounter = 0;
const queuedMailDocs = []; // كل مستندات mail عبر كل batch.commit() في التشغيل
```

(ب) في `setupBatchMock` داخل `commit` لا تغيّر شيئاً (المصفوفة تجمع تلقائياً). في `beforeEach` أضف:

```js
    mailDocCounter = 0;
    queuedMailDocs.length = 0;
```

(ج) في `setupReminderTest` داخل `mockDb.collection.mockImplementation` أضف فرعاً قبل `throw` (لاحظ: `doc` يقبل معرّفاً حتمياً — Task 4 يكتب مستند mail بمعرّف `${appointmentId}_${eventType}`):

```js
    if (name === 'mail') {
      return {
        doc: jest.fn((id) => ({ id: id || `mail-${++mailDocCounter}` })),
      };
    }
```

وداخل `setupBatchMock` بعد `commit` أضف التقاط مستندات mail — بعد `batchOps.push(...ops);` أضف:

```js
        for (const op of ops) {
          if (op.type === 'set' && op.ref && typeof op.ref.id === 'string' && op.ref.id.startsWith('appt-')) {
            queuedMailDocs.push(op.data);
          }
        }
```

ملاحظة: `queuedMailDocs` مصفوفة module-level كالأخرى — أعد ضبطها في beforeEach (فُعل في ب).

- [ ] **Step 2: ألحق الاختبارات الفاشلة** بنهاية الملف:

```js
describe('بريد التذكير — طابور mail مرة-بالضبط داخل نفس الـbatch', () => {
  let handleAppointmentReminder;
  beforeAll(() => { handleAppointmentReminder = require('../index').handleAppointmentReminder; });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    batchOps = [];
    mirrorDocCounter = 0;
    mailDocCounter = 0;
    queuedMailDocs.length = 0;
    setupBatchMock();
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('يُنشئ مستند mail للطرفين داخل نفس batch الأعلام مع meta صحيحة', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w', email: 'doc@example.com' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com' },
    });

    await handleAppointmentReminder(appt);

    expect(queuedMailDocs).toHaveLength(2);
    const byTo = Object.fromEntries(queuedMailDocs.map((d) => [d.to, d]));
    expect(byTo['doc@example.com'].message.subject).toContain('تذكير');
    expect(byTo['pat@example.com'].message.subject).toContain('تذكير');
    expect(byTo['pat@example.com'].meta).toMatchObject({
      eventType: 'appointment_reminder_patient',
      userId: 'pat-1',
      appointmentId: 'appt-9',
    });
    // العلم ضمن نفس تحديث الموعد (نفس الـbatch) + المعرّفات الحتمية
    const mailRefIds = batchOps
      .filter((o) => o.type === 'set' && o.ref && typeof o.ref.id === 'string')
      .map((o) => o.ref.id)
      .filter((id) => id.includes('appointment_reminder'));
    expect(mailRefIds.sort()).toEqual([
      'appt-9_appointment_reminder_doctor',
      'appt-9_appointment_reminder_patient',
    ]);
    const allFlags = batchOps
      .filter((o) => o.type === 'update' && o.ref.path === 'appointments/appt-9')
      .flatMap((o) => Object.keys(o.data));
    expect(allFlags).toContain('doctorReminderEmailQueued');
    expect(allFlags).toContain('patientReminderEmailQueued');
  });

  test('لا بريد مكرر: تشغيل ثانٍ بعد تسوية جزئية لا يعيد إنشاء mail (العلم ذري مع المستند)', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w', email: 'doc@example.com' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com' },
    });

    // تشغيل 1: push الويب للمريض يفشل (أي خطأ غير توكن ⇒ 'error' ⇒ غير مُسوّاة)
    mockMessagingSend.mockImplementation(async (msg) => {
      if (msg.data.type === 'appointment_reminder_patient' && msg.token === 'p-w') {
        throw new Error('transient web failure');
      }
      return 'msg-ok';
    });
    await handleAppointmentReminder(appt);
    const afterRun1 = queuedMailDocs.length; // 2 — طبيب + مريض (البريد مستقل عن نجاح push)
    expect(afterRun1).toBe(2);

    // تشغيل 2 (تداخل النافذة): حالة الموعد بعد commit التشغيل 1 — أعلام مريض الجوال والبريد مضبوطة
    const appt2 = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w', email: 'doc@example.com' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com' },
      appointmentData: {
        doctorReminderSentMobile: true,
        doctorReminderSentWeb: true,
        doctorReminderEmailQueued: true,
        patientReminderSentMobile: true,
        patientReminderEmailQueued: true,
      },
    });
    mockMessagingSend.mockReset();
    mockMessagingSend.mockResolvedValue('msg-ok');
    await handleAppointmentReminder(appt2);

    // الطبيب سُوّي كلياً ⇒ خرج مبكراً؛ المريض أكمل الويب فقط ⇒ batch فيه علم الويب + مرآة، وبلا mail جديد
    const mailOpsAfter = queuedMailDocs.length;
    expect(mailOpsAfter).toBe(2); // لم يتغير — لا بريد مكرر
    const patientWebMirror = batchOps.some(
      (o) => o.type === 'set' && o.data && o.data.userId === 'pat-1'
    );
    expect(patientWebMirror).toBe(true);
  });

  test('مستخدم بلا بريد: لا mail ويُضبط العلم (مُسوّاة-متخطاة)', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
    });

    await handleAppointmentReminder(appt);

    expect(queuedMailDocs).toHaveLength(0);
    const allFlags = batchOps
      .filter((o) => o.type === 'update' && o.ref.path === 'appointments/appt-9')
      .flatMap((o) => Object.keys(o.data));
    expect(allFlags).toContain('doctorReminderEmailQueued');
    expect(allFlags).toContain('patientReminderEmailQueued');
  });

  test('علم قديم مزدوج: خروج مبكر — لا mail ولا batch', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w', email: 'doc@example.com' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com' },
      appointmentData: { doctorReminderSent: true, patientReminderSent: true },
    });

    await handleAppointmentReminder(appt);

    expect(queuedMailDocs).toHaveLength(0);
    expect(batchOps).toHaveLength(0);
    expect(mockMessagingSend).not.toHaveBeenCalled();
  });
});
```

- [ ] **Step 3: شغّل — Expected: FAIL** (queuedMailDocs فارغة — الربط غير منفذ)

Run: `cd functions && npx jest --config jest.config.standalone.js test/appointment-reminder-dual.test.js --runInBand`

- [ ] **Step 4: طبّق الربط** في `functions/index.js`:

(أ) أعلى الملف بعد `const nodemailer = require('nodemailer');`:

```js
const {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
} = require('./email_templates');
```

(ب) في `handleAppointmentReminder` قبل `const doctorTask = ...` أضف حساب التاريخ والقوالب:

```js
  // formattedDate للبريد (نفس النمط المنزلي DD/MM/YYYY)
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

  const doctorEmailContent = reminderDoctorEmail({
    doctorName: appointment.doctorName ? `د. ${appointment.doctorName}` : 'الطبيب',
    patientName: appointment.patientName,
    dateStr: formattedDate,
    timeSlot: appointment.timeSlot,
    minutesLeft,
  });
  const patientEmailContent = reminderPatientEmail({
    patientName: appointment.patientName,
    doctorName: appointment.doctorName ? `د. ${appointment.doctorName}` : 'طبيبك',
    dateStr: formattedDate,
    timeSlot: appointment.timeSlot,
    minutesLeft,
  });
```

وأضف لكل استدعاء `sendReminderChannelTask` بارامترين:

```js
    emailFlag: 'doctorReminderEmailQueued',
    emailContent: doctorEmailContent,
```
و
```js
    emailFlag: 'patientReminderEmailQueued',
    emailContent: patientEmailContent,
```

(ج) في `sendReminderChannelTask` — استبدل جسم الدالة (من التوقيع حتى نهاية try/catch) بهذا (السلوك القائم للـpush/المرآة مطابق حرفياً — الجديد: البريد قناة مستقلة لا تخرج مبكراً مع قناتي push):

```js
async function sendReminderChannelTask({
  appointmentId,
  doc,
  appointment,
  userId,
  mobileFlag,
  webFlag,
  legacyFlag,
  emailFlag,
  emailContent,
  body,
  eventType,
}) {
  // alias توافق: علم قديم مزدوج = القناتان مُسوّاتان معاً — لا بريد بأثر رجعي
  if (appointment[legacyFlag] === true) return;

  const mobileSettled = appointment[mobileFlag] === true;
  const webSettled = appointment[webFlag] === true;
  const emailQueued = appointment[emailFlag] === true;
  if (mobileSettled && webSettled && emailQueued) return;

  try {
    const result = await sendToUser(userId, {
      title: 'تذكير بالموعد',
      body,
      data: {
        type: eventType,
        appointmentId: appointmentId,
      },
      channels: { mobile: !mobileSettled, web: !webSettled },
    });

    const mobileNowSettled = mobileSettled || result.mobile !== 'error';
    const webNowSettled = webSettled || result.web !== 'error';
    // يُسوّى بمجرد نجاح قراءة مستند المستخدم (email حاضر ولو null — بلا عنوان = قناة مُسوّاة-متخطاة).
    // مسارا error/no_user لا يحملان المفتاح ⇒ تبقى غير مُسوّاة ويُعاد التقييم في التشغيل التالي.
    const emailNowSettled = emailQueued || result.email !== undefined;

    const flagUpdate = {};
    if (!mobileSettled && mobileNowSettled) flagUpdate[mobileFlag] = true;
    if (!webSettled && webNowSettled) flagUpdate[webFlag] = true;
    // يُضبط حتى بلا بريد (قناة «مُسوّاة-متخطاة») حتى لا يُعاد التقييم كل 5 دقائق
    if (!emailQueued && emailNowSettled) flagUpdate[emailFlag] = true;

    const batch = db.batch();
    let hasOps = false;
    if (Object.keys(flagUpdate).length > 0) {
      batch.update(doc.ref, flagUpdate);
      hasOps = true;
    }
    // المرآة فقط عند تسوية جديدة هذه الدورة — يستعيد ضمانة N3 عند إعادة الدخول
    // (سقوط بين sendToUser والcommit أو أي مسار يعيد الزيارة بلا أعلام محفوظة)
    if (!(mobileSettled && webSettled) && mobileNowSettled && webNowSettled) {
      const mirrorRef = db.collection('notifications').doc();
      batch.set(mirrorRef, {
        id: mirrorRef.id,
        userId,
        title: 'تذكير بالموعد',
        body,
        type: eventType,
        isRead: false,
        createdAt: new Date().toISOString(),
        data: { appointmentId },
      });
      hasOps = true;
    }
    // مستند mail داخل نفس الذرية ⇒ لا بريد مكرر ولا مفقود مع العلم (مواصفة §8).
    // معرّف حتمي `${appointmentId}_${eventType}`: حتى لو سقطت الدالة بين sendToUser
    // والcommit ثم أعاد التشغيل الكتابة، onCreate لا يُطلق لمستند قائم ⇒ لا إرسال مزدوج.
    if (!emailQueued && result.email) {
      batch.set(db.collection('mail').doc(`${appointmentId}_${eventType}`), buildMailDocument({
        to: result.email,
        subject: emailContent.subject,
        html: emailContent.html,
        meta: { eventType, userId, appointmentId },
      }));
      hasOps = true;
    }
    if (hasOps) {
      await batch.commit();
    }

    await logNotificationEvent({
      appointmentId,
      userId,
      eventType,
      status: isChannelDelivered(result.mobile) || isChannelDelivered(result.web) ? 'success' : 'partial_success',
      metadata: { sendToUser: result },
    });
  } catch (e) {
    console.error(`❌ Error sending reminder (${eventType}) for ${appointmentId}:`, e);
  }
}
```

- [ ] **Step 5: شغّل الملف ثم المجموعة**

Run: `cd functions && npx jest --config jest.config.standalone.js test/appointment-reminder-dual.test.js --runInBand` — Expected: PASS
Run: `cd functions && npx jest --config jest.config.standalone.js --runInBand` — Expected: PASS. مع الإصلاحات أعلاه (emailNowSettled بـ`!== undefined` + حارس المرآة) تبقى الاختبارات القائمة صحيحة دلالياً — وإن فشل اختبار قائم كان يؤكد كائن علم بالتساوي التام (`toEqual` على تحديث الموعد)، أضف للمفتاح المتوقع `doctorReminderEmailQueued: true` أو `patientReminderEmailQueued: true` حسب الطرف — العلم الجديد جزء من نفس التحديث عمداً.

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/appointment-reminder-dual.test.js
git commit -m "feat(email): reminder emails queued atomically in reminder batch (exactly-once via emailQueued flags)"
```

---

### Task 5: ربط تأكيد الحجز — طبيب (قبل push، يغطي مسار لا-توكنات) ومريض (بعد push)

**Files:**
- Modify: `functions/index.js` — `sendDoctorAppointmentNotification` (:2860 تقريباً) و`sendPatientBookingConfirmation` (:2945 تقريباً)
- Test: `functions/test/doctor-booking-notifications.test.js` و`functions/test/patient-booking-confirmation.test.js` (إلحاق + ملاءمة harness كلٍّ على حدة)

**Interfaces:**
- Consumes: `bookingConfirmationPatientEmail/bookingConfirmationDoctorEmail` (مستوردة منذ Task 4)، `enqueueEmail`، `sendToUser(...).email`.
- Produces: مستند `mail` بـmeta `{eventType:'appointment_booked_doctor'|'appointment_booked_patient', userId, appointmentId}` — eventTypes مطابقة للقائمة (`appointment_booked_doctor` :2912، `appointment_booked_patient` :3000).

- [ ] **Step 1: ملاءمة harness الملفين** — في كل من `doctor-booking-notifications.test.js` و`patient-booking-confirmation.test.js`:

(أ) بجانب `let lastNotificationSet` (أو `const addedLogDocs`) أضف:

```js
let lastMailSet = null;
```

(ب) في `setupCollections` داخل `mockDb.collection.mockImplementation` أضف قبل `throw`:

```js
    if (name === 'mail') {
      const setFn = jest.fn(async () => {});
      lastMailSet = setFn;
      return { doc: jest.fn(() => ({ id: 'mail-1', set: setFn })) };
    }
```

(ج) في `beforeEach` لكل describe أضف: `lastMailSet = null;`

- [ ] **Step 2: ألحق الاختبارات الفاشلة**

في `doctor-booking-notifications.test.js` (نهاية الملف):

```js
describe('بريد تأكيد الحجز للطبيب', () => {
  let sendDoctorAppointmentNotification;
  beforeAll(() => {
    const index = require('../index');
    sendDoctorAppointmentNotification = index.sendDoctorAppointmentNotification;
    process.env.NODE_ENV = 'test-live-push';
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastMailSet = null;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('يُنشئ mail بsubject حجز جديد حتى لو غابت توكنات الطبيب (البريد قبل push ومستقل عنها)', async () => {
    setupCollections({ userData: { email: 'doc@example.com' } }); // بلا توكنات — push يرجع no_token

    await sendDoctorAppointmentNotification('appt1', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') },
      timeSlot: '10:00 AM',
    });

    expect(lastMailSet).not.toBeNull();
    const mailDoc = lastMailSet.mock.calls[0][0];
    expect(mailDoc.to).toBe('doc@example.com');
    expect(mailDoc.message.subject).toContain('حجز جديد');
    expect(mailDoc.meta).toMatchObject({ eventType: 'appointment_booked_doctor', userId: 'doc-1', appointmentId: 'appt1' });
  });

  test('بلا بريد للطبيب: لا mail ولا انهيار', async () => {
    setupCollections({ userData: { fcmToken: 'm', fcmTokenWeb: 'w' } });
    await sendDoctorAppointmentNotification('appt1', {
      doctorId: 'doc-1', patientName: 'أحمد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') }, timeSlot: '10:00 AM',
    });
    expect(lastMailSet).toBeNull();
  });
});
```

في `patient-booking-confirmation.test.js` (نهاية الملف):

```js
describe('بريد تأكيد الحجز للمريض', () => {
  let sendPatientBookingConfirmation;
  beforeAll(() => {
    sendPatientBookingConfirmation = require('../index').sendPatientBookingConfirmation;
    process.env.NODE_ENV = 'test-live-push';
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastMailSet = null;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('يُنشئ mail بتأكيد الحجز من result.email', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com' } });

    await sendPatientBookingConfirmation('appt1', {
      patientId: 'pat-1',
      status: 'pending',
      doctorName: 'خالد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') },
      timeSlot: '10:00 AM',
    });

    expect(lastMailSet).not.toBeNull();
    const mailDoc = lastMailSet.mock.calls[0][0];
    expect(mailDoc.to).toBe('pat@example.com');
    expect(mailDoc.message.subject).toContain('تأكيد حجز');
    expect(mailDoc.meta).toMatchObject({ eventType: 'appointment_booked_patient', userId: 'pat-1', appointmentId: 'appt1' });
  });

  test('بلا بريد للمريض: لا mail', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' } });
    await sendPatientBookingConfirmation('appt1', {
      patientId: 'pat-1', status: 'pending', doctorName: 'خالد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') }, timeSlot: '10:00 AM',
    });
    expect(lastMailSet).toBeNull();
  });
});
```

- [ ] **Step 3: شغّل — Expected: FAIL** (lastMailSet يبقى null)

Run: `cd functions && npx jest --config jest.config.standalone.js test/doctor-booking-notifications.test.js test/patient-booking-confirmation.test.js --runInBand`

- [ ] **Step 4: طبّق** في `functions/index.js`:

(أ) في `sendDoctorAppointmentNotification` — بعد `console.log` إنشاء الإشعار الداخلي (`✅ In-app notification created for doctor`) وقبل `// 2. FCM push` مباشرة (قبل فرع الـreturn المبكر لمسار لا-توكنات ⇒ البريد لا يتأثر بها):

```js
    // 1.ب البريد الإلكتروني (قناة إضافية — best-effort، مستقلة عن نجاح push)
    // قراءة عبر .data() (النمط المنزلي — mock الاختبار لا يملك get(field))
    const doctorData = doctorDoc.data() || {};
    const doctorEmail = doctorData.email || null;
    if (doctorEmail) {
      const emailTpl = bookingConfirmationDoctorEmail({
        doctorName: `د. ${doctorData.fullName || 'الطبيب'}`,
        patientName: appointment.patientName,
        dateStr: formattedDate,
        timeSlot: appointment.timeSlot,
      });
      await enqueueEmail({
        to: doctorEmail,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'appointment_booked_doctor', userId: doctorId, appointmentId },
      });
    }
```

ملاحظة: تحقق أن اسم المتغير `formattedDate` هو المستخدم فعلاً في هذه الدالة (نعم — محسوب أعلاها) وإن كان اسم الطبيب المتاح في `doctorDoc` باسم مختلف من `fullName` فاعتمد الموجود فعلياً بنفس الدقة. **لا تستخدم `doctorDoc.get(field)` إطلاقاً** — النمط المنزلي `.data()` حصراً (mock harness بلا `get`).

(ب) في `sendPatientBookingConfirmation` — بعد كتلة `logNotificationEvent` وقبل `console.log('✅ Booking confirmation sent to patient...')`:

```js
    // 3. البريد الإلكتروني (قناة إضافية — best-effort) من القيمة العائدة لـsendToUser
    if (result.email) {
      const emailTpl = bookingConfirmationPatientEmail({
        patientName: appointment.patientName || 'المريض',
        doctorName: `د. ${appointment.doctorName || 'الطبيب'}`,
        dateStr: formattedDate,
        timeSlot: appointment.timeSlot,
      });
      await enqueueEmail({
        to: result.email,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'appointment_booked_patient', userId: patientId, appointmentId },
      });
    }
```

- [ ] **Step 5: شغّل الملفين ثم المجموعة** — Expected: PASS (وإن كسر أي اختبار قائم قديم للتأكيد المتسلسل، راجع أن الإدراج لم يحرك كتلة قائمة)

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/doctor-booking-notifications.test.js functions/test/patient-booking-confirmation.test.js
git commit -m "feat(email): booking-confirmation emails for doctor (pre-push) and patient (via sendToUser result)"
```

---

### Task 6: ربط السجلات الطبية — المريض فقط

**Files:**
- Modify: `functions/index.js` — `sendMedicalRecordNotification` (:4597 تقريباً)
- Test: `functions/test/record-outcome-notifications.test.js` (إلحاق + ملاءمة harness)

**Interfaces:**
- Consumes: `medicalRecordEmail` (مستوردة منذ Task 4)، `enqueueEmail`، `patientData.email` المحمَّل أصلاً.
- Produces: مستند `mail` بـmeta `{eventType:'medical_record', userId, recordId, recordType}`.

- [ ] **Step 1: ملاءمة harness** — في `record-outcome-notifications.test.js` أضف كما في Task 5 بالضبط (متغير `lastMailSet` + فرع `mail` في `setupCollections` + تصفير beforeEach).

- [ ] **Step 2: ألحق الاختبار الفاشل** بنهاية الملف:

```js
describe('بريد السجلات الطبية — للمريض فقط', () => {
  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastMailSet = null;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('وصفة طبية: mail للمريض بmeta eventType=medical_record', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w', email: 'pat@example.com', fullName: 'أحمد' } });
    process.env.NODE_ENV = 'test-live-push';

    await sendMedicalRecordNotification('pat-1', 'doc-1', 'وصفة طبية', 'rec-1', 'prescription');

    expect(lastMailSet).not.toBeNull();
    const mailDoc = lastMailSet.mock.calls[0][0];
    expect(mailDoc.to).toBe('pat@example.com');
    expect(mailDoc.message.subject).toContain('سجل طبي');
    expect(mailDoc.meta).toMatchObject({ eventType: 'medical_record', userId: 'pat-1', recordId: 'rec-1', recordType: 'وصفة طبية' });
    process.env.NODE_ENV = 'test';
  });
});
```

ملاحظة: `sendMedicalRecordNotification` مأخوذة في describe الأول أعلى الملف (`beforeAll` فيه require) — إن لم تكن مرئية للنطاق فخذها `require('../index').sendMedicalRecordNotification` داخل الاختبار مباشرة.

- [ ] **Step 3: شغّل — Expected: FAIL**

Run: `cd functions && npx jest --config jest.config.standalone.js test/record-outcome-notifications.test.js --runInBand`

- [ ] **Step 4: طبّق** — في `sendMedicalRecordNotification` بعد `console.log('✅ FCM sent for ${recordType}...')` وقبل إغلاق try:

```js
    // 3. البريد الإلكتروني للمريض فقط (قناة إضافية — best-effort)
    const patientEmail = patientData.email;
    if (patientEmail) {
      const emailTpl = medicalRecordEmail({
        patientName: patientData.fullName || 'المريض',
        doctorName,
        recordTypeLabel: recordType,
      });
      await enqueueEmail({
        to: patientEmail,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'medical_record', userId: patientId, recordId: documentId, recordType },
      });
    }
```

- [ ] **Step 5: شغّل الملف ثم المجموعة** — Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add functions/index.js functions/test/record-outcome-notifications.test.js
git commit -m "feat(email): medical-record emails to patient only (5 record types, best-effort)"
```

---

### Task 7: قواعد Firestore — حظر `mail` صريحاً في النسختين

**Files:**
- Modify: `firestore.rules` (قبل كتلة Default Deny الختامية)
- Modify: `firebase_backend/firestore.rules` (نفس الكتلة حرفياً)

- [ ] **Step 1: أضف قبل `// -- Default Deny --` في كلا الملفين**:

```
    // ───────────────────────────────────────────────────────────────────
    // MAIL QUEUE — طابور البريد الخادمي فقط (Admin SDK عبر processMailQueue).
    // صريحٌ هنا رغم تغطية Default Deny — حماية من أي إعادة هيكلة مستقبلية للقواعد.
    // ───────────────────────────────────────────────────────────────────
    match /mail/{mailId} {
      allow read, write: if false;
    }
```

- [ ] **Step 2: تحقق من التزامن والموضع**

Run:
```bash
grep -n -A3 "match /mail" firestore.rules firebase_backend/firestore.rules
git diff --stat
```
Expected: الكتلة موجودة في الملفين بموضع مطابق قبل Default Deny؛ لا فروق أخرى جديدة (الفروق القائمة القديمة تبقى كما هي).

- [ ] **Step 3: Commit**

```bash
git add firestore.rules firebase_backend/firestore.rules
git commit -m "chore(rules): explicit deny on mail queue collection (both rules copies, synced)"
```

---

### Task 8: البوابات النهائية — suite كاملة + flutter analyze + حرسا §15 + قائمة المالك

**Files:** لا كود جديد — تحقق شامل.

- [ ] **Step 1: المجموعة كاملة خضراء**

Run: `cd functions && npx jest --config jest.config.standalone.js --runInBand`
Expected: PASS — صفر فشل جديد (دوّن العدد الكلي الناجح في تقرير النتيجة).

- [ ] **Step 2: أساس Dart سليم**

Run: `flutter analyze`
Expected: نفس نتائج الأساس قبل التغييرات (لا تغييرات Dart في هذه الخطة أصلاً).

- [ ] **Step 3: الحرسان (§15.1/15.2)** — نفّذ مهارة `clean-code-guard` على كل تغييرات `functions/index.js` و`email_templates.js`، ومهارة `test-guard` على كل ملفات الاختبار المعدلة/الجديدة، وأصلح كل ما يظهر قبل المتابعة. Expected: صفر مخالفات Must-fix.

- [ ] **Step 4: مراجعة الفرق مع المنسّق/المالك** (`git log --oneline` + `git diff 0b583d7..HEAD --stat`) — لا deploy قبل موافقة المالك (الموجز §2.5).

- [ ] **Step 5 (بعد موافقة المالك فقط): خطوات المالك اليدوية + النشر**

قائمة المالك (لا يمكن لأي جلسة تنفيذها):
1. `firebase functions:secrets:set SMTP_CONNECTION_URI` بالقيمة: `smtps://info%40androcare.net:PASSWORD@mail.androcare.net:465` (⚠️ `@` ⇒ `%40`؛ إن فشل 465 جرّب `smtp://info%40androcare.net:PASSWORD@mail.androcare.net:587`).
2. التأكد من خطة Blaze (غالباً مفعّلة).
3. DNS: SPF يصرح لخادم البريد + DKIM من لوحة الاستضافة.

ثم النشر (جلسة التنفيذ):
```bash
firebase deploy --only functions
firebase deploy --only firestore:rules
```

- [ ] **Step 6: التحقق الحي (بوابة النجاح النهائية)**

1. مستند `mail` يدوي تجريبي على Console (قاعدة elajtech) ⇒ وصول بريد لصندوق حقيقي + `delivery: SUCCESS`.
2. موعد تجريبي مدفوع ⇒ بريدا تأكيد (مريض + طبيب)؛ تذكير داخل النافذة ⇒ بريدا تذكير **مرة واحدة لكل طرف** (فحص عدم التكرار بتداخل 28–36)؛ سجل طبي تجريبي ⇒ بريد للمريض فقط.
3. فحص `mail.delivery` و`notification_logs` (eventType`s*_email`).
4. تنظيف كل الوثائق التجريبية (موعد + mail + logs تجريبية).

---

## Self-Review (نُفذ عند كتابة الخطة)

- **تغطية المواصفة:** §6 المعمارية=Task 2/3، §7.1-7.2=Task 2، §7.3=Task 1، §7.4=Task 3، §7.5=Task 2، §8 نقاط الربط=Tasks 4-6، §9 القواعد=Task 7، §10 خطوات المالك=Task 8.5، §11 الاختبارات=كل مهمة، §12 التحقق الحي=Task 8.6. لا فجوات.
- **Placeholders:** لا TBD/TODO؛ كل خطوة بكود/أوامر كاملة.
- **اتساق الأنواع:** `buildMailDocument`/`enqueueEmail`/`emailContent`/`emailFlag`/`queuedMailDocs`/`lastMailSet` متطابقة عبر المهام؛ eventTypes الأربعة مطابقة للمصدر (:2912/:3000/التذكير)؛ أعلام `doctorReminderEmailQueued`/`patientReminderEmailQueued` موحدة.

## سجل المراجعة

### جولة claude-delegate (`--read-only`) — 2026-09-20 (session 3b364644، 5 إيجادات)

| الإيجاد | الدرجة | القرار |
|---|---|---|
| `emailNowSettled = Boolean(result.email)` لا يستقر أبداً لمستخدم بلا بريد ⇒ تكرار مرآة الإشعار الداخلي في كل تشغيل (bug إنتاجي) + فشل اختبار قائم | **P0** | **أُصلح**: `result.email !== undefined` — يُسوّى بمجرد نجاح قراءة المستخدم حتى لو null؛ مسارا error/no_user يبقيان التقييم مفتوحاً عمداً (Task 4 Step 4ج) |
| `doctorDoc.get('email')` يرمي TypeError (mock harness بلا `get`، والنمط المنزلي `.data()`) ⇒ خروج صامت قبل push وكسر اختبارين قائمين | **P0** | **أُصلح**: `doctorDoc.data()` مع تحذير صريح من `get(field)` (Task 5 Step 4أ) |
| سقوط الدالة بين `sendToUser` و`batch.commit()` ⇒ إعادة تشغيل تُنشئ mail ثانياً — يبطل «مرة-بالضبط» | **P1** | **أُصلح**: معرّف حتمي `doc(\`${appointmentId}_${eventType}\`)` — إعادة الكتابة بنفس المعرّف لا تُطلق onCreate ثانية (Task 4 Step 4ج + المواصفة §8) |
| استيراد غير مستخدم في اختبار Task 4 | **P2** | **أُصلح**: حُذف (Task 4 Step 1) |
| صياغة Step 5 في Task 4 توحي بمعالجة مشكلة قائمة | **P2** | **أُصلح**: إعادة صياغة توضح أن الاختبارات القائمة تبقى صحيحة دلالياً بعد الإصلاحين |

نقاط أفصح عنها المراجع ولم يجد فيها مشكلة: mocks المهام 2/3، عدم كسر مستدعِي `sendToUser` القائمين، قوالب Task 1 (تهريب XSS واختبارات خصوصية)، إدراج Task 6 حرفياً (:4648-4649)، موضع كتلة القواعد في النسختين، ترتيب الـrequires، لا أسرار/PII في أي مسار.

**الحكم بعد الجولة:** جميع الإيجادات P0/P1/P2 مُصلحة في نص الخطة — الخطة جاهزة للاعتماد.
