# المرحلة 3 — المكالمات الحية على الويب (Agora Web + UX المكالمة الواردة) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**الهدف (Goal):** تمكين المريض من استقبال مكالمات الفيديو الطبية داخل المتصفح (androcare360.web.app): رنين حقيقي مع UX مكالمة واردة، قبول/رفض، محادثة فيديو/صوت حية عبر Agora Web SDK، وإنهاء نظيف — مع بقاء تدفق الموبايل المجرَّب دون أي تغيير سلوكي.

**المعمارية (Architecture):** حزمة `agora_rtc_engine 6.5.4` لا تدعم الويب إطلاقاً (لا مجلد `web` في الحزمة ولا `agora_rtc_engine_web` في pubspec.lock)، لذلك يُبنى محرك مكالمات ويب جديد `WebCallEngine` عبر `dart:js_interop` مع Agora Web SDK 4.x (تحميل ديناميكي للسكريبت). دورة حياة المكالمة على الويب يديرها **Firestore كمصدر الحقيقة** (مستند `appointments/{id}` وحوله `callStatus/callSessionActive`) مع **FCM كوسيلة إيقاظ فقط** (data-only بـ webpush headers إلى `fcmTokenWeb`؛ Service Worker يعرض إشعار رنين `requireInteraction` ويبثّ للصفحة). الطبيب يبقى على تطبيق الموبايل دون تغيير.

**Tech Stack:** Flutter Web (Dart 3.9 / `dart:js_interop` + `package:web` ^1.1.1 موجود فعلاً)، Agora Web SDK 4.x (CDN)، Firebase Functions (Node, `functions/index.js`)، FCM HTTP v1 (`webpush` config)، Firestore (قاعدة مسماة `elajtech`)، Jest عبر `jest.config.standalone.js` للمحاكي + `firebase emulators` لاختبارات المكالمات.

## Global Constraints (من قواعد المشروع وتاريخ التنفيذ)

- **لا تغيير سلوكي على تدفق الموبايل**: كل التعديلات في ملفات مشتركة (`call_handler_mixin.dart`, `fcm_service.dart`, `functions/index.js`) يجب أن تكون مُقنَّعة بـ `kIsWeb` أو تعديل إضافي (additive) لا يغير مسار الجوال.
- **نصوص المستخدم عربية RTL** بالكامل (نفس أسلوب `firebase-messaging-sw.js` وشاشة الموبايل).
- **مفتاح Agora App Certificate يبقى سيرفري فقط** — العميل يستلم توكن جاهزاً من `patientJoinCall`/`startAgoraCall` فقط (`AgoraConfig.appId = 'f9ff6f5ab52c43d0ab7ba76fcee25dbf'` في `lib/core/config/agora_config.dart:9`).
- **قاعدة Firestore المسماة**: كل كود Firestore في تدفق المكالمات يستخدم `getIt<FirebaseFirestore>()` (مسجلة على القاعدة `elajtech` في `lib/core/di/firebase_module.dart:25`). يُمنع استخدام `FirebaseFirestore.instance` في كود الويب الجديد.
- **jest standalone allowlist**: أي ملف اختبار جديد بلا محاكي يجب إضافته صراحة إلى `functions/jest.config.standalone.js` (درس موثق من المرحلة السابقة).
- **build_web.ps1 إلزامي لكل نشر ويب** (يتحقق من مفتاحي reCAPTCHA وVAPID) ثم `firebase deploy --only hosting:pwa --project elajtech-fc804`.
- **أتمتة Flutter web**: IAB يتجمد عند App Check — الاختبار الحي بكروم حقيقي + CDP عبر WebSocket فقط (درس 2026-09-20).
- **`FieldValue.serverTimestamp()` لا `Timestamp.now()`** في أي كتابة جديدة من Cloud Functions.
- **enforceAppCheck يبقى `false`** على callables المكالمات (حالة قائمة معلقة — يوثَّق ولا يُغيَّر في هذه المرحلة).
- كل مهمة TDD: اختبار فاشل → تنفيذ → اختبار ناجح → Commit. وبعد أي تعديل كود/اختبارات: حرسا `clean-code-guard` و`test-guard` (§15.1/§15.2) قبل الCommit.
- **لا تُنفَّذ هذه الخطة قبل موافقة المالك** على قرارات القسم التالي (مراجعة §15.3 اكتملت — انظر §4 سجل المراجعة).

---

## 0) وضع الكود الحالي (حقائق مثبتة بالفحص 2026-09-21، ومصححة بعد المراجعة الخصمية)

ما يلي خلاصة الفحص الذي بُنيت عليه الخطة — المُنفِّذ يفترض أنه لا يعرف شيئاً سواه:

| الحقيقة | الدليل |
|---|---|
| المكالمات على الويب **مستحيلة اليوم بالتصميم** عبر 3 طبقات: (1) الخادم يرسل المكالمات إلى `fcmToken` الجوال فقط، (2) `web/firebase-messaging-sw.js:18-31` يفلتر كل أنواع المكالمات، (3) `fcm_service.dart:1041-1043` (`isCallRelatedMessage`) يتجاهلها في فرع الويب | تقرير الفحص؛ الكود قائم |
| `agora_rtc_engine 6.5.4` **لا يدعم الويب** (مجلدات الحزمة: android/ios/macos/windows فقط؛ لا حزمة `agora_rtc_engine_web` في pubspec.lock) | pub cache + pubspec.lock |
| `web/index.html` (31 سطراً) **لا يحمّل Agora Web SDK** إطلاقاً | الفحص |
| تدفق المكالمة الحالي (موبايل): الطبيب `startAgoraCall` (functions/index.js:1037) يكتب على مستند الموعد `agoraChannelName/agoraUid/doctorAgoraToken/callStatus:calling/callSessionActive` ويرسل **data-only FCM** `type:incoming_call` عبر `sendVoIPNotification` (:1540) + مسار APNs VoIP (:1492)؛ المريض يقبل من CallKit → `notifyPatientAnswered` (:1764) → `patientJoinCall` (:2269) يولّد توكناً جديداً 7200s وuid عشوائياً **كل استدعاء** (:2359-2365) | functions/index.js |
| حالة المكالمة كلها على مستند الموعد (لا مجموعة `calls`): `callStatus` ∈ calling/ringing/patient_answered/declined/ended/cancelled/missed، `status` ∈ calling/in_progress/missed/ended_pending_confirmation/...، `callSessionActive`, `callSessionId`؛ اسم القناة `appointment_${appointmentId}_${Date.now()}` (:1317) | explore report §3 |
| توقيعات الأغلفة الفعلية في `lib/core/services/video_consultation_service.dart`: `endVideoCall({appointmentId})` :297، `notifyPatientAnswered({appointmentId})` :303، `patientJoinCall({appointmentId, patientId}) → Future<AgoraCallData>` :335 (class عند :477 بحقول `agoraToken/channelName/uid`)، `renewAgoraToken({appointmentId, channelName, currentUid}) → Future<String>` :436، `cancelCall` :323. **لا يوجد غلاف `endAgoraCall` ولا `handleCallDeclined`** (الرفض اليوم يُرسل من `voip_call_service.dart:1091` مباشرة) | الكود |
| `logCallEvent(logData)` في functions/index.js:919 تأخذ **كائناً واحداً** `{eventType, appointmentId, userId, metadata}` (لا وسائط موضعية) | functions/index.js:919-947 |
| `IncomingCallScreen` (lib/features/patient/consultation/presentation/screens/incoming_call_screen.dart) **كود ميت** — لا يُستدعى من أي مكان (الرنين الفعلي CallKit أصلي) | grep |
| `AgoraVideoCallScreen` (1823 سطراً) مرتبط بـ `AgoraVideoView/VideoViewController` الأصليين + `dart:io` + CallKit — **لا يعمل على الويب** ولا يُعدَّل في هذه الخطة إلا ما اقتضته T6 | explore report §2 |
| `endAgoraCall` (:1806) يرسل data-only `type:call_ended, action:end_call` للمستلم؛ `cancelCall` (:2250)؛ `handleMissedCall` (:2118) يرسل `missed_call` notification+data للمريض عبر `sendMissedCallNotification` (:476) | functions/index.js |
| `sendToUser` (:2915-2996) هو النمط المرجعي للإرسال المزدوج `fcmToken+fcmTokenWeb` مع تنظيف التوكنات الميتة — **لا `webpush` config موجود في أي مكان بعد** | functions/index.js |
| `renewAgoraToken` (functions/index.js:2404-2438) **بلا أي تحقق مشاركة**: أي مستخدم مصادق يولّد توكن لأي channel/uid — تصلحه T8 | functions/index.js |
| `*ForTest` callables (:3374-:3602) **محصّنة أصلاً** بـ `assertEmulatorOnlyTestHook()` (:621-628) التي ترمي `permission-denied` خارج المحاكي — تصحيح لتقرير استكشاف سابق كان ظنه أنها مفعلة بالإنتاج بلا حماية | functions/index.js:621, :3374-:3602 |
| توكن الطبيب `doctorAgoraToken` يُخزَّن نصاً صريحاً على مستند الموعد (startAgoraCall:1376) | functions/index.js |
| اختبارات المكالمات في Functions تتطلب محاكي Firebase (`jest.config.js`)؛ أما `jest.config.standalone.js` فقائمة سماح تستثني كل اختبارات المكالمات | jest configs |
| الموقع الحي: `https://androcare360.web.app` — حساب اختبار مريض: `انظر info.txt` | ذاكرة المشروع |
| إشعار نقر الخلفية يفتح/يركز جذر التطبيق فقط (قيد موثق في SW:50-53) — الويب يستقبل `?appointment=<id>` في الرابط لتعويض ذلك | firebase-messaging-sw.js |
| `web: ^1.1.1` تبعية مباشرة قائمة أصلاً (pubspec.yaml:35) | pubspec.yaml |

---

## 1) القرارات المعمارية (تحتاج موافقة المالك — ملخص للمناقشة)

| # | القرار | البديل المرفوض والسبب |
|---|---|---|
| D1 | محرك ويب جديد بـ `dart:js_interop` فوق Agora Web SDK 4.x بتحميل ديناميكي (لا يثقل إقلاع PWA) | النزول إلى `agora_rtc_engine 5.x` (يدعم ويب) = كسر الموبايل المجرَّب؛ WebView مضمّن = أداء وصلاحيات رديئة |
| D2 | **Firestore مصدر الحقيقة** لدورة حياة مكالمة الويب (مستمع على مستند الموعد) وFCM للإيقاظ فقط | الاعتماد على FCM وحده = هشاشة data-only على الويب (throttling/متصفح مغلق) |
| D3 | حدود التغطية: متصفح **مغلق تماماً** = لا توصيل موثوق لإشعارات push → يُغطى بمسار `missed_call` اللاحق (إشعار عادي). التغطية المضمونة: تبويب مفتوح (أمامي/خلفي) + متصفح شغّال. `incoming_call` يُرسل بـ TTL موجب قصير (60s) ليتحمل انقطاع لحظي في التسليم، بينما `call_ended/cancel_call` بـ TTL:0 (عديمة القيمة إن تأخرت) | Wake للنظام من إغلاق كامل غير مضمون على كروم سطح المكتب أصلاً |
| D4 | **شاشة ويب مستقلة** `WebVideoCallScreen` بدل تعديل شاشة الموبايل (عزل المخاطر على الشاشة المجرّبة)؛ التكرار المتعمد لمنطق مستمع الحالة يُوثَّق ويُوَحَّد لاحقاً في تنظيف ما بعد المرحلة | استخراج mixin مشترك الآن = مسّ 1823 سطراً مجرّبة بدون حاجة |
| D5 | تحصينات مرفقة ضمن المرحلة: (أ) `renewAgoraToken` تحقق مشاركة — فجوة حقيقية قائمة، (ب) **التحقق فقط** أن `*ForTest` محصّنة (موجودة أصلاً بـ `assertEmulatorOnlyTestHook`)، (ج) التحقق من استخدام `doctorAgoraToken` وإزالة تخزينه إن لم يُقرأ من أي عميل | تأجيلها = يوسّع سطح الهجوم مع أول مكالمة ويب |
| D6 | المتصفحات المستهدفة: Chrome/Edge (سطح مكتب + Android) أولاً؛ Safari/على iOS PWA تثبيتاً = قائمة تحقق يدوية فقط (web push على iOS يتطلب iOS ≥16.4 + تثبيت PWA) | دعم Safari معتمد من اليوم = مجهول اختبار أكبر من نطاق أسبوع |
| D7 | نغمة الرنين تُولَّد برمجياً (WAV مزدوج النغمة 440+480Hz عبر سكريبت Node مرفق) — بلا تبعية خارجية أو ترخيص | ملف مرخّص من الإنترنت = التزام ترخيص + حزمة أكبر |

**مدخلات مطلوبة من المالك قبل T10 (E2E الحي):** حساب طبيب اختباري بكلمة مرور معروفة (لبناء توكن REST للأتمتة) — أو الموافقة على تشغيل خطوات الطبيب يدوياً من الجهاز.

---

## 2) تدفق الويب المستهدف (Reference Flow)

```
الطبيب (موبايل) startAgoraCall
   ├─ Firestore: appointments/{id} ← callStatus:calling, callSessionActive:true, agoraChannelName
   ├─ FCM جوال (data-only → CallKit) — كما هو دون تغيير
   └─ FCM ويب (جديد T1): data-only + webpush{URGENCY:high, TTL:60 للرنين/0 للمسح, link:?appointment=id} → fcmTokenWeb
          ├─ تبويب أمامي: FCMService.onMessage → WebCallCoordinator → غطاء رنين + صوت + مستمع مستند الموعد
          ├─ تبويب خلفي/مغلق ومتصفح شغّال: SW onBackgroundMessage → إشعار requireInteraction "مكالمة واردة"
          │     + postMessage للصفحة (إن كانت حية) → نفس غطاء الرنين
          │     └─ النقر على الإشعار: focus/open الجذر مع ?appointment=id → الرنين يُستأنف من المستند
          └─ متصفح مغلق: (قيد موثق D3) → missed_call لاحقاً كإشعار عادي
المريض يقبل ← notifyPatientAnswered + patientJoinCall({appointmentId, patientId}) → AgoraCallData{token,channel,uid}
        ← loadAgoraWebSdk → client.join → publish(mic+cam) → WebVideoCallScreen
        ← مستمع المستند يدير: patient_answered/declined/cancelled/ended/missed
الطبيب ينتهي endAgoraCall ← FCM ويب call_ended (جديد T1) → مسح الرنين/خروج + ملخص + leave
رفض المريض ← handleCallDeclined (غلاف Dart جديد في T6 ← callable موجود :2231) ← إشعار الطبيب (موجود) — ويب: إخفاء الغطاء فقط
```

