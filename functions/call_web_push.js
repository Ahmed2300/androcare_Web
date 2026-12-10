'use strict';

/**
 * منشئ رسائل FCM الويبية لمكالمات AndroCare360 (المرحلة 3).
 * data-only دائماً: Service Worker هو من يعرض إشعار الرنين (requireInteraction)،
 * بينما call_ended/cancel_call تُستخدم لمسح الرنين ونبث للصفحة عبر postMessage.
 * TTL: الرنين/الفوات 60 ثانية (نافذة رنين + هامش)، والمسح 0 (لا قيمة بعد التأخر).
 */
const WEB_ORIGIN = 'https://androcare360.web.app';
const RING_TTL_SECONDS = '60';
const DISMISS_TTL_SECONDS = '0';
const NON_DISMISS_TYPES = new Set(['incoming_call', 'missed_call']);

function buildWebCallPushConfig(webToken, data) {
  if (!webToken || typeof webToken !== 'string') {
    throw new Error('buildWebCallPushConfig: webToken مطلوب');
  }
  if (!data || !data.appointmentId) {
    throw new Error('buildWebCallPushConfig: appointmentId مطلوب');
  }
  const ttl = NON_DISMISS_TYPES.has(data.type) ? RING_TTL_SECONDS : DISMISS_TTL_SECONDS;
  return {
    token: webToken,
    data: Object.assign({}, data, { platform: 'web' }),
    webpush: {
      headers: { URGENCY: 'high', TTL: ttl },
      fcmOptions: {
        link: `${WEB_ORIGIN}/?appointment=${encodeURIComponent(String(data.appointmentId))}`,
      },
    },
  };
}

module.exports = { WEB_ORIGIN, buildWebCallPushConfig };
