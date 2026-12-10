# خطة إصلاح انزياح تاريخ الموعد (+24h) وتدقيق منطق التأجيل — v2 (مدمجة مراجعة §15.3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**الهدف:** إصلاح السبب الجذري لانزياح تاريخ عرض الموعد يوماً كاملاً (+24h) عند حجز نفس-اليوم بعد 21:00 بتوقيت الرياض، وإغلاق فجوات منطق التأجيل (قاعدة "موعد لاحق"، تعارض خادمي، تحريك قفلي الطبيب والمريض، إعادة جدولة تذكير الجوال)، وإصلاح البيانات الحية المتأثرة — بلا ارتدادات (انظر سجل §15.3 أدناه: قيد النشر المدمج وترتيب الإصلاح بعد النشر).

**البنية:** العميل يرسل `date` كسلسلة ISO إلى `initiateFawaterkPayment`؛ الخادم يشتق `appointmentTimestamp` صحيحاً عبر `parseRiyadhDateTime` لكنه يخزّن `appointmentDate` من نص العميل غير الموثوق. الإصلاح بطبقتين: date-only بالعميل + اشتقاق خادمي من اللحظة الموثوقة، مع جعل trigger التأجيل يقارن `appointmentTimestamp` (لا النص متغير-النوع)، وإصلاح البيانات أخيراً بعد النشر.

**التقنيات:** Flutter/Dart (موبايل+ويب)، Cloud Functions (Node 18, europe-west1)، Firestore `elajtech`، Jest عبر `jest.config.standalone.js` (+ مجموعة emulator في `jest.config.js` للاختبار الخادمي للتعارض).

## الأدلة الحية (مثبتة — 2026-10-01)

مستند `appointments/XDVwjV0x7D1s68aPzSpY` (حجز 30/9 الساعة 22:30، حُجز 21:49):

```
createTime:            2026-09-30T18:49:55.695Z  (21:49:55 الرياض)
appointmentTimestamp:  2026-09-30T19:30:00Z      = 22:30 الرياض 30/9  ← صحيح (اللحظة الفعلية)
appointmentDate:       2026-09-30T21:49:32.125Z  = 00:49 الرياض 1/10  ← خطأ (لحظة الحجز + 3h)
```

- العرض = تاريخ من `appointmentDate` (عبر `parseRiyadhDate` +3h) + وقت من `timeSlot` النصي → "1/10 10:30 م".
- المواعيد الثلاثة لذات اليوم تحمل البصمة `appointmentDate ≈ بداية الطلب + 3h`؛ الحجزان الأسبق بقيا صحيحين بالمصادفة (+3h لم يعبر منتصف الليل).
- عرض المريض "تغيّر لاحقاً" = تحديث stream فقط؛ القيمة خاطئة منذ الإنشاء (`updateTime` 21:58 = webhook الدفع، لا يعدل التواريخ).

## السبب الجذري (طبقتان)

1. **المصدر (العميل):** `book_appointment_screen.dart:45` — `_selectedDate = DateTime.now()` بوقت اليوم؛ عند حجز "اليوم" دون ضغط التقويم تُرسل `"2026-09-30T21:49:32.xxx"` (المسلك الوحيد: `:219` → `appointments_provider.dart:173` → `appointment_repository_impl.dart:1238` — تحقق المراجعة أنه المسلك الوحيد والويب بنفس الشاشة).
2. **الدفاع المفقود (الخادم):** `functions/index.js:4232/4266` — `Timestamp.fromDate(new Date(date))` يفسر السلسلة بلا منطقة بتوقيت الخادم UTC. (`appointmentTimestamp` سليم لأن `parseRiyadhDateTime:4040` يقرأ y/m/d فقط ويبني `+03:00`.)

## فجوات التأجيل (طلب المالك: موعد لاحق + ضمن ساعات العمل + غير محجوز)

- **F-a:** قاعدة "لاحقاً" غير مفروضة (تأكيد نفس السلوت معطّل أصلاً في الزر `reschedule_appointment_sheet.dart:431-433` — الخطر هو سلوت مستقبلي أبكر من الأصلي).
- **F-b:** الخادم لا يفحص مجموعة `appointments` في `initiateFawaterkPayment` (أقفال فقط) → سلوت تحرر بتأجيل يمكن حجز مزدوج عبر الدفع.
- **F-c:** التأجيل لا يحرك قفلي الطبيب والمريض (`doctorId_ms` و`patient_uid_ms`) — القديم يبقى أبدياً والجديد بلا حماية.
- **F-d:** تذكير الجوال المحلي لا يُعاد جدولته بعد التأجيل.
- **F-e (مُصحَّح بعد المراجعة):** الخادم لا يقرأ `reminderSent` القديم إطلاقاً؛ الحماية الفعلية أن `saveAppointment` يكتب `.set(toJson())` **بلا merge** فتمحو أعلام القنوات الثمانية → تذكير الوقت الجديد يعمل. نضيف اختبار انحدار يثبت عدم استخدام merge حتى لا يكسرها أحد.
- **F-f:** أربع كتل تنسيق تاريخ خادمية تستخدم `getDate()` بتوقيت UTC: `3224-3235` (إشعار حجز الطبيب+بريد)، `3329-3340` (تأكيد المريض+بريد)، `3411-3422` (إشعار تأجيل الطبيب)، `3976-3987` (تواريخ بريد التذكير) → قد تطبع يوماً مجاوراً، وبعد تغيير التخزين ستصبح D-1 للجميع إن لم تُصلح معاً (P0-2).

