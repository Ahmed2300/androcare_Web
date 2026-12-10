# Security Audit Remediation Analysis

## Purpose

This file records audit findings, implementation decisions, verification results, and any approved deferrals for `security-audit-remediation`.

## Source Of Truth

- Final rules authority: `important-rules.md`
- Constitution: `.specify/memory/constitution.md`
- Spec: `.specify/specs/security-audit-remediation/spec.md`
- Plan: `.specify/specs/security-audit-remediation/plan.md`
- Tasks: `.specify/specs/security-audit-remediation/tasks.md`

## Audit Findings

### Firestore `fromFirestore` Factories

Status: Phase 1 complete.

| File | Model/Factory | Finding | Task | Decision |
|------|---------------|---------|------|----------|
| `lib/shared/models/appointment_model.dart` | `AppointmentModel.fromFirestore` | Already validates `exists`, `data() != null`, and debug-only stack traces for parse failures. | T001/T006/T007 | Covered by existing and focused tests. |
| `lib/features/admin/data/models/audit_log_model.dart` | `AuditLogModel.fromFirestore` | Already validates missing/null documents and debug-only parse traces. | T001/T006/T007 | Added missing/null guard tests. |
| `lib/features/admin/domain/entities/patient_package.dart` | `PatientPackage.fromFirestore` | Already validates missing/null documents and debug-only parse traces. | T001/T006/T007 | Added missing/null guard tests. |
| `lib/features/doctor/medical_records/data/models/physiotherapy_emr_model.dart` | `PhysiotherapyEMRModel.fromFirestore` | Already validates missing/null documents and debug-only parse traces. | T001/T006/T007 | Added missing/null guard tests. |
| `lib/features/packages/data/models/package_model.dart` | `PackageModel.fromFirestore` | Already returns safe null for missing/null docs and logs only in debug mode. | T001/T007 | No code change needed in Phase 1. |
| `lib/features/packages/data/models/package_document_model.dart` | `PackageDocumentModel.fromFirestore` | Already returns safe null for missing/null docs and logs only in debug mode. | T001/T007 | No code change needed in Phase 1. |
| `lib/features/packages/data/models/patient_package_model.dart` | `fromFirestoreForPatient` / `fromFirestoreForAdmin` | Shared parser validates missing/null docs and catches parse exceptions. | T001/T007 | No code change needed in Phase 1. |

### Sensitive Screen Guards

Status: Phase 1 complete.

| File | Screen | Required Roles | Finding | Task | Decision |
|------|--------|----------------|---------|------|----------|
| `lib/features/doctor/medical_records/presentation/screens/add_emr_screen.dart` | `AddEMRScreen` | Active doctor | Existing build guard denies null, inactive, and non-doctor users. | T002/T008/T009 | Added widget coverage for unauthenticated, inactive, wrong-role, and valid doctor access. |
| `lib/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart` | `AddInternalMedicineEMRScreen` | Active doctor | Existing build guard denies null, inactive, and non-doctor users. | T002/T008/T009 | Added widget coverage for unauthenticated, inactive, wrong-role, and valid doctor access. |
| `lib/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart` | `AddMedicalRequestScreen` | Active doctor | Existing build guard denies null, inactive, and non-doctor users. | T002/T008/T009 | Added widget coverage for unauthenticated, inactive, wrong-role, and valid doctor access. |
| `lib/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart` | `AddPrescriptionScreen` | Active doctor | Existing build guard denies null, inactive, and non-doctor users. | T002/T008/T009 | Added widget coverage for unauthenticated, inactive, wrong-role, and valid doctor access. |

### Appointment Booking Transactions

Status: Phase 1 complete.

