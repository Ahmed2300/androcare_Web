# Feature Specification: Error Boundary — Main Screens

**Feature Branch**: `014-error-boundary-screens`  
**Created**: 2026-05-22  
**Status**: Draft  
**Input**: User description: "error_boundary_main_screens"

## User Scenarios & Testing *(mandatory)*

### User Story 1 — App survives a rendering crash in AppointmentScreen (Priority: P1)

A doctor or patient navigates to the Appointments screen. A sub-widget (e.g., a date picker or appointment card) throws during rendering. Instead of the entire screen going blank or the app crashing, the screen displays a friendly Arabic/English error message with a "Retry" button. The Navigator stack remains intact — pressing Back works normally.

**Why this priority**: Appointments are the most-used workflow. A crash here disrupts scheduling for both patients and doctors, and is the primary violation of Rule 14.

**Independent Test**: Inject a broken child widget into AppointmentScreen; verify AppErrorWidget renders and Back navigation is unaffected.

**Acceptance Scenarios**:

1. **Given** AppointmentScreen is mounted with a broken sub-widget, **When** Flutter renders the tree, **Then** AppErrorWidget is displayed instead of a red-screen crash.
2. **Given** AppErrorWidget is visible, **When** the user presses the Retry button, **Then** the boundary resets and re-renders the original child.
3. **Given** AppErrorWidget is visible, **When** the user presses Back, **Then** the Navigator pops normally to the previous route.

---

### User Story 2 — EMRScreen isolated from sub-widget failures (Priority: P1)

A doctor views a patient's Electronic Medical Record. A single record card or lab-result widget throws. The rest of the EMR screen remains functional; only the failing sub-tree is replaced by the fallback widget. No PHI is exposed in any error log.

**Why this priority**: EMR contains sensitive PHI. A full-screen crash during a consultation is a critical UX and safety incident.

**Independent Test**: Inject a broken widget inside EMRScreen; verify AppErrorWidget appears without logging any PHI strings, and other parts of the screen remain visible.

**Acceptance Scenarios**:

1. **Given** EMRScreen is mounted and a record card widget throws, **When** Flutter renders, **Then** AppErrorWidget replaces the broken child without crashing the screen.
2. **Given** the error is caught, **When** debugPrint runs (debug mode only), **Then** the log contains no PHI, patient names, diagnoses, or document contents.

---

### User Story 3 — VideoCallScreen stays alive when non-critical widget fails (Priority: P1)

During an active video call, a secondary widget (e.g., participant list, timer overlay) crashes. The core call controls (mute, end call, camera toggle) remain operational. The broken widget area shows AppErrorWidget without ending the call.

**Why this priority**: A video call crash is the highest-impact incident — it interrupts a live medical consultation.

**Independent Test**: Inject a broken overlay widget; verify call controls remain interactive and AppErrorWidget is confined to the broken sub-tree.

**Acceptance Scenarios**:

1. **Given** VideoCallScreen is active and a secondary widget throws, **When** Flutter renders, **Then** only the failing sub-tree shows AppErrorWidget; call controls remain interactive.
2. **Given** AppErrorWidget is visible during a call, **When** the user taps Retry, **Then** the boundary resets without disconnecting the call.

---

### User Story 4 — PrescriptionScreen handles rendering errors gracefully (Priority: P2)

A doctor reviews or creates a prescription. A medication row or form section throws during rendering. The screen shows AppErrorWidget in the affected area; no prescription data is lost from previously rendered sections.

**Why this priority**: Prescriptions are PHI; any crash must not silently corrupt or expose data. Lower priority than calls/EMR since it is less time-critical.

**Independent Test**: Inject broken widget into PrescriptionScreen; verify AppErrorWidget renders and no PHI appears in logs.

**Acceptance Scenarios**:

1. **Given** PrescriptionScreen with a broken form widget, **When** rendered, **Then** AppErrorWidget replaces the broken widget without crashing the screen.
2. **Given** the error is caught, **When** debug logging fires, **Then** no prescription data, patient names, or drug names appear in any log output.

