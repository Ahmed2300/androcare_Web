# AndroCare360 — إشعارات البريد الإلكتروني: طابور `mail` ودالة إرسال خاصة (nodemailer)

**التاريخ:** 2026-09-20
**الحالة:** معتمدة من المالك (التصميم) — بانتظار اعتماد الخطة التفصيلية قبل التنفيذ
**النطاق:** إضافة بريد إلكتروني (Additive channel) للأحداث الستة المعتمدة، عبر طابور Firestore مجموعة `mail` على القاعدة `elajtech` ودالة إرسال خاصة نملكها — **دون أي تغيير** على قنوات push/الإشعارات الداخلية القائمة.
**الموجز المرجعي:** `docs/superpowers/briefs/2026-09-20-email-notifications-kickoff.md` (المصدر المعتمد للقرارات؛ هذه الوثيقة تُحدّث مسار التنفيذ بناء على الـSpike).

---

## 1. قرارات المالك المعتمدة (ثابتة — من الموجز §1 وجلسة 2026-09-20)

| الحدث | المريض | الطبيب |
|---|---|---|
| تأكيد الحجز/الدفع | بريد ✅ | بريد ✅ |
| تذكير قبل 30 دقيقة | بريد ✅ | بريد ✅ |
| سجلات طبية (وصفة/تحليل/أشعة/جهاز/EMR) | بريد ✅ | ❌ (هو من أنشأها) |

- البريد **إضافة** إلى الإشعارات الحالية (داخلي + push) — لا إلغاء ولا استبدال، وأي خلل بريدي لا يؤثر على القنوات القائمة إطلاقاً.
- المرسل: `AndroCare360 <info@androcare.net>` وReply-To نفسه (صندوق استضافة جاهز).
- قوالب HTML عربية RTL باسم AndroCare360، بلا توكنات ولا بيانات حساسة.
- **منع تكرار بريد التذكير إلزامي: مرة واحدة بالضبط.**
- خارج مصفوفة القرار (لا بريد له): المكالمات، التأجيل/إعادة الجدولة، الإلغاء، الفواتير.

## 2. نتيجة الـSpike الحاسم (الموجز §4) — تحديث مسار التنفيذ

**2.1 دعم القاعدة المسماة: مدعوم.** الإضافة (اسمها الرسمي `firebase/firestore-send-email` وليس `firestore-trigger-email` كما ورد في الموجز) أضافت بارامتر `DATABASE` («Firestore Instance ID») في v0.2.0، والنسخة الحالية 0.2.5. أي أن مسار الاحتياط الموثق في الموجز §4 (الكتابة على `(default)`) **لم يعد لازماً أصلاً** — كل شيء يمكن أن يبقى على `elajtech`.

**2.2 الاكتشاف المغير للقرار: خدمة Firebase Extensions كلها deprecated.** الوثائق الرسمية (محدثة 2026-09-08) تؤكد: إغلاق نهائي للخدمة في **2027-03-31** — الإضافات المثبتة تستمر بالعمل إلى حين لكن بلا أي إدارة/تحديث/تدوير إعدادات (تدوير كلمة سر SMTP بعدها يكاد يستحيل)، وبلا ترقيات أمنية، ومعظمها مبنية على Functions v1 وقد تتوقف كلياً عند إيقاف runtimes القديمة في Google Cloud.

**2.3 قرار المالك (جلسة 2026-09-20):** بناء **دالة إرسال خاصة بنا** (nodemailer داخل `functions/index.js`) بدل تثبيت الإضافة — أي الوصول المباشر إلى «الحالة النهائية» التي تنتهي إليها توثيقة Firebase «Migrate an extension to Cloud Functions» دون المرور بمرحلة وسيطة محفوفة. مسار الترحيل الرسمي نفسه لا ينطبق علينا (لا منثبَت لدينا). وثيقة الترحيل تُعتمد كمرجع تصميمي داعم فقط.
**قاعدة عامة ناتجة:** أي إضافة Firebase مستقبلاً لهذا المشروع تُقيَّم كبانٍ لها كدالة خاصة أولاً.

