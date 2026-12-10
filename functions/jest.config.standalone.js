/**
 * Jest Configuration for Standalone Tests (No Emulators)
 * 
 * This configuration is for tests that don't require Firebase emulators.
 */

module.exports = {
  testEnvironment: 'node',
  testMatch: [
    '**/test/env-vars.test.js',
    '**/test/payment_hash_utils.test.js',
    '**/test/send-to-user.test.js',
    '**/test/doctor-booking-notifications.test.js',
    '**/test/appointment-reminder-dual.test.js',
    '**/test/record-outcome-notifications.test.js',
    '**/test/reminder-window.test.js',
    '**/test/patient-booking-confirmation.test.js',
    '**/test/email-templates.test.js',
    '**/test/mail-queue.test.js',
    '**/test/web-call-push.test.js',
    '**/test/web-call-no-token.test.js',
    '**/test/call-web-fallback.test.js',
    '**/test/riyadh-appointment-date.test.js',
  ],
  testTimeout: 5000,
  verbose: true,
  forceExit: true,
};
