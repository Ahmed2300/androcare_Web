# Implementation Plan: Security Audit Remediation

**Branch**: `security-audit-remediation` | **Date**: 2026-04-28 | **Spec**: `.specify/specs/security-audit-remediation/spec.md`  
**Input**: Feature specification from `.specify/specs/security-audit-remediation/spec.md`

## Summary

Remediate high-priority security audit findings across Flutter and Cloud Functions while preserving current medical workflows. The work is risk-ordered: first close critical auth, Firestore parsing, VoIP payload, Cloud Functions authorization, and appointment concurrency issues; then improve offline handling, error boundaries, sanitized logging, and dependency injection; finally document App Check posture and split high-risk large files in behavior-preserving steps.

## Technical Context

**Language/Version**: Dart SDK ^3.10.4 / Flutter 3.x, Node.js 20 Cloud Functions  
**Primary Dependencies**: flutter_riverpod, cloud_firestore, cloud_functions, firebase_auth, firebase_messaging, firebase_crashlytics, connectivity_plus, injectable/GetIt, agora_rtc_engine, flutter_callkit_incoming, firebase-admin, firebase-functions  
**Storage**: Firebase Firestore using `databaseId: 'elajtech'`, Firebase Cloud Storage where already used, existing monitoring/log collections  
**Testing**: `flutter analyze`, focused `flutter test` suites, Cloud Functions Jest tests via `npm test --prefix functions` or the repository-supported focused Jest command  
**Target Platform**: Flutter Android/iOS/Web where existing screens apply, Firebase Cloud Functions in `europe-west1`  
**Project Type**: Mobile app with backend functions  
**Performance Goals**: no new UI-thread blocking; booking transactions and authorization checks must remain responsive under normal retry/concurrency; no broad refactors before critical fixes  
**Constraints**: `important-rules.md` final authority, no default Firestore or default Functions usage, no PHI/PII/token logging, Clean Architecture boundaries, Riverpod-first state management, build_runner after generated-code annotations change  
**Scale/Scope**: targeted security remediation across auth guards, model parsing, appointment booking, Agora/VoIP, Cloud Functions authorization, connectivity, error boundaries, logging, DI, App Check documentation, and SRP cleanup

## Constitution Check

*GATE: Must pass before implementation and re-check after each substantial phase.*

| Principle | Status | Notes |
|-----------|--------|-------|
| I. Project Architecture and Code Layers | PASS | UI guards stay in Presentation, business rules in providers/use cases, data access in repositories or Cloud Functions. |
| II. State Management | PASS | New or changed Flutter state uses Riverpod patterns already present in the app. |
| III. Code Quality and Standards | PASS | Critical fixes are minimal; Phase 3 file splits are behavior-preserving and incremental. |
| IV. Documentation and Comments | PASS | App Check posture and non-obvious security behavior must be documented. |
| V. Security and Protection of Medical Data | PASS | Primary purpose is to enforce auth, token safety, database targeting, and sensitive logging rules. |
| VI. Performance and Responsiveness | PASS | No heavy work in build methods; connectivity and transaction checks are bounded and targeted. |
| VII. UX/UI | PASS | Workflow changes are limited to safer denial, fallback, localized error, and retry states. |
| VIII. Testing and Reliability | PASS | Critical fixes require focused Flutter or Functions tests. |
| IX. Integration with Existing Project Structure | PASS | Uses existing `lib/`, `functions/`, and `test/` layout; avoids radical moves. |
| X. Using Spec Kit Itself | PASS | Spec, plan, checklist, tasks, analysis, and implementation are tracked under `.specify/specs/security-audit-remediation/`. |
| XI. Decision Governance | PASS | Ambiguities and deferred App Check or refactor decisions must be documented. |
| XII. Telemedicine and Call Lifecycle Governance | PASS | VoIP and Agora tasks preserve server-side authorization and token minimization. |

**No violations to justify.**

## Architecture

Flutter changes preserve Clean Architecture boundaries:

- Presentation: screen-level authorization guards, ErrorBoundary wrappers, localized fallback UI.
- Domain/providers/use cases: access decisions, connectivity preflight orchestration, error state mapping.
- Data/repositories/services: Firestore transaction usage, callable invocations, dependency injection, sanitized diagnostics.
- Cloud Functions: authoritative authorization for call, appointment, and medical mutations using `context.auth.uid` plus Firestore ownership in `databaseId: 'elajtech'`.

## Phase 1: Critical Safety

1. Harden Firestore model parsing with `exists`, `data != null`, typed parsing failures, and debug-only stack traces.
2. Add sensitive-screen authorization coverage for unauthenticated, inactive, wrong-role, and valid access.
3. Audit all appointment booking flows and close any non-transactional slot-reservation bypass paths.
4. Add Cloud Functions tests proving call payloads never contain Agora tokens.
5. Harden and test `startAgoraCall` authorization so server-side Firestore ownership is authoritative.

## Phase 2: Reliability

1. Add connectivity checks before writes and callable invocations touched by this remediation.
2. Add or verify local feature-level ErrorBoundary coverage for critical medical screens touched by the work.
3. Sanitize logs and monitoring metadata, especially Crashlytics, Cloud Functions logs, FCM payload handling, and call monitoring.
4. Replace unsafe service-level `late final` GetIt lookups with constructor injection or safe registered dependencies.

## Phase 3: Governance And SRP

1. Document App Check status for all reviewed Firebase entry points.
2. Split large VoIP, Agora, Functions, EMR, and monitoring files only in small behavior-preserving steps.
3. Complete Clinic Isolation and LTR/RTL cleanup where touched by remediation.

## Project Structure

### Documentation (this feature)

```text
.specify/specs/security-audit-remediation/
├── spec.md
├── plan.md
├── checklist.md
├── analysis.md
└── tasks.md

specs/security-audit-remediation/
├── spec.md              # mirror for existing repo convention
├── plan.md              # mirror for existing repo convention
├── checklist.md         # mirror for existing repo convention
├── analysis.md          # mirror for existing repo convention
└── tasks.md             # mirror for existing repo convention
```

### Source Code (repository root)

```text
lib/
├── core/
├── features/
├── shared/
└── main.dart

functions/
├── index.js
├── src/
└── test/

test/
├── unit/
├── widget/
└── integration/

docs/
└── app-check-security-status.md        # if no existing App Check doc fits
```

**Structure Decision**: keep fixes inside existing feature/service/repository boundaries. Do not introduce a new security module unless repeated logic proves it is shared and testable.

## Complexity Tracking

No constitution violations are planned. If a later task requires a broad refactor or public API change, document it in `analysis.md` before implementation.

## Verification Commands

1. Run `dart run build_runner build --delete-conflicting-outputs` when `@freezed`, `@JsonSerializable`, `@injectable`, `@lazySingleton`, `@singleton`, or `@module` changes.
2. Run `flutter analyze` after each substantial Flutter batch and before completion.
3. Run `flutter test` or focused test paths after each Flutter batch.
4. Run `npm test --prefix functions` after Cloud Functions changes, or document the supported focused Jest command if the package script is absent.
5. Verify no default Firestore or default Cloud Functions usage is introduced.
6. Verify no generated-code annotations were changed without regenerated outputs.

## Implementation Strategy

### MVP First: Phase 1 Only

1. Complete critical parsing, auth guard, appointment transaction, VoIP payload, and `startAgoraCall` authorization tasks.
2. Run focused tests plus `flutter analyze` and relevant Functions tests.
3. Stop and validate that no user-facing workflow changed except safer failure states.

### Incremental Delivery

1. Phase 1: critical safety fixes and tests.
2. Phase 2: reliability fixes and tests.
3. Phase 3: governance documentation and behavior-preserving SRP cleanup.
4. Each phase must be independently reviewable and must not require later phases to be safe.

### Parallel Team Strategy

After Phase 1 audit tasks identify exact files, Flutter guard/tests, Cloud Functions tests, appointment transaction audit, and logging sanitization can proceed in parallel if they touch different files.