| File | Flow | Transaction-Backed? | Finding | Task | Decision |
|------|------|---------------------|---------|------|----------|
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart` | `bookAppointment` | Yes | Uses `runTransaction`, creates an `appointment_slots` lock document, aborts when slot already exists, then writes appointment inside the same transaction. | T003/T010/T011 | Existing `test/conflict_validation_test.dart` covers new slot lock and duplicate slot rejection. |
| `lib/shared/providers/appointments_provider.dart` | Booking provider path | Yes | Delegates booking through repository `bookAppointment`. | T003/T011 | No bypass found in Phase 1 audit. |
| `lib/features/patient/appointments/presentation/screens/book_appointment_screen.dart` | Patient booking UI | Yes | UI routes through appointments provider/repository booking path. | T003/T011 | No bypass found in Phase 1 audit. |

### VoIP And Agora Payloads

Status: Phase 1 complete.

| File | Payload/Log Path | Sensitive Data Risk | Task | Decision |
|------|------------------|---------------------|------|----------|
| `functions/index.js` | `sendVoIPNotification` FCM payload | Existing tests prove `agoraToken` and `agoraUid` are omitted from FCM data payloads. | T004/T012/T014 | Added call-log metadata test proving caller names and FCM/VoIP/Agora tokens are not persisted. |
| `functions/index.js` | `sendVoIPNotification` call-log metadata | `notification_dispatched` metadata included `doctorName`. | T004/T012/T014 | Removed `doctorName` from persisted call-log metadata. |
| `functions/index.js` | `logCallEvent` catch path | Catch block dumped raw `logData` JSON if logging failed. | T004/T014 | Replaced raw payload dump with event-type-only diagnostic logging. |
| `functions/index.js` | Missing patient/token error metadata | Error messages/metadata included raw patient identifiers in some paths. | T004/T014 | Replaced patient-specific error text/metadata with high-level sanitized fields. |

### Cloud Function Authorization

Status: Phase 1 complete.

| File | Function | Authorization Source | Finding | Task | Decision |
|------|----------|----------------------|---------|------|----------|
| `functions/index.js` | `startAgoraCall` | `context.auth.uid`, payload `doctorId`, and Firestore appointment `doctorId` | Existing checks rejected missing auth, payload/context mismatch, and appointment owner mismatch before mutation. | T005/T013/T015 | Added transaction-time Firestore ownership recheck before updating call state. |
| `functions/test/integration.test.js` | `startAgoraCall` auth tests | Test context auth plus seeded appointment ownership | Existing tests cover unauthenticated, wrong doctor, and payload mismatch. | T013 | Focused auth tests pass. |

### Connectivity Checks

Status: Phase 2 complete — T019/T020/T021 done.

| File | Write/Callable | Pre-Phase-2 Offline Behavior | Task | Decision |
|------|----------------|------------------------------|------|----------|
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart` | `bookAppointment`, `saveAppointment`, `updateAppointment`, `completeAppointment` | Already had `_hasConnection` preflight via `@ignoreParam ConnectionChecker` on all 4 write paths (lines 144, 344, 566, 956). | T019 | No change required. |
| `lib/core/services/voip_call_service.dart` | VoIP token Firestore writes | No explicit preflight; Firebase SDK queues offline writes. Risk accepted — VoIP token saves are background/non-critical. | T019 | Deferred: low-risk background write; offline SDK queuing is acceptable. |
| `lib/core/services/fcm_service.dart` | FCM token Firestore write | No explicit preflight; onTokenRefresh listener retries on reconnect. | T019 | Deferred: low-risk background write. |
| `lib/features/emr/data/repositories/physiotherapy_emr_repository_impl.dart` | `saveEMR` | No connectivity check — returns Firestore error only on Firebase failure. | T019/T020/T021 | Added `@ignoreParam ConnectionChecker` + `Failure.network` guard before `saveEMR`. |
| `lib/features/emr/data/repositories/internal_medicine_emr_repository_impl.dart` | `saveEMR` | No connectivity check. | T019/T020/T021 | Added connectivity guard before `saveEMR`. |
| `lib/features/emr/data/repositories/nutrition_emr_repository_impl.dart` | `saveEMR` | No connectivity check. | T019/T020/T021 | Added connectivity guard before `saveEMR`. |
| `lib/features/nutrition/data/repositories/nutrition_emr_repository_impl.dart` | `saveEMR`, `lockEMR` | No connectivity check on either write. | T019/T020/T021 | Added connectivity guard before both `saveEMR` and `lockEMR`. |

Offline tests: `test/unit/security/emr_offline_connectivity_test.dart` — 5 tests covering `saveEMR` (×4 repos) and `lockEMR` (nutrition repo).

### Error Boundaries

