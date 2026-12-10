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
let lastMailSet = null;

function setupCollections({ userData }) {
  const doc = {
    id: 'doc-1',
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

  test('نص حجز الطبيب يحمل تاريخ الرياض 30/9/2026 للّحظة 19:30Z (لا getDate بتوقيت الخادم)', async () => {
    setupCollections({ userData: { fcmToken: 'd-tok-m', fcmTokenWeb: 'd-tok-w' } });

    await sendDoctorAppointmentNotification('appt-riyadh', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      // التخزين الجديد: منتصف ليل الرياض كـ Timestamp + اللحظة الفعلية
      appointmentDate: { toDate: () => new Date('2026-09-29T21:00:00Z') },
      appointmentTimestamp: { toDate: () => new Date('2026-09-30T19:30:00Z') },
      timeSlot: '10:30 م',
    });

    const bodies = mockMessagingSend.mock.calls.map((c) => c[0].notification.body);
    expect(bodies.length).toBe(2);
    expect(bodies.every((b) => b.includes('30/9/2026'))).toBe(true);
  });

  test('إشعار التأجيل يسقط إلى appointmentDate النصي بلا منطقة بمكوناته الحرفية', async () => {
    setupCollections({ userData: { fcmToken: 'd-tok-m', fcmTokenWeb: 'd-tok-w' } });

    await sendDoctorRescheduleNotification('appt-str', {
      doctorId: 'doc-1',
      patientName: 'أحمد',
      appointmentDate: '2026-10-01T00:00:00.000',
      timeSlot: '10:30 م',
    });

    const bodies = mockMessagingSend.mock.calls.map((c) => c[0].notification.body);
    expect(bodies.every((b) => b.includes('1/10/2026'))).toBe(true);
  });
});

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
