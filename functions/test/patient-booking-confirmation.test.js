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

let lastNotificationSet = null;
let lastMailSet = null;

function setupCollections({ userData }) {
  const doc = {
    id: 'pat-1',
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
    if (name === 'notifications') {
      const setFn = jest.fn(async () => {});
      lastNotificationSet = setFn;
      return { doc: jest.fn(() => ({ id: 'notif-1', set: setFn })) };
    }
    if (name === 'mail') {
      const setFn = jest.fn(async () => {});
      lastMailSet = setFn;
      return { doc: jest.fn(() => ({ id: 'mail-1', set: setFn })) };
    }
    throw new Error(`unexpected collection: ${name}`);
  });
}

describe('sendPatientBookingConfirmation — إشعار تأكيد حجز/دفع للمريض (N4)', () => {
  let sendPatientBookingConfirmation;

  beforeAll(() => {
    sendPatientBookingConfirmation = require('../index').sendPatientBookingConfirmation;
  });

  beforeEach(() => {
    mockMessagingSend.mockReset();
    addedLogDocs.length = 0;
    lastNotificationSet = null;
    mockMessagingSend.mockResolvedValue('msg-ok');
  });

  test('يكتب إشعاراً داخلياً ويُرسل push بعنوان ونوع صحيحين', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' } });

    await sendPatientBookingConfirmation('appt1', {
      patientId: 'pat-1',
      status: 'pending',
      doctorName: 'خالد',
      appointmentDate: { toDate: () => new Date('2026-09-20T10:00:00Z') },
      timeSlot: '10:00 AM',
    });

    expect(lastNotificationSet).not.toBeNull();
    const notificationCall = lastNotificationSet.mock.calls[0][0];
    expect(notificationCall.title).toBe('تم تأكيد حجزك ✅');
    expect(notificationCall.userId).toBe('pat-1');
    expect(notificationCall.type).toBe('appointment');
    expect(notificationCall.data).toEqual({ appointmentId: 'appt1' });

    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    const types = mockMessagingSend.mock.calls.map((c) => c[0].data.type);
    expect(types.every((t) => t === 'appointment_booked_patient')).toBe(true);
    const titles = mockMessagingSend.mock.calls.map((c) => c[0].notification.title);
    expect(titles[0]).toBe('تم تأكيد حجزك ✅');

    expect(
      addedLogDocs.some((l) => l.eventType === 'appointment_booked_patient' && l.status === 'success'),
    ).toBe(true);
  });

  test('موعد ملغى: لا إشعار داخلي ولا push', async () => {
    setupCollections({ userData: { fcmToken: 'p-m', fcmTokenWeb: 'p-w' } });

    await sendPatientBookingConfirmation('appt2', {
      patientId: 'pat-1',
      status: 'cancelled',
      doctorName: 'خالد',
      appointmentDate: { toDate: () => new Date() },
      timeSlot: '10:00 AM',
    });

    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(lastNotificationSet).toBeNull();
  });

  test('patientId مفقود: لا شيء يحدث', async () => {
    setupCollections({ userData: { fcmToken: 'p-m' } });

    await sendPatientBookingConfirmation('appt3', {
      status: 'pending',
      doctorName: 'خالد',
      appointmentDate: { toDate: () => new Date() },
      timeSlot: '10:00 AM',
    });

    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(lastNotificationSet).toBeNull();
  });

  test('بلا أي توكن FCM: يُنشأ الإشعار الداخلي ويُسجَّل partial_success دون فشل', async () => {
    setupCollections({ userData: {} });

    await expect(
      sendPatientBookingConfirmation('appt4', {
        patientId: 'pat-1',
        status: 'pending',
        doctorName: 'خالد',
        appointmentDate: { toDate: () => new Date() },
        timeSlot: '10:00 AM',
      }),
    ).resolves.toBeUndefined();

    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(lastNotificationSet).not.toBeNull();
    expect(
      addedLogDocs.some((l) => l.eventType === 'appointment_booked_patient' && l.status === 'partial_success'),
    ).toBe(true);
  });
});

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