---

## 3) هيكل الملفات

```
Create:
  functions/call_web_push.js                              (منشئ webpush نقي قابل للاختبار المستقل)
  functions/test/web-call-push.test.js                    (jest standalone)
  scripts/gen_ringtone.js                                 (مولد WAV)
  assets/sounds/incoming_call.wav                          (ناتج المولد)
  lib/core/call/web/ring_tone_player.dart                 (واجهة + conditional export)
  lib/core/call/web/ring_tone_player_web.dart             (Audio API)
  lib/core/call/web/ring_tone_player_stub.dart            (no-op للـ VM tests وغير الويب)
  lib/core/call/web/incoming_call_ring_controller.dart    (حلقة الرنين + autoplay guard)
  lib/core/call/web/agora_web_sdk_bindings.dart           (أنواع js_interop الخام)
  lib/core/call/web/web_call_engine.dart                  (المحرك: join/publish/subscribe/events)
  lib/core/call/web/web_call_session.dart                 (آلة حالة الجلسة — منطق نقي قابل للاختبار)
  lib/core/call/call_status_utils.dart                    (دالة isTerminalCallStatus النقية المشتركة — جولة 2)
  lib/core/call/web/web_call_coordinator.dart             (الرنين/القبول/الرفض/التوجيه/مدخلات SW+FCM+رابط)
  lib/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart
  lib/features/patient/consultation/presentation/screens/web_video_call_screen.dart
  test/core/call/web/incoming_call_ring_controller_test.dart
  test/core/call/web/web_call_session_test.dart
  test/core/call/call_status_utils_test.dart
  test/core/call/web/web_call_coordinator_test.dart
  test/features/patient/consultation/web_video_call_screen_test.dart   (@TestOn('browser'))
Modify:
  functions/index.js                                      (إرسالات الويب T1 + تحصين renewAgoraToken T8)
  functions/jest.config.standalone.js                     (allowlist)
  web/firebase-messaging-sw.js                            (T2)
  lib/core/services/video_consultation_service.dart       (T6 — غلاف handleCallDeclined الإضافي فقط)
  lib/core/services/fcm_service.dart:1041-1044            (T6 — فرع الويب فقط)
  lib/features/auth/presentation/mixins/call_handler_mixin.dart:64-85  (T6 — تفعيل منسق الويب)
  lib/core/di/injection_container.dart                    (T6 — تسجيل المنسق)
  pubspec.yaml                                            (assets/sounds/ فقط — web: موجودة)
  functions/test/voip-notification-logging.test.js        (T1 — توسعة)
  test/core/services/fcm_service_web_test.dart            (T6 — تحديث الدلالة)
  docs/pwa-web-build.md                                   (T10 — القيود المعروفة)
Deploy/Verify:
  build_web.ps1 → firebase deploy hosting:pwa + functions  (T9/T10)
```

**لا يُعدَّل في هذه المرحلة:** `agora_video_call_screen.dart`، `voip_call_service.dart`، `agora_service.dart`، قواعد Firestore (لا تغيير مخطط — لا مجموعات جديدة ولا استعلامات مركّبة جديدة)، تدفق CallKit الجوال.

---

### Task 1: الخادم — إرسال مكالمات الويب إلى `fcmTokenWeb`

**Files:**
- Create: `functions/call_web_push.js`
- Create: `functions/test/web-call-push.test.js`
- Modify: `functions/index.js` (sendVoIPNotification ~:1540، endAgoraCall ~:1925-1935، sendMissedCallNotification ~:476، cancelCall ~:2250)
- Modify: `functions/jest.config.standalone.js` (allowlist)
- Test: `functions/test/voip-notification-logging.test.js` (توسعة)

**Interfaces:**
- Produces: `require('./call_web_push')` → `{ WEB_ORIGIN: string, buildWebCallPushConfig(webToken: string, data: object) → object }` — تستخدمه كل مواضع إرسال المكالمات في index.js.
- Produces (side-effect): رسائل FCM ويب بـ `data.type` = `incoming_call|call_ended|missed_call|cancel_call` مع `data.appointmentId` و`data.platform:'web'`، TTL='60' للرنين و'0' للمسح (D3) — T2 وT6 تعتمد هذه العقود حرفياً.

- [ ] **Step 1: الاختبار الفاشل الأول (اختبار مستقل بلا محاكي)**

```js
// functions/test/web-call-push.test.js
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
```

- [ ] **Step 2: تشغيل للتأكد من الفشل**

Run: `cd functions && npx jest test/web-call-push.test.js --config jest.config.standalone.js`
Expected: FAIL — `Cannot find module '../call_web_push'`

- [ ] **Step 3: تنفيذ المنشئ النقي**

```js
// functions/call_web_push.js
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
```

- [ ] **Step 4: تشغيل حتى النجاح**

Run: `cd functions && npx jest test/web-call-push.test.js --config jest.config.standalone.js`
Expected: PASS (4 tests)

- [ ] **Step 5: إضافة الملف إلى allowlist الـ standalone** (درس موثق: قائمة سماح)

في `functions/jest.config.standalone.js` أضف `'**/test/web-call-push.test.js'` إلى مصفوفة `testMatch`.

- [ ] **Step 6: wire في index.js — إرسال مزدوج لكل مواضع المكالمات**

أعلى `functions/index.js` (بجوار بقية الـ requires):

```js
const { buildWebCallPushConfig } = require('./call_web_push');
```

أضف هيلبراً واحداً بجوار `sendToUser` (:2915) يكرر نمط تنظيف التوكن الميت الموجود هناك. **تنبيه:** `logCallEvent` (:919) تأخذ كائناً واحداً `{eventType, appointmentId, userId, metadata}`:

```js
/**
 * إرسال مكالمة إلى توكن الويب مع تنظيفه عند الموت.
 * يُسجل في call_logs بنفس النمط الكنسي لأحداث FCM (T037).
 */
async function sendWebCallMessage(uid, data, contextTag) {
  const snap = await db.collection('users').doc(uid).get();
  const webToken = snap.get('fcmTokenWeb');
  if (!webToken) return false;
  try {
    await admin.messaging().send(buildWebCallPushConfig(webToken, data));
    await logCallEvent({
      eventType: `fcm_web_delivered_${data.type}`,
      appointmentId: data.appointmentId,
      userId: uid,
      metadata: { contextTag },
    });
    return true;
  } catch (err) {
    if (err && err.code === 'messaging/registration-token-not-registered') {
      await db.collection('users').doc(uid).update({
        fcmTokenWeb: admin.firestore.FieldValue.delete(),
        fcmTokenWebUpdatedAt: admin.firestore.FieldValue.delete(),
      });
    }
    await logCallEvent({
      eventType: `fcm_web_failed_${data.type}`,
      appointmentId: data.appointmentId,
      userId: uid,
      metadata: { contextTag, error: err && err.message ? err.message : String(err) },
    });
    return false;
  }
}
```

> ملاحظة تنفيذ: `db` و`admin` متاحان كنطاق علوي في index.js (نفس ما تستخدمه `sendToUser`). إن كانت أسماء حقول `logCallEvent` الإلزامية مختلفة (افحص :919-947) فالتزم بها. مواضع الإرسال الأربعة (بعد الإرسال الجوال الموجود دون تعديله):
> 1. `sendVoIPNotification` (:1540): `await sendWebCallMessage(patientId, callData, 'incoming_call');`
> 2. `endAgoraCall` كتلة الإرسال (:1925-1935): `await sendWebCallMessage(recipientUid, { type: 'call_ended', action: 'end_call', appointmentId, callStatus: 'ended' }, 'end_agora_call');`
> 3. `sendMissedCallNotification` (:476): إرسال ويب بنفس بيانات الإشعار `{ type: 'missed_call', appointmentId, doctorName }` — إشعار الرنين لن يكون معروضاً غالباً (متصفح مغلق)، فيظهر كإشعار عادي عبر SW (T2).
> 4. `cancelCall` (:2250): `await sendWebCallMessage(appointment.patientId, { type: 'cancel_call', appointmentId }, 'cancel_call');`

- [ ] **Step 7: توسعة اختبار المحاكي**

في `functions/test/voip-notification-logging.test.js` أضف حالة: بعد `startAgoraCallForTest` مع مستخدم يملك `fcmTokenWeb` يُطالب mock messaging برسالة `data.platform === 'web'` و`data.type === 'incoming_call'` و`webpush.headers.TTL === '60'`، وبعد `endAgoraCallForTest` برسالة `call_ended` ويبية بـ TTL '0'. (اتبع نمط التوكيد الموجود في الملف نفسه للرسائل الجوالة).

- [ ] **Step 8: تشغيل اختبارات المحاكي**

Run: `cd functions && firebase emulators:exec --only functions,firestore,auth "npx jest test/voip-notification-logging.test.js test/agora-phase3.test.js"`
Expected: PASS — الاختبارات الجديدة والقديمة خضراء معاً (الجوال لم يتغير).

- [ ] **Step 9: Commit**

```bash
git add functions/call_web_push.js functions/test/web-call-push.test.js functions/index.js functions/jest.config.standalone.js functions/test/voip-notification-logging.test.js
git commit -m "feat(calls): web FCM dual-send for call lifecycle — data-only webpush to fcmTokenWeb (TTL 60 ring / 0 dismiss) with dead-token cleanup (phase3 T1)"
```

---

### Task 2: Service Worker — رنين/مسح/إشعار عادي لأنواع المكالمات

**Files:**
- Modify: `web/firebase-messaging-sw.js` (استبدال كتلة الفلترة :17-47 + skipWaiting/claim)

**Interfaces:**
- Consumes: عقود `data.type` من T1.
- Produces: (أ) إشعار ويب `tag: 'androcare360-incoming_call'` بـ `requireInteraction: true`، (ب) `postMessage` إلى كل نوافذ التطبيق بالشكل `{ kind: 'call_event', data: <callData> }`، (ج) مسح إشعار الرنين عند `call_ended|cancel_call`، (د) `missed_call` وبقية الأنواع المعلوماتية إشعار عادي كما في المرحلة 2. T6 يستهلك (ب) حرفياً.

- [ ] **Step 1: التعديل** (لا يوجد اختبار وحدة لملف SW — التحقق سلوكي في T9/T10، وهذا مقصود وموثق هنا)

أضف أعلى الملف (بعد importScripts) لضمان وصول تحديثات SW الفورية لمستخدمي PWA المثبتين — **داخل مستمعي install/activate إلزاماً** (استدعاؤهما عريضاً في نطاق السكريبت anti-pattern معروف ويرمي InvalidStateError في بعض التوقيتات):

```js
self.addEventListener('install', (event) => {
  event.waitUntil(self.skipWaiting());
});
self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});
```

واستبدل `CALL_RELATED_TYPES` وكتلة `onBackgroundMessage` كاملة بما يلي (مع ترقية تعليق الرأس إلى "المرحلة 3"):

```js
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

  // مكالمة واردة: إشعار رنين دائم + بث فوري للصفحة الحية
  if (type === INCOMING_CALL_TYPE) {
    broadcastToClients({ kind: 'call_event', data });
    return self.registration.showNotification('مكالمة واردة', {
      body: `${data.callerName || 'طبيبك'} — مكالمة فيديو طبية. انقر للفتح`,
      icon: '/icons/Icon-192.png',
      badge: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: RING_TAG,
      requireInteraction: true,
      data,
    });
  }

  // مكالمة فائتة: رسالة عربية من data (الرسائل الويبية data-only — لا notification payload)
  if (type === 'missed_call') {
    const doctor = data.doctorName || 'طبيبك';
    return self.registration.showNotification('مكالمة فائتة', {
      body: `فوّتك مكالمة من ${doctor} — افتح التطبيق لمعرفة التفاصيل`,
      icon: '/icons/Icon-192.png',
      badge: '/icons/Icon-192.png',
      lang: 'ar',
      dir: 'rtl',
      tag: 'androcare360-missed_call',
      data,
    });
  }

  // الأنواع المعلوماتية الأخرى: إشعار عادي كالمرحلة 2
  const title = (payload.notification && payload.notification.title) || 'إشعار جديد';
  const body = (payload.notification && payload.notification.body) || '';
  self.registration.showNotification(title, {
    body: body,
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    lang: 'ar',
    dir: 'rtl',
    tag: 'androcare360-' + (type || 'general'),
    data: payload.data || {},
  });
});
```

معالج `notificationclick` (:54-70) يبقى كما هو — رابط `?appointment=` يجيء من `data.link` الذي يبنيه الخادم في `fcmOptions.link` (T1) فيفتح الجذر مع المعرف.

- [ ] **Step 2: تحقق سلوكي فوري (كروم محلي)**

بعد أي بناء قائم: `python -m http.server -d build/web 8080` ثم كروم → `http://localhost:8080` → DevTools → Application → Service Workers: **Update** (مع skipWaiting تصبح النسخة الجديدة نشطة فوراً) وConsole بلا أخطاء JS في SW. التحقق النهائي الفعلي برسائل حقيقية من الخادم ضمن T9/T10.

- [ ] **Step 3: Commit**

```bash
git add web/firebase-messaging-sw.js
git commit -m "feat(web-sw): incoming-call ring notification (requireInteraction) + call_event broadcast + ring dismissal + skipWaiting (phase3 T2)"
```

---

### Task 3: نغمة الرنين — أصل مولَّد + مشغل ويب مشروط

