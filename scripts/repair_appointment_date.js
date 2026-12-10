/* scripts/repair_appointment_date.js — إصلاح appointmentDate المنزاح (+24h) في مستندات المواعيد.
 *
 * الخلفية (بلاغ 30/9/2026): العميل كان يرسل وقت-اليوم في 'date' والخادم فسّره UTC،
 * فخُزّن appointmentDate = لحظة الحجز+3h بدل منتصف ليل التاريخ — يظهر العرض يوماً منزاحاً.
 *
 * معيار الإصلاح الآمن (شرطان معاً — لا يُكتب إلا من يحققهما):
 *   1) appointmentTimestamp يطابق timeSlot تماماً: parseRiyadhDateTime(riyadhDate(ts), timeSlot) === ts
 *   2) تاريخ الرياض لـ appointmentDate ≠ تاريخ الرياض لـ appointmentTimestamp
 * غير المطابق يُعلَّم MANUAL ولا يُكتب أبداً.
 *
 * الاستخدام:
 *   node scripts/repair_appointment_date.js            # dry-run — جدول فقط بلا كتابة
 *   node scripts/repair_appointment_date.js --apply    # كتابة فعلية (بعد نشر الدوال!)
 *
 * المتطلب: جلسة firebase CLI نشطة. للقراءة في dry-run؛ الكتابة عبر REST مع
 * updateMask.fieldPaths=appointmentDate حصراً (بلا updateMask يستبدل PATCH المستند كله).
 */
const path = require('path');

const PROJECT = 'elajtech-fc804';
const DB = 'elajtech';
const CONFIGSTORE = path.join(
  process.env.USERPROFILE || process.env.HOME,
  '.config', 'configstore', 'firebase-tools.json',
);
const APPLY = process.argv.includes('--apply');

if (APPLY) {
  console.log('⚠️  وضع الكتابة --apply — تأكد أن دوال الإنتاج منشورة بأحدث كود (وإلا ستنطلق إشعارات تأجيل زائفة)');
}

async function getAccessToken() {
  const conf = JSON.parse(require('fs').readFileSync(CONFIGSTORE, 'utf8'));
  if (conf.tokens && conf.tokens.access_token && conf.tokens.expires_at > Date.now() + 60000) {
    return conf.tokens.access_token;
  }
  throw new Error('توكن firebase CLI منتهي — شغّل أي أمر firebase لإعادة التحميل ثم أعد المحاولة');
}

async function rest(token, url, options = {}) {
  const res = await fetch(url, { ...options, headers: { 'Authorization': `Bearer ${token}`, ...(options.headers || {}) } });
  const j = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`${res.status}: ${JSON.stringify(j).slice(0, 300)}`);
  return j;
}

function fieldsToObj(fields) {
  const out = {};
  if (!fields) return out;
  for (const [k, v] of Object.entries(fields)) {
    const key = Object.keys(v)[0];
    if (key === 'mapValue') out[k] = fieldsToObj(v.mapValue.fields);
    else if (key === 'arrayValue') out[k] = (v.arrayValue.values || []).map((x) => fieldsToObj({ v: x }).v);
    else out[k] = v[key];
  }
  return out;
}

function objToFields(obj) {
  const fields = {};
  for (const [k, v] of Object.entries(obj)) {
    if (v === null) fields[k] = { nullValue: null };
    else if (typeof v === 'boolean') fields[k] = { booleanValue: v };
    else if (typeof v === 'number') fields[k] = { doubleValue: v };
    else if (typeof v === 'string') fields[k] = { stringValue: v };
    else if (v instanceof Date) fields[k] = { timestampValue: v.toISOString() };
    else throw new Error(`نوع غير مدعوم للحقل ${k}`);
  }
  return fields;
}