---

### Edge Cases

- What happens when the ErrorBoundary itself throws? — The outer Flutter error handler catches it; the screen shows Flutter's default error widget only in that extreme case.
- What if Retry re-throws the same error immediately? — The boundary catches it again and keeps showing AppErrorWidget (no infinite loop — state is reset each retry).
- What if the broken widget is deeply nested inside a scroll list? — The boundary at screen top level catches it; partial scroll content may be hidden, but the screen does not crash.
- What if the app is in release mode? — `debugPrint` is a no-op; no error detail is shown to the user (AppErrorWidget shows only the localized message).

---

## Requirements *(mandatory)*

### Functional Requirements

- **FR-01**: System MUST provide a reusable `ErrorBoundary` widget under `lib/core/widgets/` that intercepts rendering exceptions thrown by any descendant widget.
- **FR-02**: When a descendant throws, `ErrorBoundary` MUST display `AppErrorWidget` as a fallback without crashing the screen or the Navigator stack.
- **FR-03**: `AppErrorWidget` MUST display a localized error message in both Arabic and English and a "Retry" / "إعادة المحاولة" button.
- **FR-04**: Pressing Retry MUST reset the boundary state and re-attempt rendering the original child widget tree.
- **FR-05**: `AppErrorWidget` MUST be self-contained with no dependency on auth state, Firestore, or any network service.
- **FR-06**: Every `fromFirestore` / `build()` method in AppointmentScreen, EMRScreen, VideoCallScreen, and PrescriptionScreen MUST be wrapped by `ErrorBoundary` as the outermost layer of `build()`.
- **FR-07**: All caught errors MUST be logged via `debugPrint` wrapped in `kDebugMode` only; log output MUST NOT contain PHI, PII, patient names, diagnoses, prescriptions, tokens, or Firestore document contents.
- **FR-08**: `ErrorBoundary` MUST be implemented as a `StatefulWidget` using Flutter's `FlutterError.onError` override or equivalent error-interception mechanism (not a React-style API — Flutter constraint).

### Key Entities

- **ErrorBoundary**: Reusable `StatefulWidget` that wraps any child and intercepts rendering errors; exposes `child` and optional `fallback` parameters.
- **AppErrorWidget**: Stateless fallback widget displaying localized error message + retry button; receives an optional `onRetry` callback.

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-01**: All four target screens survive a broken sub-widget injection without crashing — verified by widget tests for each screen (100% pass rate).
- **SC-02**: Zero PHI strings appear in debug logs when any of the four screens catches a rendering error — verified by log-inspection in widget tests.
- **SC-03**: All 700+ existing tests continue to pass after the change — zero regressions.
- **SC-04**: `flutter analyze` completes with zero errors, warnings, or info messages after the change.
- **SC-05**: The Retry button successfully re-renders the original child within one tap — verified by widget test.
- **SC-06**: Navigator stack is unaffected by a rendering crash — Back navigation works normally after AppErrorWidget is displayed.

---

## Assumptions

- The `ErrorBoundary` implementation will use `StatefulWidget` with a `FlutterError.onError` override scoped to the widget subtree; React-style `componentDidCatch` semantics are simulated in Dart.
- Localization strings (Arabic + English) will be added inline in `AppErrorWidget` without requiring a new ARB/l10n file, unless the project already has a centralized localization system in place.
- No Firestore write is needed for error events — `debugPrint` in debug mode is sufficient for this phase; Crashlytics integration (if needed) is out of scope.
- PHI-bearing screens (EMR, Prescription) may still show partial content above/below the failing widget if the ErrorBoundary is scoped tightly; full-screen fallback is the conservative default.
- Existing widget tests for the four target screens exist or will be bootstrapped as part of this feature; no pre-existing widget test infrastructure is assumed to be broken.
- The `VideoCallScreen` call session (Agora channel) is managed independently of Flutter widget rendering; wrapping in ErrorBoundary does not affect the active call connection.