**Files:**
- Create: `scripts/gen_ringtone.js`
- Create: `assets/sounds/incoming_call.wav` (ناتج)
- Create: `lib/core/call/web/ring_tone_player.dart` (+ `_web.dart` + `_stub.dart`)
- Create: `lib/core/call/web/incoming_call_ring_controller.dart`
- Modify: `pubspec.yaml` (سطر assets فقط — تبعية `web` موجودة أصلاً ^1.1.1)
- Test: `test/core/call/web/incoming_call_ring_controller_test.dart`

**Interfaces:**
- Produces: `RingTonePlayer { Future<void> loop(); Future<void> stop(); }` و`RingTonePlayer createRingTonePlayer()` عبر conditional export.
- Produces: `IncomingCallRingController { Future<void> start(); Future<void> stop(); bool get isRinging; }` مع حقن `player` للاختبار. T6 يستهلكه.

- [ ] **Step 1: الاختبار الفاشل**

```dart
// test/core/call/web/incoming_call_ring_controller_test.dart
import 'package:elajtech/core/call/web/incoming_call_ring_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePlayer implements RingTonePlayer {
  int loops = 0;
  int stops = 0;
  Object? loopError;

  @override
  Future<void> loop() async {
    loops++;
    if (loopError != null) throw loopError!;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  test('start يشغّل الحلقة مرة واحدة فقط مهما تعددت النداءات', () async {
    final player = _FakePlayer();
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    await controller.start();
    expect(player.loops, 1);
    expect(controller.isRinging, isTrue);
  });

  test('فشل autoplay لا يُسقط الرنين المنطقي (صمت بصري بدلاً من الاستثناء)', () async {
    final player = _FakePlayer()..loopError = Exception('NotAllowedError');
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    expect(controller.isRinging, isTrue);
  });

  test('stop يوقف ويصفر الحالة والنداءات اللاحقة لا تفعل شيئاً', () async {
    final player = _FakePlayer();
    final controller = IncomingCallRingController(player: player);
    await controller.start();
    await controller.stop();
    await controller.stop();
    expect(player.stops, 1);
    expect(controller.isRinging, isFalse);
  });
}
```

- [ ] **Step 2: تأكيد الفشل**

Run: `flutter test test/core/call/web/incoming_call_ring_controller_test.dart`
Expected: FAIL — لا توجد مكتبة `incoming_call_ring_controller.dart`

- [ ] **Step 3: تنفيذ المشغل المشروط والمراقب**

```dart
// lib/core/call/web/ring_tone_player.dart
/// واجهة مشغل نغمة الرنين — التنفيذ الويبي عبر Audio API، والبديل no-op.
///
/// التصدير المشروط بـ dart.library.js_interop (وليس dart.library.html كنمط
/// pwa_install_service.dart) تعمداً: جاهزية wasm مستقبلاً — لا "يصحَّح" إلى html.
library;

export 'ring_tone_player_stub.dart'
    if (dart.library.js_interop) 'ring_tone_player_web.dart'
    show RingTonePlayer, createRingTonePlayer;
```

```dart
// lib/core/call/web/ring_tone_player_stub.dart
import 'ring_tone_player.dart' as iface;

class IoRingTonePlayer implements iface.RingTonePlayer {
  @override
  Future<void> loop() async {}
  @override
  Future<void> stop() async {}
}

iface.RingTonePlayer createRingTonePlayer() => IoRingTonePlayer();
```

```dart
// lib/core/call/web/ring_tone_player_web.dart
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'ring_tone_player.dart' as iface;

class WebRingTonePlayer implements iface.RingTonePlayer {
  WebRingTonePlayer()
      : _audio = web.HTMLAudioElement('assets/sounds/incoming_call.wav') {
    _audio.loop = true;
  }

  final web.HTMLAudioElement _audio;

  @override
  Future<void> loop() async {
    // Autoplay policy: يُسمح عادةً بعد تفاعل المستخدم (تسجيل الدخول)؛
    // الرفض يُعالج في المراقب (صمت بصري) ولا يُرمى.
    _audio.currentTime = 0;
    await _audio.play().toDart;
  }

  @override
  Future<void> stop() async {
    _audio.pause();
    _audio.currentTime = 0;
  }
}

iface.RingTonePlayer createRingTonePlayer() => WebRingTonePlayer();
```

```dart
// lib/core/call/web/incoming_call_ring_controller.dart
import 'package:flutter/foundation.dart';
import 'ring_tone_player.dart';

/// يدير حلقة رنين المكالمة الواردة: start/stop متماثلان ومتسامحان —
/// فشل autoplay (المتصفح يمنع الصوت) لا يُسقط حالة الرنين المنطقية.
class IncomingCallRingController {
  IncomingCallRingController({RingTonePlayer? player})
      : _player = player ?? createRingTonePlayer();

  final RingTonePlayer _player;
  bool _ringing = false;

  bool get isRinging => _ringing;

  @mustCallSuper
  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    try {
      await _player.loop();
    } catch (_) {
      // Autoplay محجوب: الرنين البصري (الغطاء) يبقى هو الإشعار الأساسي.
    }
  }

  Future<void> stop() async {
    if (!_ringing) return;
    _ringing = false;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
```

> ملاحظة: الملفان `_stub.dart` و`_web.dart` يستوردان الواجهة ببادئة `iface` لتجنب دورة التصدير المشروط، و`ring_tone_player.dart` لا يحوي أي تنفيذ.

- [ ] **Step 4: توليد الأصل الصوتي وتسجيله**

```js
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
```

Run: `node scripts/gen_ringtone.js`
Expected: `written ...\assets\sounds\incoming_call.wav ~106000 bytes`

في `pubspec.yaml` تحت `assets:` أضف سطر `- assets/sounds/` فقط (تبعية `web: ^1.1.1` قائمة أصلاً في pubspec.yaml:35 — لا تُضَف مرتين).

- [ ] **Step 5: الاختبار ناجح + Commit**

Run: `flutter test test/core/call/web/incoming_call_ring_controller_test.dart`
Expected: PASS (3 tests)

```bash
git add scripts/gen_ringtone.js assets/sounds/incoming_call.wav pubspec.yaml pubspec.lock lib/core/call/web/ring_tone_player.dart lib/core/call/web/ring_tone_player_stub.dart lib/core/call/web/ring_tone_player_web.dart lib/core/call/web/incoming_call_ring_controller.dart test/core/call/web/incoming_call_ring_controller_test.dart
git commit -m "feat(web-calls): generated ringtone asset + web ringtone player & ring controller with autoplay guard (phase3 T3)"
```

---

### Task 4: `WebCallEngine` — ربط Agora Web SDK عبر dart:js_interop

**Files:**
- Create: `lib/core/call/web/agora_web_sdk_bindings.dart`
- Create: `lib/core/call/web/web_call_engine.dart`
- Test: تحقق ترجمة ويب + تحقق توفر سكريبت CDN (سلوكي — الاختبارات الآلية للمنطق النقي تم في T5 عبر حقن المحرك)

**Interfaces:**
- Produces: 
  - `enum WebCallEngineEventType { joined, remoteUserPublished, remoteUserLeft, connectionStateChanged, tokenPrivilegeWillExpire, error }`
  - `class WebCallEngineEvent { final WebCallEngineEventType type; final int? remoteUid; final String? connectionState; final String? mediaType; final Object? error; }`
  - `class WebCallEngine { final Stream<WebCallEngineEvent> events; String get connectionState; Future<void> ensureSdkLoaded(); Future<void> join({required String appId, required String token, required String channel, required int uid}); Future<void> publishLocalTracks({required String localContainerId}); Future<void> setMicMuted(bool muted); Future<void> setCameraEnabled(bool enabled); Future<void> renewToken(String token); Future<void> leave(); Future<void> dispose(); }`
- T5 يستهلك `WebCallEngineEvent`؛ T7 يستهلك `WebCallEngine` مباشرة (وحقنه للاختبار).

- [ ] **Step 1: تثبيت إصدار سكريبت SDK والتحقق من توفره**

Run: `curl -sI https://download.agora.io/sdk/release/AgoraRTC-N-4.20.2.js | head -3`
Expected: `HTTP/2 200`. إن أعاد 404: افتح docs.agora.io (Web SDK release notes) واختر آخر 4.x مثبت، وثبّت الرقم في الخطوة التالية واذكر التغيير في رسالة الCommit. (الرقم لا يُترك "أحدث" — تثبيت إلزامي لتوقع السلوك.)

- [ ] **Step 2: الربط الخام (bindings)**

```dart
// lib/core/call/web/agora_web_sdk_bindings.dart
@JS('AgoraRTC')
library;

import 'dart:js_interop';

extension type AgoraRtcLib._(JSObject _) implements JSObject {
  external static JSPromise<AgoraClient> createClient(JSObject config);
  external static JSPromise<JSArray<JSAny?>> createMicrophoneAndCameraTracks(
      [JSObject? micConfig, JSObject? camConfig]);
}

extension type AgoraClient._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> join(
      String appid, String channel, String token, JSAny? uid);
  external JSPromise<JSAny?> leave();
  external JSPromise<JSAny?> publish(JSArray<JSAny?> tracks);
  external JSPromise<JSAny?> subscribe(JSObject user, String mediaType);
  external JSPromise<JSAny?> renewToken(String token);
  external void on(String event, JSFunction handler);
  external String get connectionState;
}

extension type AgoraTrack._(JSObject _) implements JSObject {
  external void play([String? elementId]);
  external void close();
  external JSPromise<JSAny?> setMuted(bool muted);
  external JSPromise<JSAny?> setEnabled(bool enabled);
}

extension type AgoraUser._(JSObject _) implements JSObject {
  external JSAny? get uid;
  external bool get hasAudio;
  external bool get hasVideo;
}
```

- [ ] **Step 3: المحرك** — **قاعدة صارمة: كل `JSPromise<T>` يُستهلَك عبر `.toDart` (لا تُسقَط أبداً — لا تُنتظر مباشرة)، ووسائط `package:web` DOM تُمرر كسلاسل Dart مباشرة، أما مفاتيح/قيم `setProperty` من `dart:js_interop_unsafe` فتتطلب `.toJS` على الطرفين (هي JSAny لا String)، و`JSArray` يُفهرَس بعد `.toDart`**

```dart
// lib/core/call/web/web_call_engine.dart
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;
import 'agora_web_sdk_bindings.dart';

/// إصدار Agora Web SDK مثبّت عمداً — لترقيته تحقق من release notes وحدّث هنا فقط.
const String kAgoraWebSdkUrl =
    'https://download.agora.io/sdk/release/AgoraRTC-N-4.20.2.js';

enum WebCallEngineEventType {
  joined,
  remoteUserPublished,
  remoteUserLeft,
  connectionStateChanged,
  tokenPrivilegeWillExpire,
  error,
}

class WebCallEngineEvent {
  const WebCallEngineEvent({
    required this.type,
    this.remoteUid,
    this.connectionState,
    this.mediaType,
    this.error,
  });

  final WebCallEngineEventType type;
  final int? remoteUid;
  final String? connectionState;
  final String? mediaType;
  final Object? error;
}

class WebCallEngine {
  final StreamController<WebCallEngineEvent> _events =
      StreamController<WebCallEngineEvent>.broadcast();
  AgoraClient? _client;
  AgoraTrack? _micTrack;
  AgoraTrack? _camTrack;
  final Map<int, AgoraUser> _remoteUsers = {};

  Stream<WebCallEngineEvent> get events => _events.stream;
  String get connectionState => _client?.connectionState ?? 'IDLE';

  /// يحقن سكريبت CDN مرة واحدة (لن يثقل إقلاع PWA إلا عند أول مكالمة).
  Future<void> ensureSdkLoaded() async {
    if (web.document.querySelector('script#agora-rtc-sdk') != null) return;
    final completer = Completer<void>();
    final script =
        web.document.createElement('script') as web.HTMLScriptElement;
    script.id = 'agora-rtc-sdk';
    script.src = kAgoraWebSdkUrl;
    script.onload = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    script.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('فشل تحميل Agora Web SDK'));
      }
    }).toJS;
    web.document.head!.appendChild(script);
    await completer.future;
  }

  Future<void> join({
    required String appId,
    required String token,
    required String channel,
    required int uid,
  }) async {
    await ensureSdkLoaded();
    final config = JSObject()
      ..setProperty('mode'.toJS, 'rtc'.toJS)
      ..setProperty('codec'.toJS, 'vp8'.toJS);
    final client = await AgoraRtcLib.createClient(config).toDart;
    _client = client;

    client.on('user-published'.toJS, ((JSObject user, JSString mediaType) {
      unawaited(
          _onUserPublished(client, user as AgoraUser, mediaType.toDart));
    }).toJS);
    client.on('user-unpublished'.toJS, ((JSObject user) {
      _onUserUnpublished(user as AgoraUser);
    }).toJS);
    client.on('user-left'.toJS, ((JSObject user) {
      final u = user as AgoraUser;
      final id = (u.uid as JSNumber).toDartInt;
      _remoteUsers.remove(id);
      _events.add(WebCallEngineEvent(
          type: WebCallEngineEventType.remoteUserLeft, remoteUid: id));
    }).toJS);
    client.on(
        'connection-state-change'.toJS,
        ((JSString current, JSString previous) {
          _events.add(WebCallEngineEvent(
            type: WebCallEngineEventType.connectionStateChanged,
            connectionState: current.toDart,
          ));
        }).toJS);
    client.on('token-privilege-will-expire'.toJS, ((JSAny? _) {
      _events.add(const WebCallEngineEvent(
          type: WebCallEngineEventType.tokenPrivilegeWillExpire));
    }).toJS);

    await client.join(appId, channel, token, uid.toJS).toDart;
    _events.add(
        const WebCallEngineEvent(type: WebCallEngineEventType.joined));
  }

  Future<void> _onUserPublished(
      AgoraClient client, AgoraUser user, String mediaType) async {
    try {
      await client.subscribe(user, mediaType).toDart;
      final uid = (user.uid as JSNumber).toDartInt;
      _remoteUsers[uid] = user;
      if (mediaType == 'video') {
        final track =
            user.getProperty('videoTrack'.toJS) as AgoraTrack?;
        track?.play('agora-remote-$uid');
      } else {
        final track =
            user.getProperty('audioTrack'.toJS) as AgoraTrack?;
        track?.play(); // الصوت البعيد لا يحتاج حاوية DOM (توقيع Agora: play([elementId?]))
      }
      _events.add(WebCallEngineEvent(
        type: WebCallEngineEventType.remoteUserPublished,
        remoteUid: uid,
        mediaType: mediaType,
      ));
    } catch (e) {
      _events.add(
          WebCallEngineEvent(type: WebCallEngineEventType.error, error: e));
    }
  }

  void _onUserUnpublished(AgoraUser user) {
    final uid = (user.uid as JSNumber).toDartInt;
    final known = _remoteUsers[uid];
    if (known != null && !user.hasVideo && !user.hasAudio) {
      _remoteUsers.remove(uid);
      _events.add(WebCallEngineEvent(
          type: WebCallEngineEventType.remoteUserLeft, remoteUid: uid));
    }
  }

  /// ينشئ مساري الميكروفون والكاميرا (يطالب المتصفح بالأذونات) وينشرهما،
  /// ثم يشغّل الفيديو المحلي في الحاوية المعطاة. يُستدعى من لفتة مستخدم (قبول).
  Future<void> publishLocalTracks({required String localContainerId}) async {
    final client = _requireClient();
    final tracks = await AgoraRtcLib.createMicrophoneAndCameraTracks().toDart;
    final trackList = tracks.toDart; // JSArray → List قبل أي فهرسة
    _micTrack = trackList.isNotEmpty ? trackList[0] as AgoraTrack? : null;
    _camTrack = trackList.length > 1 ? trackList[1] as AgoraTrack? : null;
    final arr = JSArray<JSAny?>();
    if (_micTrack != null) arr.add(_micTrack! as JSAny?);
    if (_camTrack != null) arr.add(_camTrack! as JSAny?);
    await client.publish(arr).toDart;
    _camTrack?.play(localContainerId);
  }

  Future<void> setMicMuted(bool muted) async {
    final t = _micTrack;
    if (t != null) await t.setMuted(muted).toDart;
  }

  Future<void> setCameraEnabled(bool enabled) async {
    final t = _camTrack;
    if (t != null) await t.setEnabled(enabled).toDart;
  }

  Future<void> renewToken(String token) async {
    await _requireClient().renewToken(token).toDart;
  }

  Future<void> leave() async {
    try {
      _micTrack?.close();
      _camTrack?.close();
      await _client?.leave().toDart;
    } catch (e) {
      debugPrint('⚠️ [WebCallEngine] leave error: $e');
    } finally {
      _micTrack = null;
      _camTrack = null;
      _client = null;
      _remoteUsers.clear();
    }
  }

  Future<void> dispose() async {
    await leave();
    await _events.close();
  }

  AgoraClient _requireClient() {
    final c = _client;
    if (c == null) throw StateError('join() لم يُستدعَ بعد');
    return c;
  }
}
```