Status: Phase 2 complete — T022/T023/T024 done (no gaps found).

| File | Screen | Boundary Present? | Task | Decision |
|------|--------|-------------------|------|----------|
| `lib/features/appointments/presentation/screens/doctor_appointments_screen.dart` | Doctor Appointments | ✓ `FeatureErrorBoundary` at line 90 | T022 | No change required. |
| `lib/features/doctor/medical_records/presentation/screens/add_emr_screen.dart` | Add EMR | ✓ `FeatureErrorBoundary` at line 1134 | T022 | No change required. |
| `lib/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart` | Add Internal Medicine EMR | ✓ `FeatureErrorBoundary` at line 210 | T022 | No change required. |
| `lib/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart` | Add Medical Request | ✓ `FeatureErrorBoundary` at line 195 | T022 | No change required. |
| `lib/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart` | Add Prescription | ✓ `FeatureErrorBoundary` at line 143 | T022 | No change required. |
| `lib/features/patient/consultation/presentation/screens/agora_video_call_screen.dart` | Video Call | ✓ `FeatureErrorBoundary` at line 539 | T022 | No change required. |

All 6 medical screens touched by this remediation already have `FeatureErrorBoundary`. Broken-child fallback tested in `test/widget/shared/feature_error_boundary_test.dart`. T023/T024: no new tests or wiring needed.

### Logging And Monitoring

Status: Phase 2 complete — T025/T026/T027 done.

