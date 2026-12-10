---
trigger: always_on
---

# Elajtech Engineering Rules — see canonical file

Do not read this as the rules. This file is a pointer, not a copy.

The full, authoritative Elajtech engineering rules (Null Safety, Security & Stability —
auth, Firestore access, DI, logging/PHI, Cloud Functions, concurrency, secrets, CI gate,
etc.) live in **[`docs/important-rules.md`](../../docs/important-rules.md)**. Read that
file in full before making any change; treat it as binding.

Spec Kit lifecycle and AI-agent/MCP tooling rules live in
**[`docs/spec-kit-workflow.md`](../../docs/spec-kit-workflow.md)**.

A synced full copy is also kept at **`AGENT.md`** in the repo root for tools that only
read root-level agent files. If any copy ever disagrees with `docs/important-rules.md`,
`docs/important-rules.md` wins.

This stub exists instead of a duplicated copy because on 2026-09-14 this exact file was
found missing an entire section that other "identical" copies still had — three
diverging copies is the failure this stub is meant to prevent from happening again.
