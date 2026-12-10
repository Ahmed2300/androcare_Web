// يلغي تخطي الإرسال في shouldSkipPushNotifications (jest يضبط NODE_ENV='test'
// وقد يحمل FUNCTIONS_EMULATOR='true' من ملف سابق في نفس العملية المتسلسلة) —
// ويُستعاد بعد انتهاء الملف. NODE_ENV يبقى 'test' فتُسجَّل كتلة تصدير الاختبارات.
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
const ORIGINAL_NODE_ENV = process.env.NODE_ENV;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
  process.env.NODE_ENV = ORIGINAL_NODE_ENV;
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

let lastMailSet = null;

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
      return { add: jest.fn(async (d) => addedLogDocs.push(d)) };
    }
    if (name === 'notifications') {
      return { doc: jest.fn(() => ({ id: 'n1', set: jest.fn(async () => {}) })) };
    }
    if (name === 'mail') {
      const setFn = jest.fn(async () => {});
      lastMailSet = setFn;
      return { doc: jest.fn(() => ({ id: 'mail-1', set: setFn })) };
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
    // shouldSkipPushNotifications() (index.js) يتخطى الإرسال إن كان NODE_ENV === 'test' —
    // بصرف النظر عن FUNCTIONS_EMULATOR. الوحدة مُحمَّلة الآن (كتلة module.exports
    // نُفِّذت والقيمة أعلاه مأخوذة)، فتغييره هنا آمن ولا يمنع التصدير أعلاه؛
    // يُستعاد في afterAll قبل تحميل أي ملف اختبار لاحق لنفس عملية --runInBand.
    process.env.NODE_ENV = 'test-live-push';
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastMailSet = null;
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

    await require('../index').sendMedicalRecordNotification('pat-1', 'doc-1', 'وصفة طبية', 'rec-1', 'prescription');

    expect(lastMailSet).not.toBeNull();
    const mailDoc = lastMailSet.mock.calls[0][0];
    expect(mailDoc.to).toBe('pat@example.com');
    expect(mailDoc.message.subject).toContain('سجل طبي');
    expect(mailDoc.meta).toMatchObject({ eventType: 'medical_record', userId: 'pat-1', recordId: 'rec-1', recordType: 'وصفة طبية' });
    process.env.NODE_ENV = 'test';
  });
});
