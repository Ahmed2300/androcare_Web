# Feature Specification: PHI Screen Route Guards

**Feature Branch**: `015-phi-route-guards`  
**Created**: 2026-05-22  
**Status**: Draft  
**Input**: route_guards_sensitive_screens — Independent authorization checks on all PHI-bearing screens

---

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Unauthenticated Access Blocked (Priority: P1)

A user whose session has expired (or who navigates directly via deep link while logged out) attempts to open a sensitive screen such as the EMR viewer or Prescription viewer. The app must block the screen instantly and redirect to login without revealing any patient data.

**Why this priority**: This is the primary security requirement. Any session expiry that leaves PHI visible is an immediate compliance breach.

**Independent Test**: Navigate directly to EMRScreen while unauthenticated — the screen must show the access-denied state (no PHI rendered).

**Acceptance Scenarios**:

1. **Given** no authenticated session exists, **When** the user navigates to EMRScreen, **Then** AccessDeniedWidget is displayed and no PHI content is rendered.
2. **Given** no authenticated session exists, **When** the user navigates to PrescriptionScreen, **Then** AccessDeniedWidget is displayed immediately.
3. **Given** no authenticated session exists, **When** the user follows a deep link to VideoCallScreen, **Then** AccessDeniedWidget is shown without initiating any call resources.

---

### User Story 2 — Inactive Account Blocked with Clear Message (Priority: P1)

A doctor or patient whose account has been deactivated by an administrator tries to open a PHI screen. The screen must show a localized message explaining the account is disabled and must not render any medical data.

**Why this priority**: Account deactivation is an administrative security control. If it is not enforced at screen level, a deactivated user retains full access until the app restarts.

**Independent Test**: Log in with an account where `isActive == false`, navigate to PrescriptionScreen — the disabled-account message must appear in both Arabic and English.

**Acceptance Scenarios**:

1. **Given** the authenticated user has `isActive == false`, **When** any of the six sensitive screens loads, **Then** a bilingual message is shown: "الحساب معطّل، برجاء التواصل مع الدعم." / "Account disabled. Please contact support." and no PHI is rendered.
2. **Given** an active session that becomes inactive mid-session (auth state changes), **When** the currently displayed PHI screen rebuilds, **Then** the disabled message replaces the content reactively without requiring a restart.

---

### User Story 3 — Wrong-Role Access Blocked (Priority: P2)

A patient attempts to open AppointmentNotesScreen or a screen that requires the `doctor` role. The app must deny access with a generic access-denied message without hinting at what data exists behind the screen.

**Why this priority**: Role enforcement prevents horizontal privilege escalation between patient and doctor views of PHI.

**Independent Test**: Log in as a `patient` user, navigate to AppointmentNotesScreen (doctor-only) — AccessDeniedWidget must be displayed with no note content rendered.

**Acceptance Scenarios**:

1. **Given** a patient user (UserType.patient), **When** they navigate to AppointmentNotesScreen (doctor-only), **Then** AccessDeniedWidget is shown without revealing any appointment note data.
2. **Given** a doctor user, **When** they navigate to a patient-only screen, **Then** AccessDeniedWidget is shown.
3. **Given** a user with an unknown or unrecognized `userType`, **When** they attempt to access any sensitive screen, **Then** AccessDeniedWidget is displayed and the event is logged (no PHI in log).

---

### User Story 4 — Authorized Access Renders Fully (Priority: P1)

An authenticated, active user with the correct role opens a PHI screen. The screen must render its full content without any delay, extra loading state, or security prompt — the guard check is transparent and synchronous.

**Why this priority**: Guards must not degrade the user experience for legitimate access. Any added latency or flicker violates NFR-03.

**Independent Test**: Log in as an active doctor, navigate to EMRScreen — the screen content must render on the first frame with no intermediate access-denied flash.

**Acceptance Scenarios**:

1. **Given** an authenticated, active doctor, **When** they open EMRScreen, **Then** the full EMR content renders immediately with no access-denied interstitial.
2. **Given** an authenticated, active patient, **When** they open PrescriptionScreen for their own prescriptions, **Then** the content renders fully.
3. **Given** an auth state change that restores valid credentials (e.g., token refresh), **When** the screen rebuilds, **Then** full content is shown again reactively.

---

### User Story 5 — Real-Time Auth State Propagation (Priority: P2)

A user is viewing a PHI screen and their auth state changes (session revoked by server, account deactivated remotely). Without restarting the app, the screen must switch to the access-denied state immediately on the next rebuild triggered by the provider change.

**Why this priority**: Static guards checked only at screen entry leave a window where revoked access is still visible.

**Independent Test**: Mock the `authProvider` to emit a state change (user set to null) while EMRScreen is displayed — the screen must re-render to AccessDeniedWidget within one frame.

**Acceptance Scenarios**:

1. **Given** a PHI screen is open and rendering content, **When** `authProvider` emits `user == null`, **Then** the screen switches to AccessDeniedWidget on the next build cycle.
2. **Given** a PHI screen is open, **When** `authProvider` emits `user.isActive == false`, **Then** the disabled-account message appears without requiring navigation.

---

### Edge Cases

- What happens when `authProvider` is in a loading/transitional state? → Show `LoadingWidget`; never show PHI during auth resolution. (Formalized as FR-010; requires 1 widget test per screen.)
- What happens on cold start with a deep link directly to a PHI screen? → Guard fires on first `build()` call; AuthWrapper's prior resolution does not bypass screen-level guard.
- What happens if `user.userType` is null or an unrecognized value? → Treat as unauthorized; show AccessDeniedWidget; log event type without PHI.
- What happens when AccessDeniedWidget's back button is pressed and there is no navigation history? → Navigate to the app's root (home/splash) rather than crash.
- What happens if a screen is pushed multiple times in the navigation stack while auth is changing? → Each instance independently evaluates the guard on every `build()`.