## Global Constraints

- Firestore database `elajtech` (العميل `instanceFor(databaseId: 'elajtech')`، الخادم `database('elajtech')`).
- كل الأوقات تفسَّر الرياض UTC+3 (`parseRiyadhDate` ثابتة +3h).
- Jest للدوال: `jest.config.standalone.js` فقط (testMatch قائمة سماح — أي ملف جديد يُضاف)؛ بادئة `mock` إلزامية داخل مصانع `jest.mock`؛ رأس المحاكاة يُنسخ من `reminder-window.test.js:6-29` مع `require` داخل `beforeAll`. مجموعة emulator عبر `jest.config.js` لاختبارات `initiateFawaterkPayment`.
- `FieldValue.serverTimestamp()` في الخادم؛ مساعد الخادم يعيد `Date` لا Timestamp (بسبب المحاكاة المنزلية).
- نشر الويب حصراً `.\build_web.ps1`؛ الدوال مع `$env:FUNCTIONS_DISCOVERY_TIMEOUT="120"` + تحقق سجلات بعد النشر.
- **قيد النشر الحرج (P0-2/P0-3):** تغييرات الخادم (T2+T4) commit ونشر واحد؛ إصلاح البيانات `--apply` بعد التحقق من النشر فقط.
- `service-account.json` ميت — التحقق الحي عبر توكن جلسة firebase CLI.
- لا نلمس `firebase_backend/`.
- mocks المتأثرة بتوسيع العقد: `test/widget/screens/medical_records_screen_test.dart:132`، `test/widget/screens/booking_screen_test.dart:553`، `test/widget/features/appointments/reschedule_appointment_sheet_test.dart:45`، `test/integration/patient_appointments_actions_test.dart:46`، وتجديد `test/unit/providers/appointments_provider_test.mocks.dart` بـ `dart run build_runner build --delete-conflicting-outputs`.

---

### Task 1: مصدر العميل — `_selectedDate` date-only في شاشة الحجز

**Files:**
- Modify: `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart:45-46,219`
- Modify: `lib/features/patient/appointments/presentation/widgets/reschedule_appointment_sheet.dart:63`
- Test: `test/widget/screens/booking_screen_test.dart` (توسيع الـ fake القائم ليلتقط `date`)

**Interfaces:**
- Consumes: `DateUtils.dateOnly(DateTime)` من material (بدل static جديد في النموذج — قرار P2-4).
- Produces: لا شيء جديد.

- [ ] **Step 1: الاختبار الفاشل** — في `booking_screen_test.dart`: عدّل fake المستودع ليسجل وسيطة `date` في `initiateFawaterkPayment`، وأضف اختباراً: افتح شاشة الحجز اليوم، اختر سلوتاً (بدون ضغط التقويم)، اضغط الحجز → assert `capturedDate == DateTime(capturedDate.year, capturedDate.month, capturedDate.day)` (صفر وقت). (اتبع تسجيلات الـ fake القائمة في الملف.)
- [ ] **Step 2:** `flutter test test/widget/screens/booking_screen_test.dart` → FAIL (التاريخ يحمل وقت اليوم).
- [ ] **Step 3: التنفيذ** — سطر 45-46:

```dart
// كان DateTime.now() يحمل وقت اليوم فيتسرب إلى 'date' المرسلة للخادم
// فيفسرها UTC على الخادم وينزاح العرض يوماً (بلاغ 30/9/2026)
DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());
DateTime _focusedDay = DateUtils.dateOnly(DateTime.now());
```

وموضع الاستدعاء ~219: `date: DateUtils.dateOnly(_selectedDate),`، وورقة التأجيل سطر 63: `_selectedDate = DateUtils.dateOnly(now);`
- [ ] **Step 4:** PASS + `flutter analyze` نظيف.
- [ ] **Step 5:** `git commit -m "fix(booking): send date-only selected date to payment CF (root cause of +1 day)"`

### Task 2: الخادم — اشتقاق `appointmentDate` + فحص تعارض + إصلاح trigger التأجيل + التسمية الرياضية (commit/نشر واحد)

