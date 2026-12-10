---
trigger: always_on
---

# Elajtech Project: Engineering Rules (Null Safety, Security & Stability)

## Source of Truth Rule

**This file (`docs/important-rules.md`) is the single authoritative source for mandatory Elajtech engineering rules.**

The following locations are pointers only and must never hold a duplicated copy of this content:
- `AGENT.md` (repo root) — kept as a full synced copy for tools (e.g. Google Antigravity) that only read root-level agent files; if it ever disagrees with this file, this file wins and `AGENT.md` must be re-synced.
- `CLAUDE.md` (repo root) — Claude Code reads `CLAUDE.md`, not `AGENT.md` or `AGENTS.md`, so this file exists solely to `@AGENT.md`-import the same content live; it holds no rule text of its own.
- `.agent/rules/important-rules.md`, `.agent/workflows/important-rules.md` — short pointer stubs that tell the agent to read this file.
- Any rule file under `.kiro/`, `.kilocode/`, `.cursor/`, or elsewhere.

Spec Kit lifecycle rules and MCP/tool-usage instructions for AI agents live in [`docs/spec-kit-workflow.md`](spec-kit-workflow.md) — a separate concern from the engineering rules below. Do not merge the two files back together; splitting them is what prevented the drift described below from recurring.

> Why this matters: on 2026-09-14, `.agent/rules/important-rules.md` was found missing an entire section (Spec Kit rules) that both `docs/important-rules.md` and `.agent/workflows/important-rules.md` still had — three copies of "the same" file had already silently diverged. This file's existence as the *only* full copy is the fix, not a suggestion.

---

## 1. Authentication & Identity

**1.1 Never use the null-check operator (`!`) on the user object from `authProvider`.** Always null-check before accessing properties like `id` or `fullName`, and use `ref.watch(authProvider)` in `build()` so the UI updates when auth state changes.
```dart
final user = ref.watch(authProvider).user;
if (user == null) return const LoadingWidget();
```

**1.2 Role-based routing must never crash on an unknown `userType`.** `AuthWrapper` and any role-based routing logic must fall back safely (e.g., splash or login) and may log the unexpected value for debugging.

**1.3 Inactive accounts (`isActive == false`) must be blocked consistently** across every entry point (repositories, providers, UI) with a clear, localized error message — never a silent failure.

**1.4 Any change touching auth flows, identity, or role-based routing must:**
- Preserve all existing authentication-related tests (no regressions).
- Add or update tests for every new scenario (new roles, new account states, new routing branches).

**1.5 Sensitive Route Guard.** App-entry-point authentication is not sufficient. Screens that display or mutate PHI (EMR, prescriptions, lab/radiology requests, appointment notes) must independently verify authorization in `build()`. If the user is null, unauthenticated, inactive, or lacks the required role, redirect to login or show an access-denied widget immediately — never render partial data while the check is in progress.
```dart
final user = ref.watch(authProvider).user;
if (user == null || !user.isActive) return const AccessDeniedWidget();
if (user.userType != UserType.doctor && screenRequiresDoctor) {
  return const AccessDeniedWidget();
}
```
Route guards must be tested for: unauthenticated access, inactive account access, wrong-role access, and valid access, for every sensitive screen.

## 2. Firestore Data Access

**2.1 Database identity.** The authorized Firestore database is **not** the default one — it uses `databaseId: 'elajtech'`. Using `FirebaseFirestore.instance` directly is forbidden. Always use `FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'elajtech')` or the instance injected via GetIt.

**2.2 Snapshot validation.** In every `fromFirestore` method, verify `snapshot.exists` and that `snapshot.data()` is non-null before parsing. Wrap parsing in try-catch and `debugPrint` the stack trace on failure, so malformed or missing documents never crash the app.

**2.3 Safe list/collection access.** Never call `.first` on a list (e.g., `UserModel.specializations`) without checking `isNotEmpty` first. Always provide a fallback (e.g., `?? 'General'`) to avoid `StateError` on empty lists.

**2.4 Security Rules parity.** Any new Firestore collection, subcollection, or document path introduced in code must have a matching rule added to `firestore.rules` (and `firebase_backend/firestore.rules` if both are deployed) **before** merging. Code and rules must never be allowed to drift — an over-permissive or missing rule is a PHI data-leak risk, not just a bug.

