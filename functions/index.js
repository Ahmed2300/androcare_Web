const functions = require('firebase-functions');
const admin = require('firebase-admin');
const { RtcTokenBuilder, RtcRole } = require('agora-access-token');
const { getFirestore } = require('firebase-admin/firestore');
const { isWebhookHashValid } = require('./payment_hash_utils');
const { buildWebCallPushConfig, WEB_ORIGIN } = require('./call_web_push');
const nodemailer = require('nodemailer');
const {
  bookingConfirmationPatientEmail,
  bookingConfirmationDoctorEmail,
  reminderPatientEmail,
  reminderDoctorEmail,
  medicalRecordEmail,
} = require('./email_templates');

// تهيئة Firebase Admin
// Initialize Firebase Admin only if not already initialized (for testing)
if (!admin.apps.length) {
  admin.initializeApp();  // ✅ Remove databaseId parameter
}

const db = getFirestore(admin.app(), 'elajtech');

// ============================================================================
// FIRESTORE INSTANCE TRACKING
// ============================================================================
// Task 1.8: Add Firestore instance tracking
// Purpose: Track Firestore instance creation and usage to diagnose potential
//          multiple instance issues that could cause database misconfiguration
// Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
// Investigation: Hypothesis 4 - Multiple Firestore Instances
// Date: 2026-02-19
// ============================================================================

/**
 * Unique identifier for this Firestore instance
 * Used to track instance creation and verify single instance usage
 * 
 * This ID is generated once at initialization and logged with each query
 * to ensure all operations use the same configured instance.
 */
const DB_INSTANCE_ID = Math.random().toString(36).substring(2, 15);

console.log('🔧 [INSTANCE] ============================================');
console.log('🔧 [INSTANCE] FIRESTORE INSTANCE TRACKING');
console.log('🔧 [INSTANCE] ============================================');
console.log('🔧 [INSTANCE] Firestore instance created');
console.log('🔧 [INSTANCE] Instance ID:', DB_INSTANCE_ID);
console.log('🔧 [INSTANCE] Instance creation timestamp:', new Date().toISOString());
console.log('🔧 [INSTANCE] Instance type:', typeof db);
console.log('🔧 [INSTANCE] Instance constructor:', db.constructor.name);
console.log('🔧 [INSTANCE] ============================================');

// ============================================================================
// VERSION TRACKING & DEPLOYMENT VERIFICATION
// ============================================================================
// These constants enable diagnostic tracking to verify deployed versions
// and confirm that critical fixes are active in production.
//
// Purpose:
// - Track which version of Cloud Functions is deployed
// - Verify database configuration fix is present
// - Enable version verification from Flutter app
// - Facilitate debugging of deployment-related issues
//
// Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
// Task: 1.1 Add version tracking to Cloud Functions
// Date: 2026-02-19
// ============================================================================

const FUNCTIONS_VERSION = '2.2.0-fix';
const DEPLOYED_AT = new Date().toISOString();
const DATABASE_CONFIG_FIX_PRESENT = true;

// Log version information on initialization
console.log('🚀 [INIT] ============================================');
console.log('🚀 [INIT] Cloud Functions Version:', FUNCTIONS_VERSION);
console.log('🚀 [INIT] Deployed At:', DEPLOYED_AT);
console.log('🚀 [INIT] Database Config Fix Present:', DATABASE_CONFIG_FIX_PRESENT);
console.log('🚀 [INIT] ============================================');

// ============================================================================
// UNCONDITIONAL DATABASE CONFIGURATION (FIX FOR HYPOTHESIS 5)
// ============================================================================
// Task 4.3: Unconditional database configuration
// Purpose: Fix "Appointment Not Found" errors by ensuring database configuration
//          is ALWAYS applied, regardless of initial state
// Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
// Root Cause: Conditional logic prevented configuration when db._settings existed
// Date: 2026-02-19
// ============================================================================

console.log('🔧 [DB CONFIG] ============================================');
console.log('🔧 [DB CONFIG] UNCONDITIONAL DATABASE CONFIGURATION');
console.log('🔧 [DB CONFIG] ============================================');

// ============================================================================
// STEP 1: LOG INITIAL STATE BEFORE CONFIGURATION
// ============================================================================
console.log('🔧 [DB CONFIG] STEP 1: Initial State Before Configuration');
console.log('🔧 [DB CONFIG] Initial db._settings exists:', !!db._settings);
console.log('🔧 [DB CONFIG] Initial db._settings value:', JSON.stringify(db._settings, null, 2));
console.log('🔧 [DB CONFIG] Initial databaseId:', db._settings?.databaseId || 'NOT_SET');

// ============================================================================
// STEP 2: APPLY UNCONDITIONAL DATABASE CONFIGURATION
// ============================================================================
// ✅ CRITICAL FIX: Remove conditional check - ALWAYS apply configuration
// Previous approach used conditional logic that failed when db._settings existed
// New approach: ALWAYS apply database configuration, no conditions
//
// Why unconditional?
// - Ensures configuration is applied regardless of initial state
// - Prevents edge cases where condition evaluates incorrectly
// - Makes behavior predictable and debuggable
// - Fixes root cause: conditional logic skipped configuration when
//   db._settings.databaseId existed with value "(default)"
//
// Safety: db.settings() can only be called once. If already configured,
// it will throw an error which we catch and log.
// ============================================================================

console.log('🔧 [DB CONFIG] STEP 2: Applying Unconditional Configuration');
console.log('🔧 [DB CONFIG] Firestore created with getFirestore(app, "elajtech")');

try {
  console.log('✅ [DB CONFIG] Explicit databaseId is active: elajtech');
} catch (configError) {
  // If settings already applied, this is expected in some environments
  console.log('⚠️ [DB CONFIG] Settings already applied (expected in some environments)');
  console.log('⚠️ [DB CONFIG] Error type:', configError.constructor.name);
  console.log('⚠️ [DB CONFIG] Error message:', configError.message);

  // This is not necessarily a failure - settings may have been applied earlier
  // We'll verify the final state in the next step
}

// ============================================================================
// STEP 3: LOG FINAL STATE AFTER CONFIGURATION
// ============================================================================
console.log('🔧 [DB CONFIG] STEP 3: Final State After Configuration');
console.log('🔧 [DB CONFIG] Final db._settings exists:', !!db._settings);
console.log('🔧 [DB CONFIG] Final db._settings value:', JSON.stringify(db._settings, null, 2));
console.log('🔧 [DB CONFIG] Final databaseId:', db._settings?.databaseId || 'NOT_SET');

// ============================================================================
// STEP 4: CRITICAL VALIDATION
// ============================================================================
console.log('🔧 [DB CONFIG] STEP 4: Critical Validation');

const finalDatabaseId = db._settings?.databaseId;
const isCorrectDatabase = finalDatabaseId === 'elajtech';

console.log('🔧 [DB CONFIG] Expected databaseId: "elajtech"');
console.log('🔧 [DB CONFIG] Actual databaseId:', finalDatabaseId || 'NOT_SET');
console.log('🔧 [DB CONFIG] Database ID matches expected:', isCorrectDatabase);

if (!isCorrectDatabase) {
  console.error('❌ [CRITICAL] ============================================');
  console.error('❌ [CRITICAL] DATABASE CONFIGURATION FAILED!');
  console.error('❌ [CRITICAL] ============================================');
  console.error('❌ [CRITICAL] Expected databaseId: "elajtech"');
  console.error('❌ [CRITICAL] Actual databaseId:', finalDatabaseId || 'NOT_SET');
  console.error('❌ [CRITICAL] ============================================');
  console.error('❌ [CRITICAL] IMPACT:');
  console.error('❌ [CRITICAL] - All Firestore queries will target WRONG database');
  console.error('❌ [CRITICAL] - "Appointment Not Found" errors will occur');
  console.error('❌ [CRITICAL] - Call logs will be written to wrong database');
  console.error('❌ [CRITICAL] - Patient FCM tokens will not be found');
  console.error('❌ [CRITICAL] ============================================');
  console.error('❌ [CRITICAL] POSSIBLE CAUSES:');
  console.error('❌ [CRITICAL] 1. db.settings() call failed');
  console.error('❌ [CRITICAL] 2. Settings were overridden after configuration');
  console.error('❌ [CRITICAL] 3. Firebase Admin SDK version issue');
  console.error('❌ [CRITICAL] 4. Invalid databaseId value');
  console.error('❌ [CRITICAL] ============================================');

  // ✅ CRITICAL: Throw error to prevent deployment with wrong configuration
  throw new Error(`Database configuration failed: expected 'elajtech', got '${finalDatabaseId || 'NOT_SET'}'`);
} else {
  console.log('✅ [DB CONFIG] ============================================');
  console.log('✅ [DB CONFIG] DATABASE CONFIGURATION SUCCESSFUL');
  console.log('✅ [DB CONFIG] ============================================');
  console.log('✅ [DB CONFIG] Database ID correctly set to: elajtech');
  console.log('✅ [DB CONFIG] All Firestore queries will target correct database');
  console.log('✅ [DB CONFIG] Configuration verification complete');
  console.log('✅ [DB CONFIG] ============================================');
}

console.log('🔧 [DB CONFIG] ============================================');
console.log('🔧 [DB CONFIG] UNCONDITIONAL CONFIGURATION COMPLETE');
console.log('🔧 [DB CONFIG] ============================================');
console.log('🔧 [DB CONFIG] DATABASE CONFIGURATION VERIFICATION COMPLETE');
console.log('🔧 [DB CONFIG] ============================================');

const doctorAnalytics = require('./src/doctor_analytics');

// ============================================================================
// DATABASE VERIFICATION HELPER FUNCTION
// ============================================================================
// Task 1.7: Create database verification helper function
// Purpose: Verify database configuration before each Firestore query
//          to ensure queries target the correct 'elajtech' database
// Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
// Date: 2026-02-19
// ============================================================================

/**
 * Verify Database Configuration Before Query
 * التحقق من تكوين قاعدة البيانات قبل الاستعلام
 * 
 * This function verifies that the Firestore instance is configured to use
 * the 'elajtech' database before executing any query. It logs the current
 * database configuration and returns a boolean indicating correctness.
 * 
 * تتحقق هذه الدالة من أن مثيل Firestore مُكوّن لاستخدام قاعدة بيانات
 * 'elajtech' قبل تنفيذ أي استعلام. تسجل التكوين الحالي وتُرجع قيمة منطقية
 * تشير إلى صحة التكوين.
 * 
 * Purpose:
 * - Prevent "Appointment Not Found" errors caused by wrong database targeting
 * - Provide diagnostic information for debugging database configuration issues
 * - Enable early detection of database misconfiguration
 * - Log database state before critical Firestore operations
 * 
 * Usage:
 * ```javascript
 * // Before any Firestore query
 * if (!verifyDatabaseConfig('startAgoraCall - appointment query')) {
 *   console.error('Database configuration incorrect - aborting query');
 *   throw new Error('Database misconfiguration detected');
 * }
 * 
 * // Proceed with query
 * const appointmentRef = db.collection('appointments').doc(appointmentId);
 * ```
 * 
 * @param {string} operationName - Name of the operation being performed (for logging)
 *                                 اسم العملية التي يتم تنفيذها (للتسجيل)
 * @returns {boolean} - true if database is correctly configured to 'elajtech',
 *                      false otherwise
 *                      صحيح إذا كانت قاعدة البيانات مُكوّنة بشكل صحيح لـ 'elajtech'،
 *                      خطأ خلاف ذلك
 * 
 * @example
 * // Example 1: Verify before appointment query
 * verifyDatabaseConfig('startAgoraCall - appointment query');
 * const appointment = await db.collection('appointments').doc(id).get();
 * 
 * @example
 * // Example 2: Verify before user query
 * verifyDatabaseConfig('sendVoIPNotification - patient query');
 * const patient = await db.collection('users').doc(patientId).get();
 * 
 * @example
 * // Example 3: Verify before call logs write
 * verifyDatabaseConfig('logCallEvent - call_logs write');
 * await db.collection('call_logs').add(logData);
 */
function verifyDatabaseConfig(operationName) {
  // Get current database configuration
  const currentDatabaseId = db._settings?.databaseId;
  const expectedDatabaseId = 'elajtech';
  const isCorrect = currentDatabaseId === expectedDatabaseId;

  // Log verification attempt with instance tracking
  console.log(`🔍 [DB VERIFY] ============================================`);
  console.log(`🔍 [DB VERIFY] Operation: ${operationName}`);
  console.log(`🔍 [DB VERIFY] Instance ID: ${DB_INSTANCE_ID}`);
  console.log(`🔍 [DB VERIFY] Current databaseId: ${currentDatabaseId || 'NOT_SET'}`);
  console.log(`🔍 [DB VERIFY] Expected databaseId: ${expectedDatabaseId}`);
  console.log(`🔍 [DB VERIFY] Configuration correct: ${isCorrect}`);

  // Log detailed state information
  console.log(`🔍 [DB VERIFY] db._settings exists: ${!!db._settings}`);
  console.log(`🔍 [DB VERIFY] databaseId type: ${typeof currentDatabaseId}`);
  console.log(`🔍 [DB VERIFY] databaseId is null: ${currentDatabaseId === null}`);
  console.log(`🔍 [DB VERIFY] databaseId is undefined: ${currentDatabaseId === undefined}`);
  console.log(`🔍 [DB VERIFY] databaseId is empty string: ${currentDatabaseId === ''}`);

  if (!isCorrect) {
    // Log error with detailed diagnostic information
    console.error(`❌ [DB VERIFY] ============================================`);
    console.error(`❌ [DB VERIFY] DATABASE CONFIGURATION ERROR`);
    console.error(`❌ [DB VERIFY] ============================================`);
    console.error(`❌ [DB VERIFY] Operation: ${operationName}`);
    console.error(`❌ [DB VERIFY] Instance ID: ${DB_INSTANCE_ID}`);
    console.error(`❌ [DB VERIFY] Expected: ${expectedDatabaseId}`);
    console.error(`❌ [DB VERIFY] Actual: ${currentDatabaseId || 'NOT_SET'}`);
    console.error(`❌ [DB VERIFY] ============================================`);
    console.error(`❌ [DB VERIFY] IMPACT:`);
    console.error(`❌ [DB VERIFY] - Query will target WRONG database`);
    console.error(`❌ [DB VERIFY] - May result in "Not Found" errors`);
    console.error(`❌ [DB VERIFY] - Data may be read from/written to wrong database`);
    console.error(`❌ [DB VERIFY] ============================================`);
    console.error(`❌ [DB VERIFY] RECOMMENDED ACTIONS:`);
    console.error(`❌ [DB VERIFY] 1. Check database configuration in initialization code`);
    console.error(`❌ [DB VERIFY] 2. Verify db.settings({ databaseId: 'elajtech' }) was called`);
    console.error(`❌ [DB VERIFY] 3. Check for multiple Firestore instances`);
    console.error(`❌ [DB VERIFY] 4. Review Cloud Functions deployment logs`);
    console.error(`❌ [DB VERIFY] ============================================`);
  } else {
    console.log(`✅ [DB VERIFY] Database configuration verified successfully`);
    console.log(`✅ [DB VERIFY] Using instance: ${DB_INSTANCE_ID}`);
  }

  console.log(`🔍 [DB VERIFY] ============================================`);

  return isCorrect;
}

/**
 * دالة توليد Agora Token
 * Generate Agora RTC token using modern environment variable configuration.
 * 
 * تُستخدم لإنشاء رمز مصادقة آمن ومؤقت لـ Agora RTC
 * Reads credentials from process.env instead of functions.config().
 * 
 * ✅ MODERN CONFIGURATION (Firebase 2026 Standards)
 * =================================================
 * This function uses environment variables from .env file instead of
 * the legacy functions.config() approach. This provides:
 * - Better security (standard .gitignore support)
 * - Easier local development setup
 * - Simpler configuration management
 * - Alignment with Firebase 2026 standards
 * 
 * Configuration:
 * - AGORA_APP_ID: Public identifier for Agora application
 * - AGORA_APP_CERTIFICATE: Secret key for generating secure tokens
 * 
 * These values are read from the .env file in the functions/ directory.
 * See functions/README.md for setup instructions.
 * 
 * @param {string} channelName - اسم القناة (Channel Name)
 * @param {number} uid - معرّف المستخدم الفريد (User ID)
 * @param {string} role - دور المستخدم ('publisher' أو 'subscriber')
 * @param {number} expirationTime - وقت انتهاء الصلاحية بالثواني (افتراضي: 3600)
 * @returns {string} - Agora Token
 * @throws {functions.https.HttpsError} - If environment variables are not configured
 */
function generateAgoraToken(channelName, uid, role = 'publisher', expirationTime = 3600) {
  // ✅ MODERN CONFIGURATION: Read from environment variables
  // قراءة بيانات الاعتماد من متغيرات البيئة
  const appId = process.env.AGORA_APP_ID;
  const appCertificate = process.env.AGORA_APP_CERTIFICATE;

  // ✅ ENHANCED VALIDATION: Track missing variables for detailed error messages
  // التحقق المحسّن: تتبع المتغيرات المفقودة لرسائل خطأ مفصلة
  const missingVars = [];
  if (!appId) {
    missingVars.push('AGORA_APP_ID');
  }
  if (!appCertificate) {
    missingVars.push('AGORA_APP_CERTIFICATE');
  }

  // ✅ ENHANCED ERROR MESSAGE: Include database context and specific missing variables
  // رسالة خطأ محسّنة: تتضمن سياق قاعدة البيانات والمتغيرات المفقودة المحددة
  if (missingVars.length > 0) {
    const errorMessage = `[DB: elajtech] Agora credentials not configured. Missing environment variables: ${missingVars.join(', ')}. ` +
      'Please ensure your .env file contains these variables.';

    // ✅ VALIDATION LOGGING: Log configuration error for debugging
    // تسجيل خطأ التكوين: لتسهيل تتبع الأخطاء
    console.error('❌ Agora Configuration Error:', {
      missingVariables: missingVars,
      databaseId: 'elajtech',
      errorType: 'missing_environment_variables',
      timestamp: new Date().toISOString(),
    });

    throw new functions.https.HttpsError(
      'failed-precondition',
      errorMessage
    );
  }

  const currentTimestamp = Math.floor(Date.now() / 1000);
  const privilegeExpiredTs = currentTimestamp + expirationTime;

  // تحديد الدور (Publisher = 1, Subscriber = 2)
  const agoraRole = role === 'publisher' ? RtcRole.PUBLISHER : RtcRole.SUBSCRIBER;

  // توليد الـ Token
  const token = RtcTokenBuilder.buildTokenWithUid(
    appId,
    appCertificate,
    channelName,
    uid,
    agoraRole,
    privilegeExpiredTs
  );

  return token;
}

const ACTIVE_CALL_STATUSES = new Set([
  'calling',
  'in_progress',
]);

const TERMINAL_APPOINTMENT_STATUSES = new Set([
  'completed',
  'not_completed',
  'cancelled',
]);

function shouldSkipPushNotifications() {
  return process.env.FUNCTIONS_EMULATOR === 'true' || process.env.NODE_ENV === 'test';
}

/**
 * Production-safe logging helper.
 * In emulator/test: logs label + data (full PII visible for debugging).
 * In production: logs label only — no patient/doctor IDs, tokens, or channel names.
 *
 * @param {string} label - Log label (always printed)
 * @param {*} [data] - Optional data payload (suppressed in production)
 */
function safeLog(label, data) {
  const isDev = process.env.FUNCTIONS_EMULATOR === 'true' || process.env.NODE_ENV === 'test';
  if (isDev && data !== undefined) {
    console.log(label, data);
  } else {
    console.log(label);
  }
}