> **دمج إجباري (P0-1/P0-2):** كل تغييرات هذا القسم في commit واحد وتُنشر معاً — نشر الاشتقاق وحده يجعل كل الحجوزات تطبع D-1 في الإشعارات، ونشره دون إصلاح الـ trigger يطلق إشعارات "تم تأجيل" زائفة على كل إلغاء/إكمال.

**Files:**
- Modify: `functions/index.js`:
  - أ) helper `riyadhMidnightDate` (بعد `parseRiyadhDateTime` ~4088) — يعيد `Date`
  - ب) استبدال الخزانة في 4232 و4266 بـ `Timestamp.fromDate(riyadhMidnightDate(appointmentTimestamp))`
  - ج) فحص تعارض خادمي داخل `db.runTransaction` قبل فحص الأقفال (~4189)
  - د) `onAppointmentUpdated` (~3488-3505): المقارنة عبر millis لـ `appointmentTimestamp` + `timeSlot`، حذف `getSafeDateString`
  - هـ) helper `riyadhDateLabel(appointment)` واستبدال الكتل الأربع (3224-3235، 3329-3340، 3411-3422، 3976-3987)
  - و) إضافة `riyadhMidnightDate, riyadhDateLabel` إلى كتلة test-exports (قبل نهايتها — الكتلة عند ~5229-5297)
- Modify: `functions/jest.config.standalone.js` (testMatch)
- Test: `functions/test/riyadh-appointment-date.test.js` (جديد، بنمط رأس `reminder-window.test.js:6-29`، `require` داخل `beforeAll`)
- Test: `functions/test/doctor-booking-notifications.test.js` (إضافة حالة نص التاريخ)
- Test: `functions/test/fawaterak-payment.test.js` (حالتا تعارض — مجموعة emulator عبر `jest.config.js`)

**Interfaces:**
- Produces: `riyadhMidnightDate(instant: Date) → Date` (منتصف ليل الرياض كلحظة)، `riyadhDateLabel(appointment) → string` (DD/M/YYYY الرياض).

- [ ] **Step 1: الاختبار الفاشل** — `functions/test/riyadh-appointment-date.test.js` (انسخ رأس المحاكاة من `reminder-window.test.js` حرفياً — `FUNCTIONS_EMULATOR` وjest.mock المنزلي و`require('../index')` داخل `beforeAll`):

```js
describe('riyadhMidnightDate', () => {
  test('22:30 Riyadh instant → Riyadh midnight of same date', () => {
    expect(riyadhMidnightDate(new Date('2026-09-30T19:30:00.000Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });
  test('00:30 Riyadh (UTC prev-day) → same Riyadh date, not UTC date', () => {
    expect(riyadhMidnightDate(new Date('2026-09-29T21:30:00.000Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });
  test('15:34 Riyadh 30/9 → midnight 30/9 (قيمة مصححة بعد المراجعة)', () => {
    expect(riyadhMidnightDate(new Date('2026-09-30T12:34:56.789Z')).toISOString())
      .toBe('2026-09-29T21:00:00.000Z');
  });
});
describe('riyadhDateLabel', () => {
  test('Timestamp 19:30Z → 30/9/2026', () => {
    expect(riyadhDateLabel({ appointmentTimestamp: { toDate: () => new Date('2026-09-30T19:30:00Z') } }))
      .toBe('30/9/2026');
  });
  test('falls back to appointmentDate string without offset → components (لا منطقة الجهاز)', () => {
    expect(riyadhDateLabel({ appointmentDate: '2026-10-01T00:00:00.000' })).toBe('1/10/2026');
  });
  test('missing → empty', () => { expect(riyadhDateLabel({})).toBe(''); });
});
```

وحالة نص الحجز في `doctor-booking-notifications.test.js` بنمط `:77`: موعد `appointmentTimestamp=2026-09-30T19:30Z` → نص إشعار الطبيب يحوي `30/9/2026`.
- [ ] **Step 2:** `npx jest --config jest.config.standalone.js riyadh-appointment-date doctor-booking-notifications` → FAIL. أضف الملف الجديد إلى `testMatch`.
- [ ] **Step 3: التنفيذ:**

