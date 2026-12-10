/**
 * اختبارات اشتقاق تاريخ الرياض:
 * - riyadhMidnightDate: منتصف ليل الرياض للحظة الموثوقة (جذر بلاغ انزياح +24h — 30/9/2026)
 * - riyadhDateLabel: نص DD/M/YYYY بتوقيت الرياض لإشعارات الخادم (كانت getDate() بتوقيت UTC)
 */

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

describe('riyadhMidnightDate — منتصف ليل الرياض للحظة معطاة', () => {
  let riyadhMidnightDate;

  beforeAll(() => {
    riyadhMidnightDate = require('../index').riyadhMidnightDate;
  });

  test('لحظة 22:30 الرياض → منتصف ليل نفس التاريخ الرياضي', () => {
    // 2026-09-30T19:30Z = 22:30 الرياض 30/9 → منتصف ليل 30/9 = 2026-09-29T21:00Z
    expect(riyadhMidnightDate(new Date('2026-09-30T19:30:00.000Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });

  test('لحظة 00:30 الرياض (اليوم UTC سابق) → تاريخ الرياض لا تاريخ UTC', () => {
    // 2026-09-29T21:30Z = 00:30 الرياض 30/9 → منتصف ليل 30/9
    expect(riyadhMidnightDate(new Date('2026-09-29T21:30:00.000Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });

  test('الدقائق والثواني والملّي ثواني تُصفَّر (15:34:56.789Z الرياض 30/9 → منتصف ليل 30/9)', () => {
    // القيمة المتوقعة 2026-09-29T21:00Z — صححها المراجعة §15.3 (P1-6) عن 30T21:00Z الخاطئة
    expect(riyadhMidnightDate(new Date('2026-09-30T12:34:56.789Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });
});

describe('riyadhDateLabel — نص تاريخ الرياض لإشعارات الخادم', () => {
  let riyadhDateLabel;

  beforeAll(() => {
    riyadhDateLabel = require('../index').riyadhDateLabel;
  });

  test('Timestamp 19:30Z → 30/9/2026 (كان getDate() على UTC يطبع 30/9 هنا و29/9 حول منتصف الليل)', () => {
    expect(riyadhDateLabel({
      appointmentTimestamp: { toDate: () => new Date('2026-09-30T19:30:00Z') },
    })).toBe('30/9/2026');
  });

  test('منتصف ليل الرياض المخزن 21:00Z → 30/9/2026 (بعد تغيير التخزين — لا D-1)', () => {
    expect(riyadhDateLabel({
      appointmentTimestamp: { toDate: () => new Date('2026-09-29T21:00:00Z') },
    })).toBe('30/9/2026');
  });

  test('السقوط إلى appointmentDate النصي بلا منطقة → مكونات حرفية لا منطقة الجهاز', () => {
    expect(riyadhDateLabel({ appointmentDate: '2026-10-01T00:00:00.000' })).toBe('1/10/2026');
  });

  test('نص بمنطقة Z → تحويل رياضي', () => {
    // 2026-09-29T21:00Z = 00:00 الرياض 30/9 → 30/9/2026
    expect(riyadhDateLabel({ appointmentDate: '2026-09-29T21:00:00Z' })).toBe('30/9/2026');
  });

  test('حقول ناقصة → نص فارغ', () => {
    expect(riyadhDateLabel({})).toBe('');
  });
});

describe('appointmentRescheduleDetected — كشف الانتقال الحقيقي (P0-1)', () => {
  let appointmentRescheduleDetected;

  beforeAll(() => {
    appointmentRescheduleDetected = require('../index').appointmentRescheduleDetected;
  });

  test('تغيّر نوع appointmentDate فقط (Timestamp → نص) مع ثبات اللحظة: لا إشعار تأجيل', () => {
    const before = {
      appointmentTimestamp: { toMillis: () => 1790784600000 },
      appointmentDate: { toMillis: () => 1790702400000 }, // تمثيل Timestamp القديم
      timeSlot: '10:30 م',
    };
    const after = {
      appointmentTimestamp: { toMillis: () => 1790784600000 },
      appointmentDate: '2026-09-30T00:00:00.000', // كاتب العميل النصي — نفس اليوم
      timeSlot: '10:30 م',
    };
    expect(appointmentRescheduleDetected(before, after)).toBe(false);
  });

  test('تغيّر اللحظة الفعلية: إشعار تأجيل', () => {
    const before = { appointmentTimestamp: { toMillis: () => 1790784600000 }, timeSlot: '10:30 م' };
    const after = { appointmentTimestamp: { toMillis: () => 1790871000000 }, timeSlot: '10:30 م' };
    expect(appointmentRescheduleDetected(before, after)).toBe(true);
  });

  test('تغيّر نص الوقت فقط: إشعار تأجيل', () => {
    const ts = { toMillis: () => 1790784600000 };
    const before = { appointmentTimestamp: ts, timeSlot: '10:30 م' };
    const after = { appointmentTimestamp: ts, timeSlot: '11:00 م' };
    expect(appointmentRescheduleDetected(before, after)).toBe(true);
  });

  test('أعلام قديمة بلا appointmentTimestamp: يسقط إلى appointmentDate بلا انهيار', () => {
    const before = { appointmentDate: '2026-02-26T00:00:00.000', timeSlot: '01:00 م' };
    const after = { appointmentDate: '2026-03-25T00:00:00.000', timeSlot: '01:00 م' };
    expect(appointmentRescheduleDetected(before, after)).toBe(true);
  });
});

describe('parseRiyadhDateTime — دعم المناطق الزمنية الديناميكية', () => {
  let parseRiyadhDateTime;

  beforeAll(() => {
    parseRiyadhDateTime = require('../index').parseRiyadhDateTime;
  });

  test('الافتراضي بدون تمرير منطقة زمنية يستخدم Asia/Riyadh (+03:00)', () => {
    expect(parseRiyadhDateTime('2026-11-14', '03:30 م').toISOString())
      .toBe('2026-11-14T12:30:00.000Z');
  });

  test('تمرير Africa/Cairo (+02:00 شتاءً) يحول 03:30 م إلى 13:30Z', () => {
    expect(parseRiyadhDateTime('2026-11-14', '03:30 م', 'Africa/Cairo').toISOString())
      .toBe('2026-11-14T13:30:00.000Z');
  });

  test('تمرير Europe/London (+00:00 شتاءً) يحول 03:30 م إلى 15:30Z', () => {
    expect(parseRiyadhDateTime('2026-11-14', '03:30 م', 'Europe/London').toISOString())
      .toBe('2026-11-14T15:30:00.000Z');
  });
});
