---
id: "flow:engine.cognitive-turn-execution"
entityType: "Workflow"
title: "Cognitive Turn, Decisions Gate & Subagent Fan-Out Pipeline"
summary: "End-to-end prompt execution across Loop and Think<->Decide->Execute Graph modes with 5m KV-prefix pinning, recursive Agent tree fan-out, #H-N handoffs, Author-Verifier, and safety gates."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-09"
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

End-to-end prompt execution across Loop and `Think<->Decide->Execute` Graph modes with 5m KV-prefix pinning, recursive `AgentInstanceID` fan-out, Pass-by-Pointer `#H-N` handoffs, `Author ⇄ Verifier`, and safety gates.

## 1. Execution Pipeline
- **Step 1 (Turn Intake & Tail Enrichment):** `AgentKernel` and `RuntimeTurnOrchestrator` checkpoint the user turn, resolve `/` and `@` tail XML blocks (`<slash_command_directive>`, `<mentioned_context>`), warm the `SHA-256` Read Cache, and run "UserPromptSubmit" hooks.
- **Step 2 (Prefix Pinning or Cold Compaction):** `BranchPromptCacheCoordinator` freezes `pinnedSystemPrompt` during warm `5m` windows (appending `<context_graph_delta>` on graph edits) or triggers `CacheAwareContextCompactor` when cold or above `96K`/`8K` token thresholds.
- **Step 3 (Cognitive Loop / Graph Dispatch & Deterministic Phase Engine):** `Coordinator` runs unrestricted in `Loop` or `Graph` mode (isolating `.thinking` / `.execution` branches via `delegate_execution`, `maxExecutionNodeIterations = 10`). Specialist child roles run `AgentWorkflowDefinition` pipelines governed by `WorkflowPreActionRunner` (deterministic `preActions`), `WorkflowPhaseMachine` (phase-scoped tool filtering and `advance_phase` transitions), and `WorkflowOutputValidator` (`#H-N` output gate with `2`-attempt self-correction -> auto-escalation).
- **Step 4 (Stateless `Decide` Arbitration & Foreman Check):** Optional `consult_decision` calls evaluate stateless `Decisions API` probabilities, while `CognitiveLoopForemanEvaluator` inspects `>= 2` consecutive tool failures to abort stuck regression loops.
- **Step 5 (Input Gate, Parallel Fan-Out, `#H-N` Handoffs & `Author ⇄ Verifier`):** `WorkflowInputValidator` validates `delegate_subagent` inputs before spawning; valid calls run on parallel `withTaskGroup` lanes keyed by `AgentInstanceID` under `SessionAgentTreeRegistry` (`depth <= project.maxDelegationDepth`, default `1`), `DisjointPathOwnershipGuard`, and `ParallelAuthorBuildGate`, injecting `<inbound_handoff>` pointers, running optional `AuthorVerifierSubgraphRunner` (`<= 2` rounds), and committing `events-*.jsonl`, `handoffs.jsonl`, and OTel telemetry.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero-Iteration Short-Circuit Escalation):** When `Decide` reports low autonomy/confidence alongside a non-empty `escalation_question`, the turn halts immediately and surfaces the question to the user without burning an extra `Think` LLM round-trip.
- **G2 (Cascade Subtree Lifecycle, Watchdog & Dual-Channel Streaming):** `SquadSubtreeLifecycleController` and `AgentTurnCancellationRegistry` cascade `stopSubtree`, `sleepSubtree`, and `dismissSubtree` down descendant subtrees while preserving `#H-N` envelopes; `SquadStallWatchdog` converts stall timeouts and HTTP `429`/`503` errors into diagnostic `#H-N` envelopes with zero LLM tokens; `AgentEventBus` separates unbounded structural events from bounded `.turnDelta` ring buffers.
