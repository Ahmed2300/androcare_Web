const fs = require('fs');

const filePath = 'web/firebase-messaging-sw.js';
let content = fs.readFileSync(filePath, 'utf8');

const target = `  // مكالمة واردة: إشعار رنين دائم + بث فوري للصفحة الحية
  if (type === INCOMING_CALL_TYPE) {
    broadcastToClients({ kind: 'call_event', data });
    return self.registration.showNotification('مكالمة واردة', {
      body: \`\${data.callerName || 'طبيبك'} — مكالمة فيديو طبية. انقر للفتح\`,
      icon: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: RING_TAG,
      requireInteraction: true,
      renotify: true,
      vibrate: [400, 200, 400, 200, 400],
      data,
    });
  }`;

const replace = `  // مكالمة واردة: إشعار رنين دائم + بث فوري للصفحة الحية مع أزرار تفاعلية
  if (type === INCOMING_CALL_TYPE) {
    broadcastToClients({ kind: 'call_event', data });
    return self.registration.showNotification('مكالمة واردة', {
      body: \`\${data.callerName || 'طبيبك'} يتصل بك الآن — انقر للرد على المكالمة\`,
      icon: '/icons/Icon-192.png',
      badge: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: RING_TAG,
      requireInteraction: true,
      renotify: true,
      vibrate: [500, 200, 500, 200, 500, 200, 500],
      actions: [
        { action: 'accept', title: '📞 رد / فتح المكالمة' },
        { action: 'decline', title: '✕ رفض' },
      ],
      data,
    });
  }`;

const isCrlf = content.includes('\r\n');
const findStr = isCrlf ? target.replace(/\r?\n/g, '\r\n') : target.replace(/\r\n/g, '\n');
const replStr = isCrlf ? replace.replace(/\r?\n/g, '\r\n') : replace.replace(/\r\n/g, '\n');

if (!content.includes(findStr)) {
  console.error('Target not found in firebase-messaging-sw.js');
  process.exit(1);
}

content = content.replace(findStr, replStr);

// Also update notificationclick to handle action === 'decline'
const targetClick = `// النقر على الإشعار: ركّز نافذة PWA المفتوحة مع بث بيانات المكالمة أو افتح الرابط مباشرة
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  const appointmentId = data.appointmentId;
  const targetUrl = appointmentId
    ? new URL(\`/?appointment=\${encodeURIComponent(appointmentId)}\`, self.location.origin).href
    : self.location.origin + '/';`;

const replaceClick = `// النقر على الإشعار: ركّز نافذة PWA المفتوحة مع بث بيانات المكالمة أو افتح الرابط مباشرة
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  const appointmentId = data.appointmentId;
  const action = event.action;

  if (action === 'decline') {
    broadcastToClients({ kind: 'call_event', data: Object.assign({}, data, { type: 'cancel_call' }) });
    return;
  }

  const targetUrl = appointmentId
    ? new URL(\`/?appointment=\${encodeURIComponent(appointmentId)}\`, self.location.origin).href
    : self.location.origin + '/';`;

const findClickStr = isCrlf ? targetClick.replace(/\r?\n/g, '\r\n') : targetClick.replace(/\r\n/g, '\n');
const replClickStr = isCrlf ? replaceClick.replace(/\r?\n/g, '\r\n') : replaceClick.replace(/\r\n/g, '\n');

if (content.includes(findClickStr)) {
  content = content.replace(findClickStr, replClickStr);
}

fs.writeFileSync(filePath, content, 'utf8');
console.log('Successfully patched firebase-messaging-sw.js');
