---
trigger: always_on
---

# Elajtech / AndroCare: Spec Kit Workflow & AI Agent Tooling Rules

This file covers *process* — how a feature moves from idea to implementation, and how an AI coding agent should use its tools while doing so. For the engineering/code/security rules that apply to the resulting code, see [`docs/important-rules.md`](important-rules.md) (the canonical source — do not duplicate its content here).

## Spec Kit Workflow (Recommended, Not Mandatory)

**Spec Kit is available in this repository.** GitHub Spec Kit is installed and initialized under `.specify/`. For a new feature, improvement, or significant refactor, it's recommended to consider the Spec Kit lifecycle rather than jumping straight into ad-hoc implementation — but this is a judgment call, not a gate: small fixes, quick changes, and exploratory work can go straight to implementation when a full spec/plan would be overkill.

**Suggested lifecycle for larger or ambiguous work:**
1. `/speckit.constitution` — if project principles or rules might be affected
2. `/speckit.specify`
3. `/speckit.clarify` — whenever there is any ambiguity
4. `/speckit.plan`
5. `/speckit.checklist`
6. `/speckit.tasks`
7. `/speckit.analyze`
8. `/speckit.implement`

Use your judgment on how much of this a given task warrants — offer `/speckit.specify` and `/speckit.plan` as an option for non-trivial features rather than refusing to implement without them.

**When specs/plans do exist, keep them aligned.** If a spec exists at `.specify/specs/[feature]/spec.md` or a plan at `.specify/specs/[feature]/plan.md`, implementation should follow them. Specs, plans, tasks, and implementation should also stay consistent with `.specify/memory/constitution.md`, `.agent/rules/instructions-for-flutter-app-development.md`, and `docs/important-rules.md` (final authority on Elajtech engineering rules). If a request conflicts with these documents, surface the conflict explicitly rather than silently overriding it.

**Use clarifying and quality commands by default.** Suggest `/speckit.clarify` before planning when a feature description is incomplete or ambiguous. After `/speckit.plan`, suggest `/speckit.checklist`. After `/speckit.tasks`, suggest `/speckit.analyze` before `/speckit.implement`.

**Backward documentation.** If asked about an existing feature with no spec, prefer reverse-engineering one with `/speckit.specify` from the current code, then optionally a plan for refactors or improvements.

**Structure assumptions for AndroCare/Elajtech plans and specs:**
- Flutter + Dart + Clean Architecture (Presentation/Domain/Data).
- Folder structure rooted in `lib/` and `lib/features/...`.
- Tests under `test/unit`, `test/widget`, and `test/integration`.

## AI Agent & MCP Tooling Instructions

- **Real-file access.** Always use available tools (MCP or otherwise) to read actual file content. Never guess or assume a file's content — verify it.
- **Build runner.** Whenever an Entity or class using `@freezed`, `@injectable`, or `@JsonSerializable` is modified, immediately run `dart run build_runner build --delete-conflicting-outputs` (see [`docs/important-rules.md` §14.1](important-rules.md)).
- **Integrity checks.** After every substantial modification, run `flutter analyze` and treat any error, warning, or info as blocking (see [`docs/important-rules.md` §14.2](important-rules.md)).
- **Generated code inspection.** On generation errors or unexpected behavior, inspect the generated files (`.freezed.dart`, `.g.dart`) directly rather than guessing.
