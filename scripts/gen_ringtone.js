// scripts/gen_ringtone.js — يولد نغمة رنين أمريكية مزدوجة (440+480Hz) 2.4s بحلقة نظيفة
'use strict';
const fs = require('fs');
const path = require('path');

const sr = 22050, ringLen = 1.2, silenceLen = 1.2, dur = ringLen + silenceLen;
const n = Math.floor(sr * dur);
const buf = Buffer.alloc(44 + n * 2);
buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * 2, 4); buf.write('WAVE', 8);
buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20);
buf.writeUInt16LE(1, 22); buf.writeUInt32LE(sr, 24); buf.writeUInt32LE(sr * 2, 28);
buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34); buf.write('data', 36);
buf.writeUInt32LE(n * 2, 40);
for (let i = 0; i < n; i++) {
  const t = i / sr;
  const inRing = t < ringLen;
  const edge = Math.min(t, ringLen - t);
  const fade = Math.max(0, Math.min(1, edge / 0.01)); // تبديد 10ms ضد النقرات
  const s = inRing
    ? 0.3 * fade * (Math.sin(2 * Math.PI * 440 * t) + Math.sin(2 * Math.PI * 480 * t))
    : 0;
  buf.writeInt16LE(
    Math.max(-32768, Math.min(32767, Math.round(s * 32767))),
    44 + i * 2,
  );
}
const out = path.join(__dirname, '..', 'assets', 'sounds', 'incoming_call.wav');
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, buf);
console.log('written', out, buf.length, 'bytes');
