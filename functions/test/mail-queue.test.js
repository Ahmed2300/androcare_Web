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
