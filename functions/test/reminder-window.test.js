/**
 * اختبارات computeReminderWindow (N7) — نافذة 28–36 دقيقة تحمل تأخير pubsub
 * حتى ±3 دقائق بلا فجوة بين تشغيلين متتاليين كل 5 دقائق.
 */

// يلغي تخطي الإرسال في shouldSkipPushNotifications (لا يؤثر هنا فعلياً لأن
// الدالة نقية بلا FCM، لكن نحافظ على نفس نمط الملفات الشقيقة للاتساق).
const ORIGINAL_FUNCTIONS_EMULATOR = process.env.FUNCTIONS_EMULATOR;
process.env.FUNCTIONS_EMULATOR = 'false';
afterAll(() => {
  process.env.FUNCTIONS_EMULATOR = ORIGINAL_FUNCTIONS_EMULATOR;
});

jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  app: jest.fn(() => ({ name: '[DEFAULT]' })),
  messaging: jest.fn(() => ({ send: jest.fn() })),
  firestore: {
    Timestamp: { fromDate: (d) => d, fromMillis: (m) => m },
    FieldValue: { delete: () => '__FIELD_DELETED__', serverTimestamp: () => '__SERVER_TS__' },
  },
}));

const mockDb = { collection: jest.fn(), batch: jest.fn(), _settings: { databaseId: 'elajtech' } };

jest.mock('firebase-admin/firestore', () => ({
  getFirestore: jest.fn(() => mockDb),
}));

describe('computeReminderWindow — نافذة تذكير المواعيد', () => {
  let computeReminderWindow;

  beforeAll(() => {
    computeReminderWindow = require('../index').computeReminderWindow;
  });

  const isInsideWindow = (now, offsetMinutes) => {
    const { start, end } = computeReminderWindow(now);
    const target = new Date(now.getTime() + offsetMinutes * 60000);
    return target.getTime() >= start.getTime() && target.getTime() <= end.getTime();
  };

  test('now+30 داخل النافذة', () => {
    expect(isInsideWindow(new Date(), 30)).toBe(true);
  });

  test('now+33 داخل النافذة (عيّنة الفجوة القديمة الفائتة)', () => {
    expect(isInsideWindow(new Date(), 33)).toBe(true);
  });

  test('now+36 داخل النافذة (الحد الأعلى شامل)', () => {
    expect(isInsideWindow(new Date(), 36)).toBe(true);
  });

  test('now+27 خارج النافذة', () => {
    expect(isInsideWindow(new Date(), 27)).toBe(false);
  });

  test('now+37 خارج النافذة', () => {
    expect(isInsideWindow(new Date(), 37)).toBe(false);
  });

  test('خاصية التغطية عبر التشغيلات: نافذتان بفارق 5 دقائق تغطيان كل طور 0..4 من موعد', () => {
    const now = new Date('2026-09-20T10:00:00.000Z');
    const runOne = now;
    const runTwo = new Date(now.getTime() + 5 * 60000);

    for (let t = 0; t <= 4; t++) {
      // موعد يقع عند now+t دقيقة من التشغيل الأول — لحظة تذكيره الحقيقية هي
      // appointmentTime نفسه؛ نتحقق أن أحد التشغيلين يلتقط appointmentTime
      // ضمن نافذته حين تكون appointmentTime بعد ~30 دقيقة من أحد التشغيلين.
      const appointmentTime = new Date(runOne.getTime() + (30 + t) * 60000);

      const windowOne = computeReminderWindow(runOne);
      const windowTwo = computeReminderWindow(runTwo);

      const coveredByOne =
        appointmentTime.getTime() >= windowOne.start.getTime() &&
        appointmentTime.getTime() <= windowOne.end.getTime();
      const coveredByTwo =
        appointmentTime.getTime() >= windowTwo.start.getTime() &&
        appointmentTime.getTime() <= windowTwo.end.getTime();

      expect(coveredByOne || coveredByTwo).toBe(true);
    }
  });
});
