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