| File | Statement/Path | Risk | Task | Decision |
|------|----------------|------|------|----------|
| `lib/core/domain/usecases/register_doctor_usecase_impl.dart:70-72` | `debugPrint('  - Full Name: $fullName')`, `Email: $email`, `Phone: $phoneNumber` | HIGH — Full PII (name, email, phone) | T025/T027 | Remove these three lines; keep operation-name-only log. |
| `lib/core/data/repositories/doctor_registration_repository_impl.dart:142` | `debugPrint('  - phoneNumber: $phoneNumber')` | HIGH — Full phone number | T025/T027 | Remove the phoneNumber line. |
| `lib/core/services/voip_call_service.dart:1339` | `debugPrint('[VoIPCallService] VoIP token saved for $userId')` | MEDIUM — Full UID | T025/T027 | Mask userId to first-6 chars. |
| `lib/core/services/fcm_service.dart:345` | `debugPrint('✅ FCM token saved to Firestore for user: $userId')` | MEDIUM — Full UID | T025/T027 | Mask userId to first-6 chars. |
| `lib/core/services/fcm_service.dart:512` | `debugPrint('📞 User tapped on missed call notification: $appointmentId')` | MEDIUM — Full appointment UID | T025/T027 | Mask appointmentId to first-6 chars. |
| `lib/core/services/agora_service.dart:296-297` | `debugPrint('User ID: $userId')`, `Appointment ID: $appointmentId` | MEDIUM — Full UIDs in join path | T025/T027 | Mask both IDs to first-6 chars. |
| `lib/core/services/agora_service.dart:350,375,399,420` | `debugPrint('Channel: $channelName, User: $userId')` × 4 error paths | MEDIUM — Full UID in error paths | T025/T027 | Mask userId in all 4 error log lines. |
| `lib/core/services/call_monitoring_service.dart:115` | `debugPrint('User ID: $userId')` | MEDIUM — Full UID | T025/T027 | Mask userId to first-6 chars. |
| `lib/core/services/call_monitoring_service.dart:923,932,941` | `debugPrint('Appointment ID: $appointmentId')` × 3 | MEDIUM — Full appointment UID | T025/T027 | Mask appointmentId to first-6 chars. |
| `lib/core/services/call_monitoring_service.dart:982,991,1000` | `debugPrint('User ID: $userId')` × 3 | MEDIUM — Full UID | T025/T027 | Mask userId to first-6 chars. |
| `lib/core/services/video_consultation_service.dart:197` | `debugPrint('Doctor ID: $doctorId')` | MEDIUM — Full UID | T025/T027 | Mask doctorId to first-6 chars. |
| `lib/core/services/permission_service.dart:470,471` | `debugPrint('Appointment Doctor ID: ${appointment.doctorId}')`, `Current Doctor ID: $doctorId` | MEDIUM — Full UIDs | T025/T027 | Mask both doctorId values to first-6 chars. |
| `lib/core/services/appointment_completion_service.dart:169` | `debugPrint('✅ Confirming appointment completion: $appointmentId')` — missing kDebugMode guard | MEDIUM — Full UID, unguarded | T025/T027 | Add kDebugMode guard and mask appointmentId. |
| `lib/core/domain/usecases/register_doctor_usecase_impl.dart:128` | `debugPrint('  - userId: $doctorId')` | MEDIUM — Full UID | T025/T027 | Mask doctorId to first-6 chars. |
| `lib/core/domain/usecases/approve_doctor_usecase_impl.dart:62,106` | `debugPrint('Approving doctor: $doctorId')`, `userId: $doctorId` | MEDIUM — Full UID | T025/T027 | Mask doctorId to first-6 chars in both lines. |
| `lib/core/data/repositories/doctor_registration_repository_impl.dart:137` | `debugPrint('  - userId: $userId')` | MEDIUM — Full UID | T025/T027 | Mask userId to first-6 chars. |
| `lib/features/emr/data/repositories/physiotherapy_emr_repository_impl.dart:357` | `debugPrint('Patient ID: $patientId')` | MEDIUM — Full patient UID | T025/T027 | Mask patientId to first-6 chars. |
| `lib/features/emr/data/repositories/nutrition_emr_repository_impl.dart:158` | `debugPrint('Patient ID: $patientId')` | MEDIUM — Full patient UID | T025/T027 | Mask patientId to first-6 chars. |
| `lib/features/emr/data/repositories/internal_medicine_emr_repository_impl.dart:380` | `debugPrint('Patient ID: $patientId')` | MEDIUM — Full patient UID | T025/T027 | Mask patientId to first-6 chars. |
| `lib/features/nutrition/data/repositories/nutrition_emr_repository_impl.dart:439` | `debugPrint('Patient ID: $patientId')` | MEDIUM — Full patient UID | T025/T027 | Mask patientId to first-6 chars. |
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart:364` | `debugPrint('Doctor ID: $doctorId')` | MEDIUM — Full UID | T025/T027 | Mask doctorId to first-6 chars. |
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart:573,574` | `debugPrint('Patient ID: $patientId')`, `Doctor ID: ${newAppointment.doctorId}` | MEDIUM — Full UIDs | T025/T027 | Mask both IDs to first-6 chars. |
| `lib/features/patient/home/data/repositories/medical_screening_repository_impl.dart:37,66,78` | Full patientId in not-found, path, and success log messages | MEDIUM — Full patient UID | T025/T027 | Mask patientId to first-6 chars in all three lines. |
| `functions/` | All `console.log`/`console.error` paths reviewed | LOW — No PHI/tokens found | T025 | No changes needed in functions/. |

### Dependency Injection

Status: Phase 2 complete — T028/T029/T030/T031 done.

| File | Service | Unsafe Lookup | Task | Decision |
|------|---------|---------------|------|----------|
| `lib/core/services/agora_service.dart:78-79` | `AgoraService` | `late final CallMonitoringService _callMonitoringService = _callMonitoringServiceInstance ?? getIt<CallMonitoringService>()` — field initializer calls GetIt (violates CLAUDE.md Rule 8). | T028/T030 | Changed constructor to `required CallMonitoringService callMonitoringService`. Removed backing optional field and late final. Removed `injection_container.dart` import. Updated `agora_video_call_screen.dart` to pass `getIt<CallMonitoringService>()` explicitly at call site (screen `initState`, not service constructor). |
| `lib/features/admin/presentation/screens/admin_doctor_detail_screen.dart:61` | `StorageService` | `late final StorageService _storageService` — in a `State` class (UI layer), not a service. | T028 | Deferred: `late final` in StatefulWidget `State.initState` is an accepted Flutter pattern; does not violate service-layer DI rules. |
| `lib/features/patient/consultation/presentation/screens/agora_video_call_screen.dart:48` | `AgoraService` | `late final AgoraService _agoraService` — in a `State` class, initialized in `initState`. | T028 | Acceptable Flutter pattern for `State`; updated call site to pass required `callMonitoringService`. |

