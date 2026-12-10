# Feature Specification: Security Audit Remediation

**Feature Branch**: `security-audit-remediation`  
**Created**: 2026-04-28  
**Status**: Draft  
**Input**: User description: "Security Audit Remediation"

## User Scenarios & Testing

### User Story 1 - Critical Access And Data Safety (Priority: P1)

As a patient, doctor, or admin, I need protected medical data and appointment state changes to remain safe even when requests are malformed, unauthorized, concurrent, or partially offline.

**Why this priority**: These findings affect PHI exposure, authorization bypass, appointment double-booking, and app crashes in medical workflows.

**Independent Test**: Run focused Flutter and Cloud Functions tests that exercise malformed Firestore documents, sensitive-screen authorization, appointment booking concurrency, and call-start authorization.

**Acceptance Scenarios**:

1. **Given** a Firestore document is missing, malformed, or has null data, **When** a `fromFirestore` factory parses it, **Then** the app fails safely with a controlled error and debug-only stack trace without leaking sensitive data.
2. **Given** a user is unauthenticated, inactive, or has the wrong role, **When** they navigate directly to a sensitive medical screen, **Then** the screen denies access before rendering PHI.
3. **Given** two patients try to book the same doctor slot concurrently, **When** booking is attempted, **Then** only one transaction succeeds and the losing request receives a clear conflict failure.
4. **Given** a doctor starts an Agora call, **When** `startAgoraCall` runs, **Then** the backend authorizes against Firestore ownership and notification payloads do not expose Agora tokens.

---

### User Story 2 - Reliable Failure Handling (Priority: P2)

As a user, I need network, function, and widget failures to show clear safe states instead of leaving medical workflows stuck, crashing, or silently failing.

**Why this priority**: Reliability failures can cause missed calls, duplicate writes, confusing loading states, and unsafe retry behavior.

**Independent Test**: Simulate offline writes, callable failures, rendering exceptions, missing FCM tokens, and sanitized monitoring paths.

**Acceptance Scenarios**:

1. **Given** the device is offline, **When** the app attempts a Firestore write or Cloud Function call, **Then** it returns a localized network failure without starting an irreversible operation.
2. **Given** a top-level medical feature widget throws, **When** the screen renders, **Then** an ErrorBoundary displays a localized fallback and prevents a red-screen crash.
3. **Given** diagnostic logging or monitoring records an error, **When** the message is emitted, **Then** it contains only sanitized metadata and no PHI, PII, raw payloads, or tokens.
4. **Given** a service depends on Firestore, Functions, messaging, or other registered services, **When** it is constructed, **Then** dependencies are constructor-injected or otherwise safely registered without unsafe `late final` GetIt lookups.

---

### User Story 3 - Governance And Maintainability Cleanup (Priority: P3)

As an engineering maintainer, I need the remediation to document security posture and reduce high-risk coupling without changing user-facing medical behavior.

**Why this priority**: Governance and SRP cleanup lowers future defect risk after critical safety and reliability fixes are stable.

**Independent Test**: Review documentation, file splits, and UI directionality changes to confirm behavior remains unchanged and project rules are traceable.

**Acceptance Scenarios**:

1. **Given** a Firebase entry point exists, **When** security posture is reviewed, **Then** App Check status is documented as enforced, exempted, or intentionally deferred with a reason.
2. **Given** a large VoIP, Agora, Functions, EMR, or monitoring file is split, **When** tests and analysis run, **Then** behavior remains unchanged and responsibilities are clearer.
3. **Given** English clinical content appears in RTL app context, **When** the UI renders, **Then** that content is wrapped with explicit LTR directionality where required.

## Edge Cases

- Direct deep-link navigation to EMR, prescriptions, lab requests, radiology reports, appointment notes, or call screens while auth state is still loading.
- Firestore snapshots that exist but contain null, partially migrated, or wrong-typed fields.
- Simultaneous slot booking attempts from multiple devices or app retries.
- Cloud Function requests with valid auth but client-supplied doctor, patient, role, or ownership values that do not match server-side Firestore data.
- Notification, FCM, PushKit, or Agora payloads that include sensitive values during retry, logging, or monitoring.
- Offline state changes that start while the UI is already showing a loading state.
- Build-runner generated files becoming stale after entity, JSON, injectable, or module changes.

## Requirements

### Functional Requirements

