/* scripts/notif_diag.js — تشخيص حي لقنوات الإشعارات (جوال/ويب) من Firestore وCloud Logging.
 * الاستخدام: node scripts/notif_diag.js <user|calllogs|notiflogs|logging>
 * المتطلب: جلسة firebase CLI نشطة (التوكن من configstore — شغّل أي أمر firebase لتحديثه).
 * للقراءة فقط — لا يعدل بيانات، لا أسرار، PII مقنَّع. لا يُشغَّل في CI.
 */
const path = require('path');

const PROJECT = 'elajtech-fc804';
const DB = 'elajtech';
const CONFIGSTORE = path.join(process.env.USERPROFILE || process.env.HOME, '.config', 'configstore', 'firebase-tools.json');

async function getAccessToken() {
  const conf = JSON.parse(require('fs').readFileSync(CONFIGSTORE, 'utf8'));
  if (conf.tokens && conf.tokens.access_token && conf.tokens.expires_at > Date.now() + 60000) {
    return conf.tokens.access_token;
  }
  throw new Error('توكن firebase CLI منتهي — شغّل أي أمر firebase لإعادة التحميل ثم أعد المحاولة');
}

async function runQuery(token, structuredQuery) {
  const res = await fetch(
    `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/${DB}/documents:runQuery`,
    {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(structuredQuery),
    }
  );
  const j = await res.json();
  if (j.error) throw new Error(JSON.stringify(j.error));
  return j;
}

function fieldsToObj(fields) {
  const out = {};
  if (!fields) return out;
  for (const [k, v] of Object.entries(fields)) {
    const key = Object.keys(v)[0];
    let val = v[key];
    if (key === 'timestampValue' || key === 'stringValue' || key === 'booleanValue' || key === 'doubleValue' || key === 'integerValue') val = v[key];
    else if (key === 'nullValue') val = null;
    else if (key === 'mapValue') val = fieldsToObj(v.mapValue.fields);
    else if (key === 'arrayValue') val = (v.arrayValue.values || []).map((x) => fieldsToObj({ v: x }).v);
    out[k] = val;
  }
  return out;
}

function maskToken(t) {
  if (!t) return t;
  return String(t).slice(0, 12) + '…[' + String(t).length + ' chars]';
}

// maskToken يبقي أول 12 حرفاً — بريد الاختبار as@gmail.com طوله 12 بالضبط
// فيُطبع كاملاً (§7.3 PII). ماسكر مخصص للبريد: أول حرفين من local فقط.
function maskEmail(email) {
  if (!email || typeof email !== 'string') return email;
  const at = email.indexOf('@');
  if (at <= 0) return '…';
  const local = email.slice(0, Math.min(2, at));
  return `${local}…${email.slice(at)}`;
}

async function modeUser() {
  const token = await getAccessToken();
  // حساب الاختبار + أي مريض لديه توكن ويب
  const q = {
    structuredQuery: {
      from: [{ collectionId: 'users' }],
      where: { fieldFilter: { field: { fieldPath: 'email' }, op: 'EQUAL', value: { stringValue: 'as@gmail.com' } } },
      limit: 5,
    },
  };
  const results = await runQuery(token, q);
  for (const r of results) {
    if (!r.document) { console.log('(no doc)'); continue; }
    const f = fieldsToObj(r.document.fields || {});
    console.log('=== user doc:', r.document.name.split('/').pop());
    console.log('  email:', maskEmail(f.email), '| userType:', f.userType);
    console.log('  fcmToken:', maskToken(f.fcmToken), '| updatedAt:', f.fcmTokenUpdatedAt);
    console.log('  fcmTokenWeb:', maskToken(f.fcmTokenWeb), '| webUpdatedAt:', f.fcmTokenWebUpdatedAt);
    console.log('  voipToken:', maskToken(f.voipToken));
  }
}

async function modeCallLogs() {
  const token = await getAccessToken();
  const q = {
    structuredQuery: {
      from: [{ collectionId: 'call_logs' }],
      orderBy: [{ field: { fieldPath: 'timestamp' }, direction: 'DESCENDING' }],
      limit: 30,
    },
  };
  const results = await runQuery(token, q);
  for (const r of results) {
    if (!r.document) continue;
    const f = fieldsToObj(r.document.fields || {});
    console.log(`[${f.timestamp}] ${f.eventType} appt=${f.appointmentId} user=${f.userId} err=${f.errorMessage || ''}`);
    if (f.metadata) console.log('   meta:', JSON.stringify(f.metadata));
  }
}

async function modeNotifLogs() {
  const token = await getAccessToken();
  const q = {
    structuredQuery: {
      from: [{ collectionId: 'notification_logs' }],
      orderBy: [{ field: { fieldPath: 'timestamp' }, direction: 'DESCENDING' }],
      limit: 25,
    },
  };
  const results = await runQuery(token, q);
  for (const r of results) {
    if (!r.document) continue;
    const f = fieldsToObj(r.document.fields || {});
    console.log(`[${f.timestamp}] ${f.eventType} status=${f.status} user=${f.userId} appt=${f.appointmentId}`);
    if (f.metadata) console.log('   meta:', JSON.stringify(f.metadata));
  }
}

async function modeLogging() {
  const token = await getAccessToken();
  const hoursBack = 24 * 7;
  const since = new Date(Date.now() - hoursBack * 3600 * 1000).toISOString();
  const filter = [
    'resource.type="cloud_function"',
    `timestamp>="${since}"`,
    'textPayload:("fcm_web" OR "Cleaned dead" OR "no FCM Token" OR "Reminder" OR "reminder" OR "incoming_call")',
  ].join(' AND ');
  const body = {
    resourceNames: [`projects/${PROJECT}`],
    filter,
    pageSize: 60,
    orderBy: 'timestamp desc',
  };
  const res = await fetch(`https://logging.googleapis.com/v2/entries:list`, {
    method: 'POST',
    headers: { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const j = await res.json();
  if (j.error) throw new Error(JSON.stringify(j.error));
  for (const e of j.entries || []) {
    const ts = e.timestamp;
    const fn = e.resource && e.resource.labels && e.resource.labels.function_name;
    console.log(`[${ts}] ${fn}: ${String(e.textPayload).slice(0, 220)}`);
  }
  if (!j.entries || j.entries.length === 0) console.log('(no matching log entries)');
}

const mode = process.argv[2] || 'user';
const runners = { user: modeUser, calllogs: modeCallLogs, notiflogs: modeNotifLogs, logging: modeLogging };
runners[mode]().catch((e) => { console.error('ERROR:', e.message); process.exit(1); });