T029 coverage: `test/unit/services/agora_service_test.dart` — added "T029" DI test confirming `AgoraService` requires explicit `callMonitoringService` parameter (no GetIt fallback path exists). T031: build_runner ran, wrote 111 outputs; generated config unchanged as expected for `@ignoreParam` params.

### App Check Status

Status: Phase 3 complete.

| Entry Point | Enforced/Exempt/Deferred | Rationale | Task |
|-------------|--------------------------|-----------|------|
| `lib/main.dart` Firebase App Check bootstrap | Deferred | `_firebaseAppCheckEnabled` is currently `false`; activation must wait for Firebase Console provider setup and staged platform validation. | T034/T035 |
| `lib/core/di/firebase_module.dart` Firestore/Functions clients | Deferred | Clients correctly target `databaseId: 'elajtech'` and `europe-west1`; App Check enforcement is not verifiable from client DI alone. | T034/T035 |
| `lib/features/appointments/data/repositories/appointment_repository_impl.dart` | Deferred | Uses injected `elajtech` Firestore/Functions plus auth/connectivity checks; backend callable enforcement remains deferred. | T034/T035 |
| `lib/core/services/video_consultation_service.dart`, `lib/core/services/appointment_completion_service.dart`, `lib/core/services/voip_call_service.dart` | Deferred | Regional callable clients reviewed; do not assume App Check until matching backend callables enforce it. | T034/T035 |
| `functions/index.js::getFunctionsVersion` | Exempted | Deployment diagnostic endpoint returns non-sensitive metadata and must remain callable during deployment verification. | T034/T035 |
| `functions/index.js` client-callable call lifecycle/admin functions | Deferred | Auth/ownership/admin checks remain authoritative; existing TODOs and documentation require `runWith({ enforceAppCheck: true })` only after console and client rollout. | T034/T035 |
| `functions/src/doctor_analytics.js` admin callables | Deferred | Admin auth is required; App Check enforcement is deferred pending Firebase Console provider setup and tests. | T034/T035 |
| Scheduled/background functions in `functions/index.js`, `functions/src/expire_packages.ts`, and `functions/src/doctor_analytics.js` | Exempted | Server-triggered and scheduler-triggered functions are not app-client callable entry points. | T034/T035 |

Documentation: `docs/app-check-security-status.md`.

### SRP And Directionality Cleanup

Status: Phase 3 complete.

| File | Concern | Proposed Change | Task | Decision |
|------|---------|-----------------|------|----------|
| `functions/index.js` | Large mixed VoIP, Agora, appointment lifecycle, admin, and notification responsibilities. | Candidate future split into call lifecycle, notification, appointment completion, and admin account modules. | T036/T037 | Not split in this pass because the exported contracts and emulator-backed tests are high-risk; App Check documentation records rollout order before module movement. |
| `functions/src/doctor_analytics.js` | Large admin analytics/reporting/alert module. | Candidate future split into analytics queries, payout export, and alert evaluation modules. | T036/T037 | Not split in this pass because it is outside the Phase 1/2 touched remediation paths and has broad reporting behavior. |
| `lib/features/doctor/medical_records/presentation/screens/add_emr_screen.dart` | Large EMR screen with mixed physiotherapy, nutrition, and andrology presentation responsibilities plus English clinical content. | Extract a reusable LTR clinical presentation scope and apply it to English clinical sections. | T036/T037/T039/T040 | Added `ClinicalLtrScope` and wrapped the English Andrology form; nutrition retained equivalent explicit LTR behavior through the shared scope. |
| `lib/features/doctor/medical_records/presentation/screens/add_internal_medicine_emr_screen.dart` | English clinical content in RTL app context. | Replace inline `Directionality` with the shared clinical LTR scope. | T036/T037/T039/T040 | Behavior-preserving split completed; public screen contract unchanged. |
| `lib/features/doctor/medical_requests/presentation/screens/add_medical_request_screen.dart` | Clinic-specific medical request UI touched by Phase 2. | Audit for English clinical labels and clinic isolation issues. | T039/T040 | No English clinical labels found; no directionality change required. |
| `lib/features/doctor/prescriptions/presentation/screens/add_prescription_screen.dart` | Clinic-specific prescription UI touched by Phase 2. | Audit for English clinical labels and clinic isolation issues. | T039/T040 | No English clinical labels found; no directionality change required. |