> ملاحظة تركيب: `setProperty` من `dart:js_interop_unsafe` توقيعها `setProperty<T extends JSAny?>(JSAny property, T value)` — المفتاح **والقيمة** كلاهما JSAny، لذلك `'mode'.toJS` للمفتاح و`'rtc'.toJS` للقيمة. هذا يخالف وسائط `package:web` DOM (مثل `querySelector`) التي تأخذ سلاسل Dart مباشرة — لا تُطبَّق القاعدة على الأخطاء.

- [ ] **Step 4: تحقق ترجمة الويب (البوابة الحاسمة لهذه المهمة)**

Run: `flutter build web --release --dart-define=RECAPTCHA_V3_SITE_KEY=PLACEHOLDER --dart-define=VAPID_PUBLIC_KEY=PLACEHOLDER`
Expected: `✓ Built build/web` — الترجمة تنجح (الربط الجديد لم يُستخدم بعد؛ اختباره الحي في T7/T9).

- [ ] **Step 5: Commit**

```bash
git add lib/core/call/web/agora_web_sdk_bindings.dart lib/core/call/web/web_call_engine.dart
git commit -m "feat(web-calls): Agora Web SDK js_interop engine — dynamic CDN load, join/publish/subscribe/events/renew, all promises via toDart (phase3 T4)"
```

---

### Task 5: آلة حالة جلسة المكالمة (منطق نقي)

**Files:**
- Create: `lib/core/call/call_status_utils.dart` (دالة نقية مشتركة — مطلب جولة 2: مصدر واحد للحالة النهائية تستخدمه الجلسة وغطاء الرنين)
- Create: `lib/core/call/web/web_call_session.dart`
- Test: `test/core/call/call_status_utils_test.dart`
- Test: `test/core/call/web/web_call_session_test.dart`

**Interfaces:**
- Consumes: `WebCallEngineEvent` من T4.
- Produces: `bool isTerminalCallStatus(String? callStatus)` (true فقط للقيم: ended/declined/cancelled/missed — **ليس ringing**) و`enum WebCallPhase { idle, ringing, connecting, joined, reconnecting, ended }` و`class WebCallSession { WebCallPhase get phase; String? get endReason; void onEngineEvent(WebCallEngineEvent e); void onAppointmentData(Map<String, dynamic>? data); }` — T6 (الغطاء) وT7 يستهلكونها حرفياً.

- [ ] **Step 1: الاختبار الفاشل (الدالة المشتركة + الجلسة)**

```dart
// test/core/call/call_status_utils_test.dart
import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الحالات النهائية فقط: ended/declined/cancelled/missed', () {
    for (final t in ['ended', 'declined', 'cancelled', 'missed']) {
      expect(isTerminalCallStatus(t), isTrue, reason: t);
    }
  });

  test('ringing وcalling وpatient_answered وnull ليست نهائية (P0 جولة 2: '
      'الموبايل يكتب ringing عند وصول الدفع — fcm_service.dart:139/:596)', () {
    for (final t in ['ringing', 'calling', 'patient_answered', null, '']) {
      expect(isTerminalCallStatus(t), isFalse, reason: '$t');
    }
  });
}
```

```dart
// test/core/call/web/web_call_session_test.dart
import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('انقطاع الاتصال أثناء المكالمة ينتقل لإعادة الاتصال ثم يعود joined', () {
    final s = WebCallSession()
      ..onEngineEvent(const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED'));
    expect(s.phase, WebCallPhase.joined);
    s.onEngineEvent(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'DISCONNECTED'));
    expect(s.phase, WebCallPhase.reconnecting);
    s.onEngineEvent(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED'));
    expect(s.phase, WebCallPhase.joined);
  });

  test('مستند الموعد: انتهاء/رفض/إلغاء/فوات ينهي الجلسة بسبب محدد', () {
    for (final reason in ['ended', 'declined', 'cancelled', 'missed']) {
      final s = WebCallSession()
        ..onEngineEvent(const WebCallEngineEvent(
            type: WebCallEngineEventType.connectionStateChanged,
            connectionState: 'CONNECTED'));
      s.onAppointmentData({'callStatus': reason, 'callSessionActive': true});
      expect(s.phase, WebCallPhase.ended, reason: reason);
      expect(s.endReason, reason);
    }
  });

  test('patient_answered مع callSessionActive:false لا يقطع مبكراً', () {
    final s = WebCallSession()
      ..onEngineEvent(const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED'));
    s.onAppointmentData(
        {'callStatus': 'patient_answered', 'callSessionActive': false});
    expect(s.phase, WebCallPhase.joined);
  });

  test('callStatus:ended مع callSessionActive:false ينهي الجلسة', () {
    final s = WebCallSession()
      ..onEngineEvent(const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED'));
    s.onAppointmentData({'callStatus': 'ended', 'callSessionActive': false});
    expect(s.phase, WebCallPhase.ended);
  });

  test('missed مع callSessionActive:true (مسار handleMissedCall) ينهي الجلسة', () {
    final s = WebCallSession()
      ..onEngineEvent(const WebCallEngineEvent(
          type: WebCallEngineEventType.connectionStateChanged,
          connectionState: 'CONNECTED'));
    s.onAppointmentData({'callStatus': 'missed', 'callSessionActive': true});
    expect(s.phase, WebCallPhase.ended);
  });
}
```

- [ ] **Step 2: تأكيد الفشل**

Run: `flutter test test/core/call/call_status_utils_test.dart test/core/call/web/web_call_session_test.dart`
Expected: FAIL — لا توجد مكتبة `call_status_utils.dart` ولا `web_call_session.dart`

- [ ] **Step 3: التنفيذ (الدالة المشتركة أولاً ثم الجلسة)**

```dart
// lib/core/call/call_status_utils.dart
/// المصدر الوحيد لحكم "انتهاء المكالمة" — مستخدم من WebCallSession وغطاء
/// الرنين الويبي (جولة 2: منع انحراف الشرطين عن بعضهما كما حدث مع 'calling').
/// ⚠️ ringing ليست نهائية: الموبايل يكتبها عند مجرد ظهور CallKit
/// (fcm_service.dart:139/:596) — الرنين الويبي يجب أن يستمر بعدها.
bool isTerminalCallStatus(String? callStatus) {
  const terminal = {'ended', 'declined', 'cancelled', 'missed'};
  return callStatus != null && terminal.contains(callStatus);
}
```

```dart
// lib/core/call/web/web_call_session.dart
import 'package:elajtech/core/call/call_status_utils.dart';
import 'web_call_engine.dart';

enum WebCallPhase { idle, ringing, connecting, joined, reconnecting, ended }

/// آلة حالة مكالمة الويب — منطق نقي بلا Flutter/Firebase:
/// تُطعم أحداث المحرك وتحديثات مستند الموعد وتُخرج الطور.
class WebCallSession {
  WebCallPhase _phase = WebCallPhase.idle;
  String? _endReason;

  WebCallPhase get phase => _phase;
  String? get endReason => _endReason;

  void onEngineEvent(WebCallEngineEvent e) {
    switch (e.type) {
      case WebCallEngineEventType.joined:
        if (_phase != WebCallPhase.ended) _phase = WebCallPhase.connecting;
      case WebCallEngineEventType.connectionStateChanged:
        final state = e.connectionState;
        if (_phase == WebCallPhase.ended) return;
        if (state == 'CONNECTED') {
          _phase = WebCallPhase.joined;
        } else if (state == 'DISCONNECTED') {
          _phase = WebCallPhase.reconnecting;
        }
      case WebCallEngineEventType.remoteUserPublished:
      case WebCallEngineEventType.remoteUserLeft:
      case WebCallEngineEventType.tokenPrivilegeWillExpire:
      case WebCallEngineEventType.error:
        break;
    }
  }

  /// كل تحديث مستند موعد يمر من هنا. القرار من callStatus أولاً
  /// (المصدر النهائي الذي يكتبه الخادم)، وcallSessionActive تابع له.
  void onAppointmentData(Map<String, dynamic>? data) {
    if (data == null || _phase == WebCallPhase.ended) return;
    final callStatus = data['callStatus'] as String?;
    if (isTerminalCallStatus(callStatus)) {
      _endReason = callStatus;
      _phase = WebCallPhase.ended;
    }
  }
}
```

- [ ] **Step 4: الاختبار ناجح + Commit**

Run: `flutter test test/core/call/call_status_utils_test.dart test/core/call/web/web_call_session_test.dart`
Expected: PASS (7 tests)

```bash
git add lib/core/call/call_status_utils.dart lib/core/call/web/web_call_session.dart test/core/call/call_status_utils_test.dart test/core/call/web/web_call_session_test.dart
git commit -m "feat(web-calls): shared isTerminalCallStatus predicate + pure WebCallSession state machine (phase3 T5)"
```

---

### Task 6: `WebCallCoordinator` — الرنين/القبول/الرفض/التوجيه وربط FCM

**Files:**
- Create: `lib/core/call/web/web_call_coordinator.dart`
- Create: `lib/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart`
- Modify: `lib/core/services/video_consultation_service.dart` (إضافة غلاف `handleCallDeclined` بنمط `cancelCall` :323 — إضافي لا يمس القائم)
- Modify: `lib/core/services/fcm_service.dart:1041-1044` (فرع الويب فقط)
- Modify: `lib/features/auth/presentation/mixins/call_handler_mixin.dart:64-85` (تفعيل عند `kIsWeb`)
- Modify: `lib/core/di/injection_container.dart` (تسجيل المنسق)
- Modify: `test/core/services/fcm_service_web_test.dart` (تحديث دلالة التجاهل → التوجيه)
- Test: `test/core/call/web/web_call_coordinator_test.dart`

**Interfaces:**
- Consumes: `IncomingCallRingController` (T3)، callables الموجودة `VideoConsultationService.notifyPatientAnswered({appointmentId})` :303 و`patientJoinCall({appointmentId, patientId}) → Future<AgoraCallData{agoraToken,channelName,uid}>` :335، وغلاف `handleCallDeclined({appointmentId})` الجديد (هذه المهمة)، و`getIt<GlobalKey<NavigatorState>>` (نفس النمط في `_showWebForegroundBanner` :1046-1049).
- Produces: `class WebCallCoordinator { Future<void> start(); void handleFcmData(Map<String, dynamic> data); void handleSwMessage(Map<String, dynamic> message); void hideRing(); void reset(); Stream<Map<String, dynamic>> get callEvents; Future<void> acceptCall(Map<String, dynamic> callData); Future<void> declineCall(Map<String, dynamic> callData); }` مع انتظار مصادقة في `acceptCall` (`_waitForAuthUid` مهلة 5s — نمط الموبايل في call_handler_mixin.dart:333-342) ومعالجة فشل الـcallables برسالة عربية وإخفاء الغطاء — سينغلتون عبر getIt؛ T7 يستهلك `reset()` ويفتح من إعادة التوجيه هنا.

- [ ] **Step 1: غلاف handleCallDeclined في VideoConsultationService (إضافي)**

أضف بعد `cancelCall` (:323-334) بنفس نمطه حرفياً (callable `'handleCallDeclined'` موجود بالخادم :2231):