/** لقراءة Firestore القيمة Timestamp أو النص — يعيد Date أو null */
function instantOf(v) {
  if (!v) return null;
  if (v instanceof Date) return v;
  if (typeof v === 'string') {
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}

/** تاريخ الرياض (UTC+3) كلحظة/نص — يعيد {y, m, d} */
function riyadhParts(v) {
  const d = instantOf(v);
  if (!d) return null;
  const shifted = new Date(d.getTime() + 3 * 60 * 60 * 1000);
  return { y: shifted.getUTCFullYear(), m: shifted.getUTCMonth() + 1, d: shifted.getUTCDate() };
}

/** يحل نص الوقت "10:30 م"/"10:30 PM"/"22:30" إلى {hour, minute} بتوقيت 24h */
function parseSlot(timeSlotStr) {
  const cleanSlot = String(timeSlotStr || '').trim();
  const match = cleanSlot.match(/^(\d{1,2}):(\d{2})\s*([أإاآمصرPMpmAMam]{1,4})?$/);
  let hour = 0;
  let minute = 0;
  if (match) {
    hour = parseInt(match[1], 10);
    minute = parseInt(match[2], 10);
    const period = match[3] ? match[3].trim() : '';
    if ((period === 'م' || period === 'PM' || period === 'pm') && hour !== 12) hour += 12;
    if ((period === 'ص' || period === 'AM' || period === 'am') && hour === 12) hour = 0;
  } else {
    const parts = cleanSlot.split(/\s+/);
    if (parts.length === 2) {
      const tp = parts[0].split(':');
      hour = parseInt(tp[0], 10);
      minute = parseInt(tp[1], 10);
      const period = parts[1].trim();
      if ((period === 'م' || period === 'PM' || period === 'pm') && hour !== 12) hour += 12;
      if ((period === 'ص' || period === 'AM' || period === 'am') && hour === 12) hour = 0;
    } else {
      const tp = cleanSlot.split(':');
      hour = parseInt(tp[0], 10);
      minute = parseInt(tp[1], 10);
    }
  }
  if (!Number.isFinite(hour) || !Number.isFinite(minute)) return null;
  return { hour, minute };
}

async function main() {
  const token = await getAccessToken();
  let pageToken;
  let scanned = 0;
  const rows = [];
  do {
    const url = `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/${DB}/documents/appointments?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ''}`;
    const page = await rest(token, url);
    for (const doc of page.documents || []) {
      scanned++;
      const id = doc.name.split('/').pop();
      const f = fieldsToObj(doc.fields || {});
      const apptTs = instantOf(f.appointmentTimestamp);
      const timeSlot = f.timeSlot;
      if (!(apptTs instanceof Date) || !timeSlot) continue;

      // شرط 1: الـ timestamp يطابق timeSlot تماماً (وثيقة سليمة البنية)
      const slot = parseSlot(timeSlot);
      const tsParts = riyadhParts(apptTs);
      if (!slot || !tsParts) continue;
      const rebuilt = new Date(
        `${tsParts.y}-${String(tsParts.m).padStart(2, '0')}-${String(tsParts.d).padStart(2, '0')}` +
        `T${String(slot.hour).padStart(2, '0')}:${String(slot.minute).padStart(2, '0')}:00.000+03:00`,
      );
      if (rebuilt.getTime() !== apptTs.getTime()) {
        rows.push({ id, verdict: 'MANUAL', reason: 'appointmentTimestamp لا يطابق timeSlot', old: f.appointmentDate, timeSlot });
        continue;
      }

      // شرط 2: تاريخ appointmentDate المنطقي (الرياضي) مختلف عن تاريخ اللحظة
      const dateParts = riyadhParts(f.appointmentDate);
      if (!dateParts) {
        rows.push({ id, verdict: 'MANUAL', reason: 'appointmentDate غير مقروء', old: f.appointmentDate, timeSlot });
        continue;
      }
      const sameRiyadhDate = dateParts.y === tsParts.y && dateParts.m === tsParts.m && dateParts.d === tsParts.d;
      if (sameRiyadhDate) continue; // سليم — لا كتابة

      const correctMidnightIso = `${tsParts.y}-${String(tsParts.m).padStart(2, '0')}-${String(tsParts.d).padStart(2, '0')}T00:00:00+03:00`;
      rows.push({
        id,
        verdict: 'FIX',
        old: f.appointmentDate,
        newIso: new Date(correctMidnightIso).toISOString(),
        timeSlot,
        docName: doc.name,
      });
    }
    pageToken = page.nextPageToken;
  } while (pageToken);

  const fixes = rows.filter((r) => r.verdict === 'FIX');
  const manuals = rows.filter((r) => r.verdict === 'MANUAL');
  console.log(`فُحص ${scanned} مستند موعد — يحتاج إصلاحاً: ${fixes.length} | MANUAL: ${manuals.length}`);
  for (const r of fixes) {
    console.log(`FIX    ${r.id} | old=${r.old} | new=${r.newIso} | slot=${r.timeSlot}`);
  }
  for (const r of manuals) {
    console.log(`MANUAL ${r.id} | ${r.reason} | old=${r.old} | slot=${r.timeSlot}`);
  }

  if (!APPLY) {
    console.log('\n(dry-run — لا كتابة. شغّل مع --apply للتنفيذ بعد نشر الدوال)');
    return;
  }

  console.log(`\n--apply: كتابة ${fixes.length} مستنداً...`);
  for (const r of fixes) {
    // updateMask إلزامي — بلا updateMask يستبدل PATCH المستند كله
    const mask = 'updateMask.fieldPaths=appointmentDate';
    const url = `https://firestore.googleapis.com/v1/${r.docName}?${mask}&currentDocument.exists=true`;
    await rest(token, url, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ fields: objToFields({ appointmentDate: new Date(r.newIso) }) }),
    });
    console.log(`✍️  ${r.id} → ${r.newIso}`);
  }
  console.log('تم.');
}

main().catch((e) => {
  console.error('ERROR:', e.message);
  process.exit(1);
});
