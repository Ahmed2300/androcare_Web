# Tasks: Security Audit Remediation

**Input**: `.specify/specs/security-audit-remediation/spec.md`, `.specify/specs/security-audit-remediation/plan.md`, `.specify/specs/security-audit-remediation/checklist.md`, `.specify/specs/security-audit-remediation/analysis.md`

**Prerequisites**: spec.md and plan.md are required. checklist.md and analysis.md must be updated before implementation is considered complete.

**Tests**: Required for critical security and reliability paths because the feature specification requires focused Flutter and Cloud Functions coverage.

**Organization**: Tasks are grouped by risk phase and mapped to user stories: US1 critical access/data safety, US2 reliable failure handling, US3 governance/maintainability.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel when it touches different files or only reads/audits.
- **[Story]**: Maps to `US1`, `US2`, or `US3` from spec.md.
- Each implementation task must include exact file paths after the audit identifies them.

## Path Conventions

- **Flutter app**: `lib/` at repository root.
- **Cloud Functions**: `functions/` at repository root.
- **Flutter tests**: `test/` at repository root.
- **Functions tests**: `functions/test/` or the existing Functions test directory.
- **Documentation**: `.specify/specs/security-audit-remediation/`, `specs/security-audit-remediation/`, and `docs/`.

---

## Phase 1: Critical Safety (Priority P1)

**Goal**: Close the highest-risk auth, Firestore parsing, VoIP payload, Cloud Functions authorization, and appointment transaction findings.

**Independent Test**: Focused malformed-document tests, sensitive-screen guard tests, appointment transaction audit/tests, and Functions tests for token-free payloads and server-side call ownership all pass.

### Audit And Target Identification

- [X] T001 [P] [US1] Audit `fromFirestore` factories under `lib/` and list exact models needing hardening in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T002 [P] [US1] Audit sensitive medical screens under `lib/features/` and list screens requiring independent auth guard coverage in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T003 [P] [US1] Audit appointment booking and slot reservation writes under `lib/` and `functions/` and record transaction-backed vs bypass paths in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T004 [P] [US1] Audit Agora/VoIP notification construction and logging under `lib/` and `functions/` and record payload/logging risks in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T005 [P] [US1] Audit `startAgoraCall` and related callable authorization paths in `functions/` and record ownership gaps in `.specify/specs/security-audit-remediation/analysis.md`.

### Firestore Parsing Tests And Fixes

- [X] T006 [P] [US1] Add or update malformed-document tests for audited Firestore factories in `test/`, covering missing snapshot, null data, wrong-typed data, and safe debug-only stack trace behavior.
- [X] T007 [US1] Harden audited `fromFirestore` factories in `lib/` with `snapshot.exists`, `data() != null`, safe parsing errors, and sanitized debug-only stack traces.

### Sensitive Screen Guards

- [X] T008 [P] [US1] Add or update widget/provider tests in `test/` for each audited sensitive screen covering unauthenticated, inactive, wrong-role, and valid access.
- [X] T009 [US1] Implement or correct screen-level authorization guards in audited sensitive screens under `lib/features/` without rendering partial PHI while auth is loading or denied.

### Appointment Transaction Safety

- [X] T010 [P] [US1] Add or update focused tests proving audited appointment booking paths use a transaction-backed `bookAppointment` flow and reject duplicate slot booking.
- [X] T011 [US1] Route audited appointment booking bypass paths through Firestore transactions in the relevant `lib/` repositories/services or `functions/` callables.

### VoIP Payload And Cloud Function Authorization

- [X] T012 [P] [US1] Add Cloud Functions tests in `functions/test/` proving call notification payloads and logs do not contain Agora tokens, FCM tokens, PushKit tokens, raw payloads, PHI, or PII.
- [X] T013 [P] [US1] Add Cloud Functions tests in `functions/test/` proving `startAgoraCall` rejects unauthenticated callers, mismatched `doctorId`, and appointments not owned by `context.auth.uid`.
- [X] T014 [US1] Sanitize audited VoIP/Agora payloads and logs in `functions/` and any touched Flutter call services under `lib/`.
- [X] T015 [US1] Harden `startAgoraCall` authorization in `functions/` so ownership is derived from Firestore in `databaseId: 'elajtech'`, not trusted client payload values.

### Phase 1 Verification

- [X] T016 [US1] Run focused Flutter tests for Phase 1 changed paths and record results in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T017 [US1] Run focused Cloud Functions tests for Phase 1 changed paths and record results in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T018 [US1] Run `flutter analyze` and resolve all errors, warnings, and infos introduced or exposed by Phase 1.

**Checkpoint**: Critical safety findings are fixed or explicitly documented as deferred with owner-approved rationale.

---

## Phase 2: Reliability (Priority P2)

**Goal**: Make write/callable failures, rendering failures, logging, and dependency initialization fail safely.

**Independent Test**: Offline preflight tests, ErrorBoundary tests, sanitized logging tests, and DI construction tests pass for all changed paths.

### Connectivity Checks