async function sendAppointmentOutcomeNotification({ appointmentId, appointment, completed }) {
  try {
    if (shouldSkipPushNotifications()) {
      console.log('ℹ️ Skipping appointment outcome push in emulator/test environment');
      return;
    }

    verifyDatabaseConfig('sendAppointmentOutcomeNotification - patient query');

    const result = await sendToUser(appointment.patientId, {
      title: completed ? 'تم تأكيد الجلسة' : 'تم تحديث حالة الجلسة',
      body: completed
        ? `أكد د. ${appointment.doctorName} اكتمال الجلسة الطبية`
        : `قام د. ${appointment.doctorName} بتسجيل الجلسة كغير مكتملة`,
      data: {
        type: completed ? 'appointment_completed' : 'appointment_not_completed',
        appointmentId,
      },
    });
    console.log(`✅ Appointment outcome notification sent: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error sending appointment outcome notification:', error);
  }
}

async function sendMissedCallNotification({ appointmentId, appointment }) {
  try {
    if (shouldSkipPushNotifications()) {
      console.log('ℹ️ Skipping missed call push in emulator/test environment');
      return;
    }

    verifyDatabaseConfig('sendMissedCallNotification - patient query');

    const patientDoc = await db.collection('users').doc(appointment.patientId).get();
    if (!patientDoc.exists) {
      return;
    }

    // إرسال الجوال مشروط بتوكن حاضر — غيابه لا يقتل بقية القنوات (إصلاح 2026-09-26)
    const fcmToken = patientDoc.data()?.fcmToken;
    if (fcmToken) {
      // عزل القنوات (مراجعة الفرع 2026-09-26): توكن الجوال الميت
      // (registration-token-not-registered) لا يجوز أن يُسقط قناة الويب —
      // عقد sendToUser: «فشل قناة لا يمنع القناة الأخرى»
      try {
        await admin.messaging().send({
          token: fcmToken,
          notification: {
            title: `مكالمة فائتة من ${appointment.doctorName}`,
            body: 'يمكنك فتح المواعيد والانضمام إلى الاجتماع إذا كانت الجلسة لا تزال نشطة',
          },
          data: {
            type: 'missed_call',
            appointmentId,
            doctorName: appointment.doctorName || '',
          },
          android: {
            priority: 'high',
            notification: {
              channelId: 'main_channel',
              priority: 'max',
            },
          },
          apns: {
            payload: {
              aps: {
                sound: 'default',
                'mutable-content': 1,
              },
            },
          },
        });
      } catch (mobileErr) {
        console.error('❌ [sendMissedCallNotification] فشل قناة الجوال (توكن ميت؟) — تُتابع بقية القنوات:', mobileErr && mobileErr.code ? mobileErr.code : mobileErr);
      }
    }

    // phase3 T1: data-only webpush to fcmTokenWeb — additive, never throws.
    // خارج حارس توكن الجوال الآن: مريض PWA-only يستحق إشعار الفائت
    await sendWebCallMessage(
      appointment.patientId,
      { type: 'missed_call', appointmentId, doctorName: appointment.doctorName || '' },
      'missed_call'
    );
  } catch (error) {
    console.error('❌ Error sending missed call notification:', error);
  }
}

async function sendCallDeclinedNotification({ appointmentId, appointment }) {
  try {
    if (shouldSkipPushNotifications()) {
      console.log('ℹ️ Skipping declined call push in emulator/test environment');
      return;
    }

    verifyDatabaseConfig('sendCallDeclinedNotification - doctor query');

    const doctorDoc = await db.collection('users').doc(appointment.doctorId).get();
    if (!doctorDoc.exists) {
      return;
    }

    // إرسال الجوال مشروط بتوكن حاضر — غيابه لا يقتل بقية القنوات (إصلاح 2026-09-26)
    const fcmToken = doctorDoc.data()?.fcmToken;
    if (fcmToken) {
      // عزل القنوات (مراجعة الفرع 2026-09-26): توكن الجوال الميت
      // (registration-token-not-registered) لا يجوز أن يُسقط قناة الويب —
      // عقد sendToUser: «فشل قناة لا يمنع القناة الأخرى»
      try {
        await admin.messaging().send({
          token: fcmToken,
          notification: {
            title: 'تم رفض المكالمة',
            body: `رفض ${appointment.patientName || 'المريض'} المكالمة الواردة`,
          },
          data: {
            type: 'call_declined',
            appointmentId,
            doctorName: appointment.doctorName || '',
          },
          apns: {
            payload: {
              aps: {
                sound: 'default',
                'mutable-content': 1,
              },
            },
          },
        });
      } catch (mobileErr) {
        console.error('❌ [sendCallDeclinedNotification] فشل قناة الجوال (توكن ميت؟) — تُتابع بقية القنوات:', mobileErr && mobileErr.code ? mobileErr.code : mobileErr);
      }
    }

    // قناة الويب كانت غائبة كلياً — طبيب PWA لن يرى رفض المريض للمكالمة.
    // sendToUser فقط لقناة الويب (شكل رسالة الجوال القائم فوق لم يُمس)
    await sendToUser(appointment.doctorId, {
      title: 'تم رفض المكالمة',
      body: `رفض ${appointment.patientName || 'المريض'} المكالمة الواردة`,
      data: {
        type: 'call_declined',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
      channels: { mobile: false, web: true },
    });
  } catch (error) {
    console.error('❌ Error sending call declined notification:', error);
  }
}

async function sendConfirmationExpiredNotifications({ appointmentId, appointment }) {
  try {
    if (shouldSkipPushNotifications()) {
      console.log('ℹ️ Skipping confirmation expired pushes in emulator/test environment');
      return;
    }

    verifyDatabaseConfig('sendConfirmationExpiredNotifications - user query');

    const patientResult = await sendToUser(appointment.patientId, {
      title: 'تم تسجيل الجلسة كغير مكتملة',
      body: 'تم تسجيل جلستك الطبية كغير مكتملة بعد انتهاء مهلة التأكيد',
      data: {
        type: 'appointment_not_completed',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
    });

    const doctorResult = await sendToUser(appointment.doctorId, {
      title: 'انتهت مهلة التأكيد',
      body: 'انتهت نافذة تأكيد الموعد وتم تسجيل الجلسة كغير مكتملة',
      data: {
        type: 'confirmation_expired',
        appointmentId,
        doctorName: appointment.doctorName || '',
      },
    });

    console.log(`✅ Confirmation expired notifications sent: patient=${JSON.stringify(patientResult)}, doctor=${JSON.stringify(doctorResult)}`);
  } catch (error) {
    console.error('❌ Error sending confirmation expired notifications:', error);
  }
}


async function cleanupStuckActiveCallsInternal(now = new Date()) {
  verifyDatabaseConfig('cleanupStuckActiveCalls');
  const nowMs = now.getTime();
  const ONE_HOUR_MS = 60 * 60 * 1000;
  const THREE_MIN_MS = 3 * 60 * 1000;

  const snapshot = await db.collection('appointments')
    .where('callSessionActive', '==', true)
    .get();

  let cleaned = 0;
  const batch = db.batch();

  for (const doc of snapshot.docs) {
    const data = doc.data();
    const startedAtMs = data.callStartedAt ? data.callStartedAt.toMillis() : null;
    const createdAtMs = data.createdAt ? data.createdAt.toMillis() : null;
    const refMs = startedAtMs || createdAtMs;

    // 1. Stuck in 'calling' state without answer for > 3 minutes
    const isStuckCalling = (data.status === 'calling' || data.callStatus === 'calling') &&
      refMs && (nowMs - refMs > THREE_MIN_MS);

    // 2. Stuck in active session for > 1 hour
    const isStuckActive = refMs && (nowMs - refMs > ONE_HOUR_MS);

    if (isStuckCalling || isStuckActive) {
      batch.update(doc.ref, {
        callSessionActive: false,
        callStatus: isStuckCalling ? 'missed' : 'ended',
        status: isStuckCalling ? 'missed' : 'ended_pending_confirmation',
        callEndedBy: 'system',
        callEndReason: isStuckCalling ? 'missed' : 'system_timeout',
        callEndedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      cleaned++;
    }
  }

  if (cleaned > 0) {
    await batch.commit();
  }
  return { cleaned };
}

async function autoCompleteExpiredConfirmationsInternal(now = new Date()) {
  verifyDatabaseConfig('autoCompleteExpiredConfirmations');

  const expiredSnapshot = await db.collection('appointments')
    .where('status', '==', 'ended_pending_confirmation')
    .where('confirmationDeadlineAt', '<=', admin.firestore.Timestamp.fromDate(now))
    .get();

  let processed = 0;

  for (const doc of expiredSnapshot.docs) {
    const appointmentRef = doc.ref;
    let appointment = null;
    let updated = false;

    await db.runTransaction(async (transaction) => {
      const latestDoc = await transaction.get(appointmentRef);
      if (!latestDoc.exists) {
        return;
      }

      appointment = latestDoc.data();
      if (appointment.status !== 'ended_pending_confirmation') {
        return;
      }

      transaction.update(appointmentRef, {
        status: 'not_completed',
        notCompletedAt: admin.firestore.FieldValue.serverTimestamp(),
        callSessionActive: false,
      });

      updated = true;
    });

    if (!updated || !appointment) {
      continue;
    }

    processed += 1;

    await sendConfirmationExpiredNotifications({
      appointmentId: doc.id,
      appointment,
    });

    await logCallEvent({
      eventType: 'appointment_auto_not_completed',
      appointmentId: doc.id,
      userId: appointment.doctorId,
      metadata: {
        actorRole: 'system',
        transition: 'not_completed',
        reason: 'confirmation_expired',
      },
    });
  }

  return {
    processed,
  };
}

function assertEmulatorOnlyTestHook() {
  if (process.env.FUNCTIONS_EMULATOR !== 'true' && process.env.NODE_ENV !== 'test') {
    throw new functions.https.HttpsError(
      'permission-denied',
      'This function is only available in emulator/test environments'
    );
  }
}

async function handleCallDeclinedInternal(data, context) {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
  }

  const { appointmentId } = data;
  if (!appointmentId) {
    throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
  }

  verifyDatabaseConfig('handleCallDeclined - appointment update');

  const appointmentRef = db.collection('appointments').doc(appointmentId);
  const appointmentDoc = await appointmentRef.get();

  if (!appointmentDoc.exists) {
    throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
  }

  const appointment = appointmentDoc.data();
  const callerId = context.auth.uid;

  const currentCallStatus = appointment.callStatus;
  const currentAppointmentStatus = appointment.status;
  const isAlreadyTerminal =
    currentAppointmentStatus === 'completed' ||
    currentAppointmentStatus === 'not_completed' ||
    currentAppointmentStatus === 'cancelled' ||
    currentCallStatus === 'ended' ||
    currentCallStatus === 'declined' ||
    currentCallStatus === 'missed';

  if (appointment.patientId !== callerId && appointment.doctorId !== callerId) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'غير مصرح لك بتحديث هذه المكالمة'
    );
  }

  if (currentAppointmentStatus === 'declined') {
    return {
      success: true,
      message: 'تم تسجيل رفض المكالمة مسبقاً',
    };
  }

  if (isAlreadyTerminal) {
    await logCallEvent({
      eventType: 'call_declined_ignored',
      appointmentId,
      userId: callerId,
      metadata: {
        actorRole: appointment.patientId === callerId ? 'patient' : 'doctor',
        transition: 'ignored',
        reason: 'state_already_terminal',
        currentCallStatus: currentCallStatus || null,
        currentAppointmentStatus: currentAppointmentStatus || null,
      },
    });

    return {
      success: true,
      message: 'تم تجاهل رفض المكالمة لأن الحالة النهائية مسجلة بالفعل',
    };
  }

  const declinedUpdate = {
    status: 'declined',
    callStatus: 'declined',
    callSessionActive: false,
    declinedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  if (!appointment.callEndReason) {
    declinedUpdate.callEndedBy = appointment.doctorId === callerId ? 'doctor' : 'patient';
    declinedUpdate.callEndReason = 'declined';
    declinedUpdate.callEndedAt = admin.firestore.FieldValue.serverTimestamp();
  }

  await appointmentRef.update(declinedUpdate);

  await sendCallDeclinedNotification({ appointmentId, appointment });

  await logCallEvent({
    eventType: 'call_declined',
    appointmentId,
    userId: callerId,
    metadata: {
      actorRole: appointment.patientId === callerId ? 'patient' : 'doctor',
      transition: 'declined',
      reason: 'user_declined',
    },
  });

  return {
    success: true,
    message: 'تم تسجيل رفض المكالمة',
  };
}

async function cancelCallInternal(data, context) {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
  }

  const { appointmentId, doctorId } = data || {};
  if (!appointmentId || !doctorId) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'appointmentId and doctorId are required'
    );
  }

  if (context.auth.uid !== doctorId) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'معرف الطبيب لا يطابق المستخدم المصادق عليه'
    );
  }

  verifyDatabaseConfig('cancelCall - appointment update');

  const appointmentRef = db.collection('appointments').doc(appointmentId);
  let cancelledPatientId;

  await db.runTransaction(async (transaction) => {
    const appointmentDoc = await transaction.get(appointmentRef);
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();
    cancelledPatientId = appointment.patientId;

    if (appointment.doctorId !== doctorId) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'غير مصرح لك بإلغاء هذه المكالمة'
      );
    }

    if (appointment.status !== 'calling') {
      throw new functions.https.HttpsError(
        'failed-precondition',
        'لا يمكن إلغاء المكالمة إلا أثناء حالة الاتصال'
      );
    }

    transaction.update(appointmentRef, {
      status: 'scheduled',
      callSessionId: admin.firestore.FieldValue.delete(),
      callStartedAt: admin.firestore.FieldValue.delete(),
      callStatus: admin.firestore.FieldValue.delete(),
      callSessionActive: false,
      agoraChannelName: admin.firestore.FieldValue.delete(),
      agoraToken: admin.firestore.FieldValue.delete(),
      agoraUid: admin.firestore.FieldValue.delete(),
      doctorAgoraToken: admin.firestore.FieldValue.delete(),
      doctorAgoraUid: admin.firestore.FieldValue.delete(),
      callEndedBy: 'doctor',
      callEndReason: 'cancelled_before_answer',
      callEndedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  });

  await logCallEvent({
    eventType: 'call_cancelled',
    appointmentId,
    userId: doctorId,
    metadata: {
      actorRole: 'doctor',
      transition: 'scheduled',
      reason: 'doctor_cancelled_call',
    },
  });

  // phase3 T1: data-only webpush to fcmTokenWeb — additive, never throws.
  if (cancelledPatientId) {
    await sendWebCallMessage(cancelledPatientId, { type: 'cancel_call', appointmentId }, 'cancel_call');
  }

  return {
    success: true,
    status: 'scheduled',
    message: 'تم إلغاء المكالمة وإعادة الموعد إلى الحالة المجدولة',
  };
}

async function confirmAppointmentCompletionInternal(data, context) {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      'unauthenticated',
      'يجب تسجيل الدخول لتأكيد حالة الموعد'
    );
  }

  const { appointmentId, doctorId, completed = true, targetStatus } = data;

  if (!appointmentId || !doctorId) {
    throw new functions.https.HttpsError(
      'invalid-argument',
      'appointmentId و doctorId مطلوبة'
    );
  }

  if (context.auth.uid !== doctorId) {
    throw new functions.https.HttpsError(
      'permission-denied',
      'معرف الطبيب لا يطابق المستخدم المصادق عليه'
    );
  }

  verifyDatabaseConfig('confirmAppointmentCompletion - appointment query');

  const appointmentRef = db.collection('appointments').doc(appointmentId);
  
  let nextStatus;
  if (targetStatus && ['completed', 'missed', 'not_completed', 'cancelled'].includes(targetStatus)) {
    nextStatus = targetStatus;
  } else {
    nextStatus = completed ? 'completed' : 'not_completed';
  }
  const isCompleted = nextStatus === 'completed';

  let appointment;
  let terminalResponse = null;

  await db.runTransaction(async (transaction) => {
    const appointmentDoc = await transaction.get(appointmentRef);

    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    appointment = appointmentDoc.data();

    if (appointment.doctorId !== doctorId) {
      throw new functions.https.HttpsError(
        'permission-denied',
        'غير مصرح لك بتأكيد هذا الموعد'
      );
    }

    // If the appointment is already in the requested status, return early (idempotent)
    if (appointment.status === nextStatus) {
      terminalResponse = {
        success: true,
        status: appointment.status,
        message: nextStatus === 'completed'
          ? 'تم تأكيد اكتمال الجلسة مسبقاً'
          : nextStatus === 'missed'
            ? 'تم تسجيل الموعد كفائت مسبقاً'
            : nextStatus === 'cancelled'
              ? 'تم إلغاء الموعد مسبقاً'
              : 'تم تسجيل الجلسة كغير مكتملة مسبقاً',
      };
      return;
    }

    const updateData = {
      status: nextStatus,
    };

    if (nextStatus === 'completed') {
      updateData.completedAt = admin.firestore.FieldValue.serverTimestamp();
    } else if (nextStatus === 'missed') {
      updateData.missedAt = admin.firestore.FieldValue.serverTimestamp();
    } else if (nextStatus === 'not_completed') {
      updateData.notCompletedAt = admin.firestore.FieldValue.serverTimestamp();
    } else if (nextStatus === 'cancelled') {
      updateData.cancelledAt = admin.firestore.FieldValue.serverTimestamp();
      updateData.cancelledBy = 'doctor';
    }

    // Always clean up any active or stuck call sessions
    if (appointment.status === 'in_progress' || appointment.status === 'calling' || appointment.callSessionActive) {
      updateData.callEndedAt = admin.firestore.FieldValue.serverTimestamp();
      updateData.callStatus = 'ended';
      updateData.callSessionActive = false;
    }

    transaction.update(appointmentRef, updateData);
  });

  if (terminalResponse) {
    return terminalResponse;
  }

  if (nextStatus === 'completed' || nextStatus === 'not_completed') {
    await sendAppointmentOutcomeNotification({
      appointmentId,
      appointment,
      completed: isCompleted,
    });
  } else if (nextStatus === 'missed') {
    await sendMissedCallNotification({
      appointmentId,
      appointment,
    });
  }

  await logCallEvent({
    eventType: 'appointment_completion_confirmed',
    appointmentId,
    userId: doctorId,
    metadata: {
      actorRole: 'doctor',
      transition: nextStatus,
      completed: isCompleted,
    },
  });

  return {
    success: true,
    status: nextStatus,
    message: nextStatus === 'completed'
      ? 'تم إكمال الموعد بنجاح'
      : nextStatus === 'missed'
        ? 'تم تسجيل الموعد كفائت'
        : nextStatus === 'cancelled'
          ? 'تم إلغاء الموعد بنجاح'
          : 'تم تسجيل الموعد كغير مكتمل',
  };
}

/**
 * دالة مساعدة لتسجيل أحداث المكالمات في call_logs
 * 
 * Enhanced with database context for better debugging and monitoring.
 * All logs include database ID and collection information.
 * 
 * @param {Object} logData - بيانات السجل
 * @returns {Promise<void>}
 */
async function logCallEvent(logData) {
  try {
    // ============================================================================
    // DATABASE VERIFICATION BEFORE WRITE
    // ============================================================================
    // Task 1.7: Verify database configuration before call_logs write
    verifyDatabaseConfig('logCallEvent - call_logs write');

    const callLogsRef = db.collection('call_logs');

    // ✅ Enhanced: Add database context to all log entries
    const enhancedLogData = {
      ...logData,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      // Database context for debugging
      metadata: {
        ...(logData.metadata || {}),
        databaseId: 'elajtech', // Explicitly document which database is being used
        collectionName: 'call_logs', // Document the collection name
      },
    };

    // ✅ Enhanced: Include database context in error messages
    if (logData.errorMessage) {
      enhancedLogData.errorMessage = `[DB: elajtech] ${logData.errorMessage}`;
    }

    await callLogsRef.add(enhancedLogData);
    console.log(`✅ Call event logged to elajtech database: ${logData.eventType}`);
  } catch (error) {
    console.error('❌ Error logging call event to elajtech database:', error.message);
    console.error('❌ Failed log event type:', logData.eventType || 'unknown');
    // لا نرمي خطأ هنا لأن الـ logging لا يجب أن يعطل الـ flow الأساسي
  }
}

/**
 * Cloud Function: Get Functions Version
 * دالة للحصول على معلومات إصدار Cloud Functions
 * 
 * Purpose:
 * - Verify which version of Cloud Functions is deployed
 * - Confirm database configuration fix is present
 * - Enable diagnostic verification from Flutter app
 * - Facilitate debugging of deployment-related issues
 * 
 * Returns:
 * - version: Current functions version number
 * - deployedAt: Timestamp when functions were deployed
 * - databaseId: Configured Firestore database ID
 * - hasDatabaseConfigFix: Whether database config fix is present
 * - timestamp: Current server timestamp
 * 
 * Usage from Flutter:
 * ```dart
 * final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');
 * final result = await functions.httpsCallable('getFunctionsVersion').call();
 * print('Version: ${result.data['version']}');
 * print('Database ID: ${result.data['databaseId']}');
 * ```
 * 
 * Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
 * Task: 1.2 Create getFunctionsVersion endpoint
 * Date: 2026-02-19
 */
exports.getFunctionsVersion = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    try {
      // Get current database configuration
      const currentDatabaseId = db._settings?.databaseId || 'NOT_SET';

      // Log version check request
      console.log('📋 [VERSION CHECK] Functions version requested', {
        version: FUNCTIONS_VERSION,
        deployedAt: DEPLOYED_AT,
        databaseId: currentDatabaseId,
        instanceId: DB_INSTANCE_ID,
        hasDatabaseConfigFix: DATABASE_CONFIG_FIX_PRESENT,
        requestedBy: context.auth?.uid || 'anonymous',
        timestamp: new Date().toISOString(),
      });

      // Return version information
      return {
        version: FUNCTIONS_VERSION,
        deployedAt: DEPLOYED_AT,
        databaseId: currentDatabaseId,
        instanceId: DB_INSTANCE_ID,
        hasDatabaseConfigFix: DATABASE_CONFIG_FIX_PRESENT,
        timestamp: new Date().toISOString(),
      };
    } catch (error) {
      console.error('❌ [VERSION CHECK] Error getting functions version:', error);

      // Return error information but don't throw
      // This ensures the endpoint always returns useful data
      return {
        version: FUNCTIONS_VERSION,
        deployedAt: DEPLOYED_AT,
        databaseId: 'ERROR',
        instanceId: DB_INSTANCE_ID,
        hasDatabaseConfigFix: DATABASE_CONFIG_FIX_PRESENT,
        timestamp: new Date().toISOString(),
        error: error.message,
      };
    }
  });

/**
 * Cloud Function: بدء مكالمة Agora
 * 
 * يتم استدعاؤها من الطبيب لبدء المكالمة
 * تقوم بـ:
 * 1. توليد Agora Token للطبيب والمريض
 * 2. تحديث بيانات الموعد في Firestore
 * 3. إرسال VoIP notification للمريض
 */
exports.startAgoraCall = functions
  .region('europe-west1')
  .runWith({
    enforceAppCheck: false,
  })
  .https.onCall(async (data, context) => {
    try {
      // التحقق من المصادقة
      if (!context.auth) {
        throw new functions.https.HttpsError(
          'unauthenticated',
          'يجب تسجيل الدخول لبدء المكالمة'
        );
      }

      const { appointmentId, doctorId, deviceInfo } = data;

      // ============================================================================
      // APPOINTMENTID TRACING - DIAGNOSTIC LOGGING
      // ============================================================================
      // Task 1.5: Implement AppointmentId tracing in Cloud Functions
      // Purpose: Diagnose "Appointment Not Found" errors by tracing appointmentId
      //          from Flutter app through Cloud Functions to Firestore query
      // Reference: Doctor Start Call "Appointment Not Found" Recurrence Bugfix
      // Date: 2026-02-19
      // ============================================================================

      console.log('🔍 [ID TRACE] ============================================');
      console.log('🔍 [ID TRACE] AppointmentId Tracing Started');
      console.log('🔍 [ID TRACE] Instance ID:', DB_INSTANCE_ID);
      safeLog('🔍 [ID TRACE] Received appointmentId', appointmentId);
      safeLog('🔍 [ID TRACE] appointmentId type', typeof appointmentId);
      safeLog('🔍 [ID TRACE] appointmentId length', appointmentId ? appointmentId.length : 'NULL');
      console.log('🔍 [ID TRACE] appointmentId is null:', appointmentId === null);
      console.log('🔍 [ID TRACE] appointmentId is undefined:', appointmentId === undefined);
      console.log('🔍 [ID TRACE] appointmentId is empty string:', appointmentId === '');
      safeLog('🔍 [ID TRACE] Received doctorId', doctorId);
      console.log('🔍 [ID TRACE] Current database ID:', db._settings?.databaseId || 'NOT_SET');
      console.log('🔍 [ID TRACE] ============================================');

      // التحقق من المدخلات
      if (!appointmentId || !doctorId) {
        console.error('❌ [ID TRACE] Validation failed: Missing required parameters');
        console.error('❌ [ID TRACE] appointmentId provided:', !!appointmentId);
        console.error('❌ [ID TRACE] doctorId provided:', !!doctorId);

        throw new functions.https.HttpsError(
          'invalid-argument',
          'appointmentId and doctorId are required'
        );
      }

      if (context.auth.uid !== doctorId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'معرف الطبيب لا يطابق المستخدم المصادق عليه'
        );
      }

      // تسجيل محاولة بدء المكالمة — canonical event: call_attempt
      await logCallEvent({
        eventType: 'call_attempt',
        appointmentId: appointmentId,
        userId: doctorId,
        actorRole: 'doctor',
        deviceInfo: deviceInfo || null,
      });

      // ============================================================================
      // FIRESTORE QUERY TRACING
      // ============================================================================
      // Log the exact document path being queried
      console.log('🔍 [ID TRACE] Preparing Firestore query...');
      console.log('🔍 [ID TRACE] Collection: appointments');
      safeLog('🔍 [ID TRACE] Document ID', appointmentId);

      // ============================================================================
      // DATABASE VERIFICATION BEFORE QUERY
      // ============================================================================
      // Task 1.7: Verify database configuration before critical query
      // This ensures we're querying the correct 'elajtech' database
      verifyDatabaseConfig('startAgoraCall - appointment query');

      // جلب بيانات الموعد
      const appointmentRef = db.collection('appointments').doc(appointmentId);

      safeLog('🔍 [ID TRACE] Document path', appointmentRef.path);
      safeLog('🔍 [ID TRACE] Full path', '/appointments/' + appointmentId);
      console.log('🔍 [ID TRACE] Executing Firestore query...');

      const appointmentDoc = await appointmentRef.get();

      // ============================================================================
      // QUERY RESULT TRACING
      // ============================================================================
      console.log('🔍 [ID TRACE] Query completed');
      console.log('🔍 [ID TRACE] Document exists:', appointmentDoc.exists);
      safeLog('🔍 [ID TRACE] Document ID from result', appointmentDoc.id);
      console.log('🔍 [ID TRACE] Document has data:', !!appointmentDoc.data());

      if (appointmentDoc.exists) {
        const data = appointmentDoc.data();
        console.log('🔍 [ID TRACE] Document data keys:', Object.keys(data || {}));
        safeLog('🔍 [ID TRACE] Document doctorId', data?.doctorId);
        safeLog('🔍 [ID TRACE] Document patientId', data?.patientId);
        console.log('🔍 [ID TRACE] Document status:', data?.status);
      }

      if (!appointmentDoc.exists) {
        // ============================================================================
        // APPOINTMENT NOT FOUND - ENHANCED DIAGNOSTIC LOGGING
        // ============================================================================
        console.error('❌ [ID TRACE] ============================================');
        console.error('❌ [ID TRACE] APPOINTMENT NOT FOUND - Starting Diagnostics');
        console.error('❌ [ID TRACE] ============================================');
        safeLog('❌ [ID TRACE] Requested appointmentId', appointmentId);
        console.error('❌ [ID TRACE] appointmentId type:', typeof appointmentId);
        console.error('❌ [ID TRACE] appointmentId length:', appointmentId.length);
        console.error('❌ [ID TRACE] Database queried:', db._settings?.databaseId || 'NOT_SET');
        console.error('❌ [ID TRACE] Collection queried: appointments');
        safeLog('❌ [ID TRACE] Document path queried', appointmentRef.path);
        console.error('❌ [ID TRACE] Query timestamp:', new Date().toISOString());

        // ============================================================================
        // QUERY ALL DOCTOR APPOINTMENTS FOR COMPARISON
        // ============================================================================
        safeLog('🔍 [ID TRACE] Querying all appointments for doctor', doctorId);
        console.log('🔍 [ID TRACE] This will help identify ID format mismatches...');

        let doctorAppointmentsQuery = null;

        try {
          doctorAppointmentsQuery = await db.collection('appointments')
            .where('doctorId', '==', doctorId)
            .limit(10)
            .get();

          console.log('🔍 [ID TRACE] Found', doctorAppointmentsQuery.size, 'appointments for doctor');

          if (doctorAppointmentsQuery.size > 0) {
            console.log('🔍 [ID TRACE] ============================================');
            console.log('🔍 [ID TRACE] EXISTING APPOINTMENT IDs FOR COMPARISON:');
            console.log('🔍 [ID TRACE] ============================================');

            doctorAppointmentsQuery.forEach((doc, index) => {
              const existingId = doc.id;
              const data = doc.data();

              console.log(`🔍 [ID TRACE] Appointment ${index + 1}:`);
              safeLog('🔍 [ID TRACE]   - Document ID', existingId);
              console.log(`🔍 [ID TRACE]   - ID length: ${existingId.length}`);
              console.log(`🔍 [ID TRACE]   - ID type: ${typeof existingId}`);
              safeLog('🔍 [ID TRACE]   - Patient ID', data.patientId);
              console.log(`🔍 [ID TRACE]   - Status: ${data.status}`);
              console.log(`🔍 [ID TRACE]   - Created: ${data.createdAt?.toDate?.() || 'N/A'}`);

              // Compare with requested ID
              safeLog('🔍 [ID TRACE]   - Exact match', existingId === appointmentId);
              safeLog('🔍 [ID TRACE]   - Case-insensitive match', existingId.toLowerCase() === appointmentId.toLowerCase());
              safeLog('🔍 [ID TRACE]   - Contains requested ID', existingId.includes(appointmentId));
              safeLog('🔍 [ID TRACE]   - Requested ID contains this', appointmentId.includes(existingId));

              // Check for common ID format differences
              const trimmedExisting = existingId.trim();
              const trimmedRequested = appointmentId.trim();
              console.log(`🔍 [ID TRACE]   - Match after trim: ${trimmedExisting === trimmedRequested}`);

              // Check for prefix/suffix differences
              if (existingId.startsWith(appointmentId)) {
                console.log(`🔍 [ID TRACE]   - ⚠️ Existing ID starts with requested ID (possible prefix issue)`);
                safeLog('🔍 [ID TRACE]   - Extra suffix', existingId.substring(appointmentId.length));
              }
              if (appointmentId.startsWith(existingId)) {
                console.log(`🔍 [ID TRACE]   - ⚠️ Requested ID starts with existing ID (possible prefix issue)`);
                safeLog('🔍 [ID TRACE]   - Extra prefix', appointmentId.substring(existingId.length));
              }

              console.log(`🔍 [ID TRACE]   ---`);
            });

            console.log('🔍 [ID TRACE] ============================================');
          } else {
            console.error('❌ [ID TRACE] No appointments found for doctor:', doctorId);
            console.error('❌ [ID TRACE] This suggests either:');
            console.error('❌ [ID TRACE]   1. Wrong doctorId provided');
            console.error('❌ [ID TRACE]   2. Appointments in different database');
            console.error('❌ [ID TRACE]   3. No appointments exist for this doctor');
          }
        } catch (queryError) {
          console.error('❌ [ID TRACE] Error querying doctor appointments:', queryError);
          console.error('❌ [ID TRACE] Error message:', queryError.message);
          console.error('❌ [ID TRACE] Error stack:', queryError.stack);
        }

        console.error('❌ [ID TRACE] ============================================');
        console.error('❌ [ID TRACE] DIAGNOSTIC LOGGING COMPLETE');
        console.error('❌ [ID TRACE] ============================================');

        // تسجيل الخطأ مع سياق قاعدة البيانات والمعلومات التشخيصية
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: appointmentId,
          userId: doctorId,
          errorCode: 'appointment_not_found',
          errorMessage: 'الموعد غير موجود في قاعدة البيانات elajtech',
          deviceInfo: deviceInfo || null,
          metadata: {
            instanceId: DB_INSTANCE_ID,
            queriedDatabase: 'elajtech',
            queriedCollection: 'appointments',
            queriedDocumentId: appointmentId,
            appointmentIdType: typeof appointmentId,
            appointmentIdLength: appointmentId.length,
            documentPath: appointmentRef.path,
            queryTimestamp: new Date().toISOString(),
            doctorAppointmentsCount: doctorAppointmentsQuery?.size || 0,
          },
        });

        throw new functions.https.HttpsError(
          'not-found',
          'الموعد غير موجود في قاعدة البيانات'
        );
      }

      console.log('✅ [ID TRACE] Appointment found successfully');
      console.log('✅ [ID TRACE] Proceeding with call initiation...');

      const appointment = appointmentDoc.data();
      const force = data.force === true || data.isRedial === true;

      if (TERMINAL_APPOINTMENT_STATUSES.has(appointment.status)) {
        let canStillReconnect = false;
        
        // Allow reconnect for uncompleted appointments within 30 minutes
        if (appointment.status === 'not_completed' && appointment.date) {
          const appointmentDate = appointment.date.toDate();
          const thirtyMinsLater = new Date(appointmentDate.getTime() + 30 * 60000);
          if (new Date() < thirtyMinsLater) {
            canStillReconnect = true;
          }
        }

        if (!canStillReconnect) {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'لا يمكن بدء مكالمة جديدة لأن الموعد في حالة اتصال نهائية أو انتهى وقته المسموح'
          );
        }
      }

      if (!force && ACTIVE_CALL_STATUSES.has(appointment.status)) {
        throw new functions.https.HttpsError(
          'failed-precondition',
          'لا يمكن بدء مكالمة جديدة لأن الموعد في حالة اتصال نشطة أو نهائية'
        );
      }

      // التحقق من أن المستخدم هو الطبيب المسؤول
      if (appointment.doctorId !== doctorId) {
        // تسجيل الخطأ مع سياق قاعدة البيانات
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: appointmentId,
          userId: doctorId,
          errorCode: 'permission_denied',
          errorMessage: 'غير مصرح لك ببدء هذه المكالمة',
          deviceInfo: deviceInfo || null,
          metadata: {
            queriedDatabase: 'elajtech',
            expectedDoctorId: appointment.doctorId,
            providedDoctorId: doctorId,
          },
        });

        throw new functions.https.HttpsError(
          'permission-denied',
          'غير مصرح لك ببدء هذه المكالمة'
        );
      }

      // إنشاء Channel Name فريد
      const channelName = `appointment_${appointmentId}_${Date.now()}`;

      // توليد UIDs فريدة
      const doctorUid = Math.floor(Math.random() * 1000000) + 1;
      const patientUid = Math.floor(Math.random() * 1000000) + 1000001;

      // توليد Tokens (صلاحية ساعتين = 7200 ثانية)
      let doctorToken;
      let patientToken;
      try {
        doctorToken = generateAgoraToken(channelName, doctorUid, 'publisher', 7200);
        patientToken = generateAgoraToken(channelName, patientUid, 'publisher', 7200);
      } catch (tokenError) {
        // تسجيل خطأ توليد Token
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: appointmentId,
          userId: doctorId,
          errorCode: 'token_generation_failed',
          errorMessage: tokenError.message,
          stackTrace: tokenError.stack,
          deviceInfo: deviceInfo || null,
        });

        throw tokenError;
      }

      // تحديث بيانات الموعد في Firestore
      try {
        await db.runTransaction(async (transaction) => {
          const latestDoc = await transaction.get(appointmentRef);

          if (!latestDoc.exists) {
            throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
          }

          const latestAppointment = latestDoc.data();
          if (latestAppointment.doctorId !== context.auth.uid) {
            throw new functions.https.HttpsError(
              'permission-denied',
              'غير مصرح لك ببدء هذه المكالمة'
            );
          }

          if (TERMINAL_APPOINTMENT_STATUSES.has(latestAppointment.status)) {
            let canStillReconnect = false;
            if (latestAppointment.status === 'not_completed' && latestAppointment.date) {
              const appointmentDate = latestAppointment.date.toDate ? latestAppointment.date.toDate() : new Date(latestAppointment.date);
              const thirtyMinsLater = new Date(appointmentDate.getTime() + 30 * 60000);
              if (new Date() < thirtyMinsLater) {
                canStillReconnect = true;
              }
            }

            if (!canStillReconnect) {
              throw new functions.https.HttpsError(
                'failed-precondition',
                'لا يمكن بدء مكالمة جديدة لأن الموعد في حالة اتصال نهائية أو انتهى وقته المسموح'
              );
            }
          }

          if (!force && ACTIVE_CALL_STATUSES.has(latestAppointment.status)) {
            throw new functions.https.HttpsError(
              'failed-precondition',
              'لا يمكن بدء مكالمة جديدة لأن الموعد في حالة اتصال نشطة أو نهائية'
            );
          }

          transaction.update(appointmentRef, {
            agoraChannelName: channelName,
            agoraToken: patientToken, // ✅ Stored so patient client has immediate credentials
            agoraUid: patientUid,
            doctorAgoraToken: doctorToken, // phase3 T8: kept — read/asserted by functions/test/{integration,database-isolation}.test.js
            doctorAgoraUid: doctorUid,
            meetingProvider: 'agora',
            callSessionId: channelName,
            callStartedAt: admin.firestore.FieldValue.serverTimestamp(),
            callEndedAt: admin.firestore.FieldValue.delete(), // ✅ Clear prior call end timestamp so redial is recognized as fresh
            callEndReason: admin.firestore.FieldValue.delete(), // ✅ Clear prior call end reason
            callEndedBy: admin.firestore.FieldValue.delete(),   // ✅ Clear prior call ended by
            declinedAt: admin.firestore.FieldValue.delete(),   // ✅ Clear prior decline timestamp
            notCompletedAt: admin.firestore.FieldValue.delete(), // ✅ Clear prior not_completed timestamp on reconnect
            callStatus: 'calling',
            status: 'calling',
            callSessionActive: true,
          });
        });
      } catch (firestoreError) {
        // تسجيل خطأ Firestore update
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: appointmentId,
          userId: doctorId,
          errorCode: 'firestore_update_failed',
          errorMessage: firestoreError.message,
          stackTrace: firestoreError.stack,
          deviceInfo: deviceInfo || null,
        });

        throw firestoreError;
      }

      // إرسال VoIP notification للمريض
      let notificationFailed = false;
      try {
        await sendVoIPNotification({
          patientId: appointment.patientId,
          doctorName: appointment.doctorName,
          appointmentId: appointmentId,
          agoraChannelName: channelName,
          agoraToken: patientToken,
          agoraUid: patientUid,
        });
      } catch (notificationError) {
        notificationFailed = true;
        // تسجيل فشل إرسال VoIP notification
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: appointmentId,
          userId: doctorId,
          errorCode: 'voip_notification_failed',
          errorMessage: notificationError.message,
          deviceInfo: deviceInfo || null,
        });

        console.warn('⚠️ VoIP notification failed, but call was started', notificationError);
      }

      // تسجيل نجاح بدء المكالمة
      await logCallEvent({
        eventType: 'call_started',
        appointmentId: appointmentId,
        userId: doctorId,
        metadata: {
          channelName: channelName,
          doctorUid: doctorUid,
          notificationFailed: notificationFailed,
        },
      });

      safeLog('✅ Agora call started successfully for appointment', appointmentId);

      return {
        success: true,
        notificationFailed: notificationFailed,
        message: notificationFailed
          ? 'تم بدء الجلسة ولكن تعذر إرسال تنبيه للمريض (قد يكون غير متصل)'
          : 'تم بدء المكالمة بنجاح',
        appointmentId: appointmentId,
        callerName: appointment.doctorName,
        channelName: channelName,
        agoraChannelName: channelName,
        agoraToken: doctorToken, // Return doctor's token
        agoraUid: doctorUid,
      };

    } catch (error) {
      console.error('❌ Error starting Agora call:', error);

      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      // تسجيل الخطأ العام إذا لم يتم تسجيله مسبقاً
      if (data && data.appointmentId && data.doctorId) {
        await logCallEvent({
          eventType: 'call_error',
          appointmentId: data.appointmentId,
          userId: data.doctorId,
          errorCode: 'unknown_error',
          errorMessage: error.message || 'حدث خطأ غير معروف',
          stackTrace: error.stack,
          deviceInfo: data.deviceInfo || null,
        });
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء بدء المكالمة',
        error.message
      );
    }
  });

/**
 * Send a direct APNs VoIP push using PushKit token (iOS only).
 *
 * FCM cannot route apns-push-type:voip — this helper bypasses FCM and sends
 * directly to Apple's APNs VoIP topic using the node-apn library.
 *
 * Requires env vars: APNS_KEY (p8 content), APNS_KEY_ID, APNS_TEAM_ID.
 *
 * @param {string} voipToken - Device PushKit token (hex string)
 * @param {object} payload - Data payload forwarded to AppDelegate.swift
 */
async function sendApnsVoipPush(voipToken, payload) {
  const apn = require('node-apn');

  let keyRaw = process.env.APNS_KEY;
  const keyId = process.env.APNS_KEY_ID;
  const teamId = process.env.APNS_TEAM_ID;

  const isProduction = process.env.APNS_PRODUCTION !== undefined
    ? process.env.APNS_PRODUCTION === 'true'
    : true;

  console.log('🍎 [APNs VoIP] Credentials status:', {
    hasKey: !!keyRaw,
    hasKeyId: !!keyId,
    hasTeamId: !!teamId,
    isProduction: isProduction,
  });

  if (!keyRaw || !keyId || !teamId) {
    console.warn('⚠️ [APNs VoIP] Missing APNS_KEY / APNS_KEY_ID / APNS_TEAM_ID — skipping direct APNs push');
    return { path: 'apns_voip', skipped: true, reason: 'missing_credentials' };
  }

  // Convert literal "\n" sequences in APNS_KEY into real newlines
  if (typeof keyRaw === 'string') {
    keyRaw = keyRaw.replace(/\\n/g, '\n');
  }

  const provider = new apn.Provider({
    token: {
      key: keyRaw,
      keyId: keyId,
      teamId: teamId,
    },
    production: isProduction,
  });

  const note = new apn.Notification();
  note.topic = 'com.elajtech.androcare360.voip';
  note.pushType = 'voip';
  note.priority = 10;
  note.expiry = Math.floor(Date.now() / 1000) + 3600;
  note.payload = payload;

  try {
    const result = await provider.send(note, voipToken);
    if (result.failed && result.failed.length > 0) {
      console.error('❌ [APNs VoIP] Push failed:', JSON.stringify(result.failed));
      const failItem = result.failed[0];
      const failReason = failItem?.response?.reason || failItem?.error?.message || 'apns_push_failed';
      const err = new Error(`APNs VoIP push failed: ${failReason}`);
      err.code = failReason;
      throw err;
    } else {
      console.log('✅ [APNs VoIP] Direct VoIP push sent successfully');
      return { path: 'apns_voip', success: true };
    }
  } finally {
    provider.shutdown();
  }
}

/**
 * دالة إرسال VoIP Notification للمريض
 *
 * ترسل إشعار VoIP عبر FCM لتنبيه المريض بمكالمة واردة
 *
 * Enhanced with comprehensive logging for debugging and monitoring.
 * All logs include database context and detailed metadata.
 */
async function sendVoIPNotification(data) {
  const { patientId, doctorName, appointmentId, agoraChannelName, agoraToken, agoraUid } = data;
  const channelName = agoraChannelName;

  try {
    // ✅ LOG: FCM token retrieval attempt
    safeLog('📱 Retrieving FCM token for patient', patientId);

    // ============================================================================
    // DATABASE VERIFICATION BEFORE QUERY
    // ============================================================================
    // Task 1.7: Verify database configuration before patient query
    verifyDatabaseConfig('sendVoIPNotification - patient query');

    // جلب FCM token للمريض
    const patientDoc = await db.collection('users').doc(patientId).get();

    if (!patientDoc.exists) {
      const errorMessage = '[DB: elajtech] Patient document not found';
      console.error(`❌ ${errorMessage}`);

      // ✅ LOG: Patient not found error
      await logCallEvent({
        eventType: 'call_error',
        appointmentId: appointmentId,
        userId: patientId,
        errorCode: 'patient_not_found',
        errorMessage: errorMessage,
        metadata: {
          databaseId: 'elajtech',
          queriedCollection: 'users',
          queriedDocumentType: 'patient',
          queriedDocumentId: patientId,
        },
      });

      return;
    }

    const patient = patientDoc.data();
    const fcmToken = patient.fcmToken;
    const voipToken = patient.voipToken; // PushKit token for direct APNs VoIP (iOS)
    const fcmTokenPlatform = patient.fcmTokenPlatform; // 'android' | 'ios'

    // Shared VoIP payload (Path B + مسار الويب) — مرفوع فوق الحارس لأن غياب
    // توكنات الجوال لا يعني غياب المكالمة عن قناة الويب (إصلاح 2026-09-26).
    // كل متغيراته مُفكَّكة في أعلى الدالة (1556-1557) فالنقل سليم دلالياً
    const voipPayload = {
      type: 'incoming_call',
      appointmentId: appointmentId,
      doctorName: doctorName,
      callerName: doctorName,
      channelName: channelName,
      agoraChannelName: agoraChannelName,
      agoraToken: agoraToken || '',
      agoraUid: agoraUid ? String(agoraUid) : '',
    };

    if (!fcmToken && !voipToken) {
      const errorMessage = '[DB: elajtech] Both FCM and VoIP tokens missing for patient';
      console.error(`❌ FCM and VoIP tokens both missing`);

      // ✅ LOG: token missing error
      await logCallEvent({
        eventType: 'call_error',
        appointmentId: appointmentId,
        userId: patientId,
        errorCode: 'fcm_token_missing',
        errorMessage: errorMessage,
        metadata: {
          databaseId: 'elajtech',
          hasPatientDocument: true,
          fcmTokenField: 'null or undefined',
          voipTokenField: 'null or undefined',
          patientId: patientId,
        },
      });

      // مريض PWA-only (أو نُظِّف توكن جواله الميت) كان يخسر المكالمة كلياً
      // بسبب هذا الخروج المبكر — الويب مستقل عن توكنات الجوال
      await sendWebCallMessage(patientId, voipPayload, 'incoming_call');
      return;
    }

    // ✅ LOG: FCM token retrieved successfully
    console.log(`✅ FCM token retrieved successfully`);

    // إعداد رسالة FCM بصيغة VoIP مع دعم CallKit
    // IMPORTANT: This MUST be a data-only message (no android.notification).
    // Adding android.notification makes FCM treat it as a "notification message":
    // Android delivers it directly to the system tray and the Dart background
    // handler (_firebaseMessagingBackgroundHandler) is NOT invoked →
    // showCallkitIncoming() is never called → no native ring UI.
    // flutter_callkit_incoming manages its own notification channel internally.
    const message = {
      token: fcmToken,
      data: {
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
      },
      android: {
        priority: 'high', // wake device — do NOT add notification here
        // 60-second TTL (in milliseconds) prevents queuing stale call notifications if offline/dozing
        ttl: 60 * 1000,
        // Allow delivery before the user unlocks their device (Direct Boot) using camelCase for firebase-admin
        directBootOk: true,
      },
      // iOS: background push so FCM can deliver it (FCM cannot route apns-push-type:voip).
      // The Flutter background handler fires and calls showCallkitIncoming() from Dart.
      // For iOS PushKit/CallKit native handling, Path B below sends the true VoIP push.
      apns: {
        headers: {
          // Priority 10 = immediate delivery (critical for calls).
          // Priority 5 is for silent/background and is throttled by iOS.
          'apns-priority': '10',
          'apns-push-type': 'alert',
          // Expire after 60 seconds (Unix timestamp string) instead of 0 to avoid immediate drop
          'apns-expiration': String(Math.floor(Date.now() / 1000) + 60),
        },
        payload: {
          aps: {
            'content-available': 1,
            // alert required when apns-push-type is 'alert'
            alert: {
              title: 'مكالمة واردة',
              body: `${doctorName} يتصل بك`,
            },
            sound: 'default',
            // Interrupt level: time-sensitive bypasses Focus/DND
            'interruption-level': 'time-sensitive',
          },
        },
      },
    };

    // ✅ LOG: notification send attempt
    safeLog(`📤 Sending VoIP notification (dual-path)`, {
      appointmentId: appointmentId,
      channelName: agoraChannelName,
      patientId: patientId,
      hasFcmToken: !!fcmToken,
      hasVoipToken: !!voipToken,
    });

    const sendTasks = [];

    // Check if direct APNs VoIP path can be used for iOS PushKit
    const hasApnsVoipCredentials = !!(process.env.APNS_KEY && process.env.APNS_KEY_ID && process.env.APNS_TEAM_ID);
    // Path routing:
    // 1. Android devices (fcmTokenPlatform === 'android') MUST ALWAYS use FCM only.
    // 2. iOS devices (fcmTokenPlatform === 'ios') OR legacy documents without fcmTokenPlatform:
    //    if voipToken exists and APNs credentials are present, try APNs first.
    //    On rejection, it falls back to FCM and deletes the dead voipToken.
    const isExplicitlyAndroid = fcmTokenPlatform === 'android';
    const useDirectApnsVoip = !isExplicitlyAndroid && !!(voipToken && hasApnsVoipCredentials);

    if (useDirectApnsVoip) {
      // Path B: Direct APNs VoIP push via PushKit token (iOS native CallKit screen)
      sendTasks.push(
        (async () => {
          try {
            const apnsSender = (typeof module !== 'undefined' && module.exports && module.exports.sendApnsVoipPush) ? module.exports.sendApnsVoipPush : sendApnsVoipPush;
            const apnsResult = await apnsSender(voipToken, voipPayload);
            return apnsResult;
          } catch (apnsErr) {
            console.error(`❌ [CALLDBG] [Path B - APNs VoIP] Push rejected: ${apnsErr.code || apnsErr.message}`);
            // If the APNs send is rejected (BadDeviceToken, Unregistered, etc.), delete the dead voipToken
            try {
              console.log(`🧹 Removing dead/rejected voipToken for patient: ${patientId}`);
              await db.collection('users').doc(patientId).update({
                voipToken: admin.firestore.FieldValue.delete(),
                voipTokenUpdatedAt: admin.firestore.FieldValue.delete(),
              });
              console.log(`✅ Dead voipToken cleared for patient: ${patientId}`);
            } catch (dbErr) {
              console.error(`⚠️ Failed to remove dead voipToken for patient: ${patientId}`, dbErr);
            }

            // Fall back to the FCM path in the same invocation if fcmToken exists
            if (fcmToken) {
              console.log(`🔄 [Fallback] Falling back to FCM Path A for patient: ${patientId}`);
              try {
                const fallbackMessageId = await admin.messaging().send(message);
                console.log(`✅ [CALLDBG] [Fallback FCM] Succeeded | messageId: ${fallbackMessageId}`);
                return { path: 'fcm_fallback', messageId: fallbackMessageId };
              } catch (fcmErr) {
                console.error(`❌ [CALLDBG] [Fallback FCM Failed]:`, fcmErr);
                throw fcmErr;
              }
            }
            throw apnsErr;
          }
        })()
      );
    } else if (fcmToken) {
      // Path A: FCM background push (Android, or iOS when voipToken is missing/disabled)
      sendTasks.push(
        admin.messaging().send(message).then((response) => {
          console.log(`✅ [Path A] FCM notification sent successfully | messageId: ${response}`);
          return { path: 'fcm', messageId: response };
        }).catch(async (err) => {
          console.error(`❌ [Path A] FCM send failed:`, err);
          if (
            err.code === 'messaging/registration-token-not-registered' ||
            err.code === 'messaging/invalid-registration-token'
          ) {
            console.log(`🧹 Removing dead/unregistered FCM token for patient: ${patientId}`);
            try {
              await db.collection('users').doc(patientId).update({
                fcmToken: admin.firestore.FieldValue.delete(),
                fcmTokenUpdatedAt: admin.firestore.FieldValue.delete(),
              });
              console.log(`✅ Dead FCM token cleared for patient: ${patientId}`);
            } catch (dbErr) {
              console.error(`⚠️ Failed to remove dead FCM token for patient: ${patientId}`, dbErr);
            }
          }
          throw err;
        })
      );
    }

    if (fcmToken && useDirectApnsVoip) {
      console.log(`ℹ️ [Path A] Skipped primary FCM push for patient ${patientId} (direct APNs VoIP active on iOS)`);
    }

    const results = await Promise.allSettled(sendTasks);

    // Separately log each path's outcome (messageId or error.code)
    for (const res of results) {
      if (res.status === 'fulfilled') {
        const val = res.value;
        if (val?.path === 'fcm') {
          console.log(`✅ [CALLDBG] [Path A - FCM] Succeeded | messageId: ${val.messageId}`);
        } else if (val?.path === 'fcm_fallback') {
          console.log(`✅ [CALLDBG] [Path A - Fallback FCM] Succeeded | messageId: ${val.messageId}`);
        } else if (val?.path === 'apns_voip') {
          console.log(`✅ [CALLDBG] [Path B - APNs VoIP] Succeeded${val.skipped ? ' (skipped: ' + val.reason + ')' : ''}`);
        }
      } else {
        const err = res.reason;
        console.error(`❌ [CALLDBG] [Notification Path Failed] code: ${err?.code || 'unknown'} | message: ${err?.message}`);
      }
    }

    // A failed FCM send must not hide the result of the APNs VoIP path:
    // Only fail overall if ALL attempted paths were rejected
    const rejections = results.filter((r) => r.status === 'rejected');
    if (sendTasks.length > 0 && rejections.length === sendTasks.length) {
      console.error('❌ [sendVoIPNotification] All attempted notification paths failed');
      throw rejections[0].reason;
    }

    const fcmResult = results.find((r) => r.status === 'fulfilled' && r.value?.path === 'fcm');
    const fcmMessageId = fcmResult?.value?.messageId || null;

    // ✅ LOG: Successful notification dispatch
    await logCallEvent({
      eventType: 'notification_dispatched',
      appointmentId: appointmentId,
      userId: patientId,
      metadata: {
        databaseId: 'elajtech',
        fcmMessageId: fcmMessageId,
        channelName: channelName,
        notificationSentAt: new Date().toISOString(),
        pathFcm: !!fcmToken,
        pathApnsVoip: !!voipToken,
      },
    });

    // Path C (phase3 T1): data-only webpush to fcmTokenWeb — additive, never throws.
    await sendWebCallMessage(patientId, voipPayload, 'incoming_call');

  } catch (error) {
    const errorMessage = `[DB: elajtech] Error sending VoIP notification: ${error.message}`;
    console.error(`❌ Error sending VoIP notification:`, error);

    // ✅ LOG: VoIP notification send failure
    await logCallEvent({
      eventType: 'call_error',
      appointmentId: appointmentId,
      userId: patientId,
      errorCode: 'voip_notification_failed',
      errorMessage: errorMessage,
      stackTrace: error.stack,
      metadata: {
        databaseId: 'elajtech',
        errorType: error.code || 'unknown',
        doctorName: doctorName,
        channelName: channelName,
      },
    });

    // لا نرمي خطأ هنا لأن المكالمة نفسها نجحت
  }
}

/**
 * Cloud Function: إنهاء المكالمة
 * 
 * تُستدعى عند إنهاء أي طرف للمكالمة
 */
// ============================================================================
// notifyPatientAnswered — sets callStatus:'patient_answered' + patientAnsweredAt
// Called by client the moment the patient taps Accept, before Agora join starts.
// This is read by endAgoraCall to enforce a 40-second join grace period.
// ============================================================================
exports.notifyPatientAnswered = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
    }

    const { appointmentId } = data;
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
    }

    verifyDatabaseConfig('notifyPatientAnswered');

    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentDoc = await appointmentRef.get();
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();
    if (appointment.patientId !== context.auth.uid) {
      throw new functions.https.HttpsError('permission-denied', 'غير مصرح لك');
    }

    await appointmentRef.update({
      callStatus: 'patient_answered',
      patientAnsweredAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    await logCallEvent({
      eventType: 'answer_accepted',
      appointmentId,
      userId: context.auth.uid,
      actorRole: 'patient',
      metadata: { source: 'notifyPatientAnswered' },
    });

    return { success: true };
  });

exports.endAgoraCall = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
      }

      const { appointmentId, endedBy, endReason } = data || {};

      if (!appointmentId) {
        throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
      }

      // ============================================================================
      // DATABASE VERIFICATION BEFORE QUERY
      // ============================================================================
      // Task 1.7: Verify database configuration before appointment update
      verifyDatabaseConfig('endAgoraCall - appointment update');

      // تحديث وقت انتهاء المكالمة فقط
      // ✅ لا نحدث الحالة إلى 'completed' هنا
      // ✅ الحالة تبقى 'on_call' حتى يضغط الطبيب على زر "إكمال الموعد"
      const appointmentRef = db.collection('appointments').doc(appointmentId);
      const appointmentDoc = await appointmentRef.get();

      if (!appointmentDoc.exists) {
        throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
      }

      const appointment = appointmentDoc.data();
      const callerId = context.auth.uid;
      const isParticipant =
        appointment.doctorId === callerId || appointment.patientId === callerId;

      if (!isParticipant) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'غير مصرح لك بإنهاء هذه المكالمة'
        );
      }

      if (TERMINAL_APPOINTMENT_STATUSES.has(appointment.status)) {
        await logCallEvent({
          eventType: 'call_end_ignored',
          appointmentId,
          userId: callerId,
          metadata: {
            actorRole: appointment.doctorId === callerId ? 'doctor' : 'patient',
            reason: 'terminal_state',
            currentStatus: appointment.status,
          },
        });

        return {
          success: true,
          message: 'تم تجاهل إنهاء المكالمة لأن الموعد في حالة نهائية',
        };
      }

      // ── Join grace period: if the patient just answered, give them 40 seconds
      // to join Agora before allowing the doctor to end the call.
      const JOIN_GRACE_MS = 40_000;
      if (
        appointment.doctorId === callerId &&
        appointment.callStatus === 'patient_answered' &&
        appointment.patientAnsweredAt
      ) {
        const answeredMs = appointment.patientAnsweredAt.toMillis();
        const elapsedMs = Date.now() - answeredMs;
        if (elapsedMs < JOIN_GRACE_MS) {
          await logCallEvent({
            eventType: 'call_end_ignored',
            appointmentId,
            userId: callerId,
            metadata: {
              actorRole: 'doctor',
              reason: 'patient_join_grace_period',
              elapsedMs,
              remainingMs: JOIN_GRACE_MS - elapsedMs,
            },
          });
          return {
            success: false,
            message: 'المريض يلتحق بالمكالمة. انتظر لحظة.',
          };
        }
      }

      const updateData = {
        callEndedAt: admin.firestore.FieldValue.serverTimestamp(),
        callStatus: 'ended',
        callSessionActive: false,
      };

      if (!appointment.callEndReason) {
        updateData.callEndedBy = endedBy || (appointment.doctorId === callerId ? 'doctor' : 'patient');
        updateData.callEndReason = endReason || 'ended_by_user';
      }

      if (
        (appointment.status === 'calling' || appointment.status === 'missed') &&
        appointment.callStatus !== 'joining' &&
        appointment.callStatus !== 'patient_answered'
      ) {
        updateData.status = 'missed';
      } else {
        updateData.status = 'ended_pending_confirmation';
        updateData.confirmationDeadlineAt = admin.firestore.Timestamp.fromMillis(
          Date.now() + 24 * 60 * 60 * 1000
        );
      }

      await appointmentRef.update(updateData);

      // Send high-priority FCM notification to recipient to dismiss native CallKit/ringing immediately
      const targetUserId = appointment.doctorId === callerId ? appointment.patientId : appointment.doctorId;
      if (targetUserId) {
        try {
          const userDoc = await db.collection('users').doc(targetUserId).get();
          if (userDoc.exists) {
            const fcmToken = userDoc.data().fcmToken;
            if (fcmToken) {
              await admin.messaging().send({
                token: fcmToken,
                data: {
                  type: 'call_ended',
                  action: 'end_call',
                  appointmentId: appointmentId,
                  callStatus: 'ended',
                  channelName: appointment.agoraChannelName || '',
                },
                android: { priority: 'high' },
                apns: { headers: { 'apns-priority': '10' } },
              });
              safeLog('📱 Sent end_call FCM notification to recipient', targetUserId);
            }
          }
        } catch (fcmError) {
          console.warn('⚠️ Failed to send end_call FCM notification:', fcmError);
        }

        // phase3 T1: data-only webpush to fcmTokenWeb — additive, never throws.
        await sendWebCallMessage(
          targetUserId,
          { type: 'call_ended', action: 'end_call', appointmentId, callStatus: 'ended' },
          'end_agora_call'
        );
      }

      // Log end_agora_call_invoked then callended — canonical events
      await logCallEvent({
        eventType: 'end_agora_call_invoked',
        appointmentId,
        userId: callerId,
        actorRole: appointment.doctorId === callerId ? 'doctor' : 'patient',
        metadata: { endedBy: data.endedBy || 'unknown', reasonCode: data.reasonCode || null },
      });

      await logCallEvent({
        eventType: 'callended',
        appointmentId,
        userId: callerId,
        metadata: {
          actorRole: appointment.doctorId === callerId ? 'doctor' : 'patient',
          transition: updateData.status,
        },
      });

      safeLog('✅ Call ended for appointment', appointmentId);

      return {
        success: true,
        message: 'تم إنهاء المكالمة',
      };

    } catch (error) {
      console.error('❌ Error ending call:', error);

      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError('internal', 'حدث خطأ أثناء إنهاء المكالمة');
    }
  });

/**
 * Cloud Function: إكمال الموعد يدوياً
 * 
 * يتم استدعاؤها من الطبيب عند الضغط على زر "إكمال الموعد"
 * تقوم بـ:
 * 1. التحقق من أن المستخدم هو الطبيب المسؤول
 * 2. تحديث حالة الموعد إلى 'completed'
 * 3. تسجيل وقت الإكمال
 */
exports.completeAppointment = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      return await confirmAppointmentCompletionInternal({
        ...data,
        completed: true,
      }, context);
    } catch (error) {
      console.error('❌ Error completing appointment:', error);

      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء إكمال الموعد',
        error.message
      );
    }
  });

exports.confirmAppointmentCompletion = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      return await confirmAppointmentCompletionInternal(data, context);
    } catch (error) {
      console.error('❌ Error confirming appointment completion:', error);

      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تأكيد حالة الموعد',
        error.message
      );
    }
  });

exports.markCallInProgress = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
      }

      const { appointmentId } = data;
      if (!appointmentId) {
        throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
      }

      verifyDatabaseConfig('markCallInProgress - appointment update');

      const appointmentRef = db.collection('appointments').doc(appointmentId);
      const callerId = context.auth.uid;
      let appointment;
      let currentStatus;

      await db.runTransaction(async (transaction) => {
        const appointmentDoc = await transaction.get(appointmentRef);

        if (!appointmentDoc.exists) {
          throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
        }

        appointment = appointmentDoc.data();
        currentStatus = appointment.status;
        const isParticipant = appointment.doctorId === callerId || appointment.patientId === callerId;

        if (!isParticipant) {
          throw new functions.https.HttpsError('permission-denied', 'غير مصرح لك بتحديث حالة المكالمة');
        }

        if (currentStatus === 'in_progress' || TERMINAL_APPOINTMENT_STATUSES.has(currentStatus)) {
          return;
        }

        if (currentStatus !== 'calling' && currentStatus !== 'missed') {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'لا يمكن تحويل الموعد إلى قيد الجلسة من حالته الحالية'
          );
        }

        transaction.update(appointmentRef, {
          status: 'in_progress',
        });
      });

      if (currentStatus === 'in_progress' || TERMINAL_APPOINTMENT_STATUSES.has(currentStatus)) {
        return { success: true, status: currentStatus };
      }

      await logCallEvent({
        eventType: 'call_in_progress',
        appointmentId,
        userId: callerId,
        metadata: {
          actorRole: appointment.doctorId === callerId ? 'doctor' : 'patient',
          transition: 'in_progress',
        },
      });

      return { success: true, status: 'in_progress' };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تحديث حالة المكالمة',
        error.message
      );
    }
  });

/**
 * Cloud Function: تسجيل المكالمة الفائتة
 */
exports.handleMissedCall = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
      }

      const { appointmentId } = data;
      if (!appointmentId) {
        throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
      }

      verifyDatabaseConfig('handleMissedCall - appointment update');

      const appointmentRef = db.collection('appointments').doc(appointmentId);
      const appointmentDoc = await appointmentRef.get();

      if (!appointmentDoc.exists) {
        throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
      }

      const appointment = appointmentDoc.data();
      const callerId = context.auth.uid;

      const currentCallStatus = appointment.callStatus;
      const currentAppointmentStatus = appointment.status;
      const isAlreadyTerminal =
        currentAppointmentStatus === 'completed' ||
        currentAppointmentStatus === 'not_completed' ||
        currentAppointmentStatus === 'cancelled' ||
        currentCallStatus === 'ended' ||
        currentCallStatus === 'declined' ||
        currentCallStatus === 'missed';

      if (appointment.patientId !== callerId && appointment.doctorId !== callerId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'غير مصرح لك بتحديث هذه المكالمة'
        );
      }

      if (currentAppointmentStatus === 'missed') {
        return {
          success: true,
          message: 'تم تسجيل المكالمة الفائتة مسبقاً',
        };
      }

      if (isAlreadyTerminal) {
        await logCallEvent({
          eventType: 'call_missed_ignored',
          appointmentId,
          userId: callerId,
          metadata: {
            actorRole: appointment.patientId === callerId ? 'patient' : 'doctor',
            transition: 'ignored',
            reason: 'state_already_terminal',
            currentCallStatus: currentCallStatus || null,
            currentAppointmentStatus: currentAppointmentStatus || null,
          },
        });

        return {
          success: true,
          message: 'تم تجاهل المكالمة الفائتة لأن الحالة النهائية مسجلة بالفعل',
        };
      }

      await appointmentRef.update({
        status: 'missed',
        callStatus: 'missed',
        callSessionActive: true,
        missedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      await sendMissedCallNotification({
        appointmentId,
        appointment,
      });

      await logCallEvent({
        eventType: 'call_missed',
        appointmentId,
        userId: callerId,
        metadata: {
          actorRole: appointment.patientId === callerId ? 'patient' : 'doctor',
          transition: 'missed',
          reason: 'timeout',
        },
      });

      return {
        success: true,
        message: 'تم تسجيل المكالمة الفائتة',
      };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تسجيل المكالمة الفائتة',
        error.message
      );
    }
  });

/**
 * Cloud Function: تسجيل رفض المكالمة
 */
exports.handleCallDeclined = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      return await handleCallDeclinedInternal(data, context);
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تسجيل رفض المكالمة',
        error.message
      );
    }
  });

exports.cancelCall = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      return await cancelCallInternal(data, context);
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء إلغاء المكالمة',
        error.message
      );
    }
  });

exports.patientJoinCall = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false, memory: '512MB', timeoutSeconds: 60 })
  .https.onCall(async (data, context) => {
    try {
      if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
      }

      const { appointmentId, patientId } = data;
      if (!appointmentId || !patientId) {
        throw new functions.https.HttpsError(
          'invalid-argument',
          'appointmentId and patientId are required'
        );
      }

      if (context.auth.uid !== patientId) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'You are not authorized to join this meeting'
        );
      }

      console.log(`📞 [patientJoinCall:start] appointmentId=${appointmentId}, patientId=${patientId}`);

      verifyDatabaseConfig('patientJoinCall - appointment query');

      // مراجعة F1: يُولَّد قبل المعاملة ليدخل في update نفسها (اتساق المخزَّن
      // مع ما يُعاد للعميل في نفس الاستدعاء).
      const patientUid = Math.floor(Math.random() * 1000000) + 1000001;

      const appointmentRef = db.collection('appointments').doc(appointmentId);
      let appointment;
      let shouldUpdateStatus = false;

      await db.runTransaction(async (transaction) => {
        const appointmentDoc = await transaction.get(appointmentRef);

        if (!appointmentDoc.exists) {
          throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
        }

        appointment = appointmentDoc.data();

        if (appointment.patientId !== patientId) {
          throw new functions.https.HttpsError(
            'permission-denied',
            'You are not authorized to join this meeting'
          );
        }

        const channelName = appointment.callSessionId || appointment.agoraChannelName;
        if (!channelName) {
          throw new functions.https.HttpsError(
            'not-found',
            'No active session found for this appointment'
          );
        }

        const appointmentStatus = appointment.status;
        const isTerminal = appointmentStatus === 'completed' || appointmentStatus === 'cancelled';
        
        // Extract raw date from appointmentDate or appointmentTimestamp or date
        const rawDate = appointment.appointmentDate || appointment.appointmentTimestamp || appointment.date;
        let isWithinGraceWindow = false;
        if (!isTerminal && rawDate) {
          const appointmentDate = rawDate.toDate ? rawDate.toDate() : new Date(rawDate);
          if (!isNaN(appointmentDate.getTime())) {
            const thirtyMinsLater = new Date(appointmentDate.getTime() + 30 * 60000);
            if (new Date() < thirtyMinsLater) {
              isWithinGraceWindow = true;
            }
          }
        }

        const isSessionActive = appointment.callSessionActive === true;
        const isLiveCallState = appointment.callStatus === 'calling' || 
            appointment.callStatus === 'in_progress' || 
            appointmentStatus === 'calling' || 
            appointmentStatus === 'in_progress';

        if (!isLiveCallState && appointment.callSessionActive === false && !isWithinGraceWindow) {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'This meeting is no longer available'
          );
        }

        if (!['calling', 'in_progress', 'missed', 'ended_pending_confirmation', 'not_completed'].includes(appointmentStatus) && !isSessionActive && !isWithinGraceWindow && !isLiveCallState) {
          throw new functions.https.HttpsError(
            'failed-precondition',
            'This meeting is no longer available'
          );
        }

        let callStartedMs = 0;
        const rawCallStarted = appointment.callStartedAt || appointment.appointmentTimestamp || appointment.createdAt;
        if (typeof extractTimestampMillis === 'function') {
          callStartedMs = extractTimestampMillis(rawCallStarted);
        } else if (rawCallStarted?.toDate) {
          callStartedMs = rawCallStarted.toDate().getTime();
        } else if (rawCallStarted) {
          callStartedMs = new Date(rawCallStarted).getTime();
        }
        if (!callStartedMs || isNaN(callStartedMs)) {
          callStartedMs = Date.now();
        }

        if ((callStartedMs + 3600 * 1000) < Date.now()) {
          throw new functions.https.HttpsError(
            'deadline-exceeded',
            'This meeting session has expired'
          );
        }

        if (appointmentStatus !== 'in_progress' || appointment.callSessionActive === false) {
          shouldUpdateStatus = true;
          transaction.update(appointmentRef, {
            status: 'in_progress',
            callStatus: 'in_progress',
            callSessionActive: true,
            callEndedAt: admin.firestore.FieldValue.delete(),
            declinedAt: admin.firestore.FieldValue.delete(),
            // مراجعة F1: يُخزَّن uid المريض مع كل انضمام ليتسنّ ل renewAgoraToken
            // لاحقاً ربط currentUid بالمستدعي نفسه.
            patientAgoraUid: patientUid,
          });
        } else {
          // إعادة انضمام: أحدث uid يُخزَّن أيضاً حتى يطابق ما أعادته هذه الاستدعاء
          transaction.update(appointmentRef, { patientAgoraUid: patientUid });
        }
      });

      const channelName = appointment.callSessionId || appointment.agoraChannelName;
      const agoraToken = generateAgoraToken(
        channelName,
        patientUid,
        'publisher',
        7200
      );

      if (shouldUpdateStatus) {
        await logCallEvent({
          eventType: 'patient_rejoined_call',
          appointmentId,
          userId: patientId,
          metadata: {
            actorRole: 'patient',
            transition: 'in_progress',
          },
        });
      }

      console.log(`✅ [patientJoinCall:success] appointmentId=${appointmentId}, patientUid=${patientUid}, channel=${channelName}`);

      return {
        success: true,
        agoraToken,
        channelName,
        agoraChannelName: channelName,
        uid: patientUid,
      };
    } catch (error) {
      console.error(`❌ [patientJoinCall:error] appointmentId=${data?.appointmentId}:`, error);
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء الانضمام إلى المكالمة',
        error.message
      );
    }
  });

/**
 * Cloud Function: تجديد Agora Token
 * 
 * تستخدم لتجديد الرمز السري قبل انتهاء صلاحيته
 */
exports.renewAgoraToken = functions
  .region('europe-west1')
  .runWith({ enforceAppCheck: false })
  .https.onCall(async (data, context) => {
    try {
      if (!context.auth) {
        throw new functions.https.HttpsError(
          'unauthenticated',
          'يجب تسجيل الدخول لتجديد الرمز'
        );
      }

      const { appointmentId, channelName, currentUid } = data;

      if (!appointmentId || !channelName || !currentUid) {
        throw new functions.https.HttpsError(
          'invalid-argument',
          'يجب توفير appointmentId و channelName و currentUid'
        );
      }

      verifyDatabaseConfig('renewAgoraToken');

      // المرحلة 3: التحقق من المشاركة — appointmentId مستخرج من صيغة القناة
      const uid = context.auth.uid;
      const m = /^appointment_(.+)_(\d+)$/.exec(String(channelName || ''));
      if (!m) {
        throw new functions.https.HttpsError('invalid-argument', 'channelName غير صالح');
      }
      const apptSnap = await db.collection('appointments').doc(m[1]).get();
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

      // مراجعة F1: currentUid الذي أرسله العميل يجب أن يعود للمستدعي نفسه —
      // قبل ذلك كان المريض (مشاركاً) يستطيع سكّ توكن publisher لهوية الطبيب
      // (doctorAgoraUid مقروء له من مستند الموعد). توافق العملاء الحاليين:
      // agoraUid في المستند هو uid المريض المحجوز عند بدء المكالمة (عميل
      // الموبايل يجدّد به)، وpatientAgoraUid أحدث uid أعادته patientJoinCall
      // (عميل الويب يجدّد به). uid الطبيب مقبول لحامل هوية الطبيب وحده.
      const currentUidNum = Number(currentUid);
      let uidOwned = false;
      if (uid === appt.patientId) {
        uidOwned = [appt.patientAgoraUid, appt.agoraUid].some(
          (v) => v !== undefined && v !== null && Number(v) === currentUidNum
        );
      } else if (uid === appt.doctorId) {
        uidOwned =
          appt.doctorAgoraUid !== undefined &&
          appt.doctorAgoraUid !== null &&
          Number(appt.doctorAgoraUid) === currentUidNum;
      }
      if (!uidOwned) {
        throw new functions.https.HttpsError(
          'permission-denied',
          'هوية Agora غير مطابقة للمستدعي'
        );
      }

      const agoraToken = generateAgoraToken(
        channelName,
        currentUid,
        'publisher',
        7200
      );

      return {
        success: true,
        agoraToken,
      };
    } catch (error) {
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تجديد الرمز',
        error.message
      );
    }
  });


/**
 * Cloud Function: تفعيل/تعطيل حساب مستخدم
 * 
 * يتم استدعاؤها من الأدمن لتغيير حالة الحساب (نشط/معطل)
 * تقوم بـ:
 * 1. التحقق من صلاحيات الأدمن
 * 2. تحديث حالة الحساب في Firebase Auth (disabled)
 * 3. تحديث حقل isActive في Firestore
 * 4. تسجيل العملية في audit_logs
 */
exports.setAccountStatus = functions
  .region('europe-west1')
  // TODO(security): Add .runWith({ enforceAppCheck: true }) after App Check is
  // configured in Firebase Console (Play Integrity for Android, DeviceCheck for iOS).
  .https.onCall(async (data, context) => {
    // 1. التحقق من المصادقة
    if (!context.auth) {
      throw new functions.https.HttpsError(
        'unauthenticated',
        'يجب تسجيل الدخول لتنفيذ هذا الإجراء'
      );
    }

    const { targetUserId, isActive } = data;
    const adminId = context.auth.uid;

    // 2. التحقق من المدخلات
    if (!targetUserId || isActive === undefined) {
      throw new functions.https.HttpsError(
        'invalid-argument',
        'معرف المستخدم وحالة الحساب مطلوبان'
      );
    }

    try {
      // 3. التحقق من أن القائم بالعملية هو أدمن
      const adminDoc = await db.collection('users').doc(adminId).get();
      if (!adminDoc.exists || adminDoc.data().userType !== 'admin') {
        throw new functions.https.HttpsError(
          'permission-denied',
          'غير مصرح لك بتنفيذ هذا الإجراء'
        );
      }

      console.log(`🔐 Admin ${adminId} is changing status for ${targetUserId} to isActive=${isActive}`);

      // 4. تحديث Firebase Auth (تعطيل/تمكين الحساب)
      // Note: Firebase Auth uses 'disabled', which is the opposite of 'isActive'
      await admin.auth().updateUser(targetUserId, {
        disabled: !isActive
      });
      console.log(`✅ Firebase Auth updated for ${targetUserId}`);

      // 5. تحديث Firestore
      await db.collection('users').doc(targetUserId).update({
        isActive: isActive,
        updatedAt: admin.firestore.FieldValue.serverTimestamp()
      });
      console.log(`✅ Firestore updated for ${targetUserId}`);

      // 6. تسجيل العملية في سجل التدقيق (audit_logs)
      await db.collection('audit_logs').add({
        adminId: adminId,
        adminName: adminDoc.data().fullName || 'Admin',
        action: isActive ? 'enable_account' : 'disable_account',
        targetId: targetUserId,
        targetType: 'user',
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        metadata: {
          isActive: isActive,
          targetUid: targetUserId
        }
      });
      console.log(`✅ Audit log written for ${targetUserId}`);

      return {
        success: true,
        message: isActive ? 'تم تفعيل الحساب بنجاح' : 'تم تعطيل الحساب بنجاح'
      };

    } catch (error) {
      console.error('❌ Error in setAccountStatus:', error);

      if (error instanceof functions.https.HttpsError) {
        throw error;
      }

      throw new functions.https.HttpsError(
        'internal',
        'حدث خطأ أثناء تحديث حالة الحساب: ' + error.message
      );
    }
  });

/**
 * ✅ مساعد للتحقق مما إذا كان المستدعي مسؤولاً (Admin)
 */
async function checkIsAdmin(context) {
  if (!context.auth) {
    throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول');
  }
  const userDoc = await db.collection('users').doc(context.auth.uid).get();
  if (!userDoc.exists || userDoc.data().userType !== 'admin') {
    throw new functions.https.HttpsError('permission-denied', 'ليس لديك صلاحية مسؤول (Admin)');
  }
}

// ============================================
// 🩺 Cloud Function: Create Doctor Account
// يتم استدعاؤها من لوحة الإدارة لإنشاء حساب طبيب جديد
// ============================================
exports.createDoctorAccount = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    console.log('🩺 createDoctorAccount called');
    await checkIsAdmin(context);

    const {
      email,
      password,
      fullName,
      phoneNumber,
      licenseNumber,
      specializations,
      workingHours,
      biography,
      yearsOfExperience,
      consultationFee,
      consultationTypes,
      clinicName,
      clinicAddress,
      profileImage
    } = data;

    if (!email || !password || !fullName) {
      throw new functions.https.HttpsError('invalid-argument', 'البريد وكلمة المرور والاسم مطلوبة');
    }

    try {
      // 1. إنشاء حساب في Firebase Auth
      const userRecord = await admin.auth().createUser({
        email,
        password,
        displayName: fullName,
        phoneNumber: phoneNumber || undefined,
      });

      // 2. إنشاء مستند المستخدم في Firestore (قاعدة بيانات elajtech)
      await db.collection('users').doc(userRecord.uid).set({
        id: userRecord.uid,
        email: email,
        fullName: fullName,
        phoneNumber: phoneNumber || '',
        userType: 'doctor',
        isActive: true,
        licenseNumber: licenseNumber || '',
        specializations: specializations || [],
        workingHours: workingHours || {},
        biography: biography || '',
        yearsOfExperience: yearsOfExperience || 0,
        consultationFee: consultationFee || 0,
        consultationTypes: consultationTypes || [],
        clinicName: clinicName || '',
        clinicAddress: clinicAddress || '',
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        profileImage: profileImage || '', // Saved from the provided URL
      });

      console.log(`✅ Doctor account created: ${userRecord.uid}`);
      return { uid: userRecord.uid };

    } catch (error) {
      console.error('❌ Error creating doctor account:', error);
      if (error.code === 'auth/email-already-exists') {
        throw new functions.https.HttpsError('already-exists', 'هذا البريد الإلكتروني مسجل مسبقاً');
      }
      throw new functions.https.HttpsError('internal', error.message);
    }
  });

// ============================================
// EXPORTS FOR TESTING
// ============================================

/**
 * استخراج المللي ثانية بأمان من أي صيغة توقيت (Timestamp, Date, String, Number)
 */
function extractTimestampMillis(ts) {
  if (ts === null || ts === undefined) return null;
  if (typeof ts.toMillis === 'function') return ts.toMillis();
  if (typeof ts.toDate === 'function') {
    const d = ts.toDate();
    return d instanceof Date && !isNaN(d.getTime()) ? d.getTime() : null;
  }
  if (ts instanceof Date) return isNaN(ts.getTime()) ? null : ts.getTime();
  if (typeof ts === 'number') return isFinite(ts) ? ts : null;
  if (typeof ts === 'string') {
    const parsed = Date.parse(ts);
    return isNaN(parsed) ? null : parsed;
  }
  if (typeof ts._seconds === 'number') {
    return ts._seconds * 1000 + Math.round((ts._nanoseconds || 0) / 1000000);
  }
  return null;
}

/**
 * Cloud Function: التحقق من مواعيد الطبيب لمنع التضارب
 * 
 * يتم استدعاؤها من المريض (أو الطبيب) للتحقق من وجود تضارب في المواعيد
 * الغرض: تجاوز قيود تصاريح Firestore التي تمنع المرضى من قراءة مواعيد الأطباء بالكامل
 * 
 * @param {string} doctorId - معرف الطبيب
 * @param {number} startTimeMs - وقت بداية النطاق (ميللي ثانية)
 * @param {number} endTimeMs - وقت نهاية النطاق (ميللي ثانية)
 * @returns {Object} - قائمة بالمواعيد المتعارضة { appointments: [] }
 */
exports.checkDoctorAppointments = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    try {
      // التحقق من المصادقة
      if (!context.auth) {
        throw new functions.https.HttpsError(
          'unauthenticated',
          'يجب تسجيل الدخول للتحقق من المواعيد'
        );
      }

      const { doctorId, startTimeMs, endTimeMs } = data || {};
      const numStart = Number(startTimeMs);
      const numEnd = Number(endTimeMs);

      if (!doctorId || isNaN(numStart) || isNaN(numEnd)) {
        throw new functions.https.HttpsError(
          'invalid-argument',
          'doctorId, startTimeMs, and endTimeMs must be valid'
        );
      }

      safeLog('🔍 [CONFLICT CHECK] Checking appointments for doctor', doctorId);
      console.log(`🔍 [CONFLICT CHECK] Range: ${new Date(numStart).toISOString()} - ${new Date(numEnd).toISOString()}`);

      // التحقق من قاعدة البيانات
      verifyDatabaseConfig('checkDoctorAppointments');

      const activeStatuses = [
        'pending',
        'confirmed',
        'scheduled',
        'completed',
        'calling',
        'in_progress',
        'ended_pending_confirmation'
      ];

      const querySnapshot = await db.collection('appointments')
        .where('doctorId', '==', doctorId)
        .where('status', 'in', activeStatuses)
        .where('appointmentTimestamp', '>=', admin.firestore.Timestamp.fromMillis(numStart))
        .where('appointmentTimestamp', '<=', admin.firestore.Timestamp.fromMillis(numEnd))
        .get();

      console.log(`✅ [CONFLICT CHECK] Found ${querySnapshot.size} appointments for doctor`);

      const appointments = [];
      const promises = [];
      const nowMs = Date.now();

      querySnapshot.forEach(doc => {
        const apptData = doc.data() || {};
        const apptId = doc.id;
        const apptTsMillis = extractTimestampMillis(apptData.appointmentTimestamp) ||
          extractTimestampMillis(apptData.appointmentDate);

        // If the appointment is unpaid, check if the temporary lock is still active
        if (apptData.paymentStatus === 'unpaid') {
          if (!apptTsMillis) {
            return;
          }
          const slotId = `${doctorId}_${apptTsMillis}`;
          
          const promise = db.collection('appointment_slots').doc(slotId).get().then(slotDoc => {
            if (slotDoc.exists) {
              const slotData = slotDoc.data() || {};
              const slotExpiresAtMillis = extractTimestampMillis(slotData.expiresAt);
              if (slotData.appointmentId === apptId && (!slotExpiresAtMillis || slotExpiresAtMillis > nowMs)) {
                // Lock is active or permanent, count as conflict
                appointments.push({
                  id: doc.id,
                  doctorId: apptData.doctorId || doctorId,
                  status: apptData.status || 'pending',
                  timeSlot: apptData.timeSlot || '',
                  appointmentTimestamp: apptTsMillis,
                  type: apptData.type || 'video',
                });
              }
            }
          }).catch(err => {
            console.error(`Error checking slot lock for appointment ${apptId}:`, err);
          });
          promises.push(promise);
        } else {
          // Paid or confirmed/scheduled/completed appointments are always conflicts
          appointments.push({
            id: doc.id,
            doctorId: apptData.doctorId || doctorId,
            status: apptData.status || 'confirmed',
            timeSlot: apptData.timeSlot || '',
            appointmentTimestamp: apptTsMillis,
            type: apptData.type || 'video',
          });
        }
      });

      // Wait for all slot checks to complete
      await Promise.all(promises);

      return { appointments };
    } catch (error) {
      console.error('❌ [CONFLICT CHECK] Error checking doctor appointments:', error);
      if (error instanceof functions.https.HttpsError) {
        throw error;
      }
      throw new functions.https.HttpsError('internal', error.message || 'حدث خطأ أثناء فحص مواعيد الطبيب');
    }
  });

/**
 * دالة تسجيل أحداث الإشعارات
 */
async function logNotificationEvent(data) {
  const { appointmentId, userId, eventType, status, errorMessage, metadata } = data;

  try {
    verifyDatabaseConfig('logNotificationEvent');

    await db.collection('notification_logs').add({
      appointmentId,
      userId,
      eventType,
      status,
      errorMessage: errorMessage || null,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      metadata: {
        databaseId: 'elajtech',
        ...metadata,
      },
    });
  } catch (error) {
    console.error('❌ Error logging notification event:', error);
  }
}

/**
 * طابور البريد الإلكتروني — مجموعة mail على قاعدة elajtech (مواصفة 2026-09-20).
 * البريد قناة إضافية: أي فشل هنا لا يمس push/الإشعارات الداخلية إطلاقاً.
 */

/**
 * يبني مستند mail بالشكل المتعاقد عليه: { to, message:{subject,html}, createdAt, expiresAt, meta }.
 * يرمي عند to ناقص (خطأ برمجي) — المستدعي المسؤول عن فحص وجود العنوان قبل الاستدعاء.
 * expiresAt Timestamp يمكّن سياسة TTL اختيارية على المجموعة لاحقاً بلا تغيير مخطط.
 */
function buildMailDocument({ to, subject, html, meta = {} }) {
  if (!to || typeof to !== 'string') {
    throw new Error('buildMailDocument: to is required');
  }
  return {
    to,
    message: { subject, html },
    createdAt: new Date().toISOString(),
    expiresAt: admin.firestore.Timestamp.fromMillis(Date.now() + 30 * 24 * 60 * 60 * 1000),
    meta,
  };
}

/**
 * يكتب مستند mail على elajtech (best-effort — لا يرمي أبداً).
 * يُستدعى فقط بعنوان موجود (المسارات تفحص صراحة) — وإلا يرجع {ok:false} دون كتابة.
 */
async function enqueueEmail({ to, subject, html, meta = {} }) {
  try {
    if (!to) return { ok: false, error: 'no_recipient_email' };
    const mailRef = db.collection('mail').doc();
    await mailRef.set(buildMailDocument({ to, subject, html, meta }));
    console.log(`📧 [enqueueEmail] mail/${mailRef.id} queued (eventType=${meta.eventType || 'unknown'})`);
    return { ok: true, mailId: mailRef.id };
  } catch (e) {
    console.error('❌ [enqueueEmail] Failed to queue email (non-fatal):', e);
    return { ok: false, error: e.message };
  }
}

// ─── مُرسِل الطابور ───
// الهوية فقط ثوابت كود (ليست أسراراً)؛ كلمة السر تعيش في Secret Manager عبر
// runWith({secrets:['SMTP_CONNECTION_URI']}) وتُقرأ كمتغير بيئة وقت التشغيل.
const EMAIL_FROM = 'AndroCare360 <info@androcare.net>';
const EMAIL_REPLY_TO = 'info@androcare.net';

let cachedMailTransport = null;

function getMailTransport() {
  if (cachedMailTransport) return cachedMailTransport;
  const uri = process.env.SMTP_CONNECTION_URI;
  if (!uri) return null; // لا تُخزَّن null — يُعاد التقييم عند ظهور السر دون إعادة نشر
  cachedMailTransport = nodemailer.createTransport(uri);
  return cachedMailTransport;
}

/** للاختبار فقط — يفكّ ذاكرة transport بين الحالات. */
function resetMailTransportCache() {
  cachedMailTransport = null;
}

/**
 * معالجة مستند mail واحد: إرسال SMTP واحد ثم تدوين delivery على المستند.
 * دلالة مقصودة: محاولة واحدة — لا إعادة محاولة (إعادة المحاولة تعني خطر تكرار بريد).
 * لا يرمي أبداً: كل فشل يُسجَّل على المستند وفي notification_logs.
 */
async function processMailDocumentInternal(mailId, mailData) {
  const meta = mailData.meta || {};
  const eventType = meta.eventType ? `${meta.eventType}_email` : 'email';
  const mailRef = db.collection('mail').doc(mailId);

  const markError = async (error) => {
    const message = String(error).slice(0, 500);
    console.error(`❌ [processMailQueue] mail/${mailId} ERROR:`, message);
    try {
      await mailRef.update({ delivery: { state: 'ERROR', error: message, attemptedAt: new Date().toISOString() } });
    } catch (e) {
      console.error(`❌ [processMailQueue] failed to mark mail/${mailId} as ERROR:`, e);
    }
    await logNotificationEvent({
      userId: meta.userId || null,
      appointmentId: meta.appointmentId || null,
      eventType,
      status: 'error',
      errorMessage: message.slice(0, 200),
      metadata: { mailId },
    });
  };

  const to = mailData.to;
  const subject = mailData.message && mailData.message.subject;
  const html = mailData.message && mailData.message.html;
  if (!to || !subject || !html) {
    await markError('invalid mail document: missing to/subject/html');
    return;
  }

  const transport = getMailTransport();
  if (!transport) {
    await markError('SMTP_CONNECTION_URI not configured');
    return;
  }

  try {
    const info = await transport.sendMail({
      from: EMAIL_FROM,
      replyTo: EMAIL_REPLY_TO,
      to,
      subject,
      html,
    });
    await mailRef.update({ delivery: { state: 'SUCCESS', messageId: info.messageId, sentAt: new Date().toISOString() } });
    console.log(`✅ [processMailQueue] mail/${mailId} sent (eventType=${eventType})`);
    await logNotificationEvent({
      userId: meta.userId || null,
      appointmentId: meta.appointmentId || null,
      eventType,
      status: 'success',
      metadata: { mailId },
    });
  } catch (e) {
    await markError(e);
  }
}

exports.processMailQueue = functions
  .runWith({ secrets: ['SMTP_CONNECTION_URI'] })
  .region('europe-west1')
  .firestore.database('elajtech')
  .document('mail/{mailId}')
  .onCreate(async (snap, context) => {
    try {
      await processMailDocumentInternal(context.params.mailId, snap.data() || {});
    } catch (e) {
      // حارس نهائي: onCreate لا يرمي إطلاقاً (لا retry تلقائي، لا سقوط صامت بعد السجل)
      console.error(`❌ [processMailQueue] unexpected error for mail/${context.params.mailId}:`, e);
    }
  });

/**
 * يرسل إشعار FCM لجميع أجهزة المستخدم: الجوال (fcmToken) + الويب (fcmTokenWeb).
 *
 * - لا تُستدعى لأنواع المكالمات الحية (incoming_call / call_ended / missed_call /
 *   call_declined) — تلك تبقى مخصصة للجوال عبر مواضعها الحالية.
 * - ينظف التوكن الميت (registration-token-not-registered) بحذف الحقل.
 * - لا ترمي أبداً: فشل قناة لا يمنع القناة الأخرى؛ النتيجة ترجع للمستدعي.
 * - androidSound/apns: اختياريان — يمررهما sendMedicalRecordNotification للحفاظ
 *   على سلوك الصوت الحالي للإشعارات الطبية (android.notification.sound + apns.aps.sound).
 * @param {string} [webLink='/'] هدف نقر إشعار الويب (مسار نسبي على WEB_ORIGIN)
 *   — يُطبَّق على قناة الويب فقط عبر webpush.fcmOptions + data.link.
 * @param {string|null} [webTtl=null] TTL اختياري للرسائل الحساسة زمنياً
 *   (التذكيرات '600') — المتأخر يُهمل بدل أن يصل خاطئ التوقيت.
 * ملاحظة: لا تستدعِ verifyDatabaseConfig هنا — المستدعي (الدوال المحوّلة) يفعلها.
 *
 * @returns {{mobile: *, web: *}} حالة كل قناة:
 *   {ok:true,messageId} | 'no_token' | 'no_user' | 'dead_token_cleaned' | 'error'
 */
async function sendToUser(userId, {
  title,
  body,
  data = {},
  androidChannel = 'main_channel',
  androidSound = null,
  apns = null,
  // يسمح للمستدعي بتخطي قناة مُسوّاة مسبقاً (إعادة إرسال جزئية — N3) دون
  // إرسال مزدوج للقناة الناجحة. الافتراض: كلتا القناتين كالسلوك القديم.
  channels = { mobile: true, web: true },
  // هدف نقر إشعار الويب (مسار نسبي على WEB_ORIGIN). الافتراضي '/' يفتح/يركّز
  // التطبيق؛ يُطبَّق على قناة الويب فقط عبر webpush.fcmOptions + data.link.
  webLink = '/',
  // TTL اختياري للرسائل الحساسة زمنياً (التذكيرات '600') — المتأخر يُهمل.
  webTtl = null,
}) {
  let userDoc;
  try {
    userDoc = await db.collection('users').doc(userId).get();
  } catch (e) {
    console.error(`❌ [sendToUser] Failed to read user ${userId}:`, e);
    return { mobile: 'error', web: 'error' };
  }

  if (!userDoc.exists) {
    console.warn(`⚠️ [sendToUser] User not found: ${userId}`);
    return { mobile: 'no_user', web: 'no_user' };
  }

  const userData = userDoc.data();

  const sendToOne = async (tokenField) => {
    const token = userData[tokenField];
    if (!token) return 'no_token';

    const webLinkAbs = `${WEB_ORIGIN}${webLink}`;
    const isWeb = tokenField === 'fcmTokenWeb';

    // إعدادات APNs افتراضية لضمان ظهور إشعارات iOS مع صوت حتى لو لم يمررها المستدعي
    const defaultApns = {
      payload: {
        aps: {
          sound: 'default',
          'mutable-content': 1,
        },
      },
    };

    const message = isWeb
      ? {
          // قناة الويب (PWA): data-only دائماً لتجنب الإشعارات المكررة على Android Chrome
          // (وجود حقل notification يجعل firebase-messaging-compat يعرض إشعاراً تلقائياً
          // بجانب showNotification في firebase-messaging-sw.js) ولضمان إرجاع
          // showNotification Promise على iOS 16.4+ Web Push.
          token,
          data: Object.assign({}, data, {
            title: String(title || ''),
            body: String(body || ''),
            link: webLinkAbs,
          }),
          webpush: {
            headers: Object.assign(
              { URGENCY: 'high' },
              webTtl ? { TTL: String(webTtl) } : {}
            ),
            fcmOptions: { link: webLinkAbs },
          },
        }
      : {
          token,
          notification: { title, body },
          data,
          android: {
            priority: 'high',
            notification: {
              channelId: androidChannel,
              priority: 'max',
              ...(androidSound ? { sound: androidSound } : {}),
            },
          },
          apns: apns || defaultApns,
        };

    try {
      const response = await admin.messaging().send(message);
      return { ok: true, messageId: response };
    } catch (e) {
      const code = e && e.code;
      if (
        code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token'
      ) {
        try {
          // التنظيف النظيف: الطابع الزمني اليتيم بلا توكن يضلّل التشخيص
          // (شواهد 2026-09-26: fcmTokenWeb مفقود مع fcmTokenWebUpdatedAt حاضر)
          await userDoc.ref.update({
            [tokenField]: admin.firestore.FieldValue.delete(),
            [`${tokenField}UpdatedAt`]: admin.firestore.FieldValue.delete(),
          });
          console.warn(`🧹 [sendToUser] Cleaned dead ${tokenField} for user ${userId}`);
        } catch (cleanupErr) {
          console.error(`❌ [sendToUser] Failed to clean dead ${tokenField} for ${userId}:`, cleanupErr);
        }
        return 'dead_token_cleaned';
      }
      console.error(`❌ [sendToUser] Send failed for ${tokenField} of ${userId}:`, e);
      return 'error';
    }
  };

  const mobile = channels.mobile ? await sendToOne('fcmToken') : 'skipped';
  const web = channels.web ? await sendToOne('fcmTokenWeb') : 'skipped';
  // email إضافي بالعقد: المستدعون الحاليون يقرؤون mobile/web فقط؛ المسارات البريدية تقرؤه.
  return { mobile, web, email: userData.email || null };
}

/**
 * هل سلّمت القناة فعلاً؟ (no_token/dead_token_cleaned تعني "لا يوجد مستلم" لا "فشل")
 */
function isChannelDelivered(result) {
  return Boolean(result && typeof result === 'object' && result.ok === true);
}

/**
 * إرسال مكالمة إلى توكن الويب مع تنظيفه عند الموت.
 * يُسجل في call_logs بنفس النمط الكنسي لأحداث FCM (T037).
 * العقد: never throws — فشل مسار الويب لا يُسقط النداء الأصلي
 * (مواضع الاستدعاء مثل cancelCallInternal ليست محمية بـ try).
 */
async function sendWebCallMessage(uid, data, contextTag) {
  try {
    const snap = await db.collection('users').doc(uid).get();
    const webToken = snap.get('fcmTokenWeb');
    if (!webToken) {
      // تشخيص 2026-09-26: غياب التوكن كان صامتاً — بلا هذا السجل لا يمكن
      // تمييز «لا توكن» عن «لم يُحاول». التقييد بأنواع المكالمات الفعلية فقط:
      // مسارات مسح الرنين (call_ended/cancel_call) تتكرر لكل مكالمة وكتابة
      // call_logs لكل مستخدم جوال-فقط فيها ضجيج بلا قيمة تشخيصية
      if (data.type === 'incoming_call' || data.type === 'missed_call') {
        await logCallEvent({
          eventType: 'fcm_web_no_token',
          appointmentId: data.appointmentId,
          userId: uid,
          metadata: { contextTag },
        });
      }
      return false;
    }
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
  } catch (err) {
    console.warn('⚠️ sendWebCallMessage suppressed error:', err && err.message ? err.message : err);
    return false;
  }
}

/**
 * Cloud Function: إشعار فوري للطبيب عند حجز موعد
 */
async function sendDoctorAppointmentNotification(appointmentId, appointment) {
  try {
    verifyDatabaseConfig('sendDoctorAppointmentNotification');
    const doctorId = appointment.doctorId;

    // سلوك موجود قبل التحويل (لا يحذف): طبيب غير موجود ⇒ لا إشعار داخلي ولا إرسال إطلاقاً
    const doctorDoc = await db.collection('users').doc(doctorId).get();
    if (!doctorDoc.exists) {
      console.error(`❌ Doctor not found: ${doctorId}`);
      return;
    }

    const doctorData = doctorDoc.data() || {};
    const doctorTz = appointment.doctorTimezone || resolveUserTimezoneServer(doctorData);
    const formatted = formatAppointmentForTimezone(appointment, doctorTz);
    const formattedDate = formatted.dateStr;
    const formattedTimeSlot = formatted.timeSlotStr;

    const title = 'موعد جديد محجوز';
    const body = `قام المريض ${appointment.patientName || 'المريض'} بحجز موعد معك بتاريخ ${formattedDate} في الساعة ${formattedTimeSlot}`;

    // 1. Create In-App Notification in Firestore
    const notificationRef = db.collection('notifications').doc();
    await notificationRef.set({
      id: notificationRef.id,
      userId: doctorId,
      title: title,
      body: body,
      type: 'appointment',
      isRead: false,
      createdAt: new Date().toISOString(),
      data: {
        appointmentId: appointmentId,
      }
    });

    console.log(`✅ In-app notification created for doctor ${doctorId} in Firestore`);

    // 1.ب البريد الإلكتروني (قناة إضافية — best-effort، مستقلة عن نجاح push)
    // قراءة عبر .data() (النمط المنزلي — mock الاختبار لا يملك get(field))
    const doctorEmail = doctorData.email || null;
    if (doctorEmail) {
      const emailTpl = bookingConfirmationDoctorEmail({
        doctorName: `د. ${doctorData.fullName || 'الطبيب'}`,
        patientName: appointment.patientName,
        dateStr: formattedDate,
        timeSlot: formattedTimeSlot,
      });
      await enqueueEmail({
        to: doctorEmail,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'appointment_booked_doctor', userId: doctorId, appointmentId },
      });
    }

    // 2. FCM push لكل أجهزة الطبيب (جوال + ويب)
    const result = await sendToUser(doctorId, {
      title,
      body,
      data: {
        type: 'appointment_booked_doctor',
        appointmentId: appointmentId,
      },
    });

    const delivered = isChannelDelivered(result.mobile) || isChannelDelivered(result.web);
    if (!delivered && (result.mobile === 'no_token' && result.web === 'no_token')) {
      console.warn(`⚠️ FCM tokens missing for doctor: ${doctorId}`);
      await logNotificationEvent({
        appointmentId: appointmentId,
        userId: doctorId,
        eventType: 'appointment_booked_doctor',
        status: 'partial_success',
        errorMessage: 'FCM tokens missing, but in-app notification created',
      });
      return;
    }

    await logNotificationEvent({
      appointmentId: appointmentId,
      userId: doctorId,
      eventType: 'appointment_booked_doctor',
      status: delivered ? 'success' : 'partial_success',
      metadata: { sendToUser: result },
    });

    console.log(`✅ Immediate booking notification sent to doctor: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error in sendDoctorAppointmentNotification:', error);
  }
}

/**
 * Cloud Function: إشعار تأكيد حجز/دفع فوري للمريض (N4)
 * قرار المنتج 2026-09-20: الدفع الناجح = تأكيد الحجز فعلياً من جهة المريض.
 */
async function sendPatientBookingConfirmation(appointmentId, appointment) {
  // حارس إلزامي: كلا مساري الدفع المتأخر (fawaterkWebhook و
  // verifyAppointmentFawaterkPayment) قد يكتبان paymentStatus:'paid' على موعد
  // أُلغي لاحقاً («تثبيت الحقيقة المالية») دون إحيائه — لا تأكيد لموعد ملغى.
  if (!appointment || appointment.status === 'cancelled' || !appointment.patientId) {
    return;
  }

  try {
    verifyDatabaseConfig('sendPatientBookingConfirmation');
    const patientId = appointment.patientId;

    const patientTz = appointment.patientTimezone || 'Asia/Riyadh';
    const formatted = formatAppointmentForTimezone(appointment, patientTz);
    const formattedDate = formatted.dateStr;
    const formattedTimeSlot = formatted.timeSlotStr;

    const title = 'تم تأكيد حجزك ✅';
    const body = `استلمنا دفعة حجزك بنجاح — موعدك مع د. ${appointment.doctorName || 'الطبيب'} بتاريخ ${formattedDate} في الساعة ${formattedTimeSlot}`;

    // 1. Create In-App Notification in Firestore
    const notificationRef = db.collection('notifications').doc();
    await notificationRef.set({
      id: notificationRef.id,
      userId: patientId,
      title: title,
      body: body,
      type: 'appointment',
      isRead: false,
      createdAt: new Date().toISOString(),
      data: {
        appointmentId: appointmentId,
      },
    });

    console.log(`✅ In-app booking confirmation created for patient ${patientId} in Firestore`);

    // 2. FCM push لكل أجهزة المريض (جوال + ويب)
    const result = await sendToUser(patientId, {
      title,
      body,
      data: {
        type: 'appointment_booked_patient',
        appointmentId: appointmentId,
      },
    });

    const delivered = isChannelDelivered(result.mobile) || isChannelDelivered(result.web);
    await logNotificationEvent({
      appointmentId: appointmentId,
      userId: patientId,
      eventType: 'appointment_booked_patient',
      status: delivered ? 'success' : 'partial_success',
      metadata: { sendToUser: result },
    });

    // 3. البريد الإلكتروني (قناة إضافية — best-effort) من القيمة العائدة لـsendToUser
    if (result.email) {
      const emailTpl = bookingConfirmationPatientEmail({
        patientName: appointment.patientName || 'المريض',
        doctorName: `د. ${appointment.doctorName || 'الطبيب'}`,
        dateStr: formattedDate,
        timeSlot: formattedTimeSlot,
      });
      await enqueueEmail({
        to: result.email,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'appointment_booked_patient', userId: patientId, appointmentId },
      });
    }

    console.log(`✅ Booking confirmation sent to patient: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error in sendPatientBookingConfirmation:', error);
  }
}

/**
 * هل انتقل الموعد فعلاً؟ اللحظة الفعلية أو نص الوقت تغيّرا.
 * لا نقارن appointmentDate متى وجدت اللحظة الموثوقة: نوعه/تمثيله يختلف بين كاتب الخادم
 * Timestamp وكاتب العميل النصي فتختلف المقارنة دائماً بعد توحيد التخزين، ويطلق كل
 * إلغاء/إكمال إشعار "تم تأجيل" زائفاً. للمستندات القديمة بلا appointmentTimestamp
 * نسقط إلى appointmentDate (سلوك المقارنة القديم).
 */
function appointmentRescheduleDetected(before, after) {
  const toMillis = (v) => (v && typeof v.toMillis === 'function')
    ? v.toMillis()
    : (v ? new Date(v).getTime() : null);
  const momentOf = (doc) => (doc.appointmentTimestamp != null ? doc.appointmentTimestamp : doc.appointmentDate);
  const tsChanged = toMillis(momentOf(before)) !== toMillis(momentOf(after));
  return tsChanged || before.timeSlot !== after.timeSlot;
}

/**
 * Cloud Function: إشعار فوري للطبيب عند تأجيل موعد
 */
async function sendDoctorRescheduleNotification(appointmentId, appointment) {
  try {
    verifyDatabaseConfig('sendDoctorRescheduleNotification');
    const doctorId = appointment.doctorId;

    const doctorTz = appointment.doctorTimezone || 'Asia/Riyadh';
    const formatted = formatAppointmentForTimezone(appointment, doctorTz);
    const formattedDate = formatted.dateStr;
    const formattedTimeSlot = formatted.timeSlotStr;

    const title = 'تم تأجيل موعد';
    const body = `قام المريض ${appointment.patientName || 'المريض'} بتأجيل موعدك إلى تاريخ ${formattedDate} في الساعة ${formattedTimeSlot}`;

    const result = await sendToUser(doctorId, {
      title,
      body,
      data: {
        type: 'appointment_rescheduled',
        appointmentId: appointmentId,
      },
    });

    const delivered = isChannelDelivered(result.mobile) || isChannelDelivered(result.web);
    await logNotificationEvent({
      appointmentId: appointmentId,
      userId: doctorId,
      eventType: 'appointment_rescheduled',
      status: delivered ? 'success' : 'partial_success',
      errorMessage: delivered ? null : `mobile=${result.mobile}, web=${result.web}`,
      metadata: { sendToUser: result },
    });

    console.log(`✅ Reschedule notification sent to doctor: ${JSON.stringify(result)}`);
  } catch (error) {
    console.error('❌ Error in sendDoctorRescheduleNotification:', error);
  }
}

exports.onAppointmentCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('appointments/{appointmentId}')
  .onCreate(async (snap, context) => {
    const appointmentId = context.params.appointmentId;
    const appointment = snap.data();

    // We only notify the doctor if the appointment is created directly as paid (e.g. fee = 0).
    // If it is created as unpaid, onAppointmentUpdated will handle it when payment succeeds.
    if (appointment.paymentStatus !== 'paid') {
      console.log(`📅 Appointment ${appointmentId} created as ${appointment.paymentStatus}. Not notifying doctor yet.`);
      return;
    }

    safeLog('📅 Appointment created as paid & confirmed', appointmentId);
    await sendDoctorAppointmentNotification(appointmentId, appointment);
    await sendPatientBookingConfirmation(appointmentId, appointment);
  });

exports.onAppointmentUpdated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('appointments/{appointmentId}')
  .onUpdate(async (change, context) => {
    const appointmentId = context.params.appointmentId;
    const before = change.before.data();
    const after = change.after.data();

    // 1. Payment status changed to paid
    if (before.paymentStatus !== 'paid' && after.paymentStatus === 'paid') {
      safeLog('📅 Appointment payment completed. Notifying doctor.', appointmentId);
      await sendDoctorAppointmentNotification(appointmentId, after);
      await sendPatientBookingConfirmation(appointmentId, after);
      return;
    }

    // 2. Rescheduled = اللحظة الفعلية أو نص الوقت تغيّر.
    // (لا نقارن appointmentDate: نوعه/تمثيله يختلف بين كاتب الخادم Timestamp وكاتب العميل النصي
    //  فتختلف المقارنة دائماً بعد توحيد التخزين، فيطلق كل إلغاء/إكمال إشعار "تم تأجيل" زائفاً)
    if (appointmentRescheduleDetected(before, after)) {
      if (after.paymentStatus === 'paid') {
        safeLog('📅 Appointment rescheduled. Notifying doctor.', appointmentId);
        await sendDoctorRescheduleNotification(appointmentId, after);
      }
    }
  });

/**
 * نافذة زمنية للتذكير: 28–36 دقيقة من الآن (تداخل 3 دقائق بين تشغيلين متتاليين
 * كل 5 دقائق) — يحمل تأخير pubsub حتى ±3 دقائق بلا فقدان أي موعد (N7).
 */
function computeReminderWindow(now = new Date()) {
  return {
    start: new Date(now.getTime() + 28 * 60000),
    end: new Date(now.getTime() + 36 * 60000),
  };
}

/**
 * Cloud Function: تذكير بالمواعيد (كل 5 دقائق)
 */
exports.checkAppointmentReminders = functions
  .region('europe-west1')
  .pubsub.schedule('every 5 minutes')
  .onRun(async (context) => {
    console.log('⏰ Running checkAppointmentReminders scheduler...');

    try {
      verifyDatabaseConfig('checkAppointmentReminders');

      const { start: startTime, end: endTime } = computeReminderWindow(new Date());

      const appointmentsSnapshot = await db.collection('appointments')
        .where('status', 'in', ['confirmed', 'scheduled', 'pending'])
        .where('appointmentTimestamp', '>=', admin.firestore.Timestamp.fromDate(startTime))
        .where('appointmentTimestamp', '<=', admin.firestore.Timestamp.fromDate(endTime))
        .get();

      console.log(`🔍 Found ${appointmentsSnapshot.size} appointments in the 30-min window`);

      const tasks = [];
      appointmentsSnapshot.forEach(doc => {
        tasks.push(handleAppointmentReminder(doc));
      });

      await Promise.all(tasks);
      console.log('✅ Appointment reminders processing complete');

    } catch (error) {
      console.error('❌ Error in checkAppointmentReminders:', error);
    }
  });


exports.cleanupStuckActiveCalls = functions
  .region('europe-west1')
  .pubsub.schedule('every 15 minutes')
  .onRun(async () => {
    try {
      const res = await cleanupStuckActiveCallsInternal();
      console.log(`🧹 cleanupStuckActiveCalls completed. Cleaned: ${res.cleaned}`);
      return res;
    } catch (err) {
      console.error('❌ Error in cleanupStuckActiveCalls:', err);
      return { cleaned: 0, error: err.message };
    }
  });

exports.cleanupStuckActiveCallsForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();
    const now = data?.now ? new Date(data.now) : new Date();
    return cleanupStuckActiveCallsInternal(now);
  });

exports.autoCompleteExpiredConfirmations = functions
  .region('europe-west1')
  .pubsub.schedule('every 30 minutes')
  .onRun(async () => {
    console.log('⏰ Running autoCompleteExpiredConfirmations scheduler...');

    try {
      const result = await autoCompleteExpiredConfirmationsInternal(new Date());
      console.log(
        `✅ autoCompleteExpiredConfirmations complete. Processed: ${result.processed}`
      );
      return result;
    } catch (error) {
      console.error('❌ Error in autoCompleteExpiredConfirmations:', error);
      return { processed: 0, error: error.message };
    }
  });

exports.runAutoCompleteExpiredConfirmationsForTest = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    assertEmulatorOnlyTestHook();

    const nowValue = data?.now;
    const now = nowValue ? new Date(nowValue) : new Date();
    if (Number.isNaN(now.getTime())) {
      throw new functions.https.HttpsError('invalid-argument', 'Invalid now timestamp');
    }

    return autoCompleteExpiredConfirmationsInternal(now);
  });

exports.startAgoraCallForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const { appointmentId, doctorId } = data || {};
    if (!appointmentId || !doctorId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId and doctorId are required');
    }

    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentDoc = await appointmentRef.get();
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();
    const channelName = `appointment_${appointmentId}_${Date.now()}`;
    const doctorUid = Math.floor(Math.random() * 1000000) + 1;
    const patientUid = Math.floor(Math.random() * 1000000) + 1000001;
    const doctorToken = generateAgoraToken(channelName, doctorUid, 'publisher', 7200);
    const patientToken = generateAgoraToken(channelName, patientUid, 'publisher', 7200);

    await appointmentRef.update({
      agoraChannelName: channelName,
      agoraToken: patientToken,
      agoraUid: patientUid,
      doctorAgoraToken: doctorToken,
      doctorAgoraUid: doctorUid,
      meetingProvider: 'agora',
      callSessionId: channelName,
      callStartedAt: admin.firestore.FieldValue.serverTimestamp(),
      callEndedAt: admin.firestore.FieldValue.delete(),
      declinedAt: admin.firestore.FieldValue.delete(),
      callStatus: 'ringing',
      status: 'calling',
      callSessionActive: true,
    });

    return {
      success: true,
      channelName,
      agoraChannelName: channelName,
      agoraToken: doctorToken,
      agoraUid: doctorUid,
      appointmentId,
      callerName: appointment.doctorName,
      patientId: appointment.patientId,
    };
  });

exports.markCallInProgressForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const { appointmentId } = data || {};
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
    }

    await db.collection('appointments').doc(appointmentId).update({
      status: 'in_progress',
      callSessionActive: true,
    });

    return { success: true, status: 'in_progress' };
  });

exports.endAgoraCallForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const { appointmentId } = data || {};
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
    }

    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentDoc = await appointmentRef.get();
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();
    const updateData = {
      callEndedAt: admin.firestore.FieldValue.serverTimestamp(),
      callStatus: 'ended',
      callSessionActive: false,
    };

    if (
      (appointment.status === 'calling' || appointment.status === 'missed') &&
      appointment.callStatus !== 'joining' &&
      appointment.callStatus !== 'patient_answered'
    ) {
      updateData.status = 'missed';
    } else {
      updateData.status = 'ended_pending_confirmation';
      updateData.confirmationDeadlineAt = admin.firestore.Timestamp.fromMillis(
        Date.now() + 24 * 60 * 60 * 1000
      );
    }

    await appointmentRef.update(updateData);
    return { success: true, status: updateData.status };
  });

exports.confirmAppointmentCompletionForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const doctorId = data?.doctorId;
    return confirmAppointmentCompletionInternal(data, {
      auth: doctorId ? { uid: doctorId } : null,
    });
  });

exports.handleCallDeclinedForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const patientId = data?.patientId;
    if (!patientId) {
      throw new functions.https.HttpsError('invalid-argument', 'patientId is required');
    }

    return handleCallDeclinedInternal(data, {
      auth: { uid: patientId },
    });
  });

exports.cancelCallForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const doctorId = data?.doctorId;
    if (!doctorId) {
      throw new functions.https.HttpsError('invalid-argument', 'doctorId is required');
    }

    return cancelCallInternal(data, {
      auth: { uid: doctorId },
    });
  });

exports.completeAppointmentForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const doctorId = data?.doctorId;
    if (!doctorId) {
      throw new functions.https.HttpsError('invalid-argument', 'doctorId is required');
    }

    return confirmAppointmentCompletionInternal(
      { ...data, completed: true },
      { auth: { uid: doctorId } },
    );
  });

exports.handleMissedCallForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const patientId = data?.patientId;
    if (!patientId) {
      throw new functions.https.HttpsError('invalid-argument', 'patientId is required');
    }

    const appointmentId = data?.appointmentId;
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
    }

    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentDoc = await appointmentRef.get();
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();

    const currentCallStatus = appointment.callStatus;
    const currentAppointmentStatus = appointment.status;
    const isAlreadyTerminal =
      currentAppointmentStatus === 'completed' ||
      currentAppointmentStatus === 'not_completed' ||
      currentAppointmentStatus === 'cancelled' ||
      currentCallStatus === 'ended' ||
      currentCallStatus === 'declined';

    if (currentAppointmentStatus === 'missed') {
      return { success: true, message: 'تم تسجيل المكالمة الفائتة مسبقاً' };
    }

    if (isAlreadyTerminal) {
      return { success: true, message: 'تم تجاهل تسجيل المكالمة الفائتة' };
    }

    await appointmentRef.update({
      status: 'missed',
      callStatus: 'missed',
      callSessionActive: true,
      missedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { success: true, status: 'missed' };
  });

exports.patientJoinCallForTest = functions
  .region('europe-west1')
  .https.onCall(async (data) => {
    assertEmulatorOnlyTestHook();

    const patientId = data?.patientId;
    if (!patientId) {
      throw new functions.https.HttpsError('invalid-argument', 'patientId is required');
    }

    const appointmentId = data?.appointmentId;
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'appointmentId is required');
    }

    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentDoc = await appointmentRef.get();
    if (!appointmentDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الموعد غير موجود');
    }

    const appointment = appointmentDoc.data();
    if (appointment.patientId !== patientId) {
      throw new functions.https.HttpsError('permission-denied', 'You are not authorized to join this meeting');
    }

    if (!appointment.callSessionId || appointment.callSessionActive === false) {
      throw new functions.https.HttpsError('failed-precondition', 'This meeting is no longer available');
    }

    const patientUid = Math.floor(Math.random() * 1000000) + 1000001;
    const agoraToken = generateAgoraToken(
      appointment.callSessionId,
      patientUid,
      'publisher',
      3600,
    );

    await appointmentRef.update({
      status: 'in_progress',
      callSessionActive: true,
    });

    return {
      success: true,
      agoraToken,
      channelName: appointment.callSessionId,
      agoraChannelName: appointment.callSessionId,
      uid: patientUid,
    };
  });

/**
 * يرسل تذكير قناة-لكل-قناة لطرف واحد (طبيب أو مريض) مع كتابة ذرية (batch)
 * لأعلام القنوات المُسوّاة حديثاً + مرآة الإشعار الداخلي عند تسوية القناتين معاً (N3).
 */
async function sendReminderChannelTask({
  appointmentId,
  doc,
  appointment,
  userId,
  mobileFlag,
  webFlag,
  legacyFlag,
  emailFlag,
  emailContent,
  body,
  eventType,
}) {
  // alias توافق: علم قديم مزدوج = القناتان مُسوّاتان معاً — لا بريد بأثر رجعي
  if (appointment[legacyFlag] === true) return;

  const mobileSettled = appointment[mobileFlag] === true;
  const webSettled = appointment[webFlag] === true;
  const emailQueued = appointment[emailFlag] === true;
  if (mobileSettled && webSettled && emailQueued) return;

  try {
    const result = await sendToUser(userId, {
      title: 'تذكير بالموعد',
      body,
      data: {
        type: eventType,
        appointmentId: appointmentId,
      },
      channels: { mobile: !mobileSettled, web: !webSettled },
      webTtl: '600',
    });

    const mobileNowSettled = mobileSettled || result.mobile !== 'error';
    const webNowSettled = webSettled || result.web !== 'error';
    // يُسوّى بمجرد نجاح قراءة مستند المستخدم (email حاضر ولو null — بلا عنوان = قناة مُسوّاة-متخطاة).
    // مسارا error/no_user لا يحملان المفتاح ⇒ تبقى غير مُسوّاة ويُعاد التقييم في التشغيل التالي.
    const emailNowSettled = emailQueued || result.email !== undefined;

    const flagUpdate = {};
    if (!mobileSettled && mobileNowSettled) flagUpdate[mobileFlag] = true;
    if (!webSettled && webNowSettled) flagUpdate[webFlag] = true;
    // يُضبط حتى بلا بريد (قناة «مُسوّاة-متخطاة») حتى لا يُعاد التقييم كل 5 دقائق
    if (!emailQueued && emailNowSettled) flagUpdate[emailFlag] = true;

    const batch = db.batch();
    let hasOps = false;
    if (Object.keys(flagUpdate).length > 0) {
      batch.update(doc.ref, flagUpdate);
      hasOps = true;
    }
    // المرآة فقط عند تسوية جديدة هذه الدورة — يستعيد ضمانة N3 عند إعادة الدخول
    // (سقوط بين sendToUser والcommit أو أي مسار يعيد الزيارة بلا أعلام محفوظة)
    if (!(mobileSettled && webSettled) && mobileNowSettled && webNowSettled) {
      const mirrorRef = db.collection('notifications').doc();
      batch.set(mirrorRef, {
        id: mirrorRef.id,
        userId,
        title: 'تذكير بالموعد',
        body,
        type: eventType,
        isRead: false,
        createdAt: new Date().toISOString(),
        data: { appointmentId },
      });
      hasOps = true;
    }
    // مستند mail داخل نفس الذرية ⇒ لا بريد مكرر ولا مفقود مع العلم (مواصفة §8).
    // معرّف حتمي `${appointmentId}_${eventType}`: حتى لو سقطت الدالة بين sendToUser
    // والcommit ثم أعاد التشغيل الكتابة، onCreate لا يُطلق لمستند قائم ⇒ لا إرسال مزدوج.
    if (!emailQueued && result.email) {
      batch.set(db.collection('mail').doc(`${appointmentId}_${eventType}`), buildMailDocument({
        to: result.email,
        subject: emailContent.subject,
        html: emailContent.html,
        meta: { eventType, userId, appointmentId },
      }));
      hasOps = true;
    }
    if (hasOps) {
      await batch.commit();
    }

    await logNotificationEvent({
      appointmentId,
      userId,
      eventType,
      status: isChannelDelivered(result.mobile) || isChannelDelivered(result.web) ? 'success' : 'partial_success',
      metadata: { sendToUser: result },
    });
  } catch (e) {
    console.error(`❌ Error sending reminder (${eventType}) for ${appointmentId}:`, e);
  }
}

/**
 * مساعد للتعامل مع تذكير موعد محدد
 */
async function handleAppointmentReminder(doc) {
  const appointmentId = doc.id;
  const appointment = doc.data();

  // N2: pending بلا دفع = حجز لم يُكمل — لا تذكير له
  if (appointment.status === 'pending' && appointment.paymentStatus !== 'paid') return;

  // N7: دقائق ديناميكية من appointmentTimestamp، سقوط آمن إلى 30 للمستندات القديمة/الناقصة
  let minutesLeft = 30;
  const ts = appointment.appointmentTimestamp;
  if (ts) {
    try {
      const apptDate = typeof ts.toDate === 'function' ? ts.toDate() : new Date(ts);
      const diffMinutes = (apptDate.getTime() - Date.now()) / 60000;
      if (Number.isFinite(diffMinutes)) {
        minutesLeft = Math.max(1, Math.round(diffMinutes));
      }
    } catch (e) {
      minutesLeft = 30;
    }
  }

  // formattedDate للبريد (نفس النمط المنزلي DD/MM/YYYY) — بتوقيت الرياض
  const formattedDate = riyadhDateLabel(appointment);

  const doctorEmailContent = reminderDoctorEmail({
    doctorName: appointment.doctorName ? `د. ${appointment.doctorName}` : 'الطبيب',
    patientName: appointment.patientName,
    dateStr: formattedDate,
    timeSlot: appointment.timeSlot,
    minutesLeft,
  });
  const patientEmailContent = reminderPatientEmail({
    patientName: appointment.patientName,
    doctorName: appointment.doctorName ? `د. ${appointment.doctorName}` : 'طبيبك',
    dateStr: formattedDate,
    timeSlot: appointment.timeSlot,
    minutesLeft,
  });

  const doctorTask = sendReminderChannelTask({
    appointmentId,
    doc,
    appointment,
    userId: appointment.doctorId,
    mobileFlag: 'doctorReminderSentMobile',
    webFlag: 'doctorReminderSentWeb',
    legacyFlag: 'doctorReminderSent',
    emailFlag: 'doctorReminderEmailQueued',
    emailContent: doctorEmailContent,
    body: `لديك موعد مع ${appointment.patientName} بعد ${minutesLeft} دقيقة`,
    eventType: 'appointment_reminder_doctor',
  });

  const patientTask = sendReminderChannelTask({
    appointmentId,
    doc,
    appointment,
    userId: appointment.patientId,
    mobileFlag: 'patientReminderSentMobile',
    webFlag: 'patientReminderSentWeb',
    legacyFlag: 'patientReminderSent',
    emailFlag: 'patientReminderEmailQueued',
    emailContent: patientEmailContent,
    // هذا هو بديل التذكيرات المحلية لمريض الويب (PWA) — يصل عبر fcmTokenWeb
    body: `موعدك مع د. ${appointment.doctorName} بعد ${minutesLeft} دقيقة`,
    eventType: 'appointment_reminder_patient',
  });

  await Promise.all([doctorTask, patientTask]);
}

/**
 * Parses appointment date and time slot strings into a Date object normalized to Riyadh timezone (UTC+3).
 * Format: dateStr: "YYYY-MM-DD...", timeSlotStr: "11:00 AM", "02:30 م", etc.
 */
function parseRiyadhDateTime(dateStr, timeSlotStr, timezone = 'Asia/Riyadh') {
  const year = dateStr.substring(0, 4);
  const month = dateStr.substring(5, 7);
  const day = dateStr.substring(8, 10);

  let hour = 0;
  let minute = 0;

  const cleanSlot = timeSlotStr.trim();
  const match = cleanSlot.match(/^(\d{1,2}):(\d{2})\s*([أإاآمصرPMpmAMam]{1,4})?$/);

  if (match) {
    hour = parseInt(match[1], 10);
    minute = parseInt(match[2], 10);
    const period = match[3] ? match[3].trim() : '';

    if ((period === 'م' || period === 'PM' || period === 'pm' || period === 'Pm') && hour !== 12) {
      hour += 12;
    }
    if ((period === 'ص' || period === 'AM' || period === 'am' || period === 'Am') && hour === 12) {
      hour = 0;
    }
  } else {
    const parts = cleanSlot.split(/\s+/);
    if (parts.length === 2) {
      const timeParts = parts[0].split(':');
      hour = parseInt(timeParts[0], 10);
      minute = parseInt(timeParts[1], 10);
      const period = parts[1].trim();

      if ((period === 'م' || period === 'PM' || period === 'pm' || period === 'Pm') && hour !== 12) {
        hour += 12;
      }
      if ((period === 'ص' || period === 'AM' || period === 'am' || period === 'Am') && hour === 12) {
        hour = 0;
      }
    } else {
      const timeParts = cleanSlot.split(':');
      hour = parseInt(timeParts[0], 10);
      minute = parseInt(timeParts[1], 10);
    }
  }

  const hh = String(hour).padStart(2, '0');
  const mm = String(minute).padStart(2, '0');

  // حساب الإزاحة الزمنية بدقة لأي منطقة زمنية IANA (الافتراضي Asia/Riyadh)
  const targetTz = (typeof timezone === 'string' && timezone.trim()) ? timezone.trim() : 'Asia/Riyadh';
  const approxUtc = new Date(Date.UTC(parseInt(year, 10), parseInt(month, 10) - 1, parseInt(day, 10), hour, minute));
  let offsetMinutes = targetTz === 'Africa/Cairo' ? 120 : 180;
  try {
    const parts = new Intl.DateTimeFormat('en-US', {
      timeZone: targetTz,
      timeZoneName: 'longOffset',
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
      hour12: false
    }).formatToParts(approxUtc);
    const tzPart = parts.find(p => p.type === 'timeZoneName');
    if (tzPart) {
      if (tzPart.value === 'GMT' || tzPart.value === 'UTC') {
        offsetMinutes = 0;
      } else {
        const m = tzPart.value.match(/GMT([+-])(\d{2}):(\d{2})/);
        if (m) {
          const sign = m[1] === '+' ? 1 : -1;
          offsetMinutes = sign * (parseInt(m[2], 10) * 60 + parseInt(m[3], 10));
        }
      }
    }
  } catch (_) {
    offsetMinutes = targetTz === 'Africa/Cairo' ? 120 : 180;
  }

  const exactUtcMs = Date.UTC(parseInt(year, 10), parseInt(month, 10) - 1, parseInt(day, 10), hour, minute) - offsetMinutes * 60000;
  return new Date(exactUtcMs);
}

/**
 * Resolves a user's IANA timezone from their Firestore document or phone prefix.
 */
function resolveUserTimezoneServer(userData, fallbackTz = 'Asia/Riyadh') {
  if (userData && typeof userData.timezone === 'string' && userData.timezone.trim()) {
    return userData.timezone.trim();
  }
  const phone = String((userData && userData.phoneNumber) || '').replace(/\s+/g, '');
  if (phone.startsWith('+20') || phone.startsWith('0020')) return 'Africa/Cairo';
  if (phone.startsWith('+966') || phone.startsWith('00966')) return 'Asia/Riyadh';
  if (phone.startsWith('+971') || phone.startsWith('00971')) return 'Asia/Dubai';
  return fallbackTz;
}

/**
 * منتصف ليل الرياض (كـ Date) لتاريخ الرياض التقويمي للحظة معطاة.
 * يُشتق من اللحظة المحلَّلة الموثوقة (parseRiyadhDateTime) لا من نص العميل غير الموثوق
 * (كان العميل يرسل وقت-اليوم فيفسَّر UTC على الخادم فينزاح تاريخ العرض يوماً — بلاغ 30/9/2026).
 */
function riyadhMidnightDate(instant) {
  const shifted = new Date(instant.getTime() + 3 * 60 * 60 * 1000);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const d = String(shifted.getUTCDate()).padStart(2, '0');
  return new Date(`${y}-${m}-${d}T00:00:00.000+03:00`);
}

/**
 * تاريخ الرياض DD/M/YYYY من اللحظة الموثوقة (appointmentTimestamp ثم appointmentDate بديلاً).
 * كانت الكتل تستخدم getDate() بتوقيت الخادم UTC فتطبع يوماً مجاوراً حول منتصف الليل.
 * النص بلا منطقة زمنية يُقرأ بمكوناته الحرفية — مطابق لقراءة parseRiyadhDate في العميل.
 */
function riyadhDateLabel(appointment) {
  const src = appointment.appointmentTimestamp || appointment.appointmentDate;
  if (!src) return '';
  try {
    if (typeof src.toDate === 'function') {
      const shifted = new Date(src.toDate().getTime() + 3 * 60 * 60 * 1000);
      return `${shifted.getUTCDate()}/${shifted.getUTCMonth() + 1}/${shifted.getUTCFullYear()}`;
    }
    const s = String(src);
    let datePart = s.substring(0, 10);
    if (/Z|\+/.test(s)) {
      const shifted = new Date(new Date(s).getTime() + 3 * 60 * 60 * 1000);
      datePart = `${shifted.getUTCFullYear()}-${String(shifted.getUTCMonth() + 1).padStart(2, '0')}-${String(shifted.getUTCDate()).padStart(2, '0')}`;
    }
    const parts = datePart.split('-').map((x) => parseInt(x, 10));
    if (parts.length !== 3 || parts.some((n) => !Number.isFinite(n) || n <= 0)) return '';
    return `${parts[2]}/${parts[1]}/${parts[0]}`;
  } catch (e) {
    return '';
  }
}

/**
 * Formats an appointment's authoritative UTC timestamp (falling back to riyadhDateLabel/timeSlot)
 * into localized DD/M/YYYY date and 12-hour Arabic time slot strings for a specific recipient timezone.
 */
function formatAppointmentForTimezone(appointment, targetTimezone = 'Asia/Riyadh') {
  const tzName = (typeof targetTimezone === 'string' && targetTimezone.trim())
    ? targetTimezone.trim()
    : 'Asia/Riyadh';
  const ts = appointment && appointment.appointmentTimestamp;
  let instant = null;
  if (ts && typeof ts.toDate === 'function') {
    instant = ts.toDate();
  } else if (ts instanceof Date && !isNaN(ts.getTime())) {
    instant = ts;
  } else if (typeof ts === 'number' && Number.isFinite(ts) && ts > 0) {
    instant = new Date(ts);
  }

  if (!instant) {
    return {
      dateStr: riyadhDateLabel(appointment),
      timeSlotStr: (appointment && appointment.timeSlot) || '',
    };
  }

  try {
    const parts = new Intl.DateTimeFormat('en-US', {
      timeZone: tzName,
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: '2-digit',
      hour12: false,
    }).formatToParts(instant);
    const getPart = (type) => {
      const p = parts.find((x) => x.type === type);
      return p ? parseInt(p.value, 10) : 0;
    };
    const year = getPart('year');
    const month = getPart('month');
    const day = getPart('day');
    let hour = getPart('hour');
    if (hour === 24) hour = 0;
    const minute = getPart('minute');

    const period = hour >= 12 ? 'م' : 'ص';
    const hour12 = hour > 12 ? hour - 12 : (hour === 0 ? 12 : hour);
    const hh = String(hour12).padStart(2, '0');
    const mm = String(minute).padStart(2, '0');

    return {
      dateStr: `${day}/${month}/${year}`,
      timeSlotStr: `${hh}:${mm} ${period}`,
    };
  } catch (_) {
    return {
      dateStr: riyadhDateLabel(appointment),
      timeSlotStr: (appointment && appointment.timeSlot) || '',
    };
  }
}

/**
 * Format Authorization header safely, preventing double 'Bearer Bearer' prefixes.
 */
function getFawaterakAuthHeader(apiKey) {
  if (!apiKey) return '';
  const trimmed = apiKey.trim();
  return trimmed.startsWith('Bearer ') ? trimmed : `Bearer ${trimmed}`;
}

/**
 * Callable Cloud Function: initiateFawaterkPayment
 * Region: europe-west1
 * Performs slot validation, locks the slot temporarily for 15 minutes, and requests a Fawaterak invoice payment link.
 */
exports.initiateFawaterkPayment = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('permission-denied', 'المستخدم غير مصرح له');
    }
    const patientId = context.auth.uid;

    const { doctorId, date, timeSlot, fee: clientFee, isVideoConsultation, notes } = data;
    if (!doctorId || !date || !timeSlot) {
      throw new functions.https.HttpsError('invalid-argument', 'المعاملات المطلوبة ناقصة (doctorId, date, timeSlot)');
    }

    const [patientDoc, doctorDoc] = await Promise.all([
      db.collection('users').doc(patientId).get(),
      db.collection('users').doc(doctorId).get()
    ]);

    if (!patientDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'المريض غير موجود');
    }
    if (!doctorDoc.exists) {
      throw new functions.https.HttpsError('not-found', 'الطبيب غير موجود');
    }

    const patientData = patientDoc.data();
    const doctorData = doctorDoc.data();

    // Check dynamic payment gateway settings (Reviewer mode / Kill-switch)
    // فحص إعدادات بوابات الدفع الديناميكية (وضع مراجع أبل ستور ومفتاح الإيقاف العام)
    const paymentSettingsDoc = await db.collection('system_config').doc('payment_settings').get();
    const paymentSettings = paymentSettingsDoc.exists ? paymentSettingsDoc.data() : {};
    const isGlobalPaymentEnabled = paymentSettings.enable_payment_gateway !== false;
    const isIosPaymentEnabled = paymentSettings.ios_payment_enabled === true;
    const isAndroidPaymentEnabled = paymentSettings.android_payment_enabled !== false;

    const clientPlatform = (data.platform || '').toString().toLowerCase();
    const isBypassedForPlatform = !isGlobalPaymentEnabled ||
        (clientPlatform === 'ios' && !isIosPaymentEnabled) ||
        (clientPlatform === 'android' && !isAndroidPaymentEnabled);

    // Resolving consultation fee from the doctor's document (single source of truth).
    // We do NOT trust client-supplied fee values to prevent unauthorized price overrides.
    // تحديد قيمة رسوم الاستشارة من وثيقة الطبيب (المصدر الوحيد للحقيقة).
    let fee = 0;
    if (!isBypassedForPlatform) {
      fee = typeof doctorData.consultationFee === 'number'
        ? doctorData.consultationFee
        : (parseFloat(doctorData.consultationFee) || 0);
    }
    // العملة من مستند الطبيب ثم الإعداد العام ثم SAR — لا نثق بعملة العميل
    // (كان يُستنتج من مقدمة رقم الهاتف فيظهر جنيه مصري لأطباء اختبار مصريين).
    const currency = doctorData.currency || paymentSettings.currency || 'SAR';

    const patientName = patientData.fullName || 'مريض';
    const patientPhone = patientData.phoneNumber || 'غير متوفر';
    const doctorName = doctorData.fullName || 'طبيب';

    let specialization = 'عام';
    if (doctorData.specializations && Array.isArray(doctorData.specializations) && doctorData.specializations.length > 0) {
      specialization = doctorData.specializations[0];
    }

    const clientTimezone = (typeof data.timezone === 'string' && data.timezone.trim()) ? data.timezone.trim() : null;
    const patientTimezone = clientTimezone || resolveUserTimezoneServer(patientData);
    const doctorTimezone = resolveUserTimezoneServer(doctorData);

    let appointmentTimestamp;
    const rawTimestampMs = Number(data.appointmentTimestampMs);
    if (Number.isFinite(rawTimestampMs) && rawTimestampMs > 0) {
      appointmentTimestamp = new Date(rawTimestampMs);
    } else {
      try {
        appointmentTimestamp = parseRiyadhDateTime(date, timeSlot, patientTimezone);
      } catch (e) {
        throw new functions.https.HttpsError('invalid-argument', 'تنسيق التاريخ أو الوقت غير صالح');
      }
    }

    const now = new Date();
    if (appointmentTimestamp.getTime() < now.getTime() - 5 * 60 * 1000) {
      throw new functions.https.HttpsError('failed-precondition', 'لا يمكن حجز موعد في وقت سابق');
    }

    const slotId = `${doctorId}_${appointmentTimestamp.getTime()}`;
    const slotRef = db.collection('appointment_slots').doc(slotId);

    const patientSlotId = `patient_${patientId}_${appointmentTimestamp.getTime()}`;
    const patientSlotRef = db.collection('appointment_slots').doc(patientSlotId);

    const appointmentRef = db.collection('appointments').doc();
    const appointmentId = appointmentRef.id;

    await db.runTransaction(async (transaction) => {
      // فحص تعارض خادمي مع المواعيد الفعلية (كان الاعتماد على أقفال السلوتس فقط:
      // سلوت تحرر بتأجيل مريض كان يمكن حجزه مزدوجاً عبر مسار الدفع).
      // pending غير المدفوع لا يعيق — قفله المؤقت بـ expiresAt يُقرأ في نفس المعاملة.
      const ACTIVE_STATUSES = ['confirmed', 'scheduled', 'calling', 'in_progress', 'ended_pending_confirmation'];
      const conflictCheck = (field, value) =>
        transaction.get(
          db.collection('appointments')
            .where(field, '==', value)
            .where('appointmentTimestamp', '==', admin.firestore.Timestamp.fromDate(appointmentTimestamp))
        ).then((snap) => snap.docs.some((doc) => {
          const d = doc.data();
          return ACTIVE_STATUSES.includes(d.status) || (d.status === 'pending' && d.paymentStatus === 'paid');
        }));
      const [doctorBusy, patientBusy] = await Promise.all([
        conflictCheck('doctorId', doctorId),
        conflictCheck('patientId', patientId),
      ]);
      if (doctorBusy) {
        throw new functions.https.HttpsError('already-exists', 'هذا الموعد محجوز بالفعل للطبيب');
      }
      if (patientBusy) {
        throw new functions.https.HttpsError('already-exists', 'لديك موعد آخر محجوز بالفعل في نفس هذا الوقت');
      }

      const slotDoc = await transaction.get(slotRef);
      if (slotDoc.exists) {
        const slotData = slotDoc.data();
        if (!slotData.expiresAt) {
          throw new functions.https.HttpsError('already-exists', 'هذا الموعد محجوز بالفعل للطبيب');
        }
        const expiresAt = slotData.expiresAt.toDate();
        if (expiresAt > now) {
          throw new functions.https.HttpsError('already-exists', 'هذا الموعد قيد الدفع حالياً، يرجى المحاولة لاحقاً');
        }
      }

      const patientSlotDoc = await transaction.get(patientSlotRef);
      if (patientSlotDoc.exists) {
        const pSlotData = patientSlotDoc.data();
        if (!pSlotData.expiresAt) {
          throw new functions.https.HttpsError('already-exists', 'لديك موعد آخر محجوز بالفعل في نفس هذا الوقت');
        }
        const expiresAt = pSlotData.expiresAt.toDate();
        if (expiresAt > now) {
          throw new functions.https.HttpsError('already-exists', 'لديك موعد آخر قيد الدفع في نفس هذا الوقت، يرجى إكماله أو المحاولة لاحقاً');
        }
      }

      if (fee === 0) {
        // Safe booking for free consultations: slot lock is permanent and status is marked paid immediately.
        // حجز آمن للاستشارات المجانية: قفل الموعد دائم وحالة الدفع مسجلة كمدفوعة مباشرة.
        transaction.set(slotRef, {
          appointmentId: appointmentId,
          patientId: patientId,
          doctorId: doctorId,
          timestamp: admin.firestore.Timestamp.fromDate(appointmentTimestamp),
          createdAt: admin.firestore.FieldValue.serverTimestamp()
        }, { merge: true });

        transaction.set(appointmentRef, {
          id: appointmentId,
          patientId: patientId,
          patientName: patientName,
          patientPhone: patientPhone,
          doctorId: doctorId,
          doctorName: doctorName,
          specialization: specialization,
          appointmentDate: admin.firestore.Timestamp.fromDate(riyadhMidnightDate(appointmentTimestamp)),
          timeSlot: timeSlot,
          appointmentTimestamp: admin.firestore.Timestamp.fromDate(appointmentTimestamp),
          type: isVideoConsultation ? 'video' : 'clinic',
          status: 'pending',
          paymentStatus: 'paid', // Mark as paid directly for free consultation
          fee: fee,
          currency: currency,
          notes: notes || null,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          bookingSource: data.bookingSource || 'direct_booking',
          assessmentId: data.assessmentId || null,
          assessmentResultBand: data.assessmentResultBand || null,
          referralTargetKey: data.referralTargetKey || null,
          patientTimezone: patientTimezone,
          doctorTimezone: doctorTimezone
        });
      } else {
        const expiresAtDate = new Date(now.getTime() + 15 * 60 * 1000);
        transaction.set(slotRef, {
          appointmentId: appointmentId,
          patientId: patientId,
          doctorId: doctorId,
          timestamp: admin.firestore.Timestamp.fromDate(appointmentTimestamp),
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          expiresAt: admin.firestore.Timestamp.fromDate(expiresAtDate)
        }, { merge: true });

        transaction.set(appointmentRef, {
          id: appointmentId,
          patientId: patientId,
          patientName: patientName,
          patientPhone: patientPhone,
          doctorId: doctorId,
          doctorName: doctorName,
          specialization: specialization,
          appointmentDate: admin.firestore.Timestamp.fromDate(riyadhMidnightDate(appointmentTimestamp)),
          timeSlot: timeSlot,
          appointmentTimestamp: admin.firestore.Timestamp.fromDate(appointmentTimestamp),
          type: isVideoConsultation ? 'video' : 'clinic',
          status: 'pending',
          paymentStatus: 'unpaid',
          fee: fee,
          currency: currency,
          notes: notes || null,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          bookingSource: data.bookingSource || 'direct_booking',
          assessmentId: data.assessmentId || null,
          assessmentResultBand: data.assessmentResultBand || null,
          referralTargetKey: data.referralTargetKey || null,
          patientTimezone: patientTimezone,
          doctorTimezone: doctorTimezone
        });
      }
    });

    if (fee === 0) {
      return {
        success: true,
        appointmentId,
        bypassedPayment: isBypassedForPlatform,
        paymentUrl: "https://elajtech-fc804.web.app/payment-success.html",
        invoiceId: isBypassedForPlatform ? "REVIEWER_MODE_BYPASS" : "FREE_CONSULTATION"
      };
    }

    const configDoc = await db.collection('system_config').doc('fawaterk_settings').get();
    const configData = configDoc.exists ? configDoc.data() : {};
    const apiUrl = configData.apiUrl || 'https://staging.fawaterk.com/api/v2';
    const fawaterakApiKey = configData.apiKey || process.env.FAWATERAK_API_KEY;

    if (!fawaterakApiKey) {
      await Promise.all([
        slotRef.delete(),
        appointmentRef.delete()
      ]);
      throw new functions.https.HttpsError('failed-precondition', 'Fawaterak API key is not configured');
    }

    const nameParts = patientName.trim().split(/\s+/);
    const firstName = nameParts[0] || 'Patient';
    const lastName = nameParts.slice(1).join(' ') || 'User';
    const cleanPhone = patientPhone.replace(/\D/g, '') || '01000000000';
    const email = patientData.email || `${patientId}@elajtech.com`;

    const redirectionUrls = {
      successUrl: `https://elajtech-fc804.web.app/payment-success.html`,
      failUrl: `https://elajtech-fc804.web.app/payment-fail.html`,
      pendingUrl: `https://elajtech-fc804.web.app/payment-pending.html`,
      webhookUrl: `https://europe-west1-elajtech-fc804.cloudfunctions.net/fawaterkWebhook`
    };

    const fawaterakPayload = {
      customer: {
        first_name: firstName,
        last_name: lastName,
        email: email,
        phone: cleanPhone
      },
      cartItems: [
        {
          name: `Consultation Fee - د. ${doctorName}`,
          price: fee,
          quantity: 1
        }
      ],
      cartTotal: fee,
      currency: currency,
      redirectionUrls: redirectionUrls,
      payLoad: JSON.stringify({ appointmentId }),
      sendEmail: false,
      sendSMS: false,
      notificationOption: "LNK",
      lang: "ar",
      theme: "#1d4ed8"
    };

    try {
      const apiResponse = await fetch(`${apiUrl}/createInvoiceLink`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': getFawaterakAuthHeader(fawaterakApiKey)
        },
        body: JSON.stringify(fawaterakPayload)
      });

      if (!apiResponse.ok) {
        const errorText = await apiResponse.text();
        throw new Error(`Fawaterak API error: ${errorText}`);
      }

      const resJson = await apiResponse.json();
      if (resJson.status !== 'success') {
        throw new Error(`Fawaterak status: ${resJson.message}`);
      }

      const invoiceId = resJson.data.invoiceId || resJson.data.invoice_id;
      const invoiceKey = resJson.data.invoiceKey || resJson.data.invoice_key;
      const paymentUrl = resJson.data.url || resJson.data.payment_url;

      await appointmentRef.update({
        paymentInvoiceId: String(invoiceId),
        paymentInvoiceKey: invoiceKey,
        paymentInvoiceUrl: paymentUrl
      });

      return {
        success: true,
        appointmentId,
        paymentUrl,
        invoiceId
      };

    } catch (apiError) {
      console.error('❌ Error calling Fawaterak API:', apiError);
      await Promise.all([
        slotRef.delete(),
        appointmentRef.delete()
      ]);
      throw new functions.https.HttpsError('internal', `Failed to create payment invoice: ${apiError.message}`);
    }
  });

