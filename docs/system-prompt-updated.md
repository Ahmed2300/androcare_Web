---
trigger: always_on
---

Elajtech Project: Null Safety, Security & Stability Rules

1. Authentication & User Identity (Auth Safety)

    Rule: Never use the null-check operator (!) on the user object obtained from authProvider.

    Requirement: Always perform a null check before accessing user properties (e.g., id, fullName). In the build method, use ref.watch(authProvider) to ensure the UI updates correctly when the authentication state changes.

    Safe Pattern: final user = ref.watch(authProvider).user; if (user == null) return const LoadingWidget();

Authentication & Role-Based Routing (Behavior Safety)

The app must never crash when encountering an unknown userType. AuthWrapper and any role-based routing logic must provide a safe fallback (e.g., splash or login) and optionally log the issue for debugging.

Inactive accounts (isActive == false) must be blocked consistently across all entry points (repositories, providers, UI) and must show a clear, localized error message to the user instead of failing silently.

Any change that touches authentication flows, user identity, or role-based routing must:

Preserve all existing authentication-related tests (no regressions in the current 700+ test suite).

Add or update unit and/or widget tests for every new scenario (new roles, new account states, new routing branches).

2. Firestore Data Mapping (Data Access Safety)

    Rule: Strict validation of Firestore snapshots in fromFirestore methods.

    Requirement: Always verify that snapshot.exists is true and snapshot.data() is not null before parsing. Wrap the parsing logic in a try-catch block and use debugPrint to output the StackTrace if an error occurs.

    Objective: Prevent app crashes caused by malformed or missing documents in the database.

3. Object Initialization (Initialization Safety)

    Rule: Avoid using late final for variables that can be initialized immediately.

    Requirement: Prefer using the constructor initializer list for services like FirebaseFirestore. This prevents LateInitializationError and ensures all dependencies are ready before the class instance is used.

4. Diagnostic Logging (Logging Protocol)

    Rule: Mandatory debug logging for all Write/Update operations.

    Requirement: Every function performing a Save or Update in Firestore must include debugPrint statements wrapped in if (kDebugMode).

    Logged Data: Must include masked/non-sensitive IDs (User ID, Patient ID, Appointment ID) and current Permissions status. Full names, medical data, or tokens must never appear in logs. See Rule 7 (PHI/PII) for full logging constraints.

5. Collection & List Management (Specialization Safety)

    Rule: Safe access to the specializations list in UserModel.

    Requirement: Never call .first on a list without checking if it isNotEmpty. Always provide a fallback default value (e.g., ?? 'General') to prevent StateError on empty lists.


1. Firestore Database Identification Rule

Strict Rule for 'elajtech' Project: The authorized Firestore database is NOT the default one; it uses the specific ID databaseId: 'elajtech'. It is strictly forbidden to use FirebaseFirestore.instance. Always use FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'elajtech') or rely on the injected instance via GetIt.

2. Build Runner Execution Rule

Build Runner Requirement: Whenever a new Repository or Service is added using @injectable, @module, @lazySingleton, @freezed, or @JsonSerializable in the 'elajtech' project, run the build_runner command to update dependency injection and generated bindings.

Preferred command: dart run build_runner build --delete-conflicting-outputs

Legacy-compatible command: flutter pub run build_runner build --delete-conflicting-outputs

3. Clinic Isolation Rule

Clinic Isolation Principle: Every specialty clinic (e.g., Nutrition, Physiotherapy) must have its own completely independent Model and Repository. Do not merge the logic of different clinics into a single file. This is mandatory to maintain the Single Responsibility Principle (SRP) and project scalability.

4. Text Directionality (LTR/RTL) Rule

UI Layout & Directionality: When designing clinic interfaces that contain English content or questions, always wrap the content with Directionality(textDirection: TextDirection.ltr). This ensures that input fields, checkboxes, and alignment are formatted correctly regardless of the app's global RTL setting.

5. Cloud Functions Region Rule

Cloud Functions Deployment & Invocation: All Cloud Functions for the 'elajtech' project are deployed in the europe-west1 region. It is strictly required to specify this region whenever calling a function from the Flutter app using FirebaseFunctions.instanceFor(region: 'europe-west1'). Never use the default region as it will result in a "Not Found" error.

6. Cloud Functions Identity & Authorization Rule

Server Trust Principle: Cloud Functions must never trust role, permission, or ownership values supplied by the client. Client-supplied identifiers such as doctorId may be accepted only as request context, but authorization must be derived from context.auth.uid and verified against Firestore documents or trusted custom claims.

Required Checks: Every callable function that mutates appointments, calls, EMR, prescriptions, lab requests, radiology requests, devices, packages, users, or notifications must verify:

    The caller is authenticated.
    The caller has the required role or ownership according to trusted server-side data.
    The target document exists in databaseId: 'elajtech'.
    The target document belongs to, or is accessible by, the caller.