- [X] T019 [P] [US2] Audit Firestore writes and Cloud Function invocations touched by Phase 1 for missing connectivity preflight and record exact files in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T020 [P] [US2] Add or update tests for offline write/callable behavior in focused `test/` paths.
- [X] T021 [US2] Add connectivity wrapper checks before audited writes and callable calls in the relevant `lib/` repositories/services/providers.

### Error Boundaries

- [X] T022 [P] [US2] Audit top-level medical screens touched by this remediation for ErrorBoundary coverage and record gaps in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T023 [P] [US2] Add widget tests that inject a broken child into audited medical screens and verify localized fallback behavior.
- [X] T024 [US2] Add or wire feature-level ErrorBoundary coverage for audited medical screens under `lib/features/`.

### Sanitized Logs And Monitoring

- [X] T025 [P] [US2] Audit `debugPrint`, `print`, `console.log`, Crashlytics, and monitoring writes touched by this remediation and list risky statements in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T026 [P] [US2] Add focused tests or assertions for sanitized logging/monitoring paths where the repository already supports such tests.
- [X] T027 [US2] Sanitize audited logs and monitoring metadata in `lib/` and `functions/` so only non-sensitive IDs, event names, error codes, timings, and high-level states are emitted.

### Dependency Injection Safety

- [X] T028 [P] [US2] Audit service-level `late final` GetIt lookups and direct Firebase singleton field initializers touched by this remediation and list exact files in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T029 [P] [US2] Add or update construction/provider tests for services changed from unsafe lookup to constructor injection.
- [X] T030 [US2] Replace audited unsafe `late final` GetIt lookups with constructor injection or safe registered dependencies.
- [X] T031 [US2] Run `dart run build_runner build --delete-conflicting-outputs` if any injectable annotations, modules, constructors, Freezed models, or JSON annotations changed.

### Phase 2 Verification

- [X] T032 [US2] Run focused Flutter tests for Phase 2 changed paths and record results in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T033 [US2] Run `flutter analyze` and resolve all errors, warnings, and infos introduced or exposed by Phase 2.

**Checkpoint**: Reliability findings are fixed or explicitly documented as deferred with owner-approved rationale.

---

## Phase 3: Governance And SRP (Priority P3)

**Goal**: Document Firebase protection posture and reduce high-risk coupling in small behavior-preserving changes.

**Independent Test**: Documentation is complete, refactor tests pass, analysis is clean, and no user-facing behavior changes except directionality corrections.

### App Check Documentation

- [X] T034 [P] [US3] Audit Firebase entry points under `lib/` and `functions/` and document App Check status in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T035 [US3] Create or update App Check documentation in `docs/` with each reviewed entry point marked enforced, exempted, or deferred with rationale.

### Behavior-Preserving File Splits

- [X] T036 [P] [US3] Identify large VoIP, Agora, Functions, EMR, and monitoring files that are safe to split and record risk/order in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T037 [US3] Split only approved large files in small behavior-preserving steps, preserving public contracts and existing tests.
- [X] T038 [US3] Run focused tests after each behavior-preserving split and record results in `.specify/specs/security-audit-remediation/analysis.md`.

### Clinic Isolation And Directionality

- [X] T039 [P] [US3] Audit clinic-specific code and English clinical content touched by this remediation for Clinic Isolation and LTR/RTL gaps.
- [X] T040 [US3] Complete Clinic Isolation and LTR/RTL cleanup only for files touched by this remediation, adding explicit `Directionality(textDirection: TextDirection.ltr)` where required.

### Final Verification

- [X] T041 [US3] Run `flutter analyze` and resolve all errors, warnings, and infos.
- [X] T042 [US3] Run relevant `flutter test` suites and record results in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T043 [US3] Run relevant Cloud Functions Jest tests and record results in `.specify/specs/security-audit-remediation/analysis.md`.
- [X] T044 [US3] Verify no direct default Firestore or default Cloud Functions usage was introduced.
- [X] T045 [US3] Verify no generated-code annotations were modified without build_runner output.
- [X] T046 [US3] Complete `.specify/specs/security-audit-remediation/checklist.md` and mirror updated docs to `specs/security-audit-remediation/`.

**Checkpoint**: Security audit remediation is ready for review.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1**: Starts immediately and blocks completion of all lower-priority remediation.
- **Phase 2**: Can start after Phase 1 target files are known; implementation should avoid conflicting with Phase 1 edits.
- **Phase 3**: Starts after critical safety and reliability changes are stable, except App Check documentation audit can run in parallel.

### Within Each Phase

- Audit tasks identify exact files before implementation tasks edit them.
- Tests should be added or updated before or alongside the implementation they validate.
- Generated-code changes require build_runner before verification.
- Each checkpoint must be independently testable before proceeding.

### Parallel Opportunities

- T001-T005 can run in parallel because they are read-only audits.
- T006, T008, T010, T012, and T013 can run in parallel after audit outputs identify target files.
- T019, T022, T025, and T028 can run in parallel after Phase 1 file targets are known.
- T034, T036, and T039 can run in parallel with each other during Phase 3.

## Notes

- `important-rules.md` remains final authority for all security and stability rules.
- If any task conflicts with existing shipped behavior, document the conflict in `analysis.md` and stop for human decision before changing behavior.
- Do not broaden Phase 3 refactors beyond files already justified in `analysis.md`.