```dart
  /// Patient declines an incoming web call (phase3).
  /// رفض المريض لمكالمة ويب واردة.
  Future<void> handleCallDeclined({required String appointmentId}) async {
    try {
      await _ensureAuthenticatedUser();
      final callable = _functions.httpsCallable('handleCallDeclined');
      await callable.call(<String, dynamic>{'appointmentId': appointmentId});
    } on FirebaseFunctionsException {
      rethrow;
    } catch (e) {
      debugPrint('📞 [VideoConsultationService] handleCallDeclined:error=$e appointmentId=$appointmentId');
      rethrow;
    }
  }
```

(طابق الـ imports والتعليقات ثنائية اللغة الموجودة في الملف نفسه.)

- [ ] **Step 2: الاختبار الفاشل**

```dart
// test/core/call/web/web_call_coordinator_test.dart
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingRouter implements WebCallRouter {
  final List<String> pushed = [];
  final List<String> errors = [];
  int dismissed = 0;

  @override
  void showRing({required Map<String, dynamic> callData}) =>
      pushed.add('ring:${callData['appointmentId']}');

  @override
  void openCallScreen({required String appointmentId}) =>
      pushed.add('call:$appointmentId');

  @override
  void dismissRing() => dismissed++;

  @override
  void showCallError(String message) => errors.add(message);
}

void main() {
  test('incoming_call يرن مرة واحدة لكل موعد ويهمل التكرار', () async {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router);
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'});
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'});
    expect(router.pushed, ['ring:a1']);
  });

  test('call_ended/cancel_call يمسحان الرنين ويزرعان آخر حدث للشاشة', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router);
    Map<String, dynamic>? last;
    c.callEvents.listen((e) => last = e);
    c.handleFcmData({'type': 'incoming_call', 'appointmentId': 'a1'});
    c.handleSwMessage({
      'kind': 'call_event',
      'data': {'type': 'call_ended', 'appointmentId': 'a1', 'action': 'end_call'},
    });
    expect(router.dismissed, 1);
    expect(last, isNotNull);
    expect(last!['type'], 'call_ended');
  });

  test('missed_call يُتجاهل هنا (SW يعرضه إشعاراً عادياً)', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router);
    c.handleFcmData({'type': 'missed_call', 'appointmentId': 'a1'});
    expect(router.pushed, isEmpty);
  });

  test('رسالة SW بلا بيانات كاملة لا تُسقط المنسق', () {
    final router = _RecordingRouter();
    final c = WebCallCoordinator.forTest(router: router);
    c.handleSwMessage({'kind': 'call_event'});
    c.handleSwMessage({'kind': 'other'});
    expect(router.pushed, isEmpty);
  });
}
```

- [ ] **Step 3: تأكيد الفشل**

Run: `flutter test test/core/call/web/web_call_coordinator_test.dart`
Expected: FAIL — لا توجد مكتبة

- [ ] **Step 4: التنفيذ**

```dart
// lib/core/call/web/web_call_coordinator.dart
import 'dart:async';
import 'dart:js_interop';
import 'package:elajtech/core/call/web/incoming_call_ring_controller.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:elajtech/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/web_video_call_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// توجيه واجهة الرنين/الشاشة — مجرّد لاختبارات VM.
abstract class WebCallRouter {
  void showRing({required Map<String, dynamic> callData});
  void openCallScreen({required String appointmentId});
  void dismissRing();
  void showCallError(String message);
}

/// يستقبل مدخلات مكالمات الويب الثلاثة (FCM أمامي، postMessage من SW،
/// رابط إقلاع ?appointment=) ويدير الرنين والقبول/الرفض.
class WebCallCoordinator {
  WebCallCoordinator({IncomingCallRingController? ringController})
      : _ring = ringController ?? IncomingCallRingController();

  @visibleForTesting
  WebCallCoordinator.forTest({required WebCallRouter router})
      : _routerOverride = router,
        _ring = IncomingCallRingController();

  final IncomingCallRingController _ring;
  WebCallRouter? _routerOverride;
  WebCallRouter? _productionRouter;
  String? _ringingAppointmentId;

  final StreamController<Map<String, dynamic>> _callEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get callEvents => _callEvents.stream;

  WebCallRouter get _router =>
      _routerOverride ?? (_productionRouter as WebCallRouter);

  /// يُستدعى مرة من CallHandlerMixin.initState عند kIsWeb.
  Future<void> start() async {
    _productionRouter =
        _NavigatorRouter(navigatorKey: getIt<GlobalKey<NavigatorState>>(), coordinator: this);
    _routerOverride = null;
    // مدخل 3: رابط الإقلاع ?appointment=<id> (نقر إشعار الرنين/الخلفية) —
    // غطاء الرنين يتحقق من مستند الموعد نفسه قبل استمرار الرنين.
    final appt = Uri.base.queryParameters['appointment'];
    if (appt != null && appt.isNotEmpty) {
      _onIncoming({'type': 'incoming_call', 'appointmentId': appt, 'fromLink': 'true'});
    }
    // مدخل 2: postMessage من SW (رنين/مسح أثناء خلفية التبويب)
    web.window.addEventListener('message', ((web.MessageEvent e) {
      final d = (e.data as JSAny?).dartify();
      if (d is Map && d['kind'] == 'call_event') {
        handleSwMessage(Map<String, dynamic>.from(d));
      }
    }).toJS);
  }

  /// مدخل 1: رسالة FCM أمامية (يستدعيها FCMService فرع الويب).
  void handleFcmData(Map<String, dynamic> data) {
    switch (data['type']) {
      case 'incoming_call':
        _onIncoming(data);
      case 'call_ended':
      case 'cancel_call':
        _onDismiss(data);
      default:
        break; // missed_call وغيرها: SW يتكفل
    }
  }

  /// من postMessage: الشكل {kind:'call_event', data:{...}}
  void handleSwMessage(Map<String, dynamic> message) {
    final data = message['data'];
    if (data is! Map) return;
    handleFcmData(Map<String, dynamic>.from(data));
  }

  void _onIncoming(Map<String, dynamic> data) {
    final appointmentId = data['appointmentId'] as String?;
    if (appointmentId == null || appointmentId.isEmpty) return;
    if (_ringingAppointmentId == appointmentId) return;
    _ringingAppointmentId = appointmentId;
    unawaited(_ring.start());
    _router.showRing(callData: data);
  }

  void _onDismiss(Map<String, dynamic> data) {
    if (_ringingAppointmentId != null) {
      _ringingAppointmentId = null;
      unawaited(_ring.stop());
      _router.dismissRing();
    }
    _callEvents.add(data);
  }

  /// من غطاء الرنين: القبول — callables موجودة، ثم فتح شاشة المكالمة.
  /// الشاشة تجلب AgoraCallData بنفسها (استدعاء ثانٍ مقصود وآمن — تحقق جولة 2
  /// Part C: functions/index.js:2315-2356 يعيد توكناً/uid جديدين ولا حارس يرفض الثاني).
  Future<void> acceptCall(Map<String, dynamic> callData) async {
    final appointmentId = callData['appointmentId'] as String?;
    if (appointmentId == null) return;
    final patientId = await _waitForAuthUid();
    if (patientId == null) {
      // المسار البارد انتهت مهلة المصادقة فيه — فشل واضح بدل no-op صامت (P0-2 جولة 2)
      hideRing();
      _router.showCallError('تعذر تأكيد هويتك — أعد المحاولة من إشعار المكالمة');
      return;
    }
    _ringingAppointmentId = null;
    unawaited(_ring.stop());
    try {
      final service = getIt<VideoConsultationService>();
      await service.notifyPatientAnswered(appointmentId: appointmentId);
      await service.patientJoinCall(
          appointmentId: appointmentId, patientId: patientId);
    } on Exception catch (e) {
      // الأكثر شيوعاً: failed-precondition — المكالمة انتهت خلال مهلة القبول (40s)
      hideRing();
      _router.showCallError('انتهت المكالمة قبل القبول');
      _callEvents.add({
        'type': 'call_ended',
        'appointmentId': appointmentId,
        'reason': 'accept_failed',
        'error': '$e',
      });
      return;
    }
    _router.openCallScreen(appointmentId: appointmentId);
    _callEvents.add({'type': 'patient_join_ready', 'appointmentId': appointmentId});
  }

  /// انتظار الجاهزية: نقر إشعار الخلفية يقلع التطبيق بارداً وقد يسبق حسم
  /// Firebase Auth — نفس السباق الذي يعالجه الموبايل في
  /// call_handler_mixin.dart:333-342 و:413-424.
  Future<String?> _waitForAuthUid() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current != null) return current.uid;
    try {
      final user = await FirebaseAuth.instance.authStateChanges().firstWhere((u) => u != null).timeout(const Duration(seconds: 5));
      return user!.uid;
    } on TimeoutException {
      return null;
    }
  }

  /// يخفي الغطاء (يستدعيه الغطاء نفسه عند حالة نهائية من مستند الموعد).
  void hideRing() {
    if (_ringingAppointmentId != null) {
      _ringingAppointmentId = null;
      unawaited(_ring.stop());
    }
    _router.dismissRing();
  }

  /// من غطاء الرنين: الرفض.
  Future<void> declineCall(Map<String, dynamic> callData) async {
    final appointmentId = callData['appointmentId'] as String?;
    _ringingAppointmentId = null;
    unawaited(_ring.stop());
    _router.dismissRing();
    if (appointmentId != null) {
      await getIt<VideoConsultationService>()
          .handleCallDeclined(appointmentId: appointmentId);
    }
  }

  /// انتهت الشاشة — تصفير كامل.
  void reset() {
    _ringingAppointmentId = null;
    unawaited(_ring.stop());
  }
}

class _NavigatorRouter implements WebCallRouter {
  _NavigatorRouter({required this.navigatorKey, required this.coordinator});

  final GlobalKey<NavigatorState> navigatorKey;
  final WebCallCoordinator coordinator;
  OverlayEntry? _ringEntry;

  @override
  void showRing({required Map<String, dynamic> callData}) {
    dismissRing();
    final context = navigatorKey.currentContext;
    if (context == null) return; // التطبيق لم يجهز — إشعار الرنين (SW) يغطي
    _ringEntry = OverlayEntry(
      builder: (_) => WebCallRingOverlay(callData: callData, coordinator: coordinator),
    );
    Overlay.of(context, rootOverlay: true).insert(_ringEntry!);
  }

  @override
  void openCallScreen({required String appointmentId}) {
    dismissRing();
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) => WebVideoCallScreen(appointmentId: appointmentId),
    ));
  }

  @override
  void dismissRing() {
    _ringEntry?.remove();
    _ringEntry = null;
  }

  @override
  void showCallError(String message) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }
}
```

وكود الغطاء الحقيقي (ليس نثراً — مطلب جولة 2 P0-1):

```dart
// lib/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/call/call_status_utils.dart';
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:flutter/material.dart';

/// غطاء رنين المكالمة الواردة الويبي — مقفل حتى قرار المستخدم أو حالة نهائية.
/// حكم البقاء عبر isTerminalCallStatus فقط (T5): 'ringing' — التي يكتبها جهاز
/// الموبايل بمجرد ظهور CallKit (fcm_service.dart:139/:596) — لا تُخفي الغطاء
/// وإلا اختفى الرنين الويبي فوراً لأي مريض يملك التطبيق والمتصفح معاً (P0-1 جولة 2).
class WebCallRingOverlay extends StatefulWidget {
  const WebCallRingOverlay({
    required this.callData,
    required this.coordinator,
    super.key,
  });

  final Map<String, dynamic> callData;
  final WebCallCoordinator coordinator;

  @override
  State<WebCallRingOverlay> createState() => _WebCallRingOverlayState();
}

class _WebCallRingOverlayState extends State<WebCallRingOverlay>
    with SingleTickerProviderStateMixin {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat(reverse: true);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final appointmentId = widget.callData['appointmentId'] as String?;
    if (appointmentId == null || appointmentId.isEmpty) return;
    // أخطاء المستمع (كصلاحيات ما قبل حسم المصادقة) لا تُخفي الغطاء —
    // إشعار missed_call من الخادم هو الصمام الأخير.
    _sub = getIt<FirebaseFirestore>()
        .collection('appointments')
        .doc(appointmentId)
        .snapshots()
        .listen((snap) {
      final data = snap.data();
      if (data != null &&
          isTerminalCallStatus(data['callStatus'] as String?)) {
        widget.coordinator.hideRing();
      }
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final caller = widget.callData['callerName'] as String? ?? 'طبيبك';
    return Material(
      color: Colors.black.withValues(alpha: 0.92),
      child: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FadeTransition(
                opacity: Tween<double>(begin: 0.6, end: 1).animate(_pulse),
                child: CircleAvatar(
                  radius: 56,
                  child: Text(
                    caller.isNotEmpty ? caller.substring(0, 1) : 'د',
                    style: const TextStyle(fontSize: 40),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('مكالمة واردة',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(caller,
                  style: const TextStyle(color: Colors.white70, fontSize: 18)),
              const SizedBox(height: 48),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ElevatedButton.icon(
                  key: const Key('web-ring-decline'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade700),
                  onPressed: _busy
                      ? null
                      : () async {
                          _busy = true;
                          await widget.coordinator.declineCall(widget.callData);
                        },
                  icon: const Icon(Icons.call_end),
                  label: const Text('رفض'),
                ),
                const SizedBox(width: 40),
                ElevatedButton.icon(
                  key: const Key('web-ring-accept'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700),
                  onPressed: _busy
                      ? null
                      : () async {
                          _busy = true;
                          try {
                            await widget.coordinator
                                .acceptCall(widget.callData);
                          } finally {
                            _busy = false;
                          }
                        },
                  icon: const Icon(Icons.videocam),
                  label: const Text('قبول'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pulse.dispose();
    super.dispose();
  }
}
```