## 3. الوضع الحالي المرجعي (متحقق منه في المستودع)

المشروع `elajtech-fc804`، Firestore قاعدة مسماة `elajtech`، `functions/index.js` (~4800 سطر، نمط Functions v1 API)، منطقة `europe-west1`.

| الوظيفة | الموقع | الدليل ذو الصلة بالبريد |
|---|---|---|
| `logNotificationEvent` | :2744 | سجل تدقيق `notification_logs` — سُلحق بكل إرسال بريدي |
| `sendToUser` | :2781 | يقرأ `users/{uid}` أصلاً (فيه `email`) ويرجع `{mobile, web}` |
| `isChannelDelivered` | :2852 | مقياس التسوية لكل قناة |
| `sendDoctorAppointmentNotification` | :2860 | يحمّل `doctorDoc` أصلاً ⇒ البريد متاح بلا قراءة إضافية |
| `sendPatientBookingConfirmation` | :2945 | يكتب الإشعار الداخلي ثم push |
| `onAppointmentCreated` / `onAppointmentUpdated` | :3075 / :3091 | triggers انتقال `paymentStatus → paid` يستدعيان المسارين أعلاه (:3083-3084، :3098-3099) |
| `computeReminderWindow` / `checkAppointmentReminders` | :3121 / :3137 | نافذة 28–36 دقيقة، تشغيل كل 5 دقائق (تداخل 3 دقائق) |
| `sendReminderChannelTask` | :3468 | **`db.batch()` ذري** يكتب أعلام القنوات + مرآة الإشعار عند تسوية القناتين (N3) |
| `handleAppointmentReminder` | :3548 | حارس `pending && !paid`، دقائق ديناميكية، مهمتا طبيب/مريض |
| `sendMedicalRecordNotification` | :4597 | يحمّل `patientData` أصلاً ⇒ البريد متاح بلا قراءة إضافية |
| 5 triggers طبية | :4654–:4697 | نمط `functions.region('europe-west1').firestore.database('elajtech').document(...).onCreate` — **هذا هو النمط الذي ستبنى عليه دالة البريد حرفياً** |
| أعلام التذكير | — | `doctorReminderSentMobile/Web`، `patientReminderSentMobile/Web`، وأعلام قديمة مزدوجة `doctorReminderSent`/`patientReminderSent` |
| `firestore.rules` | الخاتمة | **Default Deny** (`match /{document=**} { allow read, write: if false; }`) — مجموعة `mail` محجوبة مسبقاً عن العملاء |
| النسختان | — | `firestore.rules` و`firebase_backend/firestore.rules` مختلفتان في بنود سابقة (تبقى فروقهما كما هي) — أي تعديل يُطبق على النسختين معاً (قاعدة التزامن) |

عناوين البريد متوفرة أصلاً في `users/{uid}.email` للمريض والطبيب.

## 4. الأهداف

- وصول بريد إلكتروني للأحداث الستة (مصفوفة §1) إلى `users/{uid}.email`.
- دلالة «مرة-بالضبط» لطابور بريد التذكير عبر ذرية الـbatch (§7).
- عزل تام: فشل البريد (SMTP، غياب سر، أي استثناء) لا يكسر ولا يؤخر قنوات push/الداخلية أبداً.
- قابلية اختبار كاملة بالـjest standalone + سجلات تدقيق عبر `logNotificationEvent`.
- صفر تغييرات Dart/ويب ⇒ لا نشر ويب ولا `flutter` غير `flutter analyze` بنتائج الأساس.

## 5. خارج النطاق (Non-Goals)

