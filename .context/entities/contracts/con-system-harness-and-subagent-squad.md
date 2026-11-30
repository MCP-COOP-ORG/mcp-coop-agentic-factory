---
id: "con:system-harness.squad-and-trust"
entityType: "Contract"
title: "Declarative System Harness, Workspace Trust Gate & Subagent Squad Contract"
summary: "Zero-hardcode Bundle.module prompt topologies, repository trust & SHA-256 hook gates, resident subagent lifecycle, and <subagent_memory_footprint>."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["system-harness", "subagent-squad", "workspace-trust", "hook-sha256"]
relations: []
---

# Declarative System Harness, Workspace Trust Gate & Subagent Squad Contract

Zero-hardcode Bundle.module prompt topologies, repository trust & SHA-256 hook gates, resident subagent lifecycle, and <subagent_memory_footprint>.

## 1. Scope & Boundary
- Governs bundled `SystemHarness` prompt/tool compilation, untrusted repository gating, `SHA-256` external hook verification, and declarative `[MA]` -> `[SA-1..4]` (`Explorer`, `Implementer`, `Reviewer`, `Browser`) orchestration.

## 2. Contract Guarantees
- **C1 (Zero-Hardcode Bundled Topologies & Auto-Sync):** All role prompts, `Loop`/`Graph` workflows, `{{TOKEN}}` placeholders, squad specs, and tool schemas load from `SystemHarness` `Bundle.module`; unmodified manifests (`isCustomSystemPrompt == false`) auto-sync on app updates.
- **C2 (Mode-Scoped Tool Isolation):** In `Graph` mode when `[EXC]` is active, `[THK]` blocks direct `write_file` and `run_command` (`delegate_execution` required), whereas `[EXC]` and subagent `Loop` runners receive direct workspace tools with zero cognitive handoff leakage.
- **C3 (Workspace Trust Gate & `SHA-256` Hook Verification):** Newly added projects default to `isTrusted = false`, suppressing `.local` rules, skills, `hooks.json`, and `.mcp.json` until user consent; external hook scripts execute inside `Seatbelt` only when their `SHA-256` matches `trustedHookDigests`.
- **C4 (Resident Squad Lifecycle & Lock-Free Granular Stop/Sleep):** Subagents transition `sleeping -> working -> standby | stopped`; `AgentTurnCancellationRegistry` (`MutexBox` + `AtomicCounter`) cancels a single subagent task (`[Subagent stopped by user]`) or cascades `[MA]` stop across all active subagents without `NSLock`, and `Sleep` (`reset_context: true`) resets its warm memory window.
- **C5 (Role Least-Privilege, Scoped `.context/` & Shared Undo):** Subagents run isolated `events-SA-N.jsonl` `Loop` histories without `<context_graph_index>` (restricting `query_context` to `target_context_nodes` within `maxContextGraphDepth`), enforce RO Seatbelt on `Explorer`/`Reviewer`, and bind `Implementer` file edits to `[MA]`'s parent turn `Undo`.
- **C6 (Parallel Fan-Out & `<subagent_memory_footprint>`):** Multiple `delegate_subagent` calls in one step run concurrently via `withTaskGroup`, appending a ~30-token `<subagent_memory_footprint>` block (state, window tokens, warm KV status, nodes, touched files) to each returned `AgentToolResult`.