**2.5 Composite index parity.** Any new Firestore query with more than one `where`/`orderBy` clause must have its required index added to `firestore.indexes.json` and deployed. These queries succeed locally with cached/emulated data and fail only in production — do not treat "it worked in dev" as sufficient.

## 3. Dependency Injection & Initialization

**3.1 Registration.** Any service used as a dependency — including services injected into other services — must be registered in GetIt via `@lazySingleton()`, `@singleton()`, or `@injectable()`.

**3.2 Constructor injection only.** Core services receive dependencies through constructors. Never call `GetIt.I<T>()` inside a service constructor or field initializer, and never access `FirebaseFirestore.instance` directly in a field initializer — prefer the constructor initializer list so dependencies (e.g., `FirebaseFirestore`) are ready before the instance is used and `late final`/`LateInitializationError` is avoided.

**3.3 Initialization order.** `configureDependencies()` must complete before any `GetIt.I<T>()` lookup in `main.dart` or startup code.

**3.4 Verification.** After adding or modifying a registered service, run build_runner (see §14) and confirm the generated injection config contains the service and its constructor dependencies.

## 4. Clinic & Feature Isolation

**4.1** Every specialty clinic (Nutrition, Physiotherapy, etc.) must have its own independent Model and Repository. Do not merge different clinics' logic into a shared file — this is mandatory for Single Responsibility and scalability.

## 5. UI Layout & Directionality

**5.1** When a clinic interface contains English content or questions, wrap it with `Directionality(textDirection: TextDirection.ltr)` so input fields, checkboxes, and alignment render correctly regardless of the app's global RTL setting.

**5.2 Error Boundary.** Every top-level feature screen (`AppointmentScreen`, `EMRScreen`, `VideoCallScreen`, `PrescriptionScreen`) must be wrapped in an error boundary (custom `ErrorBoundary` widget or a `ErrorWidget.builder` override) that shows a localized fallback instead of a red-screen crash. Each such screen needs a widget test that injects a broken child and verifies the boundary catches it without crashing the test runner.
```dart
class SafeFeatureScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ErrorBoundary(
      fallback: const AppErrorWidget(),
      child: FeatureScreenContent(),
    );
  }
}
```

## 6. Cloud Functions

**6.1 Region.** All Cloud Functions are deployed in `europe-west1`. Every client call must use `FirebaseFunctions.instanceFor(region: 'europe-west1')` — the default region will return "Not Found".

**6.2 Server trust.** Cloud Functions must never trust role, permission, or ownership values supplied by the client. A client-supplied identifier (e.g., `doctorId`) may be accepted only as request context; authorization must be derived from `context.auth.uid` and verified against Firestore or trusted custom claims. Every callable function that mutates appointments, calls, EMR, prescriptions, lab/radiology requests, devices, packages, users, or notifications must verify:
- The caller is authenticated.
- The caller has the required role/ownership per trusted server-side data.
- The target document exists in `databaseId: 'elajtech'`.
- The target document belongs to, or is accessible by, the caller.

## 7. Logging & Privacy (PHI/PII)

**7.1 Mandatory logging on writes.** Every function that saves or updates Firestore data must include `debugPrint` statements wrapped in `if (kDebugMode)`.

**7.2 What may be logged:** non-sensitive/masked IDs (user, patient, appointment), permission status, event names, error codes, operation names, timing, and high-level state transitions. Prefer short/masked ID forms unless a full ID is required for local debugging.

**7.3 What must never be logged, anywhere, in any environment:** full names, medical data, credentials, tokens, certificates, OTPs, FCM payloads, Agora tokens, full phone numbers, or complete medical records.

**7.4 Crashlytics and production logs** must use sanitized messages and structured metadata only — never raw request payloads or Firestore document contents.

## 8. Realtime Communication (Agora & FCM)

**8.1 Token safety.** Agora tokens, VoIP call payloads, FCM tokens, and channel secrets must be generated server-side, never embedded in client code or committed to source control. If a temporary call token must be stored in Firestore for call recovery, access rules must restrict reads to the assigned participants, tokens must have a short expiration, and cleanup/overwrite behavior must be documented in the related feature spec.

**8.2 FCM token refresh.** On every app launch, fetch the current token via `FirebaseMessaging.instance.getToken()` and persist it to `users/{userId}.fcmToken`. Listen to `FirebaseMessaging.instance.onTokenRefresh` and update Firestore immediately on refresh. `VoIPCallService` must validate a non-null, non-empty FCM token exists before a doctor can initiate a call; if the patient's token is missing or stale, show a localized warning instead of letting the call proceed silently.

