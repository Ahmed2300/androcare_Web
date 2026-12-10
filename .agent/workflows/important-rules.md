---
trigger: always_on
---

# Elajtech Engineering Rules & Spec Kit Workflow — see canonical files

Do not read this as the rules. This file is a pointer, not a copy.

- Engineering rules (Null Safety, Security & Stability — auth, Firestore access, DI,
  logging/PHI, Cloud Functions, concurrency, secrets, CI gate, etc.):
  **[`docs/important-rules.md`](../../docs/important-rules.md)**.
- Spec Kit lifecycle and AI-agent/MCP tooling rules:
  **[`docs/spec-kit-workflow.md`](../../docs/spec-kit-workflow.md)**.

Read both in full before making any change; treat them as binding. A synced full copy
of the engineering rules is also kept at **`AGENT.md`** in the repo root for tools that
only read root-level agent files. If any copy ever disagrees with `docs/important-rules.md`,
that file wins.

This stub exists instead of a duplicated copy because on 2026-09-14 the sibling file
`.agent/rules/important-rules.md` was found missing an entire section that this file and
`docs/important-rules.md` still had — three diverging copies is the failure this stub is
meant to prevent from happening again.
