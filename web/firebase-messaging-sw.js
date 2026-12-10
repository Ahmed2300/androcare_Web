/* firebase-messaging-sw.js — AndroCare360 PWA (المرحلة 3)
 * إصدار Firebase JS مثبّت على 11.9.1 مطابقاً لإصدار الحزمة المبنية
 * (تحقق عند ترقية firebase_messaging من pubspec.lock وحدّث الإصدارين معاً).
 */
importScripts('https://www.gstatic.com/firebasejs/11.9.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.9.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyCCAvjopqHF0_1e3_NuoH6wNJCof8ReptU',
  appId: '1:375824242048:web:8bbdea84f709a608ea5d65',
  messagingSenderId: '375824242048',
  projectId: 'elajtech-fc804',
  authDomain: 'elajtech-fc804.firebaseapp.com',
  storageBucket: 'elajtech-fc804.firebasestorage.app',
});

self.addEventListener('install', (event) => {
  event.waitUntil(self.skipWaiting());
});
self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

const messaging = firebase.messaging();

// المرحلة 3: المكالمات حية على الويب — الرنين عبر إشعار requireInteraction + بث للصفحة.
const INCOMING_CALL_TYPE = 'incoming_call';
const RING_DISMISS_TYPES = ['call_ended', 'cancel_call'];
const RING_TAG = 'androcare360-incoming_call';

function broadcastToClients(message) {
  self.clients.matchAll({ type: 'window', includeUncontrolled: true })
    .then((list) => list.forEach((client) => client.postMessage(message)));
}

messaging.onBackgroundMessage((payload) => {
  const data = payload.data || {};
  const type = data.type;

  // إنهاء/إلغاء: صفّر إشعار الرنين وبلّغ الصفحة (إن كانت حية)
  if ((data.action === 'end_call') || RING_DISMISS_TYPES.indexOf(type) !== -1) {
    self.registration.getNotifications({ tag: RING_TAG })
      .then((notifications) => notifications.forEach((n) => n.close()));
    broadcastToClients({ kind: 'call_event', data });
    return;
  }

  // مكالمة واردة: إشعار رنين دائم + بث فوري للصفحة الحية مع أزرار تفاعلية
  if (type === INCOMING_CALL_TYPE) {
    broadcastToClients({ kind: 'call_event', data });
    return self.registration.showNotification('مكالمة واردة', {
      body: `${data.callerName || 'طبيبك'} يتصل بك الآن — انقر للرد على المكالمة`,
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
  }

  // مكالمة فائتة: رسالة عربية من data (الرسائل الويبية data-only — لا notification payload)
  if (type === 'missed_call') {
    const doctor = data.doctorName || 'طبيبك';
    return self.registration.showNotification('مكالمة فائتة', {
      body: `فوّتك مكالمة من ${doctor} — افتح التطبيق لمعرفة التفاصيل`,
      icon: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: 'androcare360-missed_call',
      data,
    });
  }

  // الأنواع المعلوماتية الأخرى: إشعار عادي (data-only من sendToUser)
  // حارس ضد التكرار: إذا وصلت رسالة تحمل payload.notification فإن firebase-messaging-compat
  // يعرضها تلقائياً — فلا نعيد استدعاء showNotification لتجنب الظهور مرتين على أندرويد.
  if (payload.notification) {
    return;
  }
  const title = data.title || 'إشعار جديد';
  const body = data.body || '';
  const tagSuffix = data.appointmentId ? '-' + data.appointmentId : '';
  // return إلزامي لـ iOS 16.4+ Safari Web Push حتى ينتظر المتصفح showNotification داخل waitUntil
  return self.registration.showNotification(title, {
    body: body,
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    lang: 'ar',
    dir: 'rtl',
    tag: 'androcare360-' + (type || 'general') + tagSuffix,
    data: data,
  });
});

// النقر على الإشعار: ركّز نافذة PWA المفتوحة مع بث بيانات المكالمة أو افتح الرابط مباشرة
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
    ? new URL(`/?appointment=${encodeURIComponent(appointmentId)}`, self.location.origin).href
    : self.location.origin + '/';

  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (let i = 0; i < clientList.length; i++) {
        const client = clientList[i];
        if (client.url.indexOf(self.location.origin) === 0) {
          client.postMessage({ kind: 'call_event', data });
          if ('focus' in client) {
            client.focus();
          }
          if (appointmentId && 'navigate' in client) {
            client.navigate(targetUrl);
          }
          return;
        }
      }
      return self.clients.openWindow(targetUrl);
    })
  );
});
