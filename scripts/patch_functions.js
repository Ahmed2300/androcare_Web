const fs = require('fs');

const filePath = 'functions/index.js';
let content = fs.readFileSync(filePath, 'utf8');

// 1. In startAgoraCall: generate patientToken and store in Firestore update and pass to sendVoIPNotification
const target1 = `      // توليد Tokens (صلاحية 5 دقائق)
      let doctorToken;
      try {
        doctorToken = generateAgoraToken(channelName, doctorUid, 'publisher', 7200);`;

const replace1 = `      // توليد Tokens (صلاحية ساعتين = 7200 ثانية)
      let doctorToken;
      let patientToken;
      try {
        doctorToken = generateAgoraToken(channelName, doctorUid, 'publisher', 7200);
        patientToken = generateAgoraToken(channelName, patientUid, 'publisher', 7200);`;

const target2 = `          transaction.update(appointmentRef, {
            agoraChannelName: channelName,
            agoraUid: patientUid,
            doctorAgoraToken: doctorToken,`;

const replace2 = `          transaction.update(appointmentRef, {
            agoraChannelName: channelName,
            agoraToken: patientToken, // ✅ Stored so patient client has immediate credentials
            agoraUid: patientUid,
            doctorAgoraToken: doctorToken,`;

const target3 = `      // إرسال VoIP notification للمريض
      let notificationFailed = false;
      try {
        await sendVoIPNotification({
          patientId: appointment.patientId,
          doctorName: appointment.doctorName,
          appointmentId: appointmentId,
          agoraChannelName: channelName,
        });`;

const replace3 = `      // إرسال VoIP notification للمريض
      let notificationFailed = false;
      try {
        await sendVoIPNotification({
          patientId: appointment.patientId,
          doctorName: appointment.doctorName,
          appointmentId: appointmentId,
          agoraChannelName: channelName,
          agoraToken: patientToken,
          agoraUid: patientUid,
        });`;

// 2. In sendVoIPNotification: extract agoraToken, agoraUid and pass to voipPayload and message.data
const target4 = `async function sendVoIPNotification(data) {
  const { patientId, doctorName, appointmentId, agoraChannelName } = data;`;

const replace4 = `async function sendVoIPNotification(data) {
  const { patientId, doctorName, appointmentId, agoraChannelName, agoraToken, agoraUid } = data;`;

const target5 = `    const voipPayload = {
      type: 'incoming_call',
      appointmentId: appointmentId,
      doctorName: doctorName,
      callerName: doctorName,
      channelName: channelName,
      agoraChannelName: agoraChannelName,
    };`;

const replace5 = `    const voipPayload = {
      type: 'incoming_call',
      appointmentId: appointmentId,
      doctorName: doctorName,
      callerName: doctorName,
      channelName: channelName,
      agoraChannelName: agoraChannelName,
      agoraToken: agoraToken || '',
      agoraUid: agoraUid ? String(agoraUid) : '',
    };`;

const target6 = `      data: {
        type: 'incoming_call',
        appointmentId: appointmentId,
        doctorName: doctorName,
        callerName: doctorName,
        patientId: patientId,
        channelName: channelName,
        agoraChannelName: agoraChannelName,
        // Timestamp helps the client discard stale pushes
        sentAt: new Date().toISOString(),
      },`;

const replace6 = `      data: {
        type: 'incoming_call',
        appointmentId: appointmentId,
        doctorName: doctorName,
        callerName: doctorName,
        patientId: patientId,
        channelName: channelName,
        agoraChannelName: agoraChannelName,
        agoraToken: agoraToken || '',
        agoraUid: agoraUid ? String(agoraUid) : '',
        // Timestamp helps the client discard stale pushes
        sentAt: new Date().toISOString(),
      },`;

// 3. In patientJoinCall: allow join if callSessionActive === true
const target7 = `        const appointmentStatus = appointment.status;
        if (!['calling', 'in_progress', 'missed'].includes(appointmentStatus)) {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'This meeting is no longer available'
          );
        }`;

const replace7 = `        const appointmentStatus = appointment.status;
        const isSessionActive = appointment.callSessionActive === true;
        if (!['calling', 'in_progress', 'missed'].includes(appointmentStatus) && !isSessionActive) {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'This meeting is no longer available'
          );
        }`;

// Check all targets
const targets = [
  { name: 'target1', target: target1, replace: replace1 },
  { name: 'target2', target: target2, replace: replace2 },
  { name: 'target3', target: target3, replace: replace3 },
  { name: 'target4', target: target4, replace: replace4 },
  { name: 'target5', target: target5, replace: replace5 },
  { name: 'target6', target: target6, replace: replace6 },
  { name: 'target7', target: target7, replace: replace7 },
];

let allFound = true;
for (const item of targets) {
  // Normalize both to LF for matching
  const normContent = content.replace(/\r\n/g, '\n');
  const normTarget = item.target.replace(/\r\n/g, '\n');
  if (!normContent.includes(normTarget)) {
    console.error('Target not found: ' + item.name);
    allFound = false;
  }
}

if (!allFound) {
  process.exit(1);
}

// Perform replacement
for (const item of targets) {
  const isCrlf = content.includes('\r\n');
  const findStr = isCrlf ? item.target.replace(/\r?\n/g, '\r\n') : item.target.replace(/\r\n/g, '\n');
  const replStr = isCrlf ? item.replace.replace(/\r?\n/g, '\r\n') : item.replace.replace(/\r\n/g, '\n');
  content = content.replace(findStr, replStr);
}

fs.writeFileSync(filePath, content, 'utf8');
console.log('Successfully patched functions/index.js');