```js
/**
 * منتصف ليل الرياض (كـ Date) لتاريخ الرياض التقويمي للحظة معطاة.
 * يُشتق من اللحظة المحلَّلة الموثوقة (parseRiyadhDateTime) لا من نص العميل غير الموثوق
 * (كان العميل يرسل وقت-اليوم فيفسَّر UTC على الخادم فينزاح العرض يوماً — بلاغ 30/9/2026).
 */
function riyadhMidnightDate(instant) {
  const shifted = new Date(instant.getTime() + 3 * 60 * 60 * 1000);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const d = String(shifted.getUTCDate()).padStart(2, '0');
  return new Date(`${y}-${m}-${d}T00:00:00.000+03:00`);
}

/**
 * تاريخ الرياض DD/M/YYYY من اللحظة الموثوقة (appointmentTimestamp ثم appointmentDate بديلاً).
 * كانت الكتل تستخدم getDate() بتوقيت الخادم UTC فتطبع يوماً مجاوراً حول منتصف الليل.
 */
function riyadhDateLabel(appointment) {
  const src = appointment.appointmentTimestamp || appointment.appointmentDate;
  if (!src) return '';
  try {
    if (typeof src.toDate === 'function') {
      const shifted = new Date(src.toDate().getTime() + 3 * 60 * 60 * 1000);
      return `${shifted.getUTCDate()}/${shifted.getUTCMonth() + 1}/${shifted.getUTCFullYear()}`;
    }
    const s = String(src);
    // نص بلا منطقة = مكونات حرفية (مطابق لقراءة parseRiyadhDate بالعميل) — لا new Date بمنطقة الجهاز
    const datePart = /Z|[+]/.test(s)
      ? (() => { const d = new Date(s); const sh = new Date(d.getTime() + 3 * 60 * 60 * 1000); return `${sh.getUTCFullYear()}-${String(sh.getUTCMonth() + 1).padStart(2, '0')}-${String(sh.getUTCDate()).padStart(2, '0')}`; })()
      : s.substring(0, 10);
    const [y, m, d] = datePart.split('-').map((x) => parseInt(x, 10));
    if (!y || !m || !d) return '';
    return `${d}/${m}/${y}`;
  } catch (e) {
    return '';
  }
}
```

(الخزانة في الفرعين: `appointmentDate: admin.firestore.Timestamp.fromDate(riyadhMidnightDate(appointmentTimestamp)),`)

فحص التعارض داخل `db.runTransaction` قبل فحص slotRef:

```js
// فحص تعارض خادمي مع المواعيد الفعلية (كان الاعتماد على أقفال السلوتس فقط:
// سلوت تحرر بتأجيل مريض كان يمكن حجزه مزدوجاً عبر مسار الدفع).
// pending غير المدفوع لا يعيق — قفله المؤقت بـ expiresAt يُقرأ في نفس المعاملة.
const ACTIVE_STATUSES = ['confirmed', 'scheduled', 'calling', 'in_progress', 'ended_pending_confirmation'];
const conflictCheck = (field, value) =>
  transaction.get(
    db.collection('appointments')
      .where(field, '==', value)
      .where('appointmentTimestamp', '==', admin.firestore.Timestamp.fromDate(appointmentTimestamp))
  ).then((snap) => snap.docs.some((doc) => {
    const d = doc.data();
    return ACTIVE_STATUSES.includes(d.status) || (d.status === 'pending' && d.paymentStatus === 'paid');
  }));
const [doctorBusy, patientBusy] = await Promise.all([
  conflictCheck('doctorId', doctorId),
  conflictCheck('patientId', patientId),
]);
if (doctorBusy) throw new functions.https.HttpsError('already-exists', 'هذا الموعد محجوز بالفعل للطبيب');
if (patientBusy) throw new functions.https.HttpsError('already-exists', 'لديك موعد آخر محجوز بالفعل في نفس هذا الوقت');
```

(`ended_pending_confirmation` مضافة بقرار مراجعة الوكيل — موعد انتهت مكالمته وينتظر تأكيداً ما زال يحتل سلطته. فلاتر المساواة-المساواة لا تحتاج composite index.)

الـ trigger (~3488-3505) يستبدل `getSafeDateString` كله بـ:

```js
// 2. Rescheduled = اللحظة الفعلية أو نص الوقت تغيّر.
// (لا نقارن appointmentDate: نوعه/تمثيله يختلف بين كاتب الخادم Timestamp وكاتب العميل النصي
//  فتختلف المقارنة دائماً بعد توحيد التخزين، فيطلق كل إلغاء/إكمال إشعار "تم تأجيل" زائفاً)
const tsMillis = (v) => (v && typeof v.toMillis === 'function') ? v.toMillis() : (v ? new Date(v).getTime() : null);
const tsChanged = tsMillis(before.appointmentTimestamp) !== tsMillis(after.appointmentTimestamp);
if (tsChanged || before.timeSlot !== after.timeSlot) {
```

واستبدل الكتل الأربع بـ `const formattedDate = riyadhDateLabel(appointment);` (وأزل try/catch المكرر في كلٍّ منها).
- [ ] **Step 4:** jest standalone كامل → أخضر. ثم اختبارا التعارض في `fawaterak-payment.test.js` (نمط `functionsTest.wrap`): (1) `confirmed` بنفس `appointmentTimestamp` بلا قفل → `already-exists`؛ (2) `pending`/unpaid بقفل منتهٍ → الحجز يُقبل. شغّل مجموعة emulator (`npx jest fawaterak-payment`) — إن تعذر تشغيل المحاكي بيئياً سجّلها خطوة مالك في التقرير.
- [ ] **Step 5:** `git commit -m "fix(functions): derive appointmentDate from parsed instant, Riyadh-safe notification dates, timestamp-based reschedule trigger, server-side double-booking check"`

