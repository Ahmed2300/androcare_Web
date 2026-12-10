const {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
} = require('../email_templates');

const ALL_BUILDERS = [
  ['bookingConfirmationPatientEmail', bookingConfirmationPatientEmail],
  ['bookingConfirmationDoctorEmail', bookingConfirmationDoctorEmail],
  ['reminderPatientEmail', reminderPatientEmail],
  ['reminderDoctorEmail', reminderDoctorEmail],
  ['medicalRecordEmail', medicalRecordEmail],
];

describe('قوالب البريد العربية RTL', () => {
  test.each(ALL_BUILDERS)('%s يرجع subject وhtml غير فارغين', (_name, fn) => {
    const out = fn({
      patientName: 'أحمد',
      doctorName: 'د. خالد',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(typeof out.subject).toBe('string');
    expect(out.subject.length).toBeGreaterThan(5);
    expect(typeof out.html).toBe('string');
    expect(out.html).toContain('dir="rtl"');
    expect(out.html).toContain('lang="ar"');
    expect(out.html).toContain('AndroCare360');
    expect(out.html).toContain('https://androcare360.web.app');
    expect(out.html).toContain('رسالة آلية من AndroCare360');
  });

  test.each(ALL_BUILDERS)('%s خالٍ من أي بيانات حساسة (حرس §7.3)', (_name, fn) => {
    const out = fn({
      patientName: 'أحمد',
      doctorName: 'د. خالد',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(out.html).not.toMatch(/token|fcm|password|smtp/i);
    expect(out.subject).not.toMatch(/token|fcm|password|smtp/i);
  });

  test.each(ALL_BUILDERS)('%s يهرّب HTML في القيم (anti-injection)', (_name, fn) => {
    const out = fn({
      patientName: 'أ <script>alert(1)</script>',
      doctorName: 'د. "خالد" & شركاه',
      dateStr: '20/09/2026',
      timeSlot: '10:00 AM',
      minutesLeft: 30,
      recordTypeLabel: 'وصفة طبية',
    });
    expect(out.html).not.toContain('<script>');
    expect(out.html).toContain('&lt;script&gt;');
    expect(out.html).toContain('&quot;خالد&quot; &amp; شركاه');
  });

  test('موضوعات ذات معنى عربي لكل حدث', () => {
    expect(bookingConfirmationPatientEmail({}).subject).toContain('تأكيد حجز');
    expect(bookingConfirmationDoctorEmail({}).subject).toContain('حجز جديد');
    expect(reminderPatientEmail({ minutesLeft: 28 }).subject).toContain('تذكير');
    expect(reminderDoctorEmail({ minutesLeft: 28 }).subject).toContain('تذكير');
    expect(medicalRecordEmail({}).subject).toContain('سجل طبي');
  });
});
