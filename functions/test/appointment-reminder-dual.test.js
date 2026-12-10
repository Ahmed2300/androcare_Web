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
let batchOps = []; // { type: 'update'|'set', ref, data } — مُسطّحة عبر كل batch.commit()
let mirrorDocCounter = 0;
let mailDocCounter = 0;
const queuedMailDocs = []; // كل مستندات mail عبر كل batch.commit() في التشغيل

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

const mockDb = {
  collection: jest.fn(),
  batch: jest.fn(),
  _settings: { databaseId: 'elajtech' },
};

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

function setupBatchMock() {
  mockDb.batch.mockImplementation(() => {
    const ops = [];
    return {
      update: jest.fn((ref, data) => ops.push({ type: 'update', ref, data })),
      set: jest.fn((ref, data) => ops.push({ type: 'set', ref, data })),
      commit: jest.fn(async () => {
        batchOps.push(...ops);
        for (const op of ops) {
          if (op.type === 'set' && op.ref && typeof op.ref.id === 'string' && op.ref.id.startsWith('appt-')) {
            queuedMailDocs.push(op.data);
          }
        }
      }),
    };
  });
}

function setupReminderTest({ doctorData, patientData, appointmentData = {} }) {
  const makeDoc = (id, data) => ({
    id,
    exists: data !== null,
    data: () => data,
    ref: { update: jest.fn(async () => {}), path: `users/${id}` },
  });
  const doctorDoc = makeDoc('doc-1', doctorData);
  const patientDoc = makeDoc('pat-1', patientData);

  mockDb.collection.mockImplementation((name) => {
    if (name === 'users') {
      return {
        doc: jest.fn((id) => ({
          get: jest.fn(async () => (id === 'doc-1' ? doctorDoc : patientDoc)),
        })),
      };
    }
    if (name === 'notification_logs') {
      return { add: jest.fn(async (d) => addedLogDocs.push(d)) };
    }
    if (name === 'notifications') {
      return {
        doc: jest.fn(() => ({ id: `mirror-${++mirrorDocCounter}` })),
      };
    }
    if (name === 'mail') {
      return {
        doc: jest.fn((id) => ({ id: id || `mail-${++mailDocCounter}` })),
      };
    }
    throw new Error(`unexpected collection: ${name}`);
  });

  const appointmentDoc = {
    id: 'appt-9',
    ref: { path: 'appointments/appt-9' },
    data: () => ({
      doctorId: 'doc-1',
      patientId: 'pat-1',
      patientName: 'أحمد',
      doctorName: 'خالد',
      status: 'confirmed',
      ...appointmentData,
    }),
  };
  return appointmentDoc;
}