### Task 3: التأجيل — قاعدة "لاحقاً" + تحريك القفلين بمعاملة + إعادة جدولة التذكير المحلي (كل شيء عبر الـ provider)

> قرار المراجعة (P1-4): لا استدعاء لـ GetIt من الورقة؛ المنطق في `AppointmentsNotifier.rescheduleAppointment(updated, {DateTime? previousTimestamp})` فيستفيد المسار الموروث `patient_profile_screen.dart` تلقائياً ولا تنكسر الاختبارات بـ StateError (Error لا يلتقطه `on Exception`).

**Files:**
- Modify: `lib/features/appointments/domain/repositories/appointment_repository.dart` (+`moveSlotLock` للتوقيع المجرد)
- Modify: `lib/features/appointments/data/repositories/appointment_repository_impl.dart` (تنفيذ بمعاملة)
- Modify: `lib/shared/providers/appointments_provider.dart:209-236` (توقيع + قاعدة لاحقاً + قفل + إشعار محلي غير قاتل)
- Modify: `lib/features/patient/appointments/presentation/widgets/reschedule_appointment_sheet.dart:154-249` (فحص لاحقاً بلحظات مطلقة قبل `setState(_isConfirming)` + تمرير previousTimestamp)
- Modify: الـ fakes الأربعة (قائمة Global Constraints) + `dart run build_runner build --delete-conflicting-outputs`
- Test: `test/unit/repositories/appointment_repository_test.dart`، `test/unit/providers/appointments_provider_test.dart`، `test/widget/features/appointments/reschedule_appointment_sheet_test.dart` (حالات بالملف القائم — لا ملف جديد)

**Interfaces:**
- Produces: `moveSlotLock({required String doctorId, required String patientId, required String appointmentId, required DateTime fromTimestamp, required DateTime toTimestamp}) → Future<void>`؛ `rescheduleAppointment(AppointmentModel updated, {DateTime? previousTimestamp}) → Future<void>`.

- [ ] **Step 1: الاختبارات الفاشلة** —
  - مستودع (نمط `MockFirebaseFirestore` القائم في الملف 54-83، وstub لـ `runTransaction` أو `FakeFirebaseFirestore` إن متاح في pubspec): حذف `doctorId_oldMs` و`patient_patientId_oldMs` (احسب ms بـ `DateTime.utc(...).millisecondsSinceEpoch` — لا قيم حرفية)، وset كامل (بلا merge) للقفلين الجديدين بـ `{doctorId, patientId, appointmentId, timestamp, createdAt}` ونسخ `expiresAt` من القفل القديم إن وجد، ورفض `StateError('slot_taken')` إن كان القفل الجديد لغير هذا الموعد وغير منتهٍ.
  - provider: (1) `rescheduleAppointment` بلحظة جديدة ≤ previousTimestamp يرمي برسالة عربية «يجب اختيار موعد لاحق للموعد الأصلي»؛ (2) استدعاء `moveSlotLock` بعد نجاح الحفظ بمعاملات صحيحة؛ (3) **اختبار انحدار (P2-1):** `saveAppointment` يستدعي `set` **بلا** `SetOptions` (بلا merge) — إثبات محو أعلام التذكير.
  - sheet (بالملف القائم مع fake الـ provider و`_TestCallMonitoringService:25`): موعد أصلي بعد 7 أيام (لا ساعة التشغيل — P1-6)، سلوت أبكر متاح → يظهر «يجب اختيار موعد لاحق للموعد الأصلي» ولا استدعاء reschedule؛ سلوت لاحق → نجاح كما الحالة القائمة.
- [ ] **Step 2:** تشغيل → FAIL.
- [ ] **Step 3: التنفيذ** — المستودع:

```dart
@override
Future<void> moveSlotLock({
  required String doctorId,
  required String patientId,
  required String appointmentId,
  required DateTime fromTimestamp,
  required DateTime toTimestamp,
}) async {
  try {
    final oldId = '${doctorId}_${fromTimestamp.millisecondsSinceEpoch}';
    final newId = '${doctorId}_${toTimestamp.millisecondsSinceEpoch}';
    final oldPatientId = 'patient_${patientId}_${fromTimestamp.millisecondsSinceEpoch}';
    final newPatientId = 'patient_${patientId}_${toTimestamp.millisecondsSinceEpoch}';
    if (oldId == newId) return;
    final slots = _firestore.collection('appointment_slots');
    await _firestore.runTransaction((tx) async {
      final oldDoc = await tx.get(slots.doc(oldId));
      final newDoc = await tx.get(slots.doc(newId));
      if (newDoc.exists && newDoc.data()?['appointmentId'] != appointmentId) {
        final exp = newDoc.data()?['expiresAt'] as Timestamp?;
        if (exp == null || exp.toDate().isAfter(DateTime.now())) {
          throw StateError('slot_taken');
        }
      }
      // استبدال كامل بلا merge — merge:true يرث expiresAt قديماً فيُحجز السلوت مرتين
      final lock = <String, dynamic>{
        'doctorId': doctorId,
        'patientId': patientId,
        'appointmentId': appointmentId,
        'timestamp': Timestamp.fromDate(toTimestamp),
        'createdAt': FieldValue.serverTimestamp(),
      };
      final oldData = oldDoc.data();
      if (oldData?['expiresAt'] != null) lock['expiresAt'] = oldData!['expiresAt'];
      tx.set(slots.doc(newId), lock);
      tx.set(slots.doc(newPatientId), lock);
      if (oldDoc.exists) tx.delete(slots.doc(oldId));
      final oldPatientDoc = await tx.get(slots.doc(oldPatientId));
      if (oldPatientDoc.exists) tx.delete(slots.doc(oldPatientId));
    });
  } on Exception catch (e) {
    // غير قاتلة: التعارض يبقى محتمياً بفحص checkAppointmentConflict
    debugPrint('⚠️ [AppointmentRepository] moveSlotLock failed (non-fatal): $e');
  }
}
```

(الحذف بشرط الوجود لأن `tx.delete` لمستند غير موجود قد يُرفض قواعدياً — `resource.data` غير مقيَّم.) القواعد تسمح: `firestore.rules:128-131` (الحذف لصاحب patientId/doctorId).
- provider (بعد نجاح `saveAppointment`):

```dart
Future<void> rescheduleAppointment(
  AppointmentModel updatedAppointment, {
  DateTime? previousTimestamp,
}) async {
  // قاعدة المالك: التأجيل لموعد لاحق فقط (لحظات مطلقة — appointmentTimestamp قد يكون معطوباً بالسجلات القديمة)
  final riyadh = tz.getLocation('Asia/Riyadh');
  final newTs = tz.TZDateTime(riyadh, updatedAppointment.fullDateTime.year,
      updatedAppointment.fullDateTime.month, updatedAppointment.fullDateTime.day,
      updatedAppointment.fullDateTime.hour, updatedAppointment.fullDateTime.minute);
  final prevTs = previousTimestamp ?? updatedAppointment.appointmentTimestamp;
  if (prevTs != null && !newTs.isAfter(tz.TZDateTime.from(prevTs, riyadh))) {
    throw Exception('يجب اختيار موعد لاحق للموعد الأصلي');
  }
  ... // saveAppointment كما هو
  // بعد النجاح فقط (P1-2) — كلٌّ في try خاص لا يفشل تأجيلاً ناجحاً:
  if (previousTimestamp != null) {
    await _repository.moveSlotLock(
      doctorId: updatedAppointment.doctorId,
      patientId: updatedAppointment.patientId,
      appointmentId: updatedAppointment.id,
      fromTimestamp: previousTimestamp,
      toTimestamp: newTs,
    );
  }
  if (!kIsWeb) {
    try {
      final notif = NotificationService();
      // zonedSchedule يستبدل الإشعار بنفس id — لا حاجة لإلغاء صريح (P2-9)
      await notif.scheduleNotification(
        id: updatedAppointment.id.hashCode,
        title: 'تذكير بموعد',
        body: 'لديك موعد مع د. ${updatedAppointment.doctorName} في الساعة ${updatedAppointment.timeSlot}',
        scheduledDate: newTs.subtract(const Duration(minutes: 30)).toLocal(),
      );
    } on Exception catch (e) {
      debugPrint('⚠️ [AppointmentsProvider] local reminder reschedule skipped: $e');
    }
  }
}
```

(أزِل `copyWith(reminderSent: false)` المقترح سابقاً — غير مؤثر (P2-1)؛ المحو الفعلي يتم بـ set بلا merge والاختبار يثبته.) الورقة: الفحص **قبل** `setState(_isConfirming = true)` (P1-1 — والإلا علق الزر على العنصر الدائر) بلحظات مطلقة بنفس الصيغة، ثم `rescheduleAppointment(rescheduled, previousTimestamp: widget.appointment.appointmentTimestamp)`.
- الـ fakes الأربعة: override يرجع `Future.value()`؛ ثم `dart run build_runner build --delete-conflicting-outputs`.
- [ ] **Step 4:** `flutter test test/unit/repositories/appointment_repository_test.dart test/unit/providers/appointments_provider_test.dart test/widget/features/appointments/` + `flutter analyze` → أخضر.
- [ ] **Step 5:** `git commit -m "fix(reschedule): later-slot rule, transactional dual slot-lock move, local reminder reschedule — via provider"`