/**
 * Callable Cloud Function: initiatePackageFawaterkPayment
 * Region: europe-west1
 * Validates package, creates a pending patient_package, and requests a Fawaterak invoice link.
 */
exports.initiatePackageFawaterkPayment = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'يجب تسجيل الدخول لإتمام عملية الشراء');
    }

    const { patientId, packageId, isTestPurchase, patientName, patientPhone } = data;
    if (!patientId || !packageId) {
      throw new functions.https.HttpsError('invalid-argument', 'بيانات المريض أو الباقة مفقودة');
    }

    const uid = context.auth.uid;
    if (patientId !== uid) {
      throw new functions.https.HttpsError('permission-denied', 'لا تملك صلاحية شراء هذه الباقة لهذا المريض');
    }

    // 1. Fetch package details
    const clinicsSnapshot = await db.collection('clinics').get();
    let packageData = null;
    let clinicId = null;

    for (const clinicDoc of clinicsSnapshot.docs) {
      const pkgDoc = await clinicDoc.ref.collection('packages').doc(packageId).get();
      if (pkgDoc.exists) {
        packageData = pkgDoc.data();
        clinicId = clinicDoc.id;
        break;
      }
    }

    if (!packageData) {
      throw new functions.https.HttpsError('not-found', 'الباقة المطلوبة غير موجودة');
    }

    if (packageData.status !== 'ACTIVE') {
      throw new functions.https.HttpsError('failed-precondition', 'هذه الباقة غير مفعلة حالياً');
    }

    const patientPackagesRef = db.collection('patients').doc(patientId).collection('packages');
    const duplicateSnapshot = await patientPackagesRef
      .where('packageId', '==', packageId)
      .where('status', '==', 'ACTIVE')
      .get();

    if (!duplicateSnapshot.empty) {
      throw new functions.https.HttpsError('already-exists', 'لديك بالفعل باقة نشطة من هذا النوع');
    }

    const configDoc = await db.collection('system_config').doc('fawaterk_settings').get();
    const configData = configDoc.exists ? configDoc.data() : {};
    const apiUrl = configData.apiUrl || 'https://staging.fawaterk.com/api/v2';
    const fawaterakApiKey = configData.apiKey || process.env.FAWATERAK_API_KEY;

    if (!fawaterakApiKey) {
      throw new functions.https.HttpsError('failed-precondition', 'Fawaterak API key is not configured');
    }

    const now = new Date();
    const expiryDate = new Date(now.getTime() + (packageData.validityDays || 0) * 24 * 60 * 60 * 1000);

    let totalQuantity = 0;
    const servicesUsageInit = [];
    const packageServices = packageData.services || [];
    packageServices.forEach(s => {
      totalQuantity += (s.quantity || 1);
      servicesUsageInit.push({ serviceId: s.serviceId, usedCount: 0 });
    });

    // 3. Create Patient Package in PENDING status
    const newPackageRef = patientPackagesRef.doc();
    const packageDocData = {
      patientId: patientId,
      packageId: packageId,
      packageName: packageData.name,
      clinicId: clinicId,
      category: packageData.category,
      status: 'PENDING',
      purchaseDate: admin.firestore.Timestamp.fromDate(now),
      expiryDate: admin.firestore.Timestamp.fromDate(expiryDate),
      totalServicesCount: totalQuantity,
      usedServicesCount: 0,
      isTestPurchase: isTestPurchase || false,
      servicesUsage: servicesUsageInit,
      packageServices: packageServices,
      paymentTransactionId: null,
      paymentInvoiceId: null,
      description: packageData.description || '',
      shortDescription: packageData.shortDescription || '',
      validityDays: packageData.validityDays || 0,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp()
    };

    await newPackageRef.set(packageDocData);

    // 4. Request Fawaterak Invoice
    const nameParts = (patientName || 'Patient').trim().split(/\s+/);
    const firstName = nameParts[0] || 'Patient';
    const lastName = nameParts.slice(1).join(' ') || 'User';
    const cleanPhone = (patientPhone || '').replace(/\D/g, '') || '01000000000';
    const email = context.auth.token.email || `${patientId}@elajtech.com`;
    const price = packageData.price || 0;
    const currency = packageData.currency || 'SAR';

    const redirectionUrls = {
      successUrl: `https://elajtech-fc804.web.app/payment-success.html`,
      failUrl: `https://elajtech-fc804.web.app/payment-fail.html`,
      pendingUrl: `https://elajtech-fc804.web.app/payment-pending.html`,
      webhookUrl: `https://europe-west1-elajtech-fc804.cloudfunctions.net/fawaterkWebhook`
    };

    const fawaterakPayload = {
      customer: {
        first_name: firstName,
        last_name: lastName,
        email: email,
        phone: cleanPhone
      },
      cartItems: [
        {
          name: `شراء باقة - ${packageData.name}`,
          price: price,
          quantity: 1
        }
      ],
      cartTotal: price,
      currency: 'SAR',
      redirectionUrls: redirectionUrls,
      payLoad: JSON.stringify({ patientPackageId: newPackageRef.id }),
      sendEmail: false,
      sendSMS: false,
      notificationOption: "LNK",
      lang: "ar",
      theme: "#1d4ed8"
    };

    try {
      const apiResponse = await fetch(`${apiUrl}/createInvoiceLink`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': getFawaterakAuthHeader(fawaterakApiKey)
        },
        body: JSON.stringify(fawaterakPayload)
      });

      if (!apiResponse.ok) {
        const errorText = await apiResponse.text();
        throw new Error(`Fawaterak API error: ${errorText}`);
      }

      const resJson = await apiResponse.json();
      if (resJson.status !== 'success') {
        throw new Error(`Fawaterak status: ${resJson.message}`);
      }

      const invoiceId = resJson.data.invoiceId || resJson.data.invoice_id;
      const invoiceKey = resJson.data.invoiceKey || resJson.data.invoice_key;
      const paymentUrl = resJson.data.url || resJson.data.payment_url;

      await newPackageRef.update({
        paymentInvoiceId: String(invoiceId),
        paymentInvoiceKey: invoiceKey,
        paymentInvoiceUrl: paymentUrl
      });

      return {
        success: true,
        patientPackageId: newPackageRef.id,
        paymentUrl,
        invoiceId
      };

    } catch (apiError) {
      console.error('❌ Error calling Fawaterak API for package:', apiError);
      await newPackageRef.delete();
      throw new functions.https.HttpsError('internal', `Failed to create package payment invoice: ${apiError.message}`);
    }
  });

