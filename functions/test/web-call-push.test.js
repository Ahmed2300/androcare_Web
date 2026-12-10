'use strict';
const { WEB_ORIGIN, buildWebCallPushConfig } = require('../call_web_push');

describe('buildWebCallPushConfig', () => {
  it('incoming_call: data-only مع URGENCY عالٍ وTTL موجب قصير (يتحمل انقطاعاً لحظياً)', () => {
    const cfg = buildWebCallPushConfig('web-token-1', {
      type: 'incoming_call',
      appointmentId: 'appt123',
      callerName: 'د. أحمد',
    });
    expect(cfg.token).toBe('web-token-1');
    expect(cfg.data.platform).toBe('web');
    expect(cfg.data.type).toBe('incoming_call');
    expect(cfg.data.appointmentId).toBe('appt123');
    expect(cfg.notification).toBeUndefined(); // data-only: SW هو من يعرض إشعار الرنين
    expect(cfg.android).toBeUndefined();
    expect(cfg.apns).toBeUndefined();
    expect(cfg.webpush.headers.URGENCY).toBe('high');
    expect(cfg.webpush.headers.TTL).toBe('60');
    expect(cfg.webpush.fcmOptions.link).toBe(`${WEB_ORIGIN}/?appointment=appt123`);
  });

  it('call_ended/cancel_call: TTL صفر (عديمة القيمة إن تأخرت)', () => {
    for (const type of ['call_ended', 'cancel_call']) {
      const cfg = buildWebCallPushConfig('t', { type, appointmentId: 'a1', action: 'end_call' });
      expect(cfg.webpush.headers.TTL).toBe('0');
    }
  });

  it('missed_call: TTL موجب مثل الرنين', () => {
    const cfg = buildWebCallPushConfig('t', { type: 'missed_call', appointmentId: 'a1' });
    expect(cfg.webpush.headers.TTL).toBe('60');
  });

  it('يرمي على webToken فارغ وappointmentId مفقود', () => {
    expect(() => buildWebCallPushConfig('', { type: 'incoming_call', appointmentId: 'a' })).toThrow(/webToken/);
    expect(() => buildWebCallPushConfig('t', { type: 'incoming_call' })).toThrow(/appointmentId/);
  });
});