### Task 5: `toJson` يكتب `appointmentDate` date-only

**Files:**
- Modify: `lib/shared/models/appointment_model.dart:339`
- Test: `test/unit/shared/models/appointment_model_firestore_test.dart`

- [ ] **Step 1: الاختبار الفاشل** (اتبع مصنع النموذج الأدنى في الملف):

```dart
test('toJson writes appointmentDate date-only regardless of time-of-day', () {
  final apt = buildMinimalAppointment(appointmentDate: DateTime(2026, 9, 30, 21, 49));
  final json = apt.toJson();
  expect(json['appointmentDate'], '2026-09-30T00:00:00.000');
  expect(AppointmentModel.fromJson(json).appointmentDate, DateTime(2026, 9, 30));
});
```

- [ ] **Step 2:** FAIL. — [ ] **Step 3:** سطر 339: `'appointmentDate': DateTime(appointmentDate.year, appointmentDate.month, appointmentDate.day).toIso8601String(),`
- [ ] **Step 4:** PASS + `flutter test test/unit/shared/models/` + analyze.
- [ ] **Step 5:** `git commit -m "fix(model): persist appointmentDate as date-only ISO"`

### Task 7: البوابات + النشر الحي والتحقق

- [ ] **Step 1:** بوابات §15: `clean-code-guard` ثم `test-guard` (analyze + flutter test كامل + jest standalone كامل + `node --check functions/index.js`).
- [ ] **Step 2:** نشر الدوال (`FUNCTIONS_DISCOVERY_TIMEOUT=120`) + تحقق سجلات `initiateFawaterkPayment`/`checkAppointmentReminders`/`onAppointmentUpdated` (بلا أخطاء cold-start).
- [ ] **Step 3:** نشر الويب `.\build_web.ps1` والتحقق من النسخة الحية.
- [ ] **Step 4:** dry-run سكربت الإصلاح (T6 Step 1) — للمراقبة المبكرة فقط (P1-8.3: أي إلغاء/إكمال على مستند معطوب قبل الإصلاح ينقل العطب إلى `appointmentTimestamp`).

### Task 6: إصلاح البيانات الحية (بعد نشر الدوال والتحقق — P0-3)

**Files:**
- Create: `scripts/repair_appointment_date.js` (نمط مصادقة `scripts/notif_diag.js`)

**معيار الإصلاح الآمن (P1-8):** لكل مستند: يُصلَّح فقط إن تحقق **شرطان معاً**:
1. `appointmentTimestamp` يطابق `timeSlot` تماماً: `parseRiyadhDateTime(riyadhDate(ts), timeSlot).getTime() === ts.toMillis()`
2. تاريخ الرياض لـ `appointmentDate` ≠ تاريخ الرياض لـ `appointmentTimestamp`
غير المطابق يُعلَّم `MANUAL` ولا يُكتب أبداً. (المستندات القديمة التي فيها `appointmentDate≈createdAt` بتاريخ مختلف تُدرج في جدول المراجعة وتُصلح — عرضها خاطئ حالياً.)

- [ ] **Step 1:** dry-run: `node scripts/repair_appointment_date.js` → جدول `id | القديم | الجديد | timeSlot | الحكم`. راجع يدوياً.
- [ ] **Step 2:** `--apply` بشرط حرفي في السكربت: ارفض التنفيذ إن لم يحوِ الـ URL `updateMask.fieldPaths`:

```
PATCH …/appointments/{id}?updateMask.fieldPaths=appointmentDate&currentDocument.exists=true
{"fields":{"appointmentDate":{"timestampValue":"2026-09-29T21:00:00Z"}}}
```

(بلا updateMask يستبدل REST المستند كله.)
- [ ] **Step 3:** تحقق: أعد dry-run → صفر صفوف (P2-8 — لا ملف مؤقت).
- [ ] **Step 4:** `git commit -m "chore(data): repair script + live fix for shifted appointmentDate values"`

### DEFERRED (توثيق فقط)

- `_parseAppointmentTimestamp` يعيد `toDate()` بمنطقة الجهاز (يختلف عن الرياض لمن خارج UTC+3).
- مستند بريد التذكير بمعرف ثابت `${appointmentId}_${eventType}`: بعد تأجيل موعد أُرسل تذكيره لا يطلق `onCreate` مجدداً → لا بريد للوقت الجديد (P2-2 — اجعل المعرف يتضمن `toMillis()` في مهمة مستقلة).
- مسار التأجيل القديم `patient_profile_screen.dart` يستفيد من قاعدة الـ provider الجديدة تلقائياً لكنه بلا UI الورقة.
- توحيد نوع حقل `appointmentDate` (Timestamp vs string) بين مسارات الكتابة.
- `DateTime.now()` على جهاز خارج UTC+3 يجعل "اليوم" محلياً يختلف عن اليوم الرياضي بين 00:00-01:00 (P2-6).
- `orderBy('appointmentDate')` على نوعين مختلطين يرتب حسب النوع أولاً (`appointment_repository_impl.dart:951`، `admin_repository_impl.dart:523`) (P2-6).
- فحص التعارض الخادمي بمساواة دقيقة لا يلتقط تداخل مدد مختلفة (P2-7).
- `String.hashCode` لid الإشعار المحلي ثابت عملياً على VM لكنه غير مضمون توثيقاً (P2-9).