- **FR-001**: All modified Firestore `fromFirestore` factories MUST verify `snapshot.exists` and `snapshot.data() != null` before parsing.
- **FR-002**: Malformed Firestore parsing failures MUST avoid PHI/PII leakage and MUST print stack traces only in debug mode.
- **FR-003**: Sensitive medical screens MUST independently guard access for unauthenticated, inactive, wrong-role, and valid-user scenarios.
- **FR-004**: All appointment slot booking and slot reservation writes MUST use Firestore transactions.
- **FR-005**: Any appointment booking bypass path that uses separate non-transactional `set()` or `update()` calls MUST be removed or routed through the transaction-backed booking path.
- **FR-006**: Cloud Functions that mutate calls, appointments, EMR, prescriptions, lab, radiology, devices, packages, users, or notifications MUST derive authorization from `context.auth.uid` and trusted Firestore data.
- **FR-007**: `startAgoraCall` MUST authorize the caller against server-side appointment ownership before returning Agora credentials or sending notifications.
- **FR-008**: VoIP, FCM, PushKit, and call notification payloads MUST NOT include Agora tokens, raw sensitive payloads, PHI, PII, FCM tokens, or PushKit tokens in logs or monitoring.
- **FR-009**: All Flutter Cloud Function clients touched by this remediation MUST use `FirebaseFunctions.instanceFor(region: 'europe-west1')` or an injected equivalent.
- **FR-010**: All Firestore clients touched by this remediation MUST use the `elajtech` database through injected Firestore or `FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'elajtech')`.
- **FR-011**: Writes and callable invocations touched by this remediation MUST check connectivity first and return a clear `NetworkFailure` or localized equivalent when offline.
- **FR-012**: Top-level medical feature screens touched by this remediation MUST have ErrorBoundary coverage or an equivalent localized fallback.
- **FR-013**: Diagnostic logs and monitoring metadata touched by this remediation MUST be sanitized and MUST NOT contain PHI, PII, credentials, tokens, raw request payloads, or full Firestore documents.
- **FR-014**: Unsafe service-level `late final` GetIt lookups touched by this remediation MUST be replaced with constructor injection or safe registered dependencies.
- **FR-015**: Firebase App Check status MUST be documented for all Firebase entry points reviewed in this remediation.
- **FR-016**: Behavior-preserving file splits MUST keep existing public contracts stable unless a task explicitly documents and tests the contract change.
- **FR-017**: English clinical content touched during this remediation MUST use explicit LTR wrappers when rendered inside RTL contexts.
- **FR-018**: Any modified `@freezed`, `@JsonSerializable`, `@injectable`, `@lazySingleton`, `@singleton`, or `@module` code MUST be followed by build_runner and generated-file verification.

### Non-Functional Requirements

- **NFR-001 Security**: The remediation MUST follow `important-rules.md` as final authority and the `.specify/memory/constitution.md` security principles.
- **NFR-002 Stability**: User-facing medical workflows MUST not change beyond safer failure, denial, retry, and fallback states.
- **NFR-003 Testability**: Critical safety changes MUST include focused Flutter or Cloud Functions automated tests.
- **NFR-004 Observability**: Logs MUST remain useful for debugging through sanitized IDs, event names, error codes, operation names, timings, and high-level state transitions.
- **NFR-005 Incrementality**: Phase 3 refactors MUST be small, behavior-preserving, and independently verifiable.

### Key Entities

- **User/Auth State**: Existing authenticated user model, role, active status, and permissions used by route and screen-level guards.
- **Appointment Slot**: Existing doctor availability slot that must be reserved atomically with appointment creation.
- **Appointment**: Existing booking record anchoring patient, doctor, status, call metadata, and clinical workflow transitions.
- **Sensitive Screen**: Any UI that displays or mutates PHI, including EMR, prescriptions, lab requests, radiology reports, appointment notes, and call-related medical context.
- **Call Session Payload**: Backend-generated Agora and notification metadata used for VoIP calls, excluding tokens from logs and push-visible payloads.
- **Firebase Entry Point**: Firestore, Cloud Functions, FCM, PushKit, Crashlytics, and any other Firebase-backed integration reviewed by this remediation.

## Success Criteria

### Measurable Outcomes

- **SC-001**: Focused malformed-document tests pass for all hardened `fromFirestore` factories changed in this remediation.
- **SC-002**: Sensitive-screen guard tests cover unauthenticated, inactive, wrong-role, and valid access scenarios for each screen changed in this remediation.
- **SC-003**: Appointment booking audit confirms no reviewed booking flow reserves slots outside a Firestore transaction.
- **SC-004**: Cloud Functions tests prove `startAgoraCall` rejects unauthorized ownership and call payload assertions prove no Agora tokens are exposed.
- **SC-005**: Focused offline, ErrorBoundary, logging, and DI tests pass for all changed reliability paths.
- **SC-006**: `flutter analyze` reports zero errors, warnings, and infos after substantial Flutter changes.
- **SC-007**: Relevant Flutter unit/widget tests and relevant Cloud Functions Jest tests pass before the remediation is considered complete.

## Assumptions

- Existing production architecture, collections, callable names, and medical workflows remain in place unless a task explicitly states a behavior-preserving refactor.
- `important-rules.md` is the final source of truth when any duplicate rules conflict.
- The active Cloud Functions backend is `functions/` and callable functions are deployed in `europe-west1`.
- The authorized Firestore database is `databaseId: 'elajtech'`, not the default database.
- Security audit remediation can be delivered incrementally by risk priority: critical safety, reliability, then governance and SRP cleanup.