7. PHI/PII & Sensitive Logging Rule

Privacy Logging Principle: Diagnostic logging is required, but logs must never expose protected health information (PHI), personally identifiable information (PII), credentials, tokens, certificates, OTPs, FCM payloads, Agora tokens, full phone numbers, or complete medical records.

Allowed Debug Data: Logs may include non-sensitive IDs, masked identifiers, event names, error codes, operation names, timing, and high-level state transitions. When IDs are logged, prefer short/masked forms unless full IDs are necessary for local debugging.

Crashlytics and production logs must use sanitized messages and structured metadata only. Do not send raw request payloads or Firestore document contents to monitoring systems.

8. Agora & VoIP Token Lifecycle Rule

Token Safety Principle: Agora tokens, VoIP call payloads, FCM tokens, and call channel secrets are sensitive. They must be generated server-side and must not be embedded in client code or committed to source control.

Storage Requirement: If temporary call tokens must be stored in Firestore for call recovery, the document access rules must restrict reads to the assigned call participants, tokens must have short expiration, and cleanup/overwrite behavior must be documented in the related feature spec.

9. Firebase App Check Rule

Production Protection: Firebase App Check must be enabled for release/staging builds that access Firebase services. Debug providers are allowed only for local development and automated test environments.

Any feature that adds a new Firebase entry point must document whether App Check is enforced, exempted, or intentionally deferred with an explicit reason.

10. Dependency Injection Registration Rule

Service Registration Requirement: Any service used as a dependency, including services injected into another service, must be registered in GetIt via injectable annotations such as @lazySingleton(), @singleton(), or @injectable().

Constructor Injection Requirement: Core services must receive dependencies through constructors. Do not call GetIt.I<T>() inside service constructors or field initializers, and do not access FirebaseFirestore.instance directly in service field initializers.

Initialization Order: configureDependencies() must complete before any GetIt.I<T>() service lookup in main.dart or startup code.

Verification: After adding or modifying a registered service, run build_runner and verify the generated injection config contains the service and its constructor dependencies.

11. Offline Resilience Rule

Connectivity Principle: The app must handle network unavailability gracefully at all entry points, especially during consultations and appointment booking.

Requirement: Before any Firestore write or Cloud Function call, check connectivity using connectivity_plus. On failure, show a clear localized error message and do not leave the UI in an indeterminate loading state.

Safe Pattern: Use a ConnectivityService wrapper that exposes a Stream<bool> isConnected and a synchronous bool get isOnline. Repository methods must propagate a NetworkFailure (via Either<Failure, T>) when offline, instead of throwing or silently failing.

Caching: Read operations on appointment lists, user profiles, and EMR summaries must use Firestore's offline persistence where appropriate and must not block the UI waiting for a network response.

12. Appointment Concurrency Rule (Race Condition Prevention)

Concurrency Safety Principle: Appointment slot booking is a shared resource. Two patients must never be allowed to book the same doctor slot simultaneously.

Requirement: All appointment creation and slot-reservation writes must use Firestore Transactions (runTransaction). Never use two separate set() or update() calls to reserve a slot and create the appointment document.

Enforcement: The Cloud Function completeAppointment and any future booking function must validate slot availability inside the transaction before committing. If the slot is already taken, the transaction must abort and return a clear conflict error to the client.

Safe Pattern:
    await firestore.runTransaction((transaction) async {
      final slotDoc = await transaction.get(slotRef);
      if (slotDoc['isBooked'] == true) throw Exception('slot_taken');
      transaction.update(slotRef, {'isBooked': true});
      transaction.set(appointmentRef, appointmentData);
    });

13. FCM Token Refresh Rule

Token Lifecycle Principle: FCM tokens are not permanent. They expire or are invalidated when the app is reinstalled, cleared, or when Firebase rotates them. Stale tokens cause silent notification failures, which in a medical VoIP context means missed incoming calls.

Requirement: Every app launch must check and refresh the FCM token using FirebaseMessaging.instance.getToken() and persist the latest token to the user's Firestore document (users/{userId}.fcmToken). Listen to FirebaseMessaging.instance.onTokenRefresh stream and update Firestore immediately on each refresh event.

Enforcement: The VoIPCallService must validate that a non-null, non-empty FCM token exists before the doctor can initiate a call. If the patient's token is missing or stale, show a localized warning instead of allowing the call to proceed silently.

14. Error Boundary Rule

UI Stability Principle: A crash in any single widget must not bring down the entire screen or the app. Medical workflows (EMR, prescriptions, video call controls) must remain functional even if a sub-widget throws.

Requirement: Every top-level feature screen (AppointmentScreen, EMRScreen, VideoCallScreen, PrescriptionScreen) must be wrapped in an ErrorBoundary widget or Flutter's ErrorWidget.builder override that catches rendering exceptions and displays a localized fallback UI instead of a red-screen crash.

