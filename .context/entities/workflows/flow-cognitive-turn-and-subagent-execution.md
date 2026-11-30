---
id: "flow:engine.cognitive-turn-execution"
entityType: "Workflow"
title: "Cognitive Turn, Decisions Gate & Subagent Fan-Out Pipeline"
summary: "End-to-end prompt execution across Loop and [THK]<->[DEC]->[EXC] Graph modes with 5m KV-prefix pinning, Short-Circuit escalation, Foreman, and subagents."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["turn-pipeline", "cognitive-graph", "subagent-fanout", "foreman-gate"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-harness]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-caching]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-execution]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-llm]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
---

# Cognitive Turn, Decisions Gate & Subagent Fan-Out Pipeline

End-to-end prompt execution across Loop and [THK]<->[DEC]->[EXC] Graph modes with 5m KV-prefix pinning, Short-Circuit escalation, Foreman, and subagents.

## 1. Execution Pipeline
- **Step 1 (Turn Intake & Tail Enrichment):** `AgentKernel` and `RuntimeTurnOrchestrator` checkpoint the user turn, resolve `/` and `@` tail XML blocks (`<slash_command_directive>`, `<mentioned_context>`), warm the `SHA-256` Read Cache, and run "UserPromptSubmit" hooks.
- **Step 2 (Prefix Pinning or Cold Compaction):** `BranchPromptCacheCoordinator` freezes `pinnedSystemPrompt` during warm `5m` windows (appending `<context_graph_delta>` on graph edits) or triggers `CacheAwareContextCompactor` when cold or above `96K`/`8K` token thresholds.
- **Step 3 (Cognitive Loop / Graph Dispatch):** `Loop` mode streams Step 1 on `[THK]` and tool continuations on `[EXC]`; `Graph` mode isolates persistent `.thinking` and `.execution` branches, gating mutating tools out of `[THK]` into `delegate_execution` (`maxExecutionNodeIterations = 10`).
- **Step 4 (Stateless `[DEC]` Arbitration & Foreman Check):** Optional `consult_decision` calls evaluate stateless `Decisions API` probabilities, while `CognitiveLoopForemanEvaluator` inspects `>= 2` consecutive tool failures to abort stuck regression loops.
- **Step 5 (Parallel Subagent Fan-Out & Ledger Commit):** Concurrent `delegate_subagent` calls execute isolated subagent `Loop` turns via `withTaskGroup` (returning `<subagent_memory_footprint>`), and completed steps persist incrementally to `events-*.jsonl` and dual OTel telemetry ledgers.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero-Iteration Short-Circuit Escalation):** When `[DEC]` reports low autonomy/confidence alongside a non-empty `escalation_question`, the turn halts immediately and surfaces the question to the user without burning an extra `[THK]` LLM round-trip.
- **G2 (Scoped Cancellation Safety & Dual-Channel Streaming):** `AgentTurnCancellationRegistry` aborts a single subagent task with a deterministic notice to `[MA]` or cascades `[MA]` cancellation across all active subagents and streaming sockets; `AgentEventBus` separates unbounded structural/audit events from bounded `.turnDelta` ring buffers batched before UI projection.