## 9. Concurrency

**9.1 Appointment slot booking is a shared resource** — two patients must never book the same slot. All slot-reservation and appointment-creation writes must use a single Firestore transaction (`runTransaction`), never two separate `set()`/`update()` calls. `completeAppointment` and any future booking function must check slot availability inside the transaction and abort with a clear conflict error if it's already taken.
```dart
await firestore.runTransaction((transaction) async {
  final slotDoc = await transaction.get(slotRef);
  if (slotDoc['isBooked'] == true) throw Exception('slot_taken');
  transaction.update(slotRef, {'isBooked': true});
  transaction.set(appointmentRef, appointmentData);
});
```

## 10. Offline Resilience

**10.1** Check connectivity (`connectivity_plus`) before any Firestore write or Cloud Function call, especially during consultations and appointment booking. On failure, show a clear localized error and never leave the UI in an indeterminate loading state. Use a `ConnectivityService` exposing `Stream<bool> isConnected` and a synchronous `bool get isOnline`; repository methods should return a `NetworkFailure` (via `Either<Failure, T>`) when offline rather than throwing or failing silently.

**10.2** Read operations on appointment lists, user profiles, and EMR summaries should use Firestore's offline persistence where appropriate and must not block the UI waiting on a network response.

## 11. Firebase App Check

**11.1** App Check must be enabled for release/staging builds that access Firebase services. Debug providers are allowed only for local development and automated tests. Any feature adding a new Firebase entry point must document whether App Check is enforced, exempted, or intentionally deferred (with a reason).

## 12. Secrets & Credentials

**12.1** Never commit API keys, service-account JSON files, Agora app certificates, or any other credential to the repository, in code, config, or git history. Secrets belong in the Firebase console, CI secret store, or an untracked local `.env` — if one is committed by mistake, rotate it, don't just delete the file.

## 13. Auditability

**13.1** Any mutation to a medical record (EMR entries, prescriptions, lab/radiology requests/results) must write an audit-trail entry recording who made the change, when, and what changed — in addition to the mutation itself. This is required for medical-record accountability, not optional logging.

## 14. Build, Codegen & Static Analysis

**14.1 Build runner.** Whenever a Repository or Service is added or changed using `@injectable`, `@module`, `@lazySingleton`, `@freezed`, or `@JsonSerializable`, run `dart run build_runner build --delete-conflicting-outputs` (legacy-compatible: `flutter pub run build_runner build --delete-conflicting-outputs`) to regenerate DI bindings and generated code before considering the change complete.

**14.2 Static analysis gate.** After any substantial change, run `flutter analyze` on the whole project. The task is not complete while it reports any error, warning, or info-level issue — this applies whether the change was made by a human or an AI agent, and should also be enforced as a CI check, not relied on as an assistant-only step.

**14.3 Generated code inspection.** If codegen produces unexpected output or errors, inspect the generated files (`.freezed.dart`, `.g.dart`) directly to verify correctness rather than guessing at the cause.

## 15. Mandatory Skill Guards & Plan Review (AI Agents)

**15.1 Clean-code guard after any app-code change.** After modifying any application file (production code under `lib/`, `functions/`, `web/`, or elsewhere), run the **`clean-code-guard`** skill as a guard pass over the changed code and fix every violation it surfaces **before** presenting, committing, or merging the change. This applies to every code change made in the session, not just the first one.

**15.2 Test guard after any test change.** When a change writes or modifies test files, run the **`test-guard`** skill over the changed test code and resolve its must-fix findings **before** presenting, committing, or merging. Adding new tests for a feature triggers this rule exactly as much as editing existing tests does.

**15.3 Plan review via claude-delegate.** When creating an implementation plan, use the **`claude-delegate`** skill to send the plan draft to a separate Claude Code session for an adversarial review (a `--read-only` review dispatch is sufficient), then fix every issue it raises — or explicitly rebut it in the plan document — before the plan may be treated as approved or executed. A plan that has not survived this review round is not ready.

---

See also: [`docs/spec-kit-workflow.md`](spec-kit-workflow.md) for Spec Kit lifecycle rules and AI-agent/MCP tooling instructions.