- بريد للمكالمات/التأجيل/الإلغاء/الفواتير — غير مصفوفة القرار.
- تفضيلات/إلغاء اشتراك لكل مستخدم — مؤجل.
- مرفقات PDF أو قوالب Handlebars للإضافة (`TEMPLATES_COLLECTION`) — لا حاجة لها.
- ترحيل أي إضافة قائمة (لا منثبَت لدينا أصلاً).
- تعديل أي سلوك push/داخلي قائم، أو مواضع إشعارات المكالمات الأربعة.

## 6. التصميم المعماري — طابور `mail` على `elajtech`

```
مسارات الإشعار القائمة (بلا أي تغيير في سلوكها)
        │  (بعد إتمام القنوات الداخلية/ push)
        ▼
buildMailDocument() / enqueueEmail()
        │  يكتب/يُدرج مستنداً في mail/{id} — قاعدة elajtech
        ▼
mail/{id} = { to, message:{subject, html}, meta, createdAt, expiresAt }
        │  onCreate trigger
        ▼
processMailQueue (دالتنا، europe-west1، Secret Manager)
        │  nodemailer ← SMTP_CONNECTION_URI
        ▼
smtps://info%40androcare.net:***@mail.androcare.net:465
        │
        ▼
تحديث mail/{id}.delivery = SUCCESS|ERROR  +  logNotificationEvent(<event>_email)
```

**لماذا طابور (onCreate على مجموعة) وليس إرسالاً مباشراً في المسارات؟**
1. ذرية الـbatch في التذكير تتطلب كتابة مستند داخل نفس `db.batch()` — لا يمكن إلا بنمط الطابور.
2. فصل زمني: مسارات الإشعار لا تنتظر SMTP إطلاقاً.
3. قابلية الفحص: حالة كل رسالة مرئية على مستند `mail`.
4. اتساق: نفس شكل مستند الإضافة `{to, message}` مع حفظ التوافق المفاهيمي مع الموجز.

## 7. المكونات الجديدة في `functions/index.js`

### 7.1 `buildMailDocument({to, subject, html, meta})` — دالة نقية
يرجع:
```js
{
  to,                        // string — عنوان المستلم الوحيد
  message: { subject, html },
  createdAt: new Date().toISOString(),          // اتساق مع notifications القائمة (ISO)
  expiresAt: admin.firestore.Timestamp.fromMillis(Date.now() + 30*24*3600*1000),
                             // Timestamp — يمكّن سياسة TTL اختيارية لاحقاً بلا تغيير مخطط
  meta                       // { eventType, userId?, appointmentId?, recordId?, recordType? }
}
```
لا آثار جانبية، لا كتابة — تُختبر وحدوياً.

### 7.2 `enqueueEmail({to, subject, html, meta})` — غلاف best-effort
يكتب `db.collection('mail').doc()` بـbuildMailDocument داخل try/catch كامل، يرجع `{ok:true, mailId}` أو `{ok:false, error}`؛ **لا يرمي أبداً**. يُستدعى من مسارات تأكيد الحجز والسجلات الطبية.

### 7.3 القوالب — دوال بناء HTML عربية RTL
ستة بنائين (بلا مكتبات، inline styles فقط): `bookingConfirmationEmail` (مريض/طبيب)، `reminderEmail` (مريض/طبيب)، `medicalRecordEmail` (مريض). مشترك بينها: ترويسة باسم التطبيق، جسم التفاصيل (أسماء الطبيب/المريض، التاريخ DD/MM/YYYY، `timeSlot`، نوع الموعد/السجل)، تذييل «رسالة آلية من AndroCare360»، رابط https://androcare360.web.app. `dir="rtl" lang="ar"`. **بلا توكنات/روابط سحرية/بيانات حساسة** — الموضوع والهوية فقط (حرس §7.3 من القواعد المهمة).