/**
 * HTTP Webhook: fawaterkWebhook
 * Region: europe-west1
 * Handles payment confirmation and cancellation webhooks from Fawaterak.
 */
exports.fawaterkWebhook = functions
  .region('europe-west1')
  .https.onRequest(async (req, res) => {
    if (req.method === 'GET') {
      // Fawaterak might send a GET request to verify the webhook URL exists
      return res.status(200).send('Webhook is active');
    }
    if (req.method !== 'POST') {
      return res.status(405).json({ success: false, message: 'Method Not Allowed' });
    }

    try {
      let body = req.body;
      if (Buffer.isBuffer(body)) {
        try {
          body = JSON.parse(body.toString('utf8'));
        } catch (e) {
          // Might be urlencoded, but let express handle that normally
          console.error('Failed to parse buffer body as JSON', body.toString('utf8'));
        }
      }

      console.log('Webhook Received Body:', JSON.stringify(body));

      const inv_key = body.invoice_key || body.transaction_key;
      const inv_id = body.invoice_id || body.transaction_id;
      const raw_inv_status = body.invoice_status || body.status || '';
      const inv_status = raw_inv_status.toString().toLowerCase();
      const hashKey = body.hashKey;

      if (!hashKey || !inv_key || !inv_id || !raw_inv_status) {
        console.error('Missing required parameters in webhook body:', Object.keys(body));
        return res.status(400).json({ success: false, message: 'Missing required webhook parameters', receivedKeys: Object.keys(body) });
      }

      const payment_method_val = body.payment_method || body.paymentMethod || '';
      // فواتيرك staging يوقّع الويب هوك بمفتاح API (مُثبت 2026-09-19 بمطابقة HMAC).
      // ترتيب السلاسل: env أولاً (لا يصل للعملاء أبداً)، ثم نسخة Firestore كاحتياط —
      // ويجب أن تكون قراءة fawaterk_settings مغلقة في firestore.rules قبل اعتمادها
      // (Step 8) وإلا صار المفتاح قابلًا للسرقة من أي عميل.
      const fkSettingsSnap = await db.collection('system_config').doc('fawaterk_settings').get();
      const fkSettings = fkSettingsSnap.exists ? fkSettingsSnap.data() : {};
      const signingSecrets = [
        process.env.FAWATERAK_API_KEY || process.env.FAWATERK_API_KEY,
        fkSettings.apiKey,
        process.env.FAWATERAK_VENDOR_KEY,
        fkSettings.vendorKey,
      ].filter(Boolean);

      if (signingSecrets.length === 0) {
        console.error('❌ No Fawaterak signing secret configured (env API/vendor key, or fawaterk_settings)');
        return res.status(500).json({ success: false, message: 'Internal Server Error: configuration missing' });
      }

      const isVerified = isWebhookHashValid(hashKey, inv_id, inv_key, payment_method_val, signingSecrets);
      const isEmulator = process.env.FUNCTIONS_EMULATOR === 'true' || process.env.NODE_ENV === 'test';
      const bypassVerification = isEmulator && hashKey === 'MOCKED_HASH_FOR_TESTING';

      if (!isVerified && !bypassVerification) {
        console.warn('❌ Webhook signature verification failed. Received hashKey (not matched against any configured secret):', hashKey);
        return res.status(400).json({ success: false, message: 'Invalid signature' });
      }

      // Find appointment by paymentInvoiceId
      const appointmentsSnapshot = await db.collection('appointments')
        .where('paymentInvoiceId', '==', inv_id.toString())
        .limit(1)
        .get();

      if (appointmentsSnapshot.empty) {
        // Fallback: Check if this invoice belongs to a Patient Package purchase
        const packagesSnapshot = await db.collectionGroup('packages')
          .where('paymentInvoiceId', '==', inv_id.toString())
          .limit(1)
          .get();

        if (packagesSnapshot.empty) {
          console.error(`❌ Webhook received for non-existent invoice id: ${inv_id}`);
          return res.status(404).json({ success: false, message: 'Appointment/Package not found for invoice' });
        }

        const packageDoc = packagesSnapshot.docs[0];
        const packageRef = packageDoc.ref;
        const packageData = packageDoc.data();
        
        console.log(`ℹ️ [Webhook] Processing invoice ${inv_id} status ${inv_status} for patient package ${packageDoc.id}`);

        if (inv_status === 'paid') {
           const now = new Date();
           const validityDays = packageData.validityDays || 0;
           const expiryDate = new Date(now.getTime() + validityDays * 24 * 60 * 60 * 1000);
           
           await packageRef.update({
             status: 'ACTIVE',
             paymentTransactionId: inv_id.toString(),
             purchaseDate: admin.firestore.Timestamp.fromDate(now),
             expiryDate: admin.firestore.Timestamp.fromDate(expiryDate),
             updatedAt: admin.firestore.FieldValue.serverTimestamp()
           });
           console.log(`✅ Package ${packageDoc.id} updated to ACTIVE`);
        } else if (inv_status === 'expired' || inv_status === 'failed') {
           await packageRef.update({
             status: 'EXPIRED',
             updatedAt: admin.firestore.FieldValue.serverTimestamp()
           });
           console.log(`❌ Package ${packageDoc.id} payment failed/expired. Status set to EXPIRED.`);
        }

        await db.collection('payment_webhook_logs').doc(String(inv_id)).set({
          invoiceId: String(inv_id),
          invoiceKey: inv_key,
          status: inv_status,
          type: 'package',
          processedAt: admin.firestore.FieldValue.serverTimestamp(),
          success: true
        });

        return res.status(200).json({ success: true, message: 'Webhook processed successfully for package' });
      }


      const appointmentDoc = appointmentsSnapshot.docs[0];
      const appointmentId = appointmentDoc.id;
      const appointmentRef = appointmentDoc.ref;
      const appointmentData = appointmentDoc.data();
      const doctorId = appointmentData.doctorId;
      const appointmentTimestamp = appointmentData.appointmentTimestamp;
      const slotId = `${doctorId}_${appointmentTimestamp.toDate().getTime()}`;
      const slotRef = db.collection('appointment_slots').doc(slotId);

      const patientSlotId = `patient_${appointmentData.patientId}_${appointmentTimestamp.toDate().getTime()}`;
      const patientSlotRef = db.collection('appointment_slots').doc(patientSlotId);

      console.log(`ℹ️ [Webhook] Processing invoice ${inv_id} status ${inv_status} for appointment ${appointmentId}`);

      if (inv_status === 'paid') {
        await db.runTransaction(async (transaction) => {
          // ── ALL READS FIRST (Firestore requirement) ──
          // نعيد قراءة الموعد داخل المعاملة: الحالة قد تكون تغيرت (إلغاء)
          // بين لحظة الاستعلام الأولي ولحظة المعاملة.
          const freshApptDoc = await transaction.get(appointmentRef);
          const fresh = freshApptDoc.exists ? freshApptDoc.data() : appointmentData;
          const wasCancelled = fresh.status === 'cancelled';

          const slotDoc = await transaction.get(slotRef);
          const patientSlotDoc = await transaction.get(patientSlotRef);

          // ── ALL WRITES AFTER ──
          if (wasCancelled) {
            // إلغاء ثم اكتمال الدفع متأخراً: نثبت الحقيقة المالية (paid) فقط،
            // ولا نُحيي أي قفل موعد — إنشاء قفل دائم هنا كان يعطّل موعد
            // الطبيب إلى الأبد. الاسترداد قرار للمسؤول من لوحة الإدارة.
            transaction.update(appointmentRef, { paymentStatus: 'paid' });
          } else {
            if (slotDoc.exists) {
              transaction.update(slotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(slotRef, {
                appointmentId: appointmentId,
                patientId: fresh.patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            if (patientSlotDoc.exists) {
              transaction.update(patientSlotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(patientSlotRef, {
                appointmentId: appointmentId,
                patientId: fresh.patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            transaction.update(appointmentRef, {
              paymentStatus: 'paid',
              status: 'pending'
            });
          }
        });

        console.log(`✅ Appointment ${appointmentId} updated to paid${appointmentData.status === 'cancelled' ? ' (kept cancelled — late payment, refund review)' : '/pending'}`);

      } else if (inv_status === 'expired' || inv_status === 'failed') {
        await db.runTransaction(async (transaction) => {
          const slotDoc = await transaction.get(slotRef);
          if (slotDoc.exists) {
            const slotData = slotDoc.data();
            if (slotData.appointmentId === appointmentId) {
              transaction.delete(slotRef);
            }
          }

          transaction.update(appointmentRef, {
            paymentStatus: inv_status,
            status: 'cancelled'
          });
        });

        console.log(`❌ Appointment ${appointmentId} payment failed/expired. Slot released.`);
      }

      await db.collection('payment_webhook_logs').doc(String(inv_id)).set({
        invoiceId: String(inv_id),
        invoiceKey: inv_key,
        status: inv_status,
        processedAt: admin.firestore.FieldValue.serverTimestamp(),
        success: true
      });

      return res.status(200).json({ success: true, message: 'Webhook processed successfully' });

    } catch (err) {
      console.error('❌ Error processing webhook:', err);
      return res.status(500).json({ success: false, message: `Webhook error: ${err.message}` });
    }
  });

/**
 * Callable Cloud Function: verifyPackageFawaterkPayment
 * Region: europe-west1
 * Checks the invoice status directly from Fawaterak API.
 * Used as a fallback if the webhook fails or is delayed, typically called when the user closes the WebView.
 */
exports.verifyPackageFawaterkPayment = functions.region('europe-west1').https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'User must be logged in.');
    }
    
    const { patientPackageId } = data;
    if (!patientPackageId) {
      throw new functions.https.HttpsError('invalid-argument', 'Missing patientPackageId.');
    }
    
    const patientId = context.auth.uid;
    const packageRef = db.collection('patients').doc(patientId).collection('packages').doc(patientPackageId);
    const packageSnap = await packageRef.get();
    
    if (!packageSnap.exists) {
      throw new functions.https.HttpsError('not-found', 'Package not found.');
    }
    
    const packageData = packageSnap.data();
    
    if (packageData.status === 'ACTIVE') {
      return { success: true, status: 'ACTIVE' }; // Already activated
    }
    
    const invoiceId = packageData.paymentInvoiceId;
    if (!invoiceId) {
       throw new functions.https.HttpsError('failed-precondition', 'No payment invoice associated with this package.');
    }
    
    const configDoc = await db.collection('system_config').doc('fawaterk_settings').get();
    const configData = configDoc.exists ? configDoc.data() : {};
    const apiUrl = configData.apiUrl || 'https://staging.fawaterk.com/api/v2';
    const fawaterakApiKey = configData.apiKey || process.env.FAWATERK_API_KEY || process.env.FAWATERAK_API_KEY;

    if (!fawaterakApiKey) {
      throw new functions.https.HttpsError('failed-precondition', 'Fawaterak API key is not configured');
    }
    
    try {
      const response = await fetch(`${apiUrl}/getInvoiceData/${invoiceId}`, {
        method: 'GET',
        headers: {
          'Authorization': getFawaterakAuthHeader(fawaterakApiKey),
          'Content-Type': 'application/json'
        }
      });
      
      if (!response.ok) {
        throw new functions.https.HttpsError('internal', 'Failed to fetch invoice from Fawaterak');
      }
      
      const resJson = await response.json();
      const isPaid = resJson.data && (resJson.data.status_text === 'paid' || resJson.data.paid === 1 || resJson.data.status === 'paid');
      console.log(`verifyPackageFawaterkPayment invoice ${invoiceId} status:`, resJson.status, isPaid ? 'paid' : 'not paid');
      
      if (resJson.status === 'success' && isPaid) {
         const now = new Date();
         const validityDays = packageData.validityDays || 0;
         const expiryDate = new Date(now.getTime() + validityDays * 24 * 60 * 60 * 1000);
         
         await packageRef.update({
           status: 'ACTIVE',
           paymentTransactionId: invoiceId.toString(),
           purchaseDate: admin.firestore.Timestamp.fromDate(now),
           expiryDate: admin.firestore.Timestamp.fromDate(expiryDate),
           updatedAt: admin.firestore.FieldValue.serverTimestamp()
         });
         
         return { success: true, status: 'ACTIVE' };
      }
      
      return { success: true, status: packageData.status }; 
    } catch (error) {
      console.error('Error verifying package payment via API:', error);
      throw new functions.https.HttpsError('internal', `Error verifying payment: ${error.message}`);
    }
});

/**
 * Callable Cloud Function: verifyAppointmentFawaterkPayment
 * Region: europe-west1
 * Checks the invoice status directly from Fawaterak API.
 * Used as a fallback if the webhook fails or is delayed, typically called when the user closes the WebView.
 */
exports.verifyAppointmentFawaterkPayment = functions.region('europe-west1').https.onCall(async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError('unauthenticated', 'User must be logged in.');
    }
    
    const { appointmentId } = data;
    if (!appointmentId) {
      throw new functions.https.HttpsError('invalid-argument', 'Missing appointmentId.');
    }
    
    const patientId = context.auth.uid;
    const appointmentRef = db.collection('appointments').doc(appointmentId);
    const appointmentSnap = await appointmentRef.get();
    
    if (!appointmentSnap.exists) {
      throw new functions.https.HttpsError('not-found', 'Appointment not found.');
    }
    
    const appointmentData = appointmentSnap.data();
    
    // Check permission: only the patient of the appointment can verify
    if (appointmentData.patientId !== patientId) {
      throw new functions.https.HttpsError('permission-denied', 'You are not authorized to check this appointment.');
    }
    
    if (appointmentData.paymentStatus === 'paid') {
      return { success: true, status: 'paid' }; // Already paid
    }
    
    const invoiceId = appointmentData.paymentInvoiceId;
    if (!invoiceId) {
       throw new functions.https.HttpsError('failed-precondition', 'No payment invoice associated with this appointment.');
    }
    
    const configDoc = await db.collection('system_config').doc('fawaterk_settings').get();
    const configData = configDoc.exists ? configDoc.data() : {};
    const apiUrl = configData.apiUrl || 'https://staging.fawaterk.com/api/v2';
    const fawaterakApiKey = configData.apiKey || process.env.FAWATERK_API_KEY || process.env.FAWATERAK_API_KEY;

    if (!fawaterakApiKey) {
      throw new functions.https.HttpsError('failed-precondition', 'Fawaterak API key is not configured');
    }
    
    try {
      const response = await fetch(`${apiUrl}/getInvoiceData/${invoiceId}`, {
        method: 'GET',
        headers: {
          'Authorization': getFawaterakAuthHeader(fawaterakApiKey),
          'Content-Type': 'application/json'
        }
      });
      
      if (!response.ok) {
        throw new functions.https.HttpsError('internal', 'Failed to fetch invoice from Fawaterak');
      }
      
      const resJson = await response.json();
      const statusData = resJson.data || {};
      const statusText = (statusData.status_text || statusData.invoice_status || statusData.status || '').toString().toLowerCase();
      const isPaid = statusData && (statusText === 'paid' || statusData.paid === 1 || statusData.paid === true);
      console.log(`verifyAppointmentFawaterkPayment invoice ${invoiceId} status:`, resJson.status, isPaid ? 'paid' : 'not paid');
      
      if ((resJson.status === 'success' || resJson.status === 200 || resJson.status === 1) && isPaid) {
        const doctorId = appointmentData.doctorId;
        const appointmentTimestamp = appointmentData.appointmentTimestamp;
        const slotId = `${doctorId}_${appointmentTimestamp.toDate().getTime()}`;
        const slotRef = db.collection('appointment_slots').doc(slotId);

        const patientSlotId = `patient_${patientId}_${appointmentTimestamp.toDate().getTime()}`;
        const patientSlotRef = db.collection('appointment_slots').doc(patientSlotId);

        await db.runTransaction(async (transaction) => {
          // ── ALL READS FIRST (Firestore requirement) ──
          // نعيد قراءة الموعد داخل المعاملة: الشاشة تستدعي التحقق كل 10 ثوانٍ،
          // وقد يكون الحجز أُلغي بعد فتح شاشة الدفع — لا تُحيِ أقفال موعد ملغىً
          // (نفس حارس fawaterkWebhook).
          const freshApptDoc = await transaction.get(appointmentRef);
          const fresh = freshApptDoc.exists ? freshApptDoc.data() : appointmentData;

          const slotDoc = await transaction.get(slotRef);
          const patientSlotDoc = await transaction.get(patientSlotRef);

          // ── ALL WRITES AFTER ──
          if (fresh.status === 'cancelled') {
            // إلغاء ثم اكتمال الدفع متأخراً: ثبّت الحقيقة المالية (paid) فقط
            // دون إحياء الموعد أو قفل الموعد — الاسترداد قرار المسؤول.
            transaction.update(appointmentRef, { paymentStatus: 'paid' });
          } else {
            if (slotDoc.exists) {
              transaction.update(slotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(slotRef, {
                appointmentId: appointmentId,
                patientId: patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            if (patientSlotDoc.exists) {
              transaction.update(patientSlotRef, {
                expiresAt: admin.firestore.FieldValue.delete()
              });
            } else {
              transaction.set(patientSlotRef, {
                appointmentId: appointmentId,
                patientId: patientId,
                doctorId: doctorId,
                timestamp: appointmentTimestamp,
                createdAt: admin.firestore.FieldValue.serverTimestamp()
              });
            }

            transaction.update(appointmentRef, {
              paymentStatus: 'paid',
              status: 'pending'
            });
          }
        });
        
        return { success: true, status: 'paid' };
      }
      
      return { success: true, status: appointmentData.paymentStatus }; 
    } catch (error) {
      console.error('Error verifying appointment payment via API:', error);
      throw new functions.https.HttpsError('internal', `Error verifying payment: ${error.message}`);
    }
});

// ─────────────────────────────────────────────────────────────────────────────
// Notification System for Medical Records (FCM & In-App)
// ─────────────────────────────────────────────────────────────────────────────

async function sendMedicalRecordNotification(patientId, doctorId, recordType, documentId, notificationType) {
  try {
    // Uses the global `db` variable (elajtech database) — do NOT use admin.firestore()
    const [patientDoc, doctorDoc] = await Promise.all([
      db.collection('users').doc(patientId).get(),
      db.collection('users').doc(doctorId).get()
    ]);

    if (!patientDoc.exists) {
      console.log(`⚠️ [MedicalNotification] Patient doc not found for patientId: ${patientId}`);
      return;
    }

    console.log(`📋 [MedicalNotification] Sending ${recordType} notification | patientId: ${patientId} | doctorId: ${doctorId} | docId: ${documentId}`);

    const patientData = patientDoc.data();
    const fcmToken = patientData.fcmToken;
    const doctorName = doctorDoc.exists ? (doctorDoc.data().fullName || 'طبيبك') : 'طبيبك';

    const title = 'سجل طبي جديد';
    const body = `تمت إضافة ${recordType} جديد لملفك من قبل د. ${doctorName}`;

    // 1. Create In-App Notification
    const notificationRef = db.collection('notifications').doc();
    await notificationRef.set({
      id: notificationRef.id,
      userId: patientId,
      title: title,
      body: body,
      type: notificationType,
      isRead: false,
      createdAt: new Date().toISOString(),
      data: {
        recordId: documentId,
        doctorId: doctorId
      }
    });

    // 2. Send FCM Push Notification لكل أجهزة المريض (جوال + ويب)
    const result = await sendToUser(patientId, {
      title: title,
      body: body,
      androidChannel: 'high_importance_channel',
      androidSound: 'default',
      apns: { payload: { aps: { sound: 'default' } } },
      data: {
        type: notificationType,
        recordId: documentId,
        click_action: 'FLUTTER_NOTIFICATION_CLICK',
      },
    });
    console.log(`✅ FCM sent for ${recordType} to patient ${patientId}: ${JSON.stringify(result)}`);

    // 3. البريد الإلكتروني للمريض فقط (قناة إضافية — best-effort)
    const patientEmail = patientData.email;
    if (patientEmail) {
      const emailTpl = medicalRecordEmail({
        patientName: patientData.fullName || 'المريض',
        doctorName,
        recordTypeLabel: recordType,
      });
      await enqueueEmail({
        to: patientEmail,
        subject: emailTpl.subject,
        html: emailTpl.html,
        meta: { eventType: 'medical_record', userId: patientId, recordId: documentId, recordType },
      });
    }
  } catch (error) {
    console.error(`❌ Error in sendMedicalRecordNotification for ${recordType}:`, error);
  }
}

exports.onPrescriptionCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('prescriptions/{recordId}')
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data.patientId || !data.doctorId) return;
    await sendMedicalRecordNotification(data.patientId, data.doctorId, 'وصفة طبية', context.params.recordId, 'prescription');
  });

exports.onLabRequestCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('lab_requests/{recordId}')
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data.patientId || !data.doctorId) return;
    await sendMedicalRecordNotification(data.patientId, data.doctorId, 'طلب تحليل', context.params.recordId, 'general');
  });

