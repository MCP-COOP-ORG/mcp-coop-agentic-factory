---
id: "con:system-harness.squad-and-trust"
entityType: "Contract"
title: "Declarative System Harness, Workspace Trust Gate & Recursive Agent Squad Contract"
summary: "Zero-hardcode Bundle.module 11-role inheritance graph, 7 deterministic workflows, Input/Output gates, preActions, phase-scoped tool filtering, repository trust & SHA-256 hooks, recursive Agent tree (default depth 1), and #H-N handoffs."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-09"
tags: ["system-harness", "subagent-squad", "workspace-trust", "hook-sha256"]
relations: []
---

# Declarative System Harness, Workspace Trust Gate & Recursive Agent Squad Contract

Zero-hardcode `Bundle.module` 11-role inheritance graph, 7 deterministic workflows (`AgentWorkflowDefinition`), Input/Output gates, `preActions`, phase-scoped tool filtering, repository trust & `SHA-256` hook gates, recursive agent tree, and `#H-N` handoffs.

## 1. Scope & Boundary
- Governs bundled `SystemHarness` prompt/workflow/tool compilation, `SystemHarnessSessionPreset` initialization, untrusted repository gating, `SHA-256` external hook verification, and recursive orchestration across the 11-role inheritance graph (`coordinator` + 7 base roles `explorer`/`architect`/`implementer`/`debugger`/`reviewer`/`qa`/`browser` + 3 subclasses `docs` -> `implementer`, `security`/`perf` -> `reviewer`).

## 2. Contract Guarantees
- **C1 (Zero-Hardcode Bundled 11-Role Graph & 7 Workflows):** All 11 role prompts, 7 deterministic `AgentWorkflowDefinition` pipelines (`wf.discovery`, `wf.plan`, `wf.implement`, `wf.debug`, `wf.review`, `wf.qa`, `wf.browser`), `{{TOKEN}}` placeholders, `SystemHarnessSessionPreset`, and tool schemas (`search_role_blueprints`, `delegate_subagent`, `advance_phase`, `complete_handoff`) load from `SystemHarness` `Bundle.module`; `search_role_blueprints` returns 1-line `RoleBlueprintSearchResult` passports without leaking internal prompts or skills.
- **C2 (Deterministic Phase Engine & Input/Output Gates):** `WorkflowInputValidator` rejects invalid `delegate_subagent` payloads before spawning (`0` LLM tokens); `WorkflowPreActionRunner` executes deterministic `preActions` on phase entry; `WorkflowPhaseMachine` filters tools strictly per phase (`advance_phase` / `complete_handoff` transitions), while `WorkflowOutputValidator` enforces structured `#H-N` handoffs (`2`-attempt self-correction -> auto-escalation). `Coordinator` stays unrestricted.
- **C3 (Mode-Scoped Tool Isolation & Workspace Trust):** In Graph mode when Execute is active, Think blocks direct `write_file` and `run_command` (`delegate_execution` required). Newly added projects default to `isTrusted = false`, suppressing `.local` rules/skills, `hooks.json`, and `.mcp.json`; external hooks run in `Seatbelt` only when `SHA-256` matches `trustedHookDigests`.
- **C4 (Unified Recursive Agent Tree & Project Delegation Depth):** Every session agent is an `AgentInstanceDescriptor` (`AgentInstanceID` `<roleSlug>-<ordinal>`, `parentAgentID`, `depth <= maxDelegationDepth`, defaulting to `1` in `ProjectResourceConfig` and configurable in Project Settings); `AgentTurnCancellationRegistry` cascades cancellation down descendant subtrees without `NSLock`.
- **C5 (Role Least-Privilege, Scoped `.context/` & Shared Undo):** Child agents run isolated `events-<agentID>.jsonl` Loop histories without `<context_graph_index>` (unless permitted by role), enforce read-only `Seatbelt` on non-writing roles, enforce disjoint `allowedRelativePaths` (or isolated CoW), and bind turn file edits to parent turn Undo.
- **C6 (Parallel Fan-Out, `#H-N` Blackboard & `<subagent_memory_footprint>`):** Multiple `delegate_subagent` calls run concurrently via `withTaskGroup` keyed by `AgentInstanceID`, inject `<inbound_handoff id="H-N">` by pointer (`input_handoff_ids`), synthesize fallback `HandoffEnvelope` records on premature exit, and append `<subagent_memory_footprint>` to `AgentToolResult`.
- **C7 (Safety Gates, `Author ⇄ Verifier` & Native Watchdog):** `DisjointPathOwnershipGuard` rejects overlapping canonical write paths across parallel authors, `ParallelAuthorBuildGate` blocks concurrent builds at `>= 2` active authors, `AuthorVerifierSubgraphRunner` runs up to `2` verification rounds, and `SquadStallWatchdog` handles timeouts and HTTP `429`/`503` with zero LLM tokens.
