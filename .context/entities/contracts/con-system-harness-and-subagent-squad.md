---
id: "con:system-harness.squad-and-trust"
entityType: "Contract"
title: "Declarative System Harness, Workspace Trust Gate & Recursive Agent Squad Contract"
summary: "Zero-hardcode Bundle.module 15-role blueprints, session presets, repository trust & SHA-256 hook gates, recursive Agent tree, and #H-N handoffs."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-09"
tags: ["system-harness", "subagent-squad", "workspace-trust", "hook-sha256"]
relations: []
---

# Declarative System Harness, Workspace Trust Gate & Recursive Agent Squad Contract

Zero-hardcode `Bundle.module` 15-role blueprints, session presets, repository trust & SHA-256 hook gates, recursive agent tree, and `#H-N` handoffs.

## 1. Scope & Boundary
- Governs bundled `SystemHarness` prompt/tool compilation, `SystemHarnessSessionPreset` initialization, untrusted repository gating, `SHA-256` external hook verification, and recursive orchestration across the 15 bundled role blueprints (`coordinator` plus 14 specialist roles across Research & Discovery, Engineering, and QA & Audit).

## 2. Contract Guarantees
- **C1 (Zero-Hardcode Bundled Topologies & Role Encapsulation):** All 15 role prompts, Loop/Graph workflows, `{{TOKEN}}` placeholders, `SystemHarnessSessionPreset`, and tool schemas (`search_role_blueprints`, `delegate_subagent`, `complete_handoff`) load from `SystemHarness` `Bundle.module` with zero legacy abbreviations; `search_role_blueprints` returns 1-line `RoleBlueprintSearchResult` passports without leaking internal role prompts or skills.
- **C2 (Mode-Scoped Tool Isolation):** In Graph mode when the Execute stage is active, the Think stage blocks direct `write_file` and `run_command` (`delegate_execution` required), whereas Execute and child Loop runners receive direct workspace tools with zero cognitive handoff leakage.
- **C3 (Workspace Trust Gate & `SHA-256` Hook Verification):** Newly added projects default to `isTrusted = false`, suppressing `.local` rules, skills, `hooks.json`, and `.mcp.json` until user consent; external hook scripts execute inside `Seatbelt` only when their `SHA-256` matches `trustedHookDigests`.
- **C4 (Unified Recursive Agent Tree & Cascading Lifecycle):** Every session agent is a single `AgentInstanceDescriptor` (`AgentInstanceID` `<roleSlug>-<ordinal>`, `parentAgentID: AgentInstanceID?`, `depth <= maxDelegationDepth`); `AgentTurnCancellationRegistry` (`MutexBox` + `AtomicCounter`) cancels or dismisses a single node and cascades down its descendant subtree without `NSLock`.
- **C5 (Role Least-Privilege, Scoped `.context/` & Shared Undo):** Child agents run isolated `events-<agentID>.jsonl` Loop histories without `<context_graph_index>` (unless permitted by role), enforce read-only `Seatbelt` on non-writing roles, enforce disjoint `allowedRelativePaths` (or isolated CoW), and bind turn file edits to the parent turn Undo.
- **C6 (Parallel Fan-Out, `#H-N` Blackboard & `<subagent_memory_footprint>`):** Multiple `delegate_subagent` calls run concurrently via `withTaskGroup` keyed by unique `AgentInstanceID`, inject `<inbound_handoff id="H-N">` by pointer (`input_handoff_ids`), synthesize deterministic fallback `HandoffEnvelope` records when agents exit without `complete_handoff`, and append `<subagent_memory_footprint>` to each returned `AgentToolResult`.
- **C7 (Safety Gates, `Author ⇄ Verifier` & Native Watchdog):** `DisjointPathOwnershipGuard` rejects overlapping canonical write paths across parallel authors (or routes `.isolatedCoW`), `ParallelAuthorBuildGate` blocks concurrent `swift build`/`swift test`/`xcodebuild` at `>= 2` active authors, `AuthorVerifierSubgraphRunner` runs up to `2` verification rounds without waking the parent until `completed` or `architecturalBlocker`, and `SquadStallWatchdog` detects stall timeouts and HTTP `429`/`503` degradation with zero LLM tokens.