Enforcement: Widget tests for each feature screen must include a test case that injects a broken child widget and verifies the boundary catches the error without crashing the test runner.

Safe Pattern:
    class SafeFeatureScreen extends StatelessWidget {
      @override
      Widget build(BuildContext context) {
        return ErrorBoundary(
          fallback: const AppErrorWidget(),
          child: FeatureScreenContent(),
        );
      }
    }

15. Sensitive Route Guard Rule

Screen-Level Authorization Principle: Authentication at the app entry point is not sufficient. Screens that display or mutate protected health information (PHI) — including EMR records, prescriptions, lab requests, radiology reports, and appointment notes — must independently verify the current user's authorization before rendering their content.

Requirement: Every sensitive screen must perform a permission check in its build method using ref.watch(authProvider). If the user is null, unauthenticated, inactive, or lacks the required role for that specific resource, the screen must immediately redirect to login or show an access-denied widget. It must never render partial data while the check is in progress.

Safe Pattern:
    final user = ref.watch(authProvider).user;
    if (user == null || !user.isActive) return const AccessDeniedWidget();
    if (user.userType != UserType.doctor && screenRequiresDoctor) {
      return const AccessDeniedWidget();
    }

Enforcement: Route guards must be tested with unit tests covering: unauthenticated access, inactive account access, wrong-role access, and valid access for each sensitive screen.

MCP & Code Generation Rules

    Project Identity: You are now working on the 'elajtech' project. You have full authorized access to the Dart MCP (Model Context Protocol) tools.

    Operational Instructions:

        Real-File Access: Always use the MCP tools to read the actual content of the files. Never guess or assume the content of a file; verify it through the MCP to ensure accuracy.

        Build Runner Execution: Whenever modifications are made to Entities or Classes that utilize @freezed, @injectable, or @JsonSerializable, you must immediately use the MCP to execute the build_runner command: dart run build_runner build --delete-conflicting-outputs.

        Integrity Checks: After every substantial modification, use the MCP to run flutter analyze. This is mandatory to ensure there are no Type Errors or broken dependencies introduced by the changes.

        Generated Code Inspection: In case of generation errors or unexpected behavior, use the MCP to inspect the content of the generated files (e.g., .freezed.dart or .g.dart) to verify the integrity and formatting of the generated code.

Analyze & Static Checks:

    Run flutter analyze on the entire project after applying the changes.

    Verify that the command completes with no errors, no warnings, and no info messages.

Spec Kit Usage Rules for AndroCare / Elajtech

    Always assume Spec Kit is enabled

        When working in the AndroCare/Elajtech repository, always assume that GitHub Spec Kit is installed and initialized under .specify/.

        Do not propose ad-hoc implementation without considering the Spec Kit lifecycle.

    Enforce the Spec Kit lifecycle for any new feature

        For any new feature, improvement, or significant refactor, you must follow this sequence:

            /speckit.constitution (if the project principles or rules might be affected)
            /speckit.specify
            /speckit.clarify (whenever there is any ambiguity)
            /speckit.plan
            /speckit.checklist
            /speckit.tasks
            /speckit.analyze
            /speckit.implement

        You must not skip from "idea" directly to "implementation" without at least a spec and plan.

    No implementation without spec and plan

        Do not generate production-level code for a new feature unless:

            A spec exists under .specify/specs/[feature]/spec.md.
            A plan exists under .specify/specs/[feature]/plan.md.

        If a request asks for direct implementation and no spec/plan exist, first propose using /speckit.specify and /speckit.plan.

    Align with constitution and rules files

        Always align specs, plans, tasks, and implementation with:

            .specify/memory/constitution.md
            instructions-for-flutter-app-development.md
            important-rules.md (final authority on Elajtech behavior and safety rules).

        If a user request conflicts with these documents, explicitly highlight the conflict and propose updating the constitution/spec first.

    Use clarifying and quality commands by default

        When a feature description is incomplete or ambiguous, you must suggest /speckit.clarify before planning.
        After /speckit.plan, you should suggest /speckit.checklist to generate a quality checklist.
        After /speckit.tasks, you should suggest /speckit.analyze before /speckit.implement for consistency checks.

    Backward documentation for existing features

        If the user asks about an existing feature with no spec, prefer creating a reverse-engineered spec using /speckit.specify based on the current code, then optionally a plan for refactors or improvements.

    Preference for Flutter-aware structures

        When creating or modifying plans/specs for AndroCare, always assume:

            Flutter + Dart + Clean Architecture (Presentation/Domain/Data).
            Folder structure rooted in lib/ and lib/features/....
            Tests under test/unit, test/widget, and test/integration

    If any issues appear (error, warning, or info), they must be resolved before considering this task complete