## Verification Results

| Command/Test | Date | Result | Notes |
|--------------|------|--------|-------|
| `flutter test test/unit/security/phi_safe_logging_test.dart test/unit/services/agora_service_test.dart test/unit/services/fcm_service_test.dart test/unit/services/call_monitoring_service_test.dart test/unit/services/voip_call_service_test.dart test/unit/services/voip_logging_property_test.dart test/unit/core/domain/usecases/approve_doctor_usecase_test.dart` | 2026-05-21 | PASS | 219 tests passed. All Phase 2 logging-sanitization paths covered including new T026 PHI-safe logging test (18 tests). |
| `flutter analyze` | 2026-05-21 | PASS | No issues found after Phase 2 T025/T026/T027 logging changes. |
| `flutter test test/unit/security/emr_offline_connectivity_test.dart test/unit/services/agora_service_test.dart test/widget/shared/feature_error_boundary_test.dart test/unit/security/phi_safe_logging_test.dart` | 2026-05-21 | PASS | 88 tests passed. Phase 2 T019–T033: 5 EMR offline connectivity tests, 64 AgoraService DI tests (incl. T029 required-constructor test), 1 ErrorBoundary fallback test, 18 PHI-safe logging tests. |
| `flutter analyze` | 2026-05-21 | PASS | No issues found after Phase 2 T019–T033 changes (connectivity guards, AgoraService DI fix, build_runner). |
| `flutter test "test/unit/shared/models/appointment_model_firestore_test.dart" "test/unit/shared/models/firestore_factory_safety_test.dart" "test/widget/security/sensitive_screen_auth_guard_test.dart" "test/conflict_validation_test.dart"` | 2026-04-28 | PASS | 28 focused Flutter tests passed. |
| `npx jest --config jest.config.js --runInBand test/fcm-notification-payload.test.js` | 2026-04-28 | PASS | 7 notification payload/log sanitization tests passed. |
| `npx jest --config jest.config.js --runInBand test/integration.test.js -t "should reject payload doctorId mismatch with authenticated doctor\|should return error when doctor is not authorized\|should handle missing authentication context"` | 2026-04-28 | PASS | 5 focused authorization tests passed; includes `startAgoraCall` auth rejection coverage and existing complete-appointment auth tests matched by the pattern. |
| `flutter analyze` | 2026-04-28 | PASS | No issues found. |
| `npx jest --config jest.config.js --runInBand test/integration.test.js` | 2026-04-28 | PASS | 26 Cloud Functions integration tests passed after aligning the suite with the secure call lifecycle and increasing the two Windows/emulator-backed property-test timeouts. |
| `flutter test "test/widget/security/sensitive_screen_auth_guard_test.dart" "test/widget/shared/feature_error_boundary_test.dart"` | 2026-04-28 | PASS | 17 focused widget tests passed after the `ClinicalLtrScope` split and directionality cleanup. |
| `flutter analyze` | 2026-04-28 | PASS | No issues found after Phase 3 governance/SRP changes. |
| `npm test --prefix functions` | 2026-04-28 | PASS | 8 Cloud Functions standalone Jest tests passed. |
| Default Firebase usage audit | 2026-04-28 | PASS | No direct default Firestore or default Cloud Functions usage introduced by Phase 3; existing `admin.firestore()` references are pre-existing Functions/test/script code paths. |
| Generated-code annotation audit | 2026-04-28 | PASS | No Freezed, JSON, injectable, singleton, module, or generated-part annotations modified; build_runner not required. |

## Deferrals

| Item | Reason | Risk | Approval |
|------|--------|------|----------|
| Firebase App Check enforcement | Requires Firebase Console provider setup, Flutter activation rollout, callable enforcement changes, and test/emulator updates before production enforcement. | Untrusted app clients are not blocked by App Check yet; mitigated by auth, server-side authorization, `elajtech` database targeting, transactions, and sanitized logging. | Documented in `docs/app-check-security-status.md`; enforcement deferred for staged rollout. |
