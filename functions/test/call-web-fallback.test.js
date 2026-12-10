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

  // انعزال القنوات (مراجعة الفرع 2026-09-26): توكن جوال حاضر لكنه ميت لا يجوز
  // أن يُسقط قناة الويب — عقد sendToUser: «فشل قناة لا يمنع القناة الأخرى».
  test('فشل إرسال الجوال (توكن ميت) لا يمنع قناة الويب — الفائتة', async () => {
    setUserDoc('both-tokens', { fcmToken: 'tok-dead', fcmTokenWeb: 'tok-web' });
    mockMessagingSend.mockImplementation((message) => {
      if (message.token === 'tok-dead') {
        return Promise.reject(Object.assign(new Error('dead'), { code: 'messaging/registration-token-not-registered' }));
      }
      return Promise.resolve('msg-id');
    });
    await sendMissedCallNotification({
      appointmentId: 'appt4',
      appointment: { patientId: 'both-tokens', doctorName: 'د. أحمد' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(2); // الجوال فشل + الويب وصل
    const webSend = mockMessagingSend.mock.calls.map((c) => c[0]).find((m) => m.token === 'tok-web');
    expect(webSend.data.type).toBe('missed_call');
  });

  test('فشل إرسال الجوال (توكن ميت) لا يمنع قناة الويب — الرفض', async () => {
    setUserDoc('doc-both-tokens', { fcmToken: 'tok-dead', fcmTokenWeb: 'tok-web' });
    mockMessagingSend.mockImplementation((message) => {
      if (message.token === 'tok-dead') {
        return Promise.reject(Object.assign(new Error('dead'), { code: 'messaging/registration-token-not-registered' }));
      }
      return Promise.resolve('msg-id');
    });
    await sendCallDeclinedNotification({
      appointmentId: 'appt5',
      appointment: { doctorId: 'doc-both-tokens', patientName: 'أحمد', doctorName: 'د. أحمد' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(2); // الجوال فشل + الويب وصل
    const webSend = mockMessagingSend.mock.calls.map((c) => c[0]).find((m) => m.token === 'tok-web');
    expect(webSend.data.type).toBe('call_declined');
  });
});