### 7.4 `processMailQueue` — الدالة المرسِلة
```js
exports.processMailQueue = functions
  .runWith({ secrets: ['SMTP_CONNECTION_URI'] })
  .region('europe-west1')
  .firestore.database('elajtech').document('mail/{mailId}')
  .onCreate(async (snap, context) => { ... });
```
- transport كسول مفرد (module-level lazy) من `process.env.SMTP_CONNECTION_URI` عبر `nodemailer.createTransport(<uri>)`.
- ثوابت غير سرية في الكود: `EMAIL_FROM = 'AndroCare360 <info@androcare.net>'`، `EMAIL_REPLY_TO = 'info@androcare.net'`.
- النجاح ⇒ تحديث المستند: `delivery: {state:'SUCCESS', messageId, sentAt: ISO}`.
- فشل SMTP/بيانات ناقصة ⇒ `delivery: {state:'ERROR', error, attemptedAt: ISO}`.
- غياب السر ⇒ ERROR بلا رمية («SMTP_CONNECTION_URI not configured»).
- **لا يعيد المحاولة ولا يرمي** (رمي trigger بلا retry معناه سقوط صامت؛ إعادة محاولة معناه خطر تكرار بريد — الدلالة المعتمدة: محاولة واحدة مُسجَّلة الحالة).
- تدقيق: `logNotificationEvent({eventType: \`${meta.eventType}_email\`, userId, status, metadata:{mailId, delivery}})` في الحالتين — **بدون** عنوان البريد ولا كلمة السر ولا أي سر في الرسائل (PII أقل، §7.3). eventTypes الأساسية تُعتمد حرفياً من الموجود فعلياً في كل موقع ربط عند التنفيذ (التذكير: `appointment_reminder_doctor`/`appointment_reminder_patient` مثبتة).

### 7.5 إضافة عقدية على `sendToUser`
يرجع `email` (من المستند الذي يقرؤه أصلاً): `return {mobile, web, email: userDoc.get('email') || null}`. إضافيّة نقية — كل المستدعين الحاليين يقرؤون `mobile/web` فقط.

## 8. نقاط الربط ومنع التكرار

| المسار | آلية الطابور | منع التكرار |
|---|---|---|
| `sendReminderChannelTask` (طبيب + مريض) | داخل **نفس `db.batch()`** القائم: `batch.set(mailRef, buildMailDocument(...))` + دمج علم `{[emailFlag]: true}` في نفس `batch.update(doc.ref, flagUpdate)` | **ذرية**: العلم والمستند معاً أو لا شيء. العلم إضافي إلزامي رغم أن الكتابة داخل الـbatch — لأن التسوية الجزئية (قناة تنجح وقناة تفشل) تُنشئ batch ثانياً في تشغيل لاحق ضمن تداخل النافذة (28–36)، ولولا العلم لتكرر البريد. **ومعرّف مستند mail حتمي** `${appointmentId}_${eventType}`: سقوط الدالة بين `sendToUser` والcommit ثم إعادة التشغيل يعيد الكتابة بنفس المعرّف — وonCreate لا يُطلق لمستند قائم ⇒ لا إرسال مزدوج |
| `sendPatientBookingConfirmation` | `enqueueEmail` بعد إتمام الإشعارات الحالية (داخلي + push) | at-least-once — نفس دلالة القنوات القائمة من trigger الدفع؛ الموجز اشترط «مرة بالضبط» للتذكير فقط |
| `sendDoctorAppointmentNotification` | `enqueueEmail` بعد الإشعارات الحالية (البريد من `doctorDoc` المحمَّل أصلاً) | كما فوق |
| `sendMedicalRecordNotification` | `enqueueEmail` للمريض فقط (البريد من `patientData` المحمَّل أصلاً) | كما فوق |