## «سجل دمج مراجعتي §15.3» — 2026-10-01

**الحكم: APPROVE-WITH-FIXES.** التشخيص مؤكد (الجدول: المسلك الوحيد للإرسال ✓، سطور الخادم ✓، قيم الحالة ✓، تساوي ms بين TZDateTime و getTime ✓، استبعاد pending/unpaid آمن ✓). الملاحظات وحكمها:

| # | الخلاصة | الحكم |
|---|---|---|
| P0-1 | trigger `onAppointmentUpdated` يقارن `appointmentDate` متغير-النوع؛ بعد توحيد التخزين كل إلغاء/إكمال يطلق «تم تأجيل» زائفاً | **مقبول — Task 2(د)** مقارنة millis+timeSlot وحذف getSafeDateString، واختبارات 3 حالات |
| P0-2 | كتل تنسيق تاريخ أربع لا اثنتين (3226/3331 أيضاً)؛ بعد التغيير تطبع D-1 للجميع | **مقبول — دمج T4 في T2** بنشر واحد + حالة نص الحجز |
| P0-3 | `--apply` قبل النشر يطلق إشعارات تأجيل خاطئة بنص خاطئ | **مقبول — T6 بعد T7** بشرط صريح |
| P1-1 | الفحص بعد `setState(_isConfirming)` يعلق الزر؛ والمقارنة بالمكونات تخطئ لوثيقة معطوبة | **مقبول** — قبل setState بلحظات مطلقة (ts ?? fallback)؛ تعديل F-a: تأكيد نفس السلوت معطل أصلاً بالزر |
| P1-2 | تحريك القفل/الإشعار قبل الحفظ قد يفشلان تأجيلاً ناجحاً | **مقبول** — بعد النجاح، try غير قاتل لكلٍّ |
| P1-3 | `moveSlotLock` يهمل قفل المريض، وmerge يرث expiresAt قديماً | **مقبول** — معاملة تحرك القفلين واستبدال كامل ونسخ expiresAt، وبشرط الوجود للحذف |
| P1-4 | توسيع العقد يكسر 4 fakes + mocks؛ استدعاء GetIt من الورقة يرمي StateError غير الملتقط | **مقبول («الأفضل»)** — المنطق بالـ provider + تحديث fakes + build_runner |
| P1-5 | إعادة الجدولة المحلية تكسر اختبار الورقة القائم (MissingPluginException) | **مقبول** — try غير قاتل بالـ provider يجعل الحالة القائمة تمر |
| P1-6 | قيمة متوقعة خاطئة في اختباري (12:34Z→29/9T21:00Z)، غياب رأس المحاكاة، مسار test-exports 5229-5297، نمط mock المستودع، ms حرفية خاطئة، اعتماد widget test على ساعة التشغيل | **مقبول كاملاً** — صُححت الأكواد أعلاه |
| P1-7 | فحص التعارض بلا اختبار | **مقبول** — حالتان بنمط emulator + تشغيلها في T7 (مع بديل «خطوة مالك» إن تعذر المحاكي بيئياً) |
| P1-8 | معيار الإصلاح يتطلب مطابقة ts↔timeSlot؛ updateMask الصحيح؛ dry-run فوري | **مقبول كاملاً** |
| P2-1 | ادعاء F-e بالعلق القديم خطأ — الحماية هي set بلا merge | **مقبول** — نص F-e صُحح؛ copyWith أُسقط؛ اختبار انحدار set-بلا-merge |
| P2-2 | معرف مستند بريد التذكير الثابت يمنع بريد التأجيل الثاني | **مؤجل** (DEFERRED) |
| P2-3 | new Date لنص بلا منطقة يعتمد منطقة الجهاز | **مقبول** — substring(0,10) للمكونات |
| P2-4 | استخدم DateUtils.dateOnly بدل static جديد | **مقبول** |
| P2-5 | T5 منخفض القيمة لكنه غير ضار | **أبقيه** |
| P2-6/P2-7/P2-8/P2-9 | توثيق/تحسينات | **مقبولة** (DEFERRED/داخل المهام) |

**ترتيب التنفيذ المعتمد:** T1 → T2(+2b+4 مدمجة، commit/نشر واحد) → T3 → T5 → T7 (بوابات+نشر) → T6 (--apply بعد التحقق) → التقرير.
