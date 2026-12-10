---
name: elajtech-engineering
description: >
  Provides the core engineering rules, database identifiers, Cloud Functions region,
  and stability guidelines for the Elajtech Flutter project. Always refer to this
  skill at the start of any task or subagent invocation to ensure compliance with project constraints.
---

# Elajtech Engineering Guidelines & Core Rules

This skill provides a centralized reference for developers and AI agents working on the Elajtech mobile app codebase. It outlines core requirements for Firestore database access, Firebase Cloud Functions, Null Safety, Dependency Injection, and stable testing.

## 🔒 1. Firestore Database & Cloud Functions Constraints

* **Firestore Database ID:** You must **never** use the default database. You must use `databaseId: 'elajtech'`.
  ```dart
  FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'elajtech')
  ```
* **Cloud Functions Region:** All cloud functions are deployed in `europe-west1`.
  ```dart
  FirebaseFunctions.instanceFor(region: 'europe-west1')
  ```
* **Firestore Snapshot Parsing:** Every `fromFirestore` must check `snapshot.exists && snapshot.data() != null` first, wrap parsing in `try-catch`, and `debugPrint(stackTrace.toString())` on error.
* **Logging Safety:** Every write/update must include debug logging, but **never log PHI, PII, tokens, or medical data**.

## 🔑 2. Dependency Injection (DI) & Code Generation

* **Service Registration:** Any new service or repository must be annotated with `@lazySingleton`, `@singleton`, or `@injectable`.
* **Constructor Injection:** Core services must receive dependencies through constructors; direct calls to `GetIt.I<T>()` inside constructors are forbidden.
* **Build Runner:** After modifying any dependency injection annotations, models with `@freezed`, or `@JsonSerializable`, execute:
  ```bash
  flutter pub run build_runner build --delete-conflicting-outputs
  ```

## 🧪 3. Flutter Architecture & UI Rules

* **State Management:** Riverpod 2.5.x.
* **Null Safety & Identity:** Never use the null-check operator (`!`) on the user object obtained from `authProvider`.
* **Collection Safety:** Never call `.first` on a list without checking if it `isNotEmpty`. Provide a fallback default value.
* **Clinic Isolation (SRP):** Every specialty clinic (e.g., Nutrition, Physiotherapy) must have its own completely independent Model and Repository.
* **Text Directionality:** When designing clinic interfaces that contain English content, wrap with `Directionality(textDirection: TextDirection.ltr)`.
* **Error Boundaries:** Every top-level feature screen must be wrapped in an `ErrorBoundary` widget.
* **Sensitive Route Guards:** Screens displaying PHI must independently verify the current user's authorization before rendering.

## 📞 4. Agora, VoIP & Appointment Rules

* **Tokens:** Agora tokens, FCM tokens, and call channel secrets must be generated server-side. Never embed them in client code.
* **FCM Token Refresh:** Refresh and persist to Firestore on every app launch, and listen to `FirebaseMessaging.instance.onTokenRefresh`.
* **Race Condition Prevention:** All appointment slot booking writes must use Firestore Transactions (`runTransaction`).

## ✅ 5. Quality & Test Stability

* **Test Suite:** 700+ tests must always pass — zero regressions.
* **Connectivity Guard:** Check connectivity before Firestore write operations or Cloud Function invocations. On failure, propagate a `NetworkFailure`.
