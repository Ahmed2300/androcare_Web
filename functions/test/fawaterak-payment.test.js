/**
 * Fawaterak Payment Integration Tests
 * 
 * File: functions/test/fawaterak-payment.test.js
 */

process.env.NODE_ENV = 'test';
process.env.FUNCTIONS_EMULATOR = 'true';
process.env.FAWATERAK_API_KEY = 'test_fawaterak_api_key_12345';
process.env.FAWATERAK_VENDOR_KEY = 'test_fawaterak_vendor_key_67890';

const { admin, db, createMockContext, functionsTest } = require('./setup');
const { createDoctorFixture, createPatientFixture } = require('./fixtures');
const { parseRiyadhDateTime, initiateFawaterkPayment, fawaterkWebhook } = require('../index');

describe('Fawaterak Payment Gateway Integration Tests', () => {
  let originalFetch;

  beforeAll(() => {
    originalFetch = global.fetch;
  });

  afterAll(() => {
    global.fetch = originalFetch;
  });

  beforeEach(() => {
    global.fetch = jest.fn((url, options) => {
      if (url && (url.toString().includes('localhost:8080') || url.toString().includes('127.0.0.1:8080'))) {
        return originalFetch(url, options);
      }
      return Promise.resolve({
        ok: true,
        json: async () => ({
          status: 'success',
          data: {
            invoice_id: 987654,
            invoice_key: 'test_invoice_key_xyz',
            payment_url: 'https://staging.fawaterk.com/invoice/987654'
          }
        })
      });
    });
  });

  afterEach(() => {
    global.fetch = originalFetch;
  });

  describe('1. Timezone Parsing Utility (parseRiyadhDateTime)', () => {
    test('should correctly parse 12-hour AM format (Arabic)', () => {
      const dateStr = '2026-06-10T00:00:00.000Z';
      const timeSlotStr = '11:30 ص';
      const parsedDate = parseRiyadhDateTime(dateStr, timeSlotStr);

      // Riyadh offset is +03:00, so 11:30 in Riyadh is 08:30 UTC
      expect(parsedDate.getUTCHours()).toBe(8);
      expect(parsedDate.getUTCMinutes()).toBe(30);
      expect(parsedDate.getUTCFullYear()).toBe(2026);
      expect(parsedDate.getUTCMonth()).toBe(5); // June is index 5
      expect(parsedDate.getUTCDate()).toBe(10);
    });

    test('should correctly parse 12-hour PM format (English)', () => {
      const dateStr = '2026-06-10';
      const timeSlotStr = '02:15 PM';
      const parsedDate = parseRiyadhDateTime(dateStr, timeSlotStr);

      // 02:15 PM in Riyadh is 14:15 local time -> 11:15 UTC
      expect(parsedDate.getUTCHours()).toBe(11);
      expect(parsedDate.getUTCMinutes()).toBe(15);
    });

    test('should correctly parse 24-hour format', () => {
      const dateStr = '2026-06-10';
      const timeSlotStr = '18:45';
      const parsedDate = parseRiyadhDateTime(dateStr, timeSlotStr);

      // 18:45 in Riyadh is 15:45 UTC
      expect(parsedDate.getUTCHours()).toBe(15);
      expect(parsedDate.getUTCMinutes()).toBe(45);
    });
  });

  describe('2. initiateFawaterkPayment Cloud Function', () => {
    test('should fail if unauthenticated', async () => {
      const context = { auth: null };
      await expect(
        functionsTest.wrap(initiateFawaterkPayment)({
          doctorId: 'doctor_123',
          date: '2026-06-10T00:00:00.000Z',
          timeSlot: '11:00 ص',
        }, context)
      ).rejects.toThrow('المستخدم غير مصرح له');
    });

    test('should successfully lock slot and return Fawaterak payment URL', async () => {
      const doctor = createDoctorFixture({ id: 'doctor_test_pay_01', consultationFee: 250, currency: 'EGP' });
      const patient = createPatientFixture({ id: 'patient_test_pay_01', fullName: 'أحمد عزام' });
      
      await db.collection('users').doc(doctor.id).set(doctor);
      await db.collection('users').doc(patient.id).set(patient);

      const context = createMockContext(patient.id);

      // Mock Fawaterak API Response
      global.fetch.mockResolvedValue({
        ok: true,
        json: async () => ({
          status: 'success',
          data: {
            invoice_id: 987654,
            invoice_key: 'test_invoice_key_xyz',
            payment_url: 'https://staging.fawaterk.com/invoice/987654'
          }
        })
      });

      const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
      const tomorrowStr = tomorrow.toISOString().split('T')[0] + 'T00:00:00.000Z';

      const result = await functionsTest.wrap(initiateFawaterkPayment)({
        doctorId: doctor.id,
        date: tomorrowStr,
        timeSlot: '04:30 م',
      }, context);

      expect(result.success).toBe(true);
      expect(result.paymentUrl).toBe('https://staging.fawaterk.com/invoice/987654');
      expect(result.invoiceId).toBe(987654);

      // Verify slot lock created with expiresAt
      const parsedTime = parseRiyadhDateTime(tomorrowStr, '04:30 م');
      const slotId = `${doctor.id}_${parsedTime.getTime()}`;
      const slotDoc = await db.collection('appointment_slots').doc(slotId).get();
      expect(slotDoc.exists).toBe(true);
      expect(slotDoc.data().expiresAt).toBeDefined();

      // Verify appointment created as unpaid
      const apptDoc = await db.collection('appointments').doc(result.appointmentId).get();
      expect(apptDoc.exists).toBe(true);
      const apptData = apptDoc.data();
      expect(apptData.paymentStatus).toBe('unpaid');
      expect(apptData.status).toBe('pending');
      expect(apptData.fee).toBe(250);
      expect(apptData.currency).toBe('EGP');
      expect(apptData.patientName).toBe('أحمد عزام');
    });

    test('should reject booking when an active appointment occupies the slot without a lock doc', async () => {
      // فحص التعارض الخادمي: سلوت تحرر بتأجيل مريض (بلا قفل) لا يُحجز مزدوجاً عبر مسار الدفع
      const doctor = createDoctorFixture({ id: 'doctor_test_conflict_01', consultationFee: 250, currency: 'EGP' });
      const patient = createPatientFixture({ id: 'patient_test_conflict_01', fullName: 'مريض تعارض' });
      await db.collection('users').doc(doctor.id).set(doctor);
      await db.collection('users').doc(patient.id).set(patient);

      const ts = parseRiyadhDateTime('2027-03-10', '10:00 ص');
      await db.collection('appointments').add({
        doctorId: doctor.id,
        patientId: 'another_patient',
        appointmentTimestamp: admin.firestore.Timestamp.fromDate(ts),
        appointmentDate: admin.firestore.Timestamp.fromDate(new Date('2027-03-09T21:00:00Z')),
        timeSlot: '10:00 ص',
        status: 'confirmed',
        paymentStatus: 'paid',
      });

      const context = createMockContext(patient.id);
      await expect(
        functionsTest.wrap(initiateFawaterkPayment)({
          doctorId: doctor.id,
          date: '2027-03-10',
          timeSlot: '10:00 ص',
        }, context)
      ).rejects.toThrow('هذا الموعد محجوز بالفعل للطبيب');
    });

    test('should allow booking when only an unpaid pending appointment sits at the slot', async () => {
      // pending غير المدفوع لا يعيق — قفله المؤقت منتهٍ هو ما يحمي أثناء الدفع فقط
      const doctor = createDoctorFixture({ id: 'doctor_test_stale_01', consultationFee: 250, currency: 'EGP' });
      const patient = createPatientFixture({ id: 'patient_test_stale_01', fullName: 'مريض قديم' });
      await db.collection('users').doc(doctor.id).set(doctor);
      await db.collection('users').doc(patient.id).set(patient);

      const ts = parseRiyadhDateTime('2027-04-20', '09:00 ص');
      await db.collection('appointments').add({
        doctorId: doctor.id,
        patientId: 'ghost_patient',
        appointmentTimestamp: admin.firestore.Timestamp.fromDate(ts),
        appointmentDate: admin.firestore.Timestamp.fromDate(new Date('2027-04-19T21:00:00Z')),
        timeSlot: '09:00 ص',
        status: 'pending',
        paymentStatus: 'unpaid',
      });

      const context = createMockContext(patient.id);
      const result = await functionsTest.wrap(initiateFawaterkPayment)({
        doctorId: doctor.id,
        date: '2027-04-20',
        timeSlot: '09:00 ص',
      }, context);
      expect(result.success).toBe(true);
    });

    test('should successfully book free consultation (fee: 0) directly as paid without calling Fawaterak', async () => {
      const doctor = createDoctorFixture({ id: 'doctor_test_free_01', consultationFee: 0, currency: 'SAR' });
      const patient = createPatientFixture({ id: 'patient_test_free_01', fullName: 'محمد عبدالله' });
      
      await db.collection('users').doc(doctor.id).set(doctor);
      await db.collection('users').doc(patient.id).set(patient);

      const context = createMockContext(patient.id);

      const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
      const tomorrowStr = tomorrow.toISOString().split('T')[0] + 'T00:00:00.000Z';

      const result = await functionsTest.wrap(initiateFawaterkPayment)({
        doctorId: doctor.id,
        date: tomorrowStr,
        timeSlot: '05:00 م',
      }, context);

      expect(result.success).toBe(true);
      expect(result.paymentUrl).toBe('https://elajtech-fc804.web.app/payment-success.html');
      expect(result.invoiceId).toBe('FREE_CONSULTATION');

      // Verify slot lock created permanently (no expiresAt)
      const parsedTime = parseRiyadhDateTime(tomorrowStr, '05:00 م');
      const slotId = `${doctor.id}_${parsedTime.getTime()}`;
      const slotDoc = await db.collection('appointment_slots').doc(slotId).get();
      expect(slotDoc.exists).toBe(true);
      expect(slotDoc.data().expiresAt).toBeUndefined();

      // Verify appointment created as paid
      const apptDoc = await db.collection('appointments').doc(result.appointmentId).get();
      expect(apptDoc.exists).toBe(true);
      const apptData = apptDoc.data();
      expect(apptData.paymentStatus).toBe('paid');
      expect(apptData.status).toBe('pending');
      expect(apptData.fee).toBe(0);
    });

    test('should NOT bypass payment for platform "web" even when mobile switches are off', async () => {
      // محاكاة حالة إنتاج حقيقية (2026-09-18): android_payment_enabled=false
      // الويب يتبع الراية العامة فقط — مفاتيح متاجر الجوال لا تنطبق عليه
      await db.collection('system_config').doc('payment_settings').set({
        enable_payment_gateway: true,
        android_payment_enabled: false,
        ios_payment_enabled: false,
      });

      const doctor = createDoctorFixture({ id: 'doctor_test_web_01', consultationFee: 150, currency: 'SAR' });
      const patient = createPatientFixture({ id: 'patient_test_web_01', fullName: 'مريض ويب' });
      await db.collection('users').doc(doctor.id).set(doctor);
      await db.collection('users').doc(patient.id).set(patient);

      const context = createMockContext(patient.id);
      global.fetch.mockResolvedValue({
        ok: true,
        json: async () => ({
          status: 'success',
          data: { invoice_id: 111222, invoice_key: 'k', payment_url: 'https://staging.fawaterk.com/invoice/111222' }
        })
      });

      const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000);
      const tomorrowStr = tomorrow.toISOString().split('T')[0] + 'T00:00:00.000Z';

      const result = await functionsTest.wrap(initiateFawaterkPayment)({
        doctorId: doctor.id,
        date: tomorrowStr,
        timeSlot: '06:00 م',
        platform: 'web',
      }, context);

      expect(result.success).toBe(true);
      expect(result.bypassedPayment).toBe(false);
      expect(result.invoiceId).toBe(111222); // فاتورة حقيقية — لا bypass

      // Verify appointment created as unpaid (real invoice path)
      const apptDoc = await db.collection('appointments').doc(result.appointmentId).get();
      expect(apptDoc.data().paymentStatus).toBe('unpaid');
      expect(apptDoc.data().fee).toBe(150);

      // تنظيف حتى لا يلوّث هذا الاختبار بقية الحالات
      await db.collection('system_config').doc('payment_settings').delete();
    });

    test('currency: doctor doc wins over client value; defaults to SAR', async () => {
      const egpDoctor = createDoctorFixture({ id: 'doctor_cur_egp', consultationFee: 100, currency: 'EGP' });
      const sarDoctor = createDoctorFixture({ id: 'doctor_cur_null', consultationFee: 100 });
      delete sarDoctor.currency;
      const patient = createPatientFixture({ id: 'patient_cur_01' });
      await db.collection('users').doc(egpDoctor.id).set(egpDoctor);
      await db.collection('users').doc(sarDoctor.id).set(sarDoctor);
      await db.collection('users').doc(patient.id).set(patient);
      const context = createMockContext(patient.id);
      const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString().split('T')[0] + 'T00:00:00.000Z';

      const r1 = await functionsTest.wrap(initiateFawaterkPayment)({ doctorId: egpDoctor.id, date: tomorrow, timeSlot: '06:00 م', currency: 'SAR' }, context);
      const r2 = await functionsTest.wrap(initiateFawaterkPayment)({ doctorId: sarDoctor.id, date: tomorrow, timeSlot: '06:30 م' }, context);
      // r1: الطبيب مصرّح EGP فيفوز حتى لو أرسل العميل SAR
      expect(r1.bypassedPayment === false && r1.invoiceId !== 'FREE_CONSULTATION').toBe(true);
      const appt1 = await db.collection('appointments').doc(r1.appointmentId).get();
      expect(appt1.data().currency).toBe('EGP');
      // r2: بلا عملة في المستند وبلا إعداد → SAR
      const appt2 = await db.collection('appointments').doc(r2.appointmentId).get();
      expect(appt2.data().currency).toBe('SAR');
      await db.collection('appointments').doc(r1.appointmentId).delete();
      await db.collection('appointments').doc(r2.appointmentId).delete();
    });
  });

  describe('3. fawaterkWebhook HTTP Endpoint', () => {
    test('should reject invalid signatures', async () => {
      const req = {
        method: 'POST',
        body: {
          hashKey: 'INVALID_SIGNATURE',
          invoice_id: 987654,
          invoice_key: 'key_123',
          invoice_status: 'paid',
          pay_load: JSON.stringify({ appointmentId: 'appt_123' })
        }
      };

      const res = {
        status: jest.fn().mockReturnThis(),
        json: jest.fn()
      };

      await fawaterkWebhook(req, res);
      expect(res.status).toHaveBeenCalledWith(400);
      expect(res.json).toHaveBeenCalledWith(expect.objectContaining({ message: 'Invalid signature' }));
    });

    test('should update appointment to paid/pending and finalize slot lock on success', async () => {
      // Arrange
      const appointmentId = 'appt_webhook_test_01';
      const doctorId = 'doctor_webhook_test_01';
      const patientId = 'patient_webhook_test_01';
      const parsedTime = parseRiyadhDateTime('2026-06-15T00:00:00.000Z', '10:00 ص');
      
      const appointmentDoc = {
        id: appointmentId,
        doctorId,
        patientId,
        status: 'pending',
        paymentStatus: 'unpaid',
        paymentInvoiceId: '987654',
        appointmentTimestamp: admin.firestore.Timestamp.fromDate(parsedTime)
      };

      const slotId = `${doctorId}_${parsedTime.getTime()}`;
      const slotDoc = {
        appointmentId,
        doctorId,
        patientId,
        timestamp: admin.firestore.Timestamp.fromDate(parsedTime),
        expiresAt: admin.firestore.Timestamp.fromDate(new Date(Date.now() + 10 * 60 * 1000))
      };

      await db.collection('appointments').doc(appointmentId).set(appointmentDoc);
      await db.collection('appointment_slots').doc(slotId).set(slotDoc);

      // Request
      const req = {
        method: 'POST',
        body: {
          hashKey: 'MOCKED_HASH_FOR_TESTING',
          invoice_id: 987654,
          invoice_key: 'key_123',
          invoice_status: 'paid',
          pay_load: JSON.stringify({ appointmentId })
        }
      };

      const res = {
        status: jest.fn().mockReturnThis(),
        json: jest.fn()
      };

      // Act
      await fawaterkWebhook(req, res);

      // Assert
      expect(res.status).toHaveBeenCalledWith(200);
      expect(res.json).toHaveBeenCalledWith(expect.objectContaining({ success: true }));

      // Check appointment
      const updatedAppt = await db.collection('appointments').doc(appointmentId).get();
      expect(updatedAppt.data().paymentStatus).toBe('paid');
      expect(updatedAppt.data().status).toBe('pending');

      // Check slot has no expiresAt (permanent)
      const updatedSlot = await db.collection('appointment_slots').doc(slotId).get();
      expect(updatedSlot.data().expiresAt).toBeUndefined();

      // Check webhook log
      const logDoc = await db.collection('payment_webhook_logs').doc('987654').get();
      expect(logDoc.exists).toBe(true);
      expect(logDoc.data().status).toBe('paid');
    });

    test('should cancel appointment and release slot lock on expired status', async () => {
      // Arrange
      const appointmentId = 'appt_webhook_test_02';
      const doctorId = 'doctor_webhook_test_02';
      const patientId = 'patient_webhook_test_02';
      const parsedTime = parseRiyadhDateTime('2026-06-15T00:00:00.000Z', '11:00 ص');
      
      const appointmentDoc = {
        id: appointmentId,
        doctorId,
        patientId,
        status: 'pending',
        paymentStatus: 'unpaid',
        paymentInvoiceId: '987655',
        appointmentTimestamp: admin.firestore.Timestamp.fromDate(parsedTime)
      };

      const slotId = `${doctorId}_${parsedTime.getTime()}`;
      const slotDoc = {
        appointmentId,
        doctorId,
        patientId,
        timestamp: admin.firestore.Timestamp.fromDate(parsedTime),
        expiresAt: admin.firestore.Timestamp.fromDate(new Date(Date.now() + 10 * 60 * 1000))
      };

      await db.collection('appointments').doc(appointmentId).set(appointmentDoc);
      await db.collection('appointment_slots').doc(slotId).set(slotDoc);

      const req = {
        method: 'POST',
        body: {
          hashKey: 'MOCKED_HASH_FOR_TESTING',
          invoice_id: 987655,
          invoice_key: 'key_124',
          invoice_status: 'expired',
          pay_load: JSON.stringify({ appointmentId })
        }
      };

      const res = {
        status: jest.fn().mockReturnThis(),
        json: jest.fn()
      };

      // Act
      await fawaterkWebhook(req, res);

      // Assert
      expect(res.status).toHaveBeenCalledWith(200);

      // Check appointment cancelled
      const updatedAppt = await db.collection('appointments').doc(appointmentId).get();
      expect(updatedAppt.data().paymentStatus).toBe('expired');
      expect(updatedAppt.data().status).toBe('cancelled');

      // Check slot deleted
      const updatedSlot = await db.collection('appointment_slots').doc(slotId).get();
      expect(updatedSlot.exists).toBe(false);
    });
  });
});