> تنبيهات تنفيذ:
> 1. كود `WebCallRingOverlay` أعلاه مكتمل — عقده: حكم البقاء عبر `isTerminalCallStatus` (T5) فقط — **ليس** مطابقة `callStatus == 'calling'`، لأن الموبايل يكتب `ringing` بمجرد ظهور CallKit على الجهاز الآخر (fcm_service.dart:139/:596) وبقاؤها منبه شبح؛ أخطاء مستمع الموعد لا تخفي الغطاء؛ الغطاء يُخفي نفسه عبر `coordinator.hideRing()` عند حالة نهائية، و`acceptCall/declineCall` يخفيانه ضمن مسارهما. تغطيته سلوكية في T9/T10 (يتطلب getIt/Firebase حقيقية) — الدالة النقية الحاكمة مختبرة في T5.
> 2. التسجيل في `injection_container.dart`: `getIt.registerLazySingleton<WebCallCoordinator>(() => WebCallCoordinator());`
> 3. `fcm_service.dart` التغيير (فرع الويب فقط، المسار الجوال لم يمس):
> ```dart
>   /// رسالة أثناء فتح التبويب: المكالمات توجه لمنسق الويب، والباقي بانر داخلي
>   void _handleWebForegroundMessage(RemoteMessage message) {
>     if (isCallRelatedMessage(message.data)) {
>       getIt<WebCallCoordinator>().handleFcmData(message.data);
>       return;
>     }
>     _showWebForegroundBanner(message);
>   }
> ```
> 4. `call_handler_mixin.dart` في نهاية `initState` (:85) أضف:
> ```dart
>     if (kIsWeb) {
>       unawaited(getIt<WebCallCoordinator>().start());
>     }
> ```
> (`kIsWeb` متاح عبر foundation الموجود ضمن material). المسارات الجوالة في الملف (CallKit/`endCallLocally`) لا تتفعل على الويب لأن أحداثها لا تنشأ أصلاً — يوثَّق ذلك بتعليق سطر واحد أعلى الاشتراك.

- [ ] **Step 5: تحديث اختبار fcm_service_web_test**

في `test/core/services/fcm_service_web_test.dart`: توكيدات `isCallRelatedMessage` تظل صحيحة (الدالة لم تتغير) — حدّث التعليقات والتوكيدات التي توثق "تُتجاهل" لتقول "تُوجَّه للمنسق" وفق ما يسمح به هيكل الاختبار القائم.

- [ ] **Step 6: الاختبارات ناجحة + Commit**

Run: `flutter test test/core/call/web/web_call_coordinator_test.dart test/core/services/fcm_service_web_test.dart`
Expected: PASS

```bash
git add lib/core/call/web/web_call_coordinator.dart lib/core/services/video_consultation_service.dart lib/features/patient/consultation/presentation/widgets/web_call_ring_overlay.dart lib/core/services/fcm_service.dart lib/features/auth/presentation/mixins/call_handler_mixin.dart lib/core/di/injection_container.dart test/core/call/web/web_call_coordinator_test.dart test/core/services/fcm_service_web_test.dart
git commit -m "feat(web-calls): WebCallCoordinator — ring overlay routing, accept/decline via callables (new handleCallDeclined wrapper), FCM+SW+link inputs (phase3 T6)"
```

---

### Task 7: `WebVideoCallScreen` — شاشة مكالمة الفيديو الويبية

**Files:**
- Create: `lib/features/patient/consultation/presentation/screens/web_video_call_screen.dart`
- Test: `test/features/patient/consultation/web_video_call_screen_test.dart` (`@TestOn('browser')`)

**Interfaces:**
- Consumes: `WebCallEngine`/`WebCallEngineEvent` (T4)، `WebCallSession` (T5)، `WebCallCoordinator` (T6)، `VideoConsultationService.patientJoinCall({appointmentId, patientId}) → AgoraCallData{agoraToken, channelName, uid}` و`renewAgoraToken({appointmentId, channelName, currentUid}) → Future<String>` و`endVideoCall({appointmentId})` (توقيعات فعلية :335/:436/:297)، `AgoraConfig.appId`، `getIt<FirebaseFirestore>()` (قاعدة `elajtech`)، حقن للاختبار عبر constructor.
- Produces: `class WebVideoCallScreen extends StatefulWidget { const WebVideoCallScreen({required this.appointmentId, this.engine, this.session, super.key}); }` — `engine` و`session` حقن الاختبار (null = إنشاء حقيقي).

- [ ] **Step 1: الاختبار الفاشل (browser widget test)**

```dart
// test/features/patient/consultation/web_video_call_screen_test.dart
@TestOn('browser')
library;

import 'dart:async';
import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:elajtech/features/patient/consultation/presentation/screens/web_video_call_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeEngine implements WebCallEngine {
  final StreamController<WebCallEngineEvent> eventsController =
      StreamController<WebCallEngineEvent>.broadcast();

  @override
  Stream<WebCallEngineEvent> get events => eventsController.stream;
  @override
  String get connectionState => 'CONNECTED';

  @override
  Future<void> ensureSdkLoaded() async {}
  @override
  Future<void> join({required String appId, required String token,
      required String channel, required int uid}) async {
    eventsController.add(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED'));
  }
  @override
  Future<void> publishLocalTracks({required String localContainerId}) async {}
  @override
  Future<void> setMicMuted(bool muted) async {}
  @override
  Future<void> setCameraEnabled(bool enabled) async {}
  @override
  Future<void> renewToken(String token) async {}
  @override
  Future<void> leave() async {}
  @override
  Future<void> dispose() async => eventsController.close();
}

void main() {
  testWidgets('الشاشة تدخل joined عند CONNECTED وتعرض أدوات التحكم', (tester) async {
    final engine = _FakeEngine();
    await tester.pumpWidget(MaterialApp(
        home: WebVideoCallScreen(
            appointmentId: 'test-appt',
            engine: engine,
            session: WebCallSession())));
    engine.eventsController.add(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web-call-controls')), findsOneWidget);
    expect(find.byKey(const Key('web-call-mic')), findsOneWidget);
    expect(find.byKey(const Key('web-call-cam')), findsOneWidget);
    expect(find.byKey(const Key('web-call-end')), findsOneWidget);
  });

  testWidgets('انقطاع الاتصال يعرض غطاء إعادة الاتصال', (tester) async {
    final engine = _FakeEngine();
    await tester.pumpWidget(MaterialApp(
        home: WebVideoCallScreen(
            appointmentId: 'test-appt',
            engine: engine,
            session: WebCallSession())));
    engine.eventsController.add(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'CONNECTED'));
    await tester.pumpAndSettle();
    engine.eventsController.add(const WebCallEngineEvent(
        type: WebCallEngineEventType.connectionStateChanged,
        connectionState: 'DISCONNECTED'));
    await tester.pumpAndSettle();
    expect(find.text('جارٍ إعادة الاتصال… ابقَ على المكالمة'), findsOneWidget);
  });
}
```

> للاختبار: `WebVideoCallScreen` في وضع الحقن (`engine != null && session != null`) يجب ألا يستدعي callables حقيقية ولا Firestore — تخطَّ `_start()` الحقيقي واكتفِ بالمحرك المزيف (هيلبر `_isTestInjected`). أزرار الرفض/الإنهاء تتخطى النداء الخارجي في وضع الاختبار.

- [ ] **Step 2: تأكيد الفشل**

Run: `flutter test test/features/patient/consultation/web_video_call_screen_test.dart --platform chrome`
Expected: FAIL — لا توجد مكتبة الشاشة

- [ ] **Step 3: تنفيذ الشاشة**

```dart
// lib/features/patient/consultation/presentation/screens/web_video_call_screen.dart
import 'dart:async';
import 'dart:js_interop';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:elajtech/core/call/web/web_call_coordinator.dart';
import 'package:elajtech/core/call/web/web_call_engine.dart';
import 'package:elajtech/core/call/web/web_call_session.dart';
import 'package:elajtech/core/config/agora_config.dart';
import 'package:elajtech/core/di/injection_container.dart';
import 'package:elajtech/core/services/video_consultation_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:web/web.dart' as web;
import 'dart:ui_web' as ui_web;

/// شاشة مكالمة ويب المريض — مستقلة عن شاشة الموبايل عمداً (قرار D4):
/// فيديو عبر HtmlElementView (حاويات div يشغلها Agora Web SDK).
class WebVideoCallScreen extends StatefulWidget {
  const WebVideoCallScreen({
    required this.appointmentId,
    this.engine,
    this.session,
    super.key,
  });

  final String appointmentId;
  final WebCallEngine? engine; // حقن الاختبار
  final WebCallSession? session;

  @override
  State<WebVideoCallScreen> createState() => _WebVideoCallScreenState();
}

class _WebVideoCallScreenState extends State<WebVideoCallScreen> {
  late final WebCallEngine _engine = widget.engine ?? WebCallEngine();
  late final WebCallSession _session = widget.session ?? WebCallSession();
  StreamSubscription<WebCallEngineEvent>? _engineSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _apptSub;
  Timer? _durationTimer;
  String? _channelName;
  int? _uid;
  int? _remoteUid;
  final Set<int> _registeredRemoteViews = <int>{};
  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isEnding = false;
  String? _startError; // فشل الانضمام — حالة واضحة بدل شاشة انتظار أبدية (P1-1 جولة 2)
  Duration _elapsed = Duration.zero;

  static const _localViewType = 'agora-web-local';
  bool get _isTestInjected => widget.engine != null && widget.session != null;

  @override
  void initState() {
    super.initState();
    ui_web.platformViewRegistry.registerViewFactory(
        _localViewType, (int viewId) => _videoContainer('agora-local'));
    if (!_isTestInjected) {
      unawaited(_start());
    } else {
      _engineSub = _engine.events.listen(_onEngineEvent);
    }
  }

  web.HTMLDivElement _videoContainer(String id) => web.HTMLDivElement()..id = id;

  Future<void> _start() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    try {
      // patientJoinCall استُدعي مرة في غطاء الرنين (T6) ويُستدعى هنا ثانية —
      // مقصود وآمن: الخادم يولّد توكناً وuid جديدين كل استدعاء (:2315-2356).
      final join = await getIt<VideoConsultationService>().patientJoinCall(
        appointmentId: widget.appointmentId,
        patientId: user.uid,
      );
      _channelName = join.channelName;
      _uid = join.uid;
      await _engine.join(
        appId: AgoraConfig.appId,
        token: join.agoraToken,
        channel: join.channelName,
        uid: join.uid,
      );
      await _engine.publishLocalTracks(localContainerId: _localViewType);
      unawaited(WakelockPlus.enable());
      _engineSub = _engine.events.listen(_onEngineEvent);
      _apptSub = getIt<FirebaseFirestore>()
          .collection('appointments')
          .doc(widget.appointmentId)
          .snapshots()
          .listen((snap) => _session.onAppointmentData(snap.data()));
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
    } on Exception catch (e) {
      // failed-precondition/deadline-exceeded من الخادم (انتهت خلال مهلة القبول)
      debugPrint('❌ [WebVideoCallScreen] start failed: $e');
      getIt<WebCallCoordinator>().reset();
      if (mounted) {
        setState(() =>
            _startError = 'تعذر الانضمام للمكالمة — ربما انتهت بالفعل');
      }
    }
  }

  void _onEngineEvent(WebCallEngineEvent e) {
    _session.onEngineEvent(e);
    // تسجيل حاوية الفيديو البعيد يجب أن يسبق بناء HtmlElementView — هنا بالضبط.
    if (e.type == WebCallEngineEventType.remoteUserPublished &&
        e.mediaType == 'video' &&
        e.remoteUid != null) {
      final uid = e.remoteUid!;
      if (_registeredRemoteViews.add(uid)) {
        ui_web.platformViewRegistry.registerViewFactory(
            'agora-remote-$uid', (int viewId) => _videoContainer('agora-remote-$uid'));
      }
    }
    if (!mounted) return;
    setState(() {
      if (e.type == WebCallEngineEventType.remoteUserPublished &&
          e.mediaType == 'video') {
        _remoteUid = e.remoteUid;
      }
      if (e.type == WebCallEngineEventType.remoteUserLeft &&
          e.remoteUid == _remoteUid) {
        _remoteUid = null;
      }
    });
    if (e.type == WebCallEngineEventType.tokenPrivilegeWillExpire) {
      unawaited(_renewToken());
    }
    if (_session.phase == WebCallPhase.ended) unawaited(_finish());
  }

  Future<void> _renewToken() async {
    final channel = _channelName;
    final uid = _uid;
    if (channel == null || uid == null) return;
    try {
      // التوقيع الفعلي: ({appointmentId, channelName, currentUid}) → Future<String> (:436)
      final token = await getIt<VideoConsultationService>().renewAgoraToken(
        appointmentId: widget.appointmentId,
        channelName: channel,
        currentUid: uid,
      );
      await _engine.renewToken(token);
    } catch (e) {
      debugPrint('⚠️ [WebVideoCallScreen] token renew failed: $e');
    }
  }

  Future<void> _finish() async {
    if (_isEnding) return;
    _isEnding = true;
    _durationTimer?.cancel();
    await _apptSub?.cancel();
    await _engineSub?.cancel();
    await _engine.leave();
    unawaited(WakelockPlus.disable());
    getIt<WebCallCoordinator>().reset();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('اكتملت الاستشارة'),
        content: Text('مدة المكالمة: ${_format(_elapsed)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }

  String _format(Duration d) =>
      '${d.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _durationTimer?.cancel();
    unawaited(_apptSub?.cancel());
    unawaited(_engineSub?.cancel());
    unawaited(_engine.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_startError != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_startError!,
                    style: const TextStyle(color: Colors.white)),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('رجوع'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final phase = _session.phase;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          // الفيديو البعيد أو انتظار
          if (_remoteUid != null)
            Positioned.fill(
                child: HtmlElementView(viewType: 'agora-remote-$_remoteUid'))
          else
            const Center(
                child: Text('بانتظار الطبيب…',
                    style: TextStyle(color: Colors.white70))),
          // PIP محلي
          Positioned(
            top: 24,
            left: 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 120,
                height: 160,
                child: HtmlElementView(viewType: _localViewType),
              ),
            ),
          ),
          // شريط الحالة
          Positioned(
            top: 12,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20)),
              child: Text('${_phaseLabel(phase)} • ${_format(_elapsed)}',
                  style: const TextStyle(color: Colors.white)),
            ),
          ),
          // غطاء إعادة الاتصال
          if (phase == WebCallPhase.reconnecting)
            Positioned.fill(
              child: Container(
                color: Colors.black54,
                child: const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 12),
                    Text('جارٍ إعادة الاتصال… ابقَ على المكالمة',
                        style: TextStyle(color: Colors.white)),
                  ]),
                ),
              ),
            ),
          // التحكم
          Positioned(
            bottom: 32,
            left: 0,
            right: 0,
            child: Row(
              key: const Key('web-call-controls'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  key: const Key('web-call-mic'),
                  onPressed: () async {
                    final next = !_isMuted;
                    await _engine.setMicMuted(next);
                    if (mounted) setState(() => _isMuted = next);
                  },
                  icon: Icon(_isMuted ? Icons.mic_off : Icons.mic),
                ),
                const SizedBox(width: 20),
                IconButton.filledTonal(
                  key: const Key('web-call-cam'),
                  onPressed: () async {
                    final next = !_isCameraOff;
                    await _engine.setCameraEnabled(!next);
                    if (mounted) setState(() => _isCameraOff = next);
                  },
                  icon: Icon(_isCameraOff ? Icons.videocam_off : Icons.videocam),
                ),
                const SizedBox(width: 20),
                IconButton.filled(
                  key: const Key('web-call-end'),
                  style: IconButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () async {
                    if (!_isTestInjected) {
                      // الغلاف الفعلي اسمه endVideoCall (لا endAgoraCall) — :297
                      await getIt<VideoConsultationService>()
                          .endVideoCall(appointmentId: widget.appointmentId);
                    }
                    unawaited(_finish());
                  },
                  icon: const Icon(Icons.call_end, color: Colors.white),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  String _phaseLabel(WebCallPhase p) => switch (p) {
        WebCallPhase.connecting => 'جارٍ الاتصال',
        WebCallPhase.joined => 'متصل',
        WebCallPhase.reconnecting => 'إعادة اتصال',
        _ => '...',
      };
}
```

