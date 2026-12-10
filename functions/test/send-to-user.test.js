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
      return { doc: jest.fn(() => ({ get: jest.fn(async () => doc) })) };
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
    // التنظيف النظيف: الطابع الزمني اليتيم يُحذف مع التوكن (تشخيص 2026-09-26)
    expect(deletedFieldUpdates[0]).toEqual(
        expect.objectContaining({fcmTokenWebUpdatedAt: '__FIELD_DELETED__'}),);
  });

  test('يرجع no_user لمستخدم غير موجود ولا يرسل', async () => {
    setUserDoc('u4', null);
    const res = await sendToUser('u4', { title: 'عنوان', body: 'نص' });
    expect(mockMessagingSend).not.toHaveBeenCalled();
    expect(res.mobile).toBe('no_user');
    expect(res.web).toBe('no_user');
  });

  test('يمرر صوت أندرويد وكتلة apns عند تمريرهما (سلوك sendMedicalRecordNotification)', async () => {
    setUserDoc('u6', { fcmToken: 'tok-m2', fcmTokenWeb: 'tok-w2' });
    mockMessagingSend.mockResolvedValue('msg-id');
    await sendToUser('u6', {
      title: 'سجل طبي جديد',
      body: 'تمت إضافة prescription جديد لملفك',
      androidChannel: 'high_importance_channel',
      androidSound: 'default',
      apns: { payload: { aps: { sound: 'default' } } },
      data: { type: 'prescription_created', recordId: 'rec1' },
    });
    expect(mockMessagingSend).toHaveBeenCalledTimes(2);
    for (const call of mockMessagingSend.mock.calls) {
      expect(call[0].android.notification.channelId).toBe('high_importance_channel');
      expect(call[0].android.notification.sound).toBe('default');
      expect(call[0].apns.payload.aps.sound).toBe('default');
    }
  });

  test('لا يرمي عند فشل إرسال عادي ويسجل error', async () => {
    setUserDoc('u5', { fcmToken: 'tok-x' });
    mockMessagingSend.mockRejectedValue(new Error('backend down'));
    const res = await sendToUser('u5', { title: 'عنوان', body: 'نص' });
    expect(res.mobile).toBe('error');
  });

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
});