exports.onRadiologyRequestCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('radiology_requests/{recordId}')
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data.patientId || !data.doctorId) return;
    await sendMedicalRecordNotification(data.patientId, data.doctorId, 'طلب أشعة', context.params.recordId, 'general');
  });

exports.onDeviceRequestCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('device_requests/{recordId}')
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data.patientId || !data.doctorId) return;
    await sendMedicalRecordNotification(data.patientId, data.doctorId, 'طلب جهاز', context.params.recordId, 'general');
  });

exports.onEmrCreated = functions
  .region('europe-west1')
  .firestore.database('elajtech').document('emr/{recordId}')
  .onCreate(async (snapshot, context) => {
    const data = snapshot.data();
    if (!data.patientId || !data.doctorId) return;
    await sendMedicalRecordNotification(data.patientId, data.doctorId, 'سجل طبي', context.params.recordId, 'general');
  });

/**
 * Account Existence Pre-check
 * Used by the Flutter app to verify if an email or phone number is already registered
 * in Firebase Auth or Firestore BEFORE sending an OTP.
 */
exports.checkAccountExists = functions
  .region('europe-west1')
  .https.onCall(async (data, context) => {
    const { phoneNumber, email } = data;
    let phoneExists = false;
    let emailExists = false;

    // 1. Check Firebase Auth for Phone
    if (phoneNumber) {
      try {
        await admin.auth().getUserByPhoneNumber(phoneNumber);
        phoneExists = true;
      } catch (e) {
        if (e.code !== 'auth/user-not-found') {
          console.error('Error checking phone in Auth:', e);
        }
      }
    }

    // 2. Check Firebase Auth for Email
    if (email) {
      try {
        await admin.auth().getUserByEmail(email);
        emailExists = true;
      } catch (e) {
        if (e.code !== 'auth/user-not-found') {
          console.error('Error checking email in Auth:', e);
        }
      }
    }

    // 3. Check Firestore for Phone (Fallback)
    if (phoneNumber && !phoneExists) {
      try {
        const phoneQuery = await db.collection('users').where('phoneNumber', '==', phoneNumber).limit(1).get();
        if (!phoneQuery.empty) {
          phoneExists = true;
        }
      } catch (e) {
        console.error('Error checking phone in Firestore:', e);
      }
    }

    // 4. Check Firestore for Email (Fallback)
    if (email && !emailExists) {
      try {
        const emailQuery = await db.collection('users').where('email', '==', email).limit(1).get();
        if (!emailQuery.empty) {
          emailExists = true;
        }
      } catch (e) {
        console.error('Error checking email in Firestore:', e);
      }
    }

    return {
      phoneExists,
      emailExists,
    };
  });