**حالات خاصة موثقة:**
- مستخدم بلا `email`: تُسوّى قناة البريد **بمجرد نجاح قراءة مستند المستخدم** (`result.email !== undefined` — الحاضر حتى لو null) ويُضبط علم التذكير البريدي دون إنشاء مستند `mail` (قناة «مُسوّاة-متخطاة») حتى لا يُعاد التقييم كل 5 دقائق. مسارا فشل القراءة (`error`/`no_user`) لا يحملان المفتاح ⇒ تبقى القناة غير مُسوّاة ويُعاد التقييم في التشغيل التالي. وفي مسارات best-effort: لا تُستدعى `enqueueEmail` أصلاً إن كان العنوان فارغاً.
- كتابة مرآة التذكير الداخلية تُقيَّد بتسوية **جديدة هذه الدورة** (`!(mobileSettled && webSettled) && mobileNowSettled && webNowSettled`) — استعادة صريحة لضمانة N3 ضد أي إعادة دخول بالدالة (سقوط ثم إعادة تشغيل) كانت ستُنشئ مرايا مكررة.
- العلم القديم `doctorReminderSent`/`patientReminderSent` = true: الخروج المبكر القائم يبقى — لا بريد بأثر رجعي لمواعيد سبق تذكيرها.
- أعلام التذكير البريدية الجديدة: `doctorReminderEmailQueued`، `patientReminderEmailQueued` (نفس مستند الموعد).

**مصدر عنوان البريد في كل مسار (حسم):** الطبيب عند الحجز من `doctorDoc` المحمَّل أصلاً؛ المريض للسجلات الطبية من `patientData` المحمَّل أصلاً؛ المريض والطبيب في مسارَي تأكيد الحجز من القيمة العائدة الجديدة `sendToUser(...).email` (بقراءة واحدة بلا استعلام إضافي).

## 9. الأمان والقواعد

- إضافة صريحة توثيقية قبل Default Deny في **النسختين** `firestore.rules` و`firebase_backend/firestore.rules` (قاعدة التزامن — لا لمس الفروق القائمة بينهما):
```
// MAIL QUEUE — طابور بريد خادمي فقط (Admin SDK عبر processMailQueue). محجوب عن العملاء نهائياً.
match /mail/{mailId} {
  allow read, write: if false;
}
```
- سر SMTP عبر Secret Manager فقط: `firebase functions:secrets:set SMTP_CONNECTION_URI` — **لا يُكتب في أي ملف بالمستودع ولا في أي لوغ** (§7.3). تدويره ممكن دائماً (ميزة حاسمة مقابل الإضافة).
- اللوغات تضم `mailId`/`userId` فقط — لا عناوين بريد ولا creds.

## 10. خطوات المالك اليدوية (تُترجم لقائمة تحقق في الخطة)

1. التأكد من خطة Blaze (غالباً مفعّلة — Functions حية أصلاً).
2. `firebase functions:secrets:set SMTP_CONNECTION_URI` بالقيمة:
   `smtps://info%40androcare.net:PASSWORD@mail.androcare.net:465` (⚠️ `@` تُرمَّز `%40`؛ إن فشل 465 جرّب `smtp://...:587` مع STARTTLS).
3. DNS لمنع السقوط في Spam: سجل **SPF** يصرح لخادم البريد + تفعيل **DKIM** من لوحة الاستضافة إن توفرت.
4. (اختياري مؤجل) سياسة TTL في Console على `mail.expiresAt` للتنظيف التلقائي.

## 11. الاختبار (jest عبر `jest.config.standalone.js` حصراً)

القواعد الثابتة: بادئة `mock` في مصانع `jest.mock`، `FieldValue.serverTimestamp` تحت FieldValue، `_settings:{databaseId:'elajtech'}`، تمهيد `FUNCTIONS_EMULATOR='false'` مع استعادة afterAll — كما في الملفات القائمة.

