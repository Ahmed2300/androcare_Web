# Firebase App Check Security Status

Last reviewed: 2026-04-28

Scope: Firebase entry points reviewed during `security-audit-remediation` Phase 3.

## Summary

No repository-backed entry point is currently verified as App Check enforced. The Flutter bootstrap keeps Firebase App Check disabled with `_firebaseAppCheckEnabled = false`, and reviewed callable Cloud Functions do not use `runWith({ enforceAppCheck: true })` yet.

Server-side scheduled/background functions are exempt from client App Check because they are not invoked by an app client. Firestore and callable access remains protected by authentication, authorization, database targeting, transactions, and security rules while App Check enforcement is deferred.

## Reviewed Entry Points

| Entry Point | Type | Status | Rationale / Follow-up |
|-------------|------|--------|------------------------|
| `lib/main.dart` Firebase App Check bootstrap | Flutter initialization | Deferred | `FirebaseAppCheck.activate` is guarded by `_firebaseAppCheckEnabled = false`; enable only after Firebase Console providers are configured for Android, iOS, and supported web targets. |
| `lib/core/di/firebase_module.dart` Firestore and Functions clients | Flutter client Firebase DI | Deferred | Uses `FirebaseFirestore.instanceFor(... databaseId: 'elajtech')` and `FirebaseFunctions.instanceFor(region: 'europe-west1')`; App Check enforcement depends on Firebase Console and callable enforcement rollout. |
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart` callable/write paths | Flutter Firestore/Functions client | Deferred | Uses injected `elajtech` Firestore and `europe-west1` Functions with auth/connectivity checks; App Check remains deferred until backend and console enforcement are enabled. |
| `lib/core/services/video_consultation_service.dart`, `lib/core/services/appointment_completion_service.dart`, `lib/core/services/voip_call_service.dart` | Flutter call lifecycle callables | Deferred | Reviewed call clients use regional Functions; do not assume App Check until corresponding callables enforce it. |
| `lib/core/services/fcm_service.dart`, `lib/core/services/background_service.dart`, `lib/features/patient_profile_screen.dart`, `lib/features/appointments/presentation/screens/doctor_appointments_screen.dart` | Flutter Firestore/FCM entry points | Deferred | Reviewed Firestore clients target `elajtech`; client App Check protection must be enabled from Firebase Console and validated per platform. |
| `functions/index.js::getFunctionsVersion` | Callable function | Exempted | Diagnostic endpoint returns deployment/database configuration metadata and is intentionally callable during deployment verification; keep non-sensitive and unauthenticated-safe. |
| `functions/index.js::startAgoraCall`, `notifyPatientAnswered`, `endAgoraCall`, `markCallInProgress`, `patientJoinCall`, `setAccountStatus` | Callable functions | Deferred | Existing TODOs note `enforceAppCheck`; keep deferred until App Check providers are configured and rollout risk is accepted. Auth and Firestore ownership remain authoritative. |
| `functions/index.js::completeAppointment`, `confirmAppointmentCompletion`, `handleMissedCall`, `handleCallDeclined`, `cancelCall`, `checkDoctorAppointments`, `createDoctorAccount` | Callable functions | Deferred | Reviewed callables rely on auth/admin/ownership checks; add `runWith({ enforceAppCheck: true })` after staged client rollout and emulator/test updates. |
| `functions/src/doctor_analytics.js` admin analytics callables | Callable functions | Deferred | Admin-only callables require authenticated admin users; App Check enforcement is deferred pending console/provider setup. |
| `functions/index.js::onAppointmentCreated`, `checkAppointmentReminders`, `autoCompleteExpiredConfirmations`; `functions/src/expire_packages.ts`; `functions/src/doctor_analytics.js::checkAdminAlerts` | Firestore/scheduled/background functions | Exempted | These are server-triggered or scheduler-triggered, not app-client callable entry points. |

## Required Before Enforcing

1. Configure Firebase App Check providers in Firebase Console for Android, iOS, and any supported web target.
2. Enable Flutter App Check activation and validate token acquisition on supported platforms.
3. Add callable enforcement in small batches, starting with lower-risk authenticated callables, then call lifecycle mutations.
4. Update Cloud Functions tests/emulator setup for enforced callables before production rollout.
5. Monitor rejection metrics and support rollback during staged rollout.