---

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST check `authProvider` state at the start of `build()` in each of the six target screens before rendering any content.
- **FR-002**: The system MUST display `AccessDeniedWidget` (with no PHI content) when the current user is `null`.
- **FR-003**: The system MUST display a bilingual disabled-account message when `user.isActive == false`, blocking all PHI rendering.
- **FR-004**: The system MUST display `AccessDeniedWidget` when the user's `userType` does not meet the screen's required role. `UserType.admin` is treated as unauthorized on all six PHI screens (same outcome as wrong role).
- **FR-005**: The system MUST NOT display any partial PHI content while the authorization check is in progress or unresolved.
- **FR-006**: The system MUST provide a reusable `AccessDeniedWidget` component at `lib/core/widgets/access_denied_widget.dart`. Its bilingual strings MUST be sourced from the existing app localization system (ARB files / AppLocalizations), not hardcoded. The widget displays a back/home navigation button.
- **FR-007**: All guards MUST react to `authProvider` state changes in real time — a change in auth state must trigger a rebuild that applies the guard without requiring app restart or manual navigation.
- **FR-008**: The system MUST NOT log any PHI, PII, or sensitive identifiers in guard-related debug output.
- **FR-009**: Guards MUST function correctly on cold start and when the screen is reached via deep link.
- **FR-010**: When `authProvider` is in a loading or transitional state (user not yet resolved), each of the six PHI screens MUST display `LoadingWidget` — no PHI content and no `AccessDeniedWidget` must be shown prematurely. Each screen must have a dedicated widget test for this scenario.

**Target screens** (one guard required on each):
1. `EMRScreen` — requires authenticated active user; doctor role for write operations
2. `PrescriptionScreen` — requires authenticated active user
3. `VideoCallScreen` — requires authenticated active user (auth + active only; no participant membership check in screen guard)
4. `LabRequestScreen` — requires authenticated active user
5. `RadiologyScreen` — requires authenticated active user
6. `AppointmentNotesScreen` — requires authenticated active doctor

### Key Entities

- **AuthState**: Holds `user` (nullable), `isAuthenticated` flag; consumed via `ref.watch(authProvider)`.
- **UserModel**: Contains `isActive` (bool), `userType` (enum: doctor/patient/admin/unknown); drives all guard decisions. For PHI screen guards: `doctor` = authorized on doctor-required screens; `patient` = authorized on patient-accessible screens; `admin` and `unknown` = always unauthorized on all six PHI screens.
- **AccessDeniedWidget**: Shared fallback UI — accepts optional `message` override; displays back/home button; emits no PHI.
- **GuardDecision**: Logical outcome of a screen-level check — one of: `authorized`, `unauthenticated`, `inactive`, `wrongRole`.

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Zero PHI is rendered on any of the six target screens when the user is unauthenticated, inactive, wrong role, or auth is loading — verified by 30 widget tests (5 scenarios × 6 screens) all passing.
- **SC-002**: Guard evaluation adds zero perceptible latency to screen load time for authorized users — no async operations are introduced; the check completes within the synchronous `build()` call.
- **SC-003**: Auth state changes (session expiry, account deactivation) are reflected on open PHI screens within one rebuild cycle — no app restart required.
- **SC-004**: All 700+ existing tests continue to pass after implementation — zero regressions.
- **SC-005**: `flutter analyze` reports zero errors, warnings, or info messages after all changes are applied.
- **SC-006**: `AccessDeniedWidget` passes its own independent widget test covering: standalone rendering, back-button behavior, and bilingual message display.

---

## Clarifications

### Session 2026-05-22

- Q: When a user with `UserType.admin` navigates to any of the six PHI screens, what should the guard do? → A: Admin is blocked on all 6 PHI screens — `AccessDeniedWidget` shown (same as wrong role).
- Q: Should the auth loading/transitional state be a formal testable requirement with its own widget test per screen, or is edge-case documentation sufficient? → A: Promote to formal FR-010 + add 1 widget test per screen (30 total tests: 5 scenarios × 6 screens).
- Q: At the screen-level guard for `VideoCallScreen`, what is the authorization rule — auth + active only, or auth + active + participant membership check? → A: Auth + active only — no participant check in the screen guard; call-level access control remains in the Agora service layer.
- Q: How should `AccessDeniedWidget` deliver its bilingual strings? → A: Use the existing app localization system (ARB files / AppLocalizations).

---

## Assumptions

- `authProvider` is already implemented and exposes a synchronous `user` getter; no async middleware is needed for the guard pattern.
- `UserModel` already has `isActive` (bool) and `userType` (enum) fields accessible in the auth state.
- The six target screens are identified and their file paths are locatable under `lib/features/`.
- Each screen is a `ConsumerWidget` or `ConsumerStatefulWidget` with access to `ref.watch`.
- The existing navigation stack uses GoRouter; the `AccessDeniedWidget` back button will call `context.pop()` or `context.go('/')` if no history exists.
- Localization strings for "account disabled" and "access denied" are added to the existing ARB localization files. Hardcoded strings are not acceptable.
- `VideoCallScreen` screen guard checks auth + active only (same rule as `LabRequestScreen` and `RadiologyScreen`). Call participant validation and Agora token/channel authorization remain exclusively in the existing service layer and are out of scope for this feature.
- No changes to `AuthWrapper`, GoRouter redirect logic, or any existing auth flow are required or permitted.