- توسيع `appointment-reminder-dual.test.js`: إنشاء مستند `mail` بالـ`to`/`subject` الصحيحين **داخل نفس الـbatch** مع ضبط العلم؛ **لا بريد مكرر عند تشغيل ثانٍ** (تسوية جزئية ثم إكمال — تحريماً)؛ لا `mail` بلا بريد للمستخدم (مع ضبط العلم)؛ لا بريد للعلم القديم.
- توسيع `doctor-booking-notifications.test.js` و`patient-booking-confirmation.test.js`: مستند `mail` صحيح لكل طرف (to/subject/html).
- توسيع `record-outcome-notifications.test.js`: مستند `mail` للمريض فقط لكل نوع من الأنواع الخمسة، ولا بريد للطبيب.
- جديد `mail-queue-processor.test.js`: SUCCESS يحدّث `delivery`؛ فشل nodemailer ⇒ ERROR بلا رمية؛ غياب السر ⇒ ERROR؛ `to` ناقص ⇒ ERROR؛ (نودميلر بمحاكاة `mock`).
- جديد/مدمج `email-templates.test.js`: بناء القوالب الستة (RTL marker، ترويسة/تذييل، عدم احتواء `token`/`fcm`/`password` — اختبار خصوصية).
- `flutter analyze` بنتائج الأساس (لا تغييرات Dart).
- **البوابات قبل أي commit (§15):** clean-code-guard على كود functions، test-guard على ملفات الاختبار.

## 12. التحقق الحي (بوابة النجاح)

1. صفر اختبارات فاشلة جديدة.
2. Deploy: functions + rules (النسختان متزامنتان قبل النشر). **لا نشر ويب** (لا تغييرات عميلة).
3. موعد تجريبي مدفوع ⇒ بريد تأكيد للمريض وللطبيب في صندوقين حقيقيين؛ انتظار نافذة التذكير ⇒ بريد تذكير للطرفين مرة واحد لكل منهما؛ إنشاء سجل طبي تجريبي ⇒ بريد للمريض فقط.
4. فحص `mail.delivery` و`notification_logs` للإرسالات.
5. تنظيف الوثائق التجريبية (مثل موعد 4zY3YkWk7L1wmhyqnNme السابق).

## 13. المخاطر والحدود (معلنة)

- سقف الإرسال الفعلي = حدود صندوق الاستضافة (تُذكَّر للمالك عند تضخم الأحجام).
- فشل SMTP لحظي لا يُعاد تلقائياً (دلالة مقصودة — حالة ERROR مرئية على المستند والسجل).
- تأكيد الحجز/السجلات: at-least-once كبقية القنوات (المصدر trigger at-least-once — سلوك قائم مقبول).
- تراكم مستندات `mail` بلا TTL اختياري (وثائق صغيرة؛ الخطوة 10.4 تحلها عند الحاجة).
- `runWith({secrets})` يتطلب Secret Manager API مفعلاً (Blaze متوفر) — يُتحقق منه أولاً في التنفيذ.

## 14. قيود ثابتة (مخالفتها = فشل المهمة — من الموجز §7)

- كلمة سر SMTP لا تُكتب في أي ملف بالمستودع ولا اللوغات.
- لا تعديل مواقع إشعارات المكالمات الأربعة؛ لا تعديل قواعد إلا بالتزامن بين النسختين؛ لا نشر ويب (لا تغييرات عميلة أصلاً).
- البريد إضافة لا بديل — أي خلل بريدي لا يمس push/الداخلية.
- §15 من القواعد المهمة: مراجعة الخطة عبر claude-delegate `--read-only` قبل الاعتماد، والبوابات بعد التنفيذ.

## 15. المراجع

- الموجز: `docs/superpowers/briefs/2026-09-20-email-notifications-kickoff.md`
- [FAQ إهمال Firebase Extensions (إغلاق 2027-03-31)](https://firebase.google.com/docs/extensions/faq-and-troubleshooting)
- [وثائق Trigger Email — شكل مستند mail](https://firebase.google.com/docs/extensions/official/firestore-send-email)
- [Migrate an extension to Cloud Functions — مرجع تصميمي](https://firebase.google.com/docs/extensions/migrate-to-cloud-functions)
- [extension.yaml للإضافة — بارامتر DATABASE (v0.2.0+)](https://github.com/firebase/extensions/blob/main/firestore-send-email/extension.yaml)