> **ملاحظات تنفيذ إلزامية:**
> 1. الحاويات: المحرك يلعب الفيديو على عنصر `div` بمعرف `agora-remote-$uid` (من `_onUserPublished` في T4) — و`registerViewFactory` لمسار `agora-remote-$uid` يُسجَّل في `_onEngineEvent` **قبل** `setState` (كما في الكود أعلاه) بحيث يجد `HtmlElementView` المسار مسجلاً عند البناء. الحاوية المحلية `agora-local` تُسجَّل في `initState`.
> 2. استيراد `dart:js_interop` لازم لـ `HTMLDivElement` (extension type على JSObject) — احذفه إن لم يستخدمه التنفيذ النهائي ورفض المحلل.
> 3. إن رفض المتصفح الكاميرا/الميكروفون أثناء `publishLocalTracks` (خطأ عبر `events` أو استثناء): اعرض SnackBar عربياً "يرجى السماح بالكاميرا والميكروفون من إعدادات المتصفح" وابقِ المستخدم في الشاشة.
> 4. `isCallRelatedMessage` في fcm_service بلا تغيير؛ غطاء الرنين (T6) هو من يتحقق من صحة الرنين عبر مستند الموعد.
> 5. متابعة لاحقة (خارج نطاق المرحلة — P2-3 جولة 2): إيقاف الطبيب كاميرته يجمّد آخر إطار بلا مؤشر "أوقف الطبيب الكاميرا" — سجّلها تذكرة تحسين ولا توسّع T7 الآن.

- [ ] **Step 4: الاختبارات ناجحة**

Run: `flutter test test/features/patient/consultation/web_video_call_screen_test.dart --platform chrome`
Expected: PASS (2 tests)

- [ ] **Step 5: Commit**

```bash
git add lib/features/patient/consultation/presentation/screens/web_video_call_screen.dart test/features/patient/consultation/web_video_call_screen_test.dart
git commit -m "feat(web-calls): WebVideoCallScreen — HTML video rendering, controls, reconnect overlay, summary, correct service signatures (phase3 T7)"
```

---

### Task 8: تحصين الخادم — renewAgoraToken (+ تحقق محصّنات ForTest + قرار doctorAgoraToken)

**Files:**
- Modify: `functions/index.js` (renewAgoraToken :2404-2438، startAgoraCall :1376 فقط لقرار doctorAgoraToken)
- Test: `functions/test/agora-hardening.test.js` (محاكي، بنفس هيكل `agora-phase3.test.js` وأدوات `fixtures.js`)

**Interfaces:**
- Consumes: صيغة القناة `appointment_<appointmentId>_<timestamp>` (functions/index.js:1317).
- Produces: (أ) `renewAgoraToken` يرفض غير المشاركين وغير النشطين، (ب) توثيق تحقق أن `*ForTest` محصّنة أصلاً بـ `assertEmulatorOnlyTestHook()` (:621) — **لا كود إنتاج جديد**، (ج) قرار موثق بشأن `doctorAgoraToken`.

- [ ] **Step 1: الاختبار الفاشل**

```js
// functions/test/agora-hardening.test.js — نفّذه على المحاكي
// (نفس هيكل agora-phase3.test.js: bootstrap/fixtures الموجودة هناك)
describe('hardening phase3', () => {
  it('renewAgoraToken يرفض غير المشارك', async () => {
    // أنشئ موعداً بمريض A وطبيب B ثم استدعِ renew بمستخدم C
    // التوقع: HttpsError permission-denied
  });
  it('renewAgoraToken يرفض قناة لا تطابق agoraChannelName في المستند', async () => {
    // channelName بصيغة صحيحة لموعد قائم لكنها ليست القناة الفعلية
    // التوقع: permission-denied
  });
  it('renewAgoraToken يرفض مكالمة غير نشطة (callSessionActive:false)', async () => {
    // التوقع: permission-denied
  });
  it('renewAgoraToken يسمح للمشارك بقناة الموعد النشطة', async () => {
    // التوقع: توكن يُعاد
  });
  it('ForTest محصّنة خارج المحاكي (تحقق، لا كود)', async () => {
    // assert: نص كل *ForTest يبدأ باستدعاء assertEmulatorOnlyTestHook()
    // عبر قراءة مصدر functions/index.js في الاختبار نفسه (fs.readFileSync)
  });
});
```

> التنفيذ التفصيلي للحالات يتبع أدوات الاختبار الموجودة في `functions/test/fixtures.js` و`agora-phase3.test.js` (إنشاء مستخدمين ومواعيد واستدعاء ForTest callables على المحاكي).

- [ ] **Step 2: تأكيد الفشل**

Run: `cd functions && firebase emulators:exec --only functions,firestore,auth "npx jest test/agora-hardening.test.js"`
Expected: FAIL — تحقق المشاركة غير موجود في renewAgoraToken

- [ ] **Step 3: التنفيذ**

في `renewAgoraToken` (:2404) بعد قراءة `channelName` وقبل بناء التوكن:

```js
// المرحلة 3: التحقق من المشاركة — appointmentId مستخرج من صيغة القناة
const m = /^appointment_(.+)_(\d+)$/.exec(String(channelName || ''));
if (!m) {
  throw new functions.https.HttpsError('invalid-argument', 'channelName غير صالح');
}
const apptSnap = await admin.firestore().doc(`appointments/${m[1]}`).get();
if (!apptSnap.exists) {
  throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
}
const appt = apptSnap.data() || {};
if (appt.patientId !== uid && appt.doctorId !== uid) {
  throw new functions.https.HttpsError('permission-denied', 'غير مشارك في هذه المكالمة');
}
if (appt.agoraChannelName !== channelName || appt.callSessionActive === false) {
  throw new functions.https.HttpsError('permission-denied', 'المكالمة غير نشطة');
}
```

> مع `uid = context.auth.uid` كما هو مستخرج في الدالة أصلاً. الاستدعاءان الشرعيان الحاليان (شاشة الموبايل :431 وشاشة الويب T7) يمرران `appointmentId+channelName+currentUid` فعليين من جلسة نشطة، فلا يكسر شيء — ويؤكد ذلك نجاح اختبارات agora-phase3..6 القديمة.

- [ ] **Step 4: قرار doctorAgoraToken**

افحص القراءات: `grep -rn "doctorAgoraToken" lib/ functions/`.
- إن لم يقرأه أي عميل (المتوقع: الطبيب يستلم توكنه من استجابة `startAgoraCall` مباشرة، وإعادة الاتصال `startVideoCall` من جديد): احذف السطر :1376 من كتابة المعاملة + أضف assertion في `agora-hardening.test.js` أن المستند بلا الحقل بعد بدء مكالمة.
- إن وجدت قارئاً: ألغِ الحذف ووثق السبب في تعليق عند السطر نفسه.

- [ ] **Step 5: الاختبارات ناجحة (المحاكي) + Commit**

Run: `cd functions && firebase emulators:exec --only functions,firestore,auth "npx jest test/agora-hardening.test.js test/agora-phase3.test.js test/agora-phase4.test.js test/agora-phase5.test.js test/agora-phase6.test.js"`
Expected: PASS — بما فيها اختبارات المراحل القديمة (تأكد أن قفل `renewAgoraToken` لم يكسر مساراً قائماً).

```bash
git add functions/index.js functions/test/agora-hardening.test.js
git commit -m "feat(calls-security): renewAgoraToken participant validation, ForTest gating verified pre-existing, doctorAgoraToken storage decision (phase3 T8)"
```

---

### Task 9: نشر + فحوص حية آلية (smoke)

**Files:**
- Deploy: `functions/` + `hosting:pwa` عبر `build_web.ps1`
- Create: `scratch/p3_smoke_cdp.js` (سكريبت CDP مؤقت — scratch لا يُودَع)

**Interfaces:**
- Consumes: كل ما سبق. Produces: إثبات حي موثق في نص المهمة.

- [ ] **Step 1: نشر الخلفية ثم الويب**

Run: `cd functions && firebase deploy --only functions --project elajtech-fc804 && cd .. && powershell -File build_web.ps1`
Expected: دوال ناجحة (بما فيها تغييرات T1/T8) + بناء ويب ناجح بفحصي المفاتيح + نشر hosting:pwa.

- [ ] **Step 2: تحقق SW حي**

كروم → https://androcare360.web.app → DevTools → Application → Service Workers: النسخة الجديدة **نشطة فوراً** (skipWaiting+clientsClaim من T2 تعالج زمن الانتظار حتى للتبويبات المفتوحة قديماً بعد أول تحميل جديد). Console بلا أخطاء SW.

- [ ] **Step 3: CDP smoke (كروم حقيقي + ws — لا IAB، درس موثق)**

سكريبت `scratch/p3_smoke_cdp.js` (Node، نفس نمط جلسة 2026-09-20):
1. يطلق كروم بـ `--remote-debugging-port=9222 --use-fake-ui-for-media-stream --use-fake-device-for-media-stream --user-data-dir=scratch/p3_profile`
2. يفتح `https://androcare360.web.app`، يسجل دخول `انظر info.txt`
3. يتحقق: `Notification.permission === 'granted'` (أو يفعّلها من البانر)، لا أخطاء كونسول (وأيقونة ⛔ = 0 — عادة الفحص القائم)
4. يقيّم في الصفحة: `typeof window.AgoraRTC === 'undefined'` قبل أي مكالمة (التحميل ديناميكي)

Expected: خطوات خضراء. أي فشل → systematic-debugging قبل المتابعة.

- [ ] **Step 4: توثيق + Commit (سكريبت scratch لا يُودَع)**

```bash
git add docs/pwa-web-build.md   # إن أجريت تحديثات قيود هنا (التوثيق الشامل في T10)
git commit -m "chore(pwa): phase3 smoke pass — SW active, AppCheck clean, SDK lazy (T9)"
```

---

### Task 10: E2E حي شامل + توثيق القيود وإغلاق المرحلة

**Files:**
- Create: `scratch/p3_e2e_cdp.js` (لا يُودَع)
- Modify: `docs/pwa-web-build.md` (قسم القيود المعروفة)، `AGORA_IMPROVEMENT_PLAN.md` (وسم القِدَم)
- ذاكرة المشروع تُحدَّث في نهاية المهمة

**Interfaces:**
- Consumes: الإنتاج الحي. مدخل مطلوب: **حساب طبيب اختباري بكلمة مرور** (قرار المالك — انظر §1) لبناء توكن REST واستدعاء `startAgoraCall`/`endAgoraCall` آلياً. بدونه: خطوات الطبيب يدوية والباقي آلي.

- [ ] **Step 1: سيناريو آلي كامل (كروم حقيقي + REST للطبيب)**

`scratch/p3_e2e_cdp.js`:
1. REST: `identitytoolkit` sign-in للطبيب → idToken.
2. REST callable: `startAgoraCall {appointmentId}` لموعد اختباري مريض=حساب المريض (انظر info.txt) حالة scheduled (أنشئه مسبقاً من التطبيق أو REST).
3. CDP: تبويب المريض مفتوح على الموقع → **انتظر** ظهور غطاء الرنين (poll DOM/Flutter key) ≤ 15s → نقر "قبول" → انتظر مفاتيح التحكم الثلاثة (`web-call-mic/cam/end`) ≤ 20s (أذونات مزيفة) → التقط screenshot `scratch/p3_call_live.png`.
4. REST callable: `endAgoraCall` من الطبيب → انتظر ملخص "اكتملت الاستشارة" ≤ 15s.
5. سيناريو الرفض: مكالمة جديدة → نقر "رفض" → تأكيد اختفاء الغطاء (ووصول إشعار الطبيب — تحقق يدوي لاحق).
6. سيناريو الخلفية: التبويب مخفي → مكالمة → تأكيد ظهور إشعار الرنين في النظام + postMessage يستأنف الغطاء عند العودة.
7. سيناريو متصفح مغلق: أغلق كروم كلياً → مكالمة → بعد مهلة الطبيب 40s+ تحقق وصول إشعار `missed_call` عند إعادة الفتح.

Expected: 1-5 آلية خضراء بالكامل؛ 6-7 متحقق منها بأسهل طريقة ممكنة (أدلة screenshots).

