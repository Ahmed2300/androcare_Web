/**
 * قوالب البريد الإلكتروني العربية RTL — دوال نقية بلا تبعيات ولا وصول بيانات.
 * لا توكنات ولا بيانات حساسة في أي قالب (قواعد المهمة §7.3) — الهوية والتفاصيل فقط.
 * كل باني يرجع { subject, html }.
 */

const APP_NAME = 'AndroCare360';
const APP_URL = 'https://androcare360.web.app';

function esc(value) {
  return String(value == null ? '' : value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function row(label, value) {
  return `<tr>
    <td style="padding:8px 0;color:#475569;font-size:14px;">${esc(label)}</td>
    <td style="padding:8px 0;color:#0f172a;font-size:14px;font-weight:bold;text-align:left;">${esc(value)}</td>
  </tr>`;
}

function wrapEmail(heading, rowsHtml) {
  return `<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;padding:0;background:#f4f6f8;font-family:'Segoe UI',Tahoma,Arial,sans-serif;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f6f8;padding:24px 0;">
    <tr><td align="center">
      <table role="presentation" width="600" cellpadding="0" cellspacing="0" style="background:#ffffff;border-radius:12px;overflow:hidden;max-width:600px;">
        <tr><td style="background:#0e7490;padding:20px 28px;color:#ffffff;font-size:20px;font-weight:bold;">${APP_NAME}</td></tr>
        <tr><td style="padding:28px;">
          <h2 style="margin:0 0 16px;color:#0f172a;font-size:18px;">${esc(heading)}</h2>
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0">${rowsHtml}</table>
        </td></tr>
        <tr><td style="padding:16px 28px;background:#f8fafc;color:#64748b;font-size:12px;text-align:center;">
          رسالة آلية من ${APP_NAME} — لا ترد على هذا البريد<br/>
          <a href="${APP_URL}" style="color:#0e7490;">androcare360.web.app</a>
        </td></tr>
      </table>
    </td></tr>
  </table>
</body>
</html>`;
}

function bookingConfirmationPatientEmail({ patientName, doctorName, dateStr, timeSlot } = {}) {
  return {
    subject: `تأكيد حجز موعدك ✅ — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، تم تأكيد حجزك`,
      row('الطبيب', doctorName || 'الطبيب') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—')
    ),
  };
}

function bookingConfirmationDoctorEmail({ doctorName, patientName, dateStr, timeSlot } = {}) {
  return {
    subject: `حجز جديد لموعد — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${doctorName || 'الطبيب'}، لديك حجز جديد`,
      row('المريض', patientName || 'المريض') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—')
    ),
  };
}

function reminderPatientEmail({ patientName, doctorName, dateStr, timeSlot, minutesLeft } = {}) {
  const mins = Number.isFinite(minutesLeft) ? minutesLeft : 30;
  return {
    subject: `تذكير: موعدك بعد ${mins} دقيقة — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، تذكير بموعدك القريب`,
      row('الطبيب', doctorName || 'الطبيب') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—') +
        row('يبدأ بعد', `${mins} دقيقة تقريباً`)
    ),
  };
}

function reminderDoctorEmail({ doctorName, patientName, dateStr, timeSlot, minutesLeft } = {}) {
  const mins = Number.isFinite(minutesLeft) ? minutesLeft : 30;
  return {
    subject: `تذكير: موعد مع ${patientName || 'المريض'} بعد ${mins} دقيقة — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${doctorName || 'الطبيب'}، تذكير بموعد قريب`,
      row('المريض', patientName || 'المريض') +
        row('التاريخ', dateStr || '—') +
        row('الوقت', timeSlot || '—') +
        row('يبدأ بعد', `${mins} دقيقة تقريباً`)
    ),
  };
}

function medicalRecordEmail({ patientName, doctorName, recordTypeLabel } = {}) {
  return {
    subject: `سجل طبي جديد في ملفك — ${APP_NAME}`,
    html: wrapEmail(
      `مرحباً ${patientName || 'المريض'}، أُضيف سجل جديد لملفك الطبي`,
      row('نوع السجل', recordTypeLabel || 'سجل طبي') +
        row('الطبيب', doctorName || 'طبيبك')
    ),
  };
}

module.exports = {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
};
