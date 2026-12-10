const fs = require('fs');
const path = require('path');
const {
  db,
  createMockContext,
  functionsTest,
} = require('./setup');
const {
  createAppointmentFixture,
  createDoctorFixture,
  createPatientFixture,
} = require('./fixtures');
const {
  renewAgoraToken,
} = require('../index');

describe('hardening phase3', () => {
  test('renewAgoraToken يرفض غير المشارك', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_001',
      doctorId: 'hardening_doctor_001',
      patientId: 'hardening_patient_001',
      status: 'calling',
      agoraChannelName: 'appointment_hardening_apt_001_1700000000001',
      callSessionActive: true,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    await expect(
      functionsTest.wrap(renewAgoraToken)({
        appointmentId: appointment.id,
        channelName: appointment.agoraChannelName,
        currentUid: 123456,
      }, createMockContext('hardening_stranger_001'))
    ).rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('renewAgoraToken يرفض قناة لا تطابق agoraChannelName في المستند', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_002',
      doctorId: 'hardening_doctor_002',
      patientId: 'hardening_patient_002',
      status: 'calling',
      agoraChannelName: 'appointment_hardening_apt_002_1700000000002',
      callSessionActive: true,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    await expect(
      functionsTest.wrap(renewAgoraToken)({
        appointmentId: appointment.id,
        // صيغة صحيحة لكنها ليست القناة الفعلية المخزَّنة على المستند
        channelName: 'appointment_hardening_apt_002_1700000000099',
        currentUid: 123456,
      }, createMockContext(patient.id))
    ).rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('renewAgoraToken يرفض مكالمة غير نشطة (callSessionActive:false)', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_003',
      doctorId: 'hardening_doctor_003',
      patientId: 'hardening_patient_003',
      status: 'ended_pending_confirmation',
      agoraChannelName: 'appointment_hardening_apt_003_1700000000003',
      callSessionActive: false,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    await expect(
      functionsTest.wrap(renewAgoraToken)({
        appointmentId: appointment.id,
        channelName: appointment.agoraChannelName,
        currentUid: 123456,
      }, createMockContext(patient.id))
    ).rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('renewAgoraToken يسمح للمشارك بقناة الموعد النشطة', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_004',
      doctorId: 'hardening_doctor_004',
      patientId: 'hardening_patient_004',
      status: 'in_progress',
      agoraChannelName: 'appointment_hardening_apt_004_1700000000004',
      callSessionActive: true,
      patientAgoraUid: 123456, // مراجعة F1: uid المريض المخزَّن من patientJoinCall
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    const result = await functionsTest.wrap(renewAgoraToken)({
      appointmentId: appointment.id,
      channelName: appointment.agoraChannelName,
      currentUid: 123456,
    }, createMockContext(patient.id));

    expect(result.success).toBe(true);
    expect(typeof result.agoraToken).toBe('string');
    expect(result.agoraToken.length).toBeGreaterThan(0);
  });

  test('renewAgoraToken يسمح للمريض بتجديد uid المحجوز agoraUid (مسار الموبايل)', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_005',
      doctorId: 'hardening_doctor_005',
      patientId: 'hardening_patient_005',
      status: 'in_progress',
      agoraChannelName: 'appointment_hardening_apt_005_1700000000005',
      callSessionActive: true,
      agoraUid: 555111, // uid المريض المحجوز عند بدء المكالمة (عميل الموبايل)
      patientAgoraUid: 666222,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    const result = await functionsTest.wrap(renewAgoraToken)({
      appointmentId: appointment.id,
      channelName: appointment.agoraChannelName,
      currentUid: 555111,
    }, createMockContext(patient.id));

    expect(result.success).toBe(true);
  });

  test('renewAgoraToken يرفض المريض إن طلب توكن لهوية الطبيب (doctorAgoraUid)', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_006',
      doctorId: 'hardening_doctor_006',
      patientId: 'hardening_patient_006',
      status: 'in_progress',
      agoraChannelName: 'appointment_hardening_apt_006_1700000000006',
      callSessionActive: true,
      patientAgoraUid: 123456,
      doctorAgoraUid: 777888,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    // المريض مشارك فعلاً لكنه يطلب توكن publisher لـuid الطبيب — يجب الرفض
    await expect(
      functionsTest.wrap(renewAgoraToken)({
        appointmentId: appointment.id,
        channelName: appointment.agoraChannelName,
        currentUid: 777888,
      }, createMockContext(patient.id))
    ).rejects.toMatchObject({ code: 'permission-denied' });
  });

  test('renewAgoraToken يسمح للطبيب بتجديد doctorAgoraUid الخاص به', async () => {
    const appointment = createAppointmentFixture({
      id: 'hardening_apt_007',
      doctorId: 'hardening_doctor_007',
      patientId: 'hardening_patient_007',
      status: 'in_progress',
      agoraChannelName: 'appointment_hardening_apt_007_1700000000007',
      callSessionActive: true,
      doctorAgoraUid: 999444,
    });
    const doctor = createDoctorFixture({ id: appointment.doctorId });
    const patient = createPatientFixture({ id: appointment.patientId });

    await db.collection('appointments').doc(appointment.id).set(appointment);
    await db.collection('users').doc(doctor.id).set(doctor);
    await db.collection('users').doc(patient.id).set(patient);

    const result = await functionsTest.wrap(renewAgoraToken)({
      appointmentId: appointment.id,
      channelName: appointment.agoraChannelName,
      currentUid: 999444,
    }, createMockContext(doctor.id));

    expect(result.success).toBe(true);
  });

  test('ForTest محصّنة خارج المحاكي (تحقق، لا كود)', () => {
    const source = fs.readFileSync(path.join(__dirname, '..', 'index.js'), 'utf8');
    const exportNames = [...source.matchAll(/exports\.(\w*ForTest)\s*=/g)].map((mm) => mm[1]);

    // لا بد من وجود محصّنات ForTest في المصدر وإلا فالاختبار لا يتحقق من شيء
    expect(exportNames.length).toBeGreaterThan(0);

    for (const name of exportNames) {
      const declStart = source.indexOf(`exports.${name} =`);
      expect(declStart).toBeGreaterThan(-1);

      const arrowIdx = source.indexOf('=>', declStart);
      const bodyStart = source.indexOf('{', arrowIdx) + 1;
      const bodySnippet = source.slice(bodyStart, bodyStart + 200).trim();

      expect(bodySnippet.startsWith('assertEmulatorOnlyTestHook();')).toBe(true);
    }
  });
});