describe('handleAppointmentReminder — إرسال مزدوج وأعلام لكل قناة', () => {
  let handleAppointmentReminder;

  beforeAll(() => {
    handleAppointmentReminder = require('../index').handleAppointmentReminder;
  });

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

  test('يرسل تذكير الطبيب والمريض لكل قناتهما ويضبط أعلام القنوات + مرآتين داخليتين', async () => {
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

    const updateOps = batchOps.filter((op) => op.type === 'update');
    expect(updateOps).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          data: { doctorReminderSentMobile: true, doctorReminderSentWeb: true, doctorReminderEmailQueued: true },
        }),
        expect.objectContaining({
          data: { patientReminderSentMobile: true, patientReminderSentWeb: true, patientReminderEmailQueued: true },
        }),
      ]),
    );

    const mirrorOps = batchOps.filter((op) => op.type === 'set');
    expect(mirrorOps).toHaveLength(2);
    expect(mirrorOps.map((op) => op.data.type)).toEqual(
      expect.arrayContaining(['appointment_reminder_doctor', 'appointment_reminder_patient']),
    );
  });

  test('لا يعيد الإرسال إذا كانت أعلام القناتين مضبوطة مسبقاً', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m' },
      patientData: { fcmToken: 'p-m' },
      appointmentData: {
        doctorReminderSentMobile: true,
        doctorReminderSentWeb: true,
        doctorReminderEmailQueued: true,
        patientReminderSentMobile: true,
        patientReminderSentWeb: true,
        patientReminderEmailQueued: true,
      },
    });

    await handleAppointmentReminder(appt);
    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(batchOps).toHaveLength(0);
  });

  test('pending مدفوع: يُرسل (قناتان × طرفان) + مرآتان + أعلام القنوات الأربعة', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
      appointmentData: { status: 'pending', paymentStatus: 'paid' },
    });

    await handleAppointmentReminder(appt);

    expect(mockMessagingSend).toHaveBeenCalledTimes(4);
    const updateOps = batchOps.filter((op) => op.type === 'update');
    expect(updateOps).toHaveLength(2);
    const mirrorOps = batchOps.filter((op) => op.type === 'set');
    expect(mirrorOps).toHaveLength(2);
  });

  test('pending بلا paymentStatus: لا إرسال ولا أعلام ولا مرآة', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
      appointmentData: { status: 'pending' },
    });

    await handleAppointmentReminder(appt);

    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(batchOps).toHaveLength(0);
  });

  test('confirmed وغير مدفوع: يُرسل كالسلوك السابق (لا تغيير)', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
      appointmentData: { status: 'confirmed', paymentStatus: 'unpaid' },
    });

    await handleAppointmentReminder(appt);
    expect(mockMessagingSend).toHaveBeenCalledTimes(4);
  });

  test('العلم القديم المزدوج (alias التوافق) يمنع الإرسال', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m' },
      patientData: { fcmToken: 'p-m' },
      appointmentData: {
        doctorReminderSent: true,
        patientReminderSent: true,
      },
    });

    await handleAppointmentReminder(appt);
    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(batchOps).toHaveLength(0);
  });

  test('إعادة إرسال جزئية (F2): تشغيل أول web:error/mobile ok يضبط علم الجوال فقط بلا مرآة؛ تشغيل ثانٍ يعيد للويب فقط دون ازدواج للجوال ثم يكتب المرآة', async () => {
    const appt1 = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
    });

    mockMessagingSend.mockImplementation(async (m) => {
      if (m.token === 'd-w') {
        throw new Error('backend down');
      }
      return 'msg-ok';
    });

    await handleAppointmentReminder(appt1);

    // الجولة الأولى: الجوال نجح، الويب فشل فعلياً (error) → علم الجوال فقط، لا مرآة للطبيب
    const doctorUpdatesRound1 = batchOps.filter(
      (op) => op.type === 'update' && op.data.doctorReminderSentMobile !== undefined,
    );
    expect(doctorUpdatesRound1).toEqual([
      expect.objectContaining({ data: { doctorReminderSentMobile: true, doctorReminderEmailQueued: true } }),
    ]);
    const doctorMirrorsRound1 = batchOps.filter(
      (op) => op.type === 'set' && op.data.type === 'appointment_reminder_doctor',
    );
    expect(doctorMirrorsRound1).toHaveLength(0);

    // الجولة الثانية: مستند محدَّث يحمل علم الجوال المُسوّى
    mockMessagingSend.mockReset();
    mockMessagingSend.mockResolvedValue('msg-ok-2');
    batchOps = [];

    const appt2 = setupReminderTest({
      doctorData: { fcmToken: 'd-m', fcmTokenWeb: 'd-w' },
      patientData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' },
      appointmentData: { doctorReminderSentMobile: true, doctorReminderEmailQueued: true },
    });

    await handleAppointmentReminder(appt2);

    const doctorSendTokens = mockMessagingSend.mock.calls
      .filter((c) => c[0].data.type === 'appointment_reminder_doctor')
      .map((c) => c[0].token);
    expect(doctorSendTokens).toEqual(['d-w']); // الويب فقط — الجوال لم يُعَد إرساله

    const doctorUpdatesRound2 = batchOps.filter(
      (op) => op.type === 'update' && op.data.doctorReminderSentWeb !== undefined,
    );
    expect(doctorUpdatesRound2).toEqual([
      expect.objectContaining({ data: { doctorReminderSentWeb: true } }),
    ]);
    const doctorMirrorsRound2 = batchOps.filter(
      (op) => op.type === 'set' && op.data.type === 'appointment_reminder_doctor',
    );
    expect(doctorMirrorsRound2).toHaveLength(1);
  });

  test('نص تذكير المريض: بعد X دقيقة ديناميكية، بلا كلمة «غداً»', async () => {
    const appt = setupReminderTest({
      doctorData: { fcmToken: 'd-m' },
      patientData: { fcmToken: 'p-m' },
      appointmentData: {
        appointmentTimestamp: { toDate: () => new Date(Date.now() + 33 * 60000) },
      },
    });

    await handleAppointmentReminder(appt);

    const patientCall = mockMessagingSend.mock.calls.find(
      (c) => c[0].data.type === 'appointment_reminder_patient',
    );
    expect(patientCall[0].notification.body).toContain('بعد');
    expect(patientCall[0].notification.body).toContain('33 دقيقة');
    expect(patientCall[0].notification.body).not.toContain('غداً');

    const mirrorOp = batchOps.find(
      (op) => op.type === 'set' && op.data.type === 'appointment_reminder_patient',
    );
    expect(mirrorOp.data.body).not.toContain('غداً');
    expect(mirrorOp.data.body).toContain('33 دقيقة');
  });
});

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