/**
 * Export functions for testing purposes
 * Only available in test/emulator environment
 * 
 * These exports allow unit tests to directly test utility functions
 * like generateAgoraToken without going through the Cloud Functions layer.
 * 
 * Security: Only exported when NODE_ENV is 'test' or FUNCTIONS_EMULATOR is 'true'
 */
if (process.env.NODE_ENV === 'test' || process.env.FUNCTIONS_EMULATOR === 'true') {
  module.exports = {
    // Utility functions for unit testing
    generateAgoraToken,
    logCallEvent,
    sendVoIPNotification,
    sendApnsVoipPush,
    sendConfirmationExpiredNotifications,
    logNotificationEvent,
    handleAppointmentReminder,
    computeReminderWindow,
    sendToUser,
    sendWebCallMessage,
    sendMissedCallNotification,
    sendCallDeclinedNotification,
    sendDoctorAppointmentNotification,
    sendDoctorRescheduleNotification,
    sendPatientBookingConfirmation,
    sendAppointmentOutcomeNotification,
    sendMedicalRecordNotification,
    cleanupStuckActiveCallsInternal,
    autoCompleteExpiredConfirmationsInternal,
    parseRiyadhDateTime,
    riyadhMidnightDate,
    riyadhDateLabel,
    formatAppointmentForTimezone,
    appointmentRescheduleDetected,
    buildMailDocument,
    enqueueEmail,
    processMailDocumentInternal,
    resetMailTransportCache,
    processMailQueue: exports.processMailQueue,

    // Cloud Functions for integration testing
    startAgoraCall: exports.startAgoraCall,
    endAgoraCall: exports.endAgoraCall,
    confirmAppointmentCompletionInternal,
    completeAppointment: exports.completeAppointment,
    confirmAppointmentCompletion: exports.confirmAppointmentCompletion,
    markCallInProgress: exports.markCallInProgress,
    patientJoinCall: exports.patientJoinCall,
    handleMissedCall: exports.handleMissedCall,
    handleCallDeclined: exports.handleCallDeclined,
    cancelCall: exports.cancelCall,
    getFunctionsVersion: exports.getFunctionsVersion,
    checkDoctorAppointments: exports.checkDoctorAppointments,
    onAppointmentCreated: exports.onAppointmentCreated,
    onAppointmentUpdated: exports.onAppointmentUpdated,
    checkAppointmentReminders: exports.checkAppointmentReminders,
    runAutoCompleteExpiredConfirmationsForTest: exports.runAutoCompleteExpiredConfirmationsForTest,
    startAgoraCallForTest: exports.startAgoraCallForTest,
    markCallInProgressForTest: exports.markCallInProgressForTest,
    endAgoraCallForTest: exports.endAgoraCallForTest,
    confirmAppointmentCompletionForTest: exports.confirmAppointmentCompletionForTest,
    handleCallDeclinedForTest: exports.handleCallDeclinedForTest,
    cancelCallForTest: exports.cancelCallForTest,
    completeAppointmentForTest: exports.completeAppointmentForTest,
    handleMissedCallForTest: exports.handleMissedCallForTest,
    patientJoinCallForTest: exports.patientJoinCallForTest,
    autoCompleteExpiredConfirmations: exports.autoCompleteExpiredConfirmations,
    notifyPatientAnswered: exports.notifyPatientAnswered,
    renewAgoraToken: exports.renewAgoraToken,
    initiateFawaterkPayment: exports.initiateFawaterkPayment,
    initiatePackageFawaterkPayment: exports.initiatePackageFawaterkPayment,
    fawaterkWebhook: exports.fawaterkWebhook,
    verifyPackageFawaterkPayment: exports.verifyPackageFawaterkPayment,
    verifyAppointmentFawaterkPayment: exports.verifyAppointmentFawaterkPayment,
    getDoctorsOverview: doctorAnalytics.getDoctorsOverview,
    getPlatformSummary: doctorAnalytics.getPlatformSummary,
    getDoctorAnalyticsDetail: doctorAnalytics.getDoctorAnalyticsDetail,
    exportPayoutReport: doctorAnalytics.exportPayoutReport,
    recordPayout: doctorAnalytics.recordPayout,
    checkAdminAlerts: doctorAnalytics.checkAdminAlerts,
    getAdminAlerts: doctorAnalytics.getAdminAlerts,
    acknowledgeAlert: doctorAnalytics.acknowledgeAlert,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// Doctor Analytics Dashboard (Feature 010)
// ─────────────────────────────────────────────────────────────────────────────
exports.getDoctorsOverview = doctorAnalytics.getDoctorsOverview;
exports.getPlatformSummary = doctorAnalytics.getPlatformSummary;
exports.getDoctorAnalyticsDetail = doctorAnalytics.getDoctorAnalyticsDetail;
exports.exportPayoutReport = doctorAnalytics.exportPayoutReport;
exports.recordPayout = doctorAnalytics.recordPayout;
exports.checkAdminAlerts = doctorAnalytics.checkAdminAlerts;
exports.getAdminAlerts = doctorAnalytics.getAdminAlerts;
exports.acknowledgeAlert = doctorAnalytics.acknowledgeAlert;