- [ ] **Step 2: قائمة التحقق اليدوية (المالك على أجهزته)**

- [ ] مكالمة حقيقية: جوال طبيب ↔ متصفح مريض (فيديو وصوت باتجاهين، سماعة/ميكروفون)
- [ ] رفض من الويب يصل إشعار الطبيب (call_declined — موجود)
- [ ] إنهاء من الويب يغلق الطبيب بنظافة
- [ ] مكالمة ثانية بعد الأولى تعمل (لا شاشة سوداء — تنظيف المحرك)
- [ ] Android Chrome (نفس الحساب): الرنين والفيديو يعملان، التبديل بين التطبيقات أثناء المكالمة
- [ ] Safari (إن توفر): التوثيق فقط — متوقع قيود (D6)

- [ ] **Step 3: التوثيق**

- `docs/pwa-web-build.md`: قسم القيود — أضف: مكالمات الويب حية (متطلباتها: إذن إشعارات + كاميرا/ميكروفون، متصفحات مدعومة D6، حدود المتصفح المغلق D3، إشعار الخلفية يفتح الجذر ثم يُستأنف الرنين من الرابط `?appointment=`).
- `AGORA_IMPROVEMENT_PLAN.md`: أضف أعلى الملف ملاحظة أن بنوده منفذة منذ 2026-09 والملف قديم (يشير إلى الخطة الحالية).
- حدّث ذاكرة المشروع (phase3 executed + دروس).

- [ ] **Step 4: Commit الإغلاق**

```bash
git add docs/pwa-web-build.md AGORA_IMPROVEMENT_PLAN.md
git commit -m "docs(pwa): phase3 calls live — browser call UX constraints, stale plan marked (T10)"
```

---

## 4) سجل مراجعة §15.3 (claude-delegate — 2026-09-21)

**الحكم: APPROVE-WITH-FIXES** (جلسة Claude خارجية read-only، session `fde78666-4149-4f99-9d13-a84b0d9278cb`). كل الملاحظات عولجت كالآتي — لا ردّ مرفوض:

| # | الشدة | الملاحظة | المعالجة |
|---|---|---|---|
| 1 | P0 | `WebCallEngine`: انتظار `JSPromise` مباشرة بلا `.toDart` + تمرير `.toJS` لسلاسل package:web + فهرسة `JSArray` بلا `.toDart` — لن يترجم | أُعيدت كتابة T4 كاملة: `.toDart` على كل Promise، سلاسل Dart مباشرة، `tracks.toDart` قبل الفهرسة، وقاعدة صارمة معلنة أعلى الكود |
| 2 | P0 | توقيعات خدمة Dart خاطئة: `patientJoinCall` يحتاج `patientId`، لا يوجد `endAgoraCall` (الفعلي `endVideoCall` :297)، `renewAgoraToken({appointmentId, channelName, currentUid}) → Future<String>` لا Map | صُححت كل مواضع الاستدعاء في T6/T7 مع توقيعات الملف الفعلية :303/:335/:436/:297 ونوع `AgoraCallData` المكتوب :477 |
| 3 | P0 | `sendWebCallMessage` تستدعي `logCallEvent` بأربع وسائط والفعلي كائن واحد (:919) | صُحح النداء إلى `{eventType, appointmentId, userId, metadata}` |
| 4 | P1 | `*ForTest` محصّنة أصلاً بـ `assertEmulatorOnlyTestHook()` (:621، مواضع :3374-:3602) — حقيقة §0 القديمة كانت خاطئة | صُحح §0 وD5-ب؛ T8-ب صار "تحقق مصدري بلا كود إنتاج" + assertion قراءة ملف في الاختبار |
| 5 | P1 | TTL:0 موحّد على `incoming_call` يهدد إسقاط الرنين عند انقطاع لحظي | D3 + المنشئ: TTL '60' للرنين/الفوات و'0' للمسح، واختبارات مطابقة |
| 6 | P1 | سباق تسجيل `registerViewFactory` للفيديو البعيد — الكود الموضح لم يسجل فعلاً | نُقل التسجيل إلى `_onEngineEvent` قبل `setState` مع `Set<int>` حارس ضد التسجيل المكرر (T7) |
| 7 | P1 | SW بلا skipWaiting/clientsClaim — التحديث يتأخر لتبويبات PWA المفتوحة | أضيفا أعلى T2 وعدّل T9-2 وصف التحقق |
| 8 | P1 | `WebCallCoordinatorHolder` غير معرّف | صار `getIt<WebCallCoordinator>().reset()` (T7) |
| 9 | P2 | `_engine_channel() => ''` بقايا مسودة و`web_video_containers()` شاردة | استبدلا بحقول حالة `_channelName/_uid` حقيقية من `AgoraCallData`؛ حُذفت الشاردة |
| 10 | P2 | `web: ^1.1.0` موجودة أصلاً بـ ^1.1.1 | صُحح §3/T3 — سطر assets فقط |
| 11 | P2 | `dart.library.js_interop` يخالف نمط `dart.library.html` القائم | أبقيت js_interop مع تعليق مسبب (جاهزية wasm) داخل الكود نفسه (T3) |

**تأكيدات المراجعة بلا ملاحظات:** عدم خطورة autoplay على أذونات الكاميرا/الميكروفون (getUserMedia لا يشترط لفتة)، انخفاض خطر انحدار الموبايل (إرسالات إضافية خلف المسار القائم + أبواب kIsWeb)، لا حاجة لتغييرات قواعد/فهارس Firestore.

---

## 5) سجل جولة النقاش الثانية (claude-delegate — استئناف نفس الجلسة 2026-09-21)

**الحكم: APPROVE-WITH-FIXES.** تحققت الجولة إصلاحات الجولة الأولى: 10/11 FIXED والباقي (#7 skipWaiting) جزئي. واكتشفت ملاحظات جديدة عولجت كلها:

| # | الشدة | الملاحظة | المعالجة |
|---|---|---|---|
| 1 | P0 | قاعدة إخفاء غطاء الرنين (`callStatus != 'calling'`) **مكسورة بمسار موبايل قائم**: معالجا FCM يكتبان `callStatus:'ringing'` بمجرد وصول الدفع لجهاز الموبايل (fcm_service.dart:139/:596) — المريض صاحب التطبيق والمتصفح سيرى الرنين الويبي يختفي فوراً | الغطاء صار يحكم عبر `isTerminalCallStatus` (النهائي فقط: ended/declined/cancelled/missed) واستُخرجت الدالة إلى `lib/core/call/call_status_utils.dart` مشتركة بين الجلسة والغطاء (اقتراح Part C) وكُتب كود الغطاء كاملاً بدل النثر |
| 2 | P0 | سباق المصادقة في المسار البارد: نقر إشعار الخلفية يقلع التطبيق وقد يصل القبول قبل حسم `FirebaseAuth` → `acceptCall` يفشل صامتاً | أُضيفت `_waitForAuthUid()` (انتظار `authStateChanges` بمهلة 5s — نفس نمط الموبايل في call_handler_mixin.dart:333-342/:413-424) وفشل واضح برسالة عربية وإخفاء الغطاء |
| 3 | P1 | `_start()` في الشاشة بلا معالجة أخطاء — فشل `patientJoinCall` يترك المريض على "بانتظار الطبيب…" للأبد | try/catch كامل → حالة خطأ عربية بزر "رجوع" + `coordinator.reset()` |
| 4 | P1 | `missed_call` الويب data-only فيظهر إشعاراً عاماً "إشعار جديد" بلا نص | فرع `missed_call` خاص في SW يبني النص العربي من `data.doctorName` (بقاء متغير data-only دون مسار خادم مزدوج) |
| 5 | P1 | `skipWaiting/clients.claim` عريضان في نطاق السكريبت — anti-pattern يرمي InvalidStateError | نُقلا داخل `install/activate` مع `event.waitUntil` |
| 6 | P1 | `setProperty('mode', …)` — مفتاح `dart:js_interop_unsafe` يتطلب `.toJS` (القاعدة عولجت بإفراط في الجولة 1) | صُحح المفتاح والقيمة معاً + دُقّت الملاحظة التركيبية |
| 7 | P2 | `attachRemoteVideo` API ميت (الشاشة لا تستدعيه) | حُذف من الواجهة والتنفيذ |
| 8 | P2 | `audioTrack.play('')` — توقيع Agora `play([elementId?])` | الربط صار `play([String? elementId])` والصوت `play()` بلا وسيط؛ التحقق الحي ضمن T9 |
| 9 | P2 | إيقاف كاميرا الطبيب يجمّد آخر إطار بلا مؤشر | مقبول التأجيل — تذكرة تحسين موثقة في ملاحظات T7 |

**نقاش Part C (لا خلاف جوهري):** D1 وD2 مؤكدان. الاستدعاء المزدوج لـ `patientJoinCall` تحقق أمنه مقابل functions/index.js:2315-2356 (بلا حارس رفض، إعادة توكن حتمية) — بقي مقصوداً. الدفع الوحيد المقبول: استخراج مسند الحالة النهائية مشتركاً **قبل** الشحن بدل "التوحيد لاحقاً" — نُفذ (B1 أعلاه).

---

## Self-Review (نُفذ قبل المراجعتين الخصميتين وبعدهما)

1. **تغطية الهدف**: اختبار Agora Web فعلي = T4/T7/T9/T10 ✓؛ UX مكالمة واردة بالمتصفح = T1(خادم)+T2(SW)+T3(صوت)+T6(غطاء/توجيه)+T7 ✓؛ الحالات الطرفية (رفض/إلغاء/فوات/انقطاع/توكن/فشل انضمام/سباق مصادقة) = T5/T6/T7/T8 ✓؛ لا كسر للموبايل = قيود عالمية + اختبارات المراحل القديمة في كل مهمة خادم ✓.
2. **مسح الـ placeholders**: لا TBD/TODO؛ كود الغطاء `WebCallRingOverlay` أصبح كاملاً في T6 (كان نثراً — جولة 2). المواضع الوحيدة "بيانات تُستكمل وقت التنفيذ" هي هياكل حالات اختبار المحاكي في T8 التي تشير صراحة إلى أدوات `fixtures.js`/`agora-phase3.test.js` الموجودة، وكل توقيعات الخدمة في الخطة مطابقة للكود الفعلي بعد إصلاحي الجولتين.
3. **اتساق الأنواع**: أسماء `WebCallEngineEvent/WebCallSession/WebCallCoordinator/WebCallRouter(isTerminalCallStatus)/RingTonePlayer/AgoraCallData` وعقود `data.type` متطابقة عبر T1-T7 ✓.
4. **فجوة معلومة**: اختبار وحدة لملف SW وغطاء الرنين غير موجود (يتطلب بيئة SW/Firebase حقيقية) — التغطية سلوكية في T9/T10 والدالة النقية الحاكمة مختبرة في T5 (موثق داخل T2/T6).

## 6) سجل جولة debate-review على الكود المنفذ (2026-09-22 — بعد التنفيذ والنشر)

جولة debate-review (main: claude / debate: codex — بوضع القراءة فقط) على نطاق `9f0105d..179d854`.
المخرَج الرسمي انهار عند تحقق مخطط codex (قيم axis خارج القائمة) فاستُخرج المستندان من artifacts
وتحقق المنسق من كل ملاحظة في الكود مباشرة. **الملاحظات الخمس كلها مؤكدة وأُصلحت** (commit 352327b):

| # | الملف | المشكلة | الإصلاح |
|---|-------|---------|---------|
| F2 (0.85) | web_call_ring_overlay | نقرة مزدوجة تشغّل القبول/الرفض مرتين — كتابة `_busy` بلا setState تُبقي الـonPressed القديمة حية | حرس دخول متزامن `if (_busy) return;` + setState |
| D2 (0.87) | web_call_engine_web + الشاشة | فيديو الطرف البعيد أسود أبداً: `play(elementId)` قبل بناء div الحاوية → CAN_NOT_GET_ELEMENT_BY_ID يُبتلع (حجبه E2E: لا ناشر بعيد حقيقي) | `playRemoteVideo(uid)` في الواجهة/الويب/stub، الشاشة تستدعيه بعد `endOfFrame` |
| F3 (0.6) | web_video_call_screen | رفض الكاميرا/الميكروفون يظهر برسالة "ربما انتهت بالفعل" | catch منفصل لمسارات الوسائط برسالة صحيحة |
| D1 (0.94) | web_video_call_screen | لا مسار تعافٍ بعد فشل الانضمام/الوسائط | زر «إعادة المحاولة» (إعادة نشر أو انضمام جديد) |
| F1 (0.55) | functions/index.js | renewAgoraToken يسكّ توكن publisher لأي currentUid — المريض يستطيع انتحال uid الطبيب (doctorAgoraUid مقروء له) | ربط currentUid بالمستدعي (مريض: patientAgoraUid/agoraUid المحجوز لمسار الموبايل؛ طبيب: doctorAgoraUid)؛ patientJoinCall يخزّن patientAgoraUid كل انضمام؛ +3 اختبارات محاكي |

درس تشغيلي: ملفات scratch الضخمة (371MB) كسرت لقطة debate-review (ENOBUFS) — أُهملت في .gitignore.
درس حرج: جلسة موازية (تصميم Apple Clean T1 = 7116578) عملت stash لشجرة العمل أثناء بوابة
الاختبارات فاختفى الفروق — استُرجعت من `stash@{0}` عبر checkout بمسارات صريحة والتزمت فوراً.
**لا تشغّل جلستي تنفيذ متوازيتين على نفس المستودع.**

البوابات بعد الإصلاح: analyze 255 (= الأساس، 0 في ملفاتنا) / jest standalone 83/83 /
node --check / dart format نظيف. اختبارات المحاكي الجديدة (agora-hardening ×7) بانتظار جولة Java.
**ملاحظة نشر**: إصلاحات F1 خادمية (functions/index.js) — تتطلب `firebase deploy --only functions`
وقبلها بناء ويب عبر build_web.ps1 لإصلاحات Dart (F2/D2/F3/D1) ثم نشر hosting.
