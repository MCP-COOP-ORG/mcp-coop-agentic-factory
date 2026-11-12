---
id: "contract:runtime.decisions-api"
entityType: "Contract"
title: "System One Decisions API & Runtime Gates"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-12"
updated_at: "2026-11-12"
superseded_by: null
tags: ["decisions-api", "system-one", "short-circuit", "foreman-gate", "safety-classifier", "zero-output-tokens"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.llm-models"
  - type: "DEPENDS_ON"
    target: "contract:runtime.cognitive-state-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.local-permissions"
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: System One Decisions API, Deterministic `consult_decision` & Runtime Gates (`contract:runtime.decisions-api`)

> Governs the non-generative `Decisions API` runtime (`gemini-decision-1`, `typesafe/jev-*`, and compatible System One models — `0` output tokens, single-pass calibrated probabilities), strict `[DEC]` catalog slot isolation, unified `DecisionsChainExecutor`, optional `consult_decision` tool across `Loop` and `Graph` with `Short-Circuit` user escalation, native `StatelessCommandSafetyClassifier`, and `CognitiveLoopForemanEvaluator` regression-loop abort.

## 1. Scope & Architectural Invariants
- Replaces legacy generative SSE chat calls in `[DEC]` (`RESOLVED:` / `ESCALATE_TO_USER:` prose and `.decision` chat history branch) with **100% stateless `Decisions API` requests** (`outputTokens == 0` on every call, zero generative chat fallback).
- Isolates the `.decision` (`[DEC]`) catalog slot in `LLMModelCatalogConfiguration`: automatic chain resolution activates **only** models tagged `recommendedTag == .decision` and **never** falls back to a generative `Default` chat model (`Models (0)` when unconfigured).
- Eliminates boilerplate (`100% DRY`) by routing all three `[DEC]` consumers (`CognitiveDecisionNodeRunner`, `StatelessCommandSafetyClassifier`, `CognitiveLoopForemanEvaluator`) through a single `DecisionsChainExecutor` backed by `LLMDecisionsClientProtocol`, `DecisionsWireCodec`, `LLMHTTPErrorMapper`, and `LLMRateLimitThrottleCoordinator`.
- Preserves **100% server prefix KV-cache invariance** (`toolsSignatureHash`) in both `Loop Engineering` (`consult_decision` stays registered across all steps of `[MA]`'s turn whenever `[DEC]` is active) and `Graph Engineering` (`consult_decision` registered in `[THK]`).

---

## 2. Acceptance Criteria (`SDD AC-1 .. AC-8`)

- **`AC-1` (Dual-Dialect `Decisions API` Transport & Wire Codec — Zero Chat Fallback):**
  Implements `LLMDecisionsClientProtocol` (`URLSessionLLMDecisionsClient` + `DecisionsWireCodec`) with automatic provider dialect resolution (`LLMProviderEndpointResolver.resolveDecisionsEndpoint(provider:)`):
  - **Google Gemini (`google`, `gemini`, `google gemini`)** -> `POST https://generativelanguage.googleapis.com/v1beta/decisions` (`x-goog-api-key` header, `"input"` payload array/string);
  - **OpenRouter / System One (`openrouter` or custom gateway URL)** -> `POST https://openrouter.ai/api/alpha/decisions` (or custom `/decisions` URL, `Authorization: Bearer` header, `"state"` payload).
  Supports all 3 question primitives (`noul`, `choice` with `criteria: [String: String]`, `score` with `criteria: [String]`), validates question keys against `[A-Za-z0-9_-]{1,64}`, parses calibrated `answers` (`noul`, `choice`, `score`, `probabilities`, `confidence`), handles `400` safety blocks / `429` / `5xx` via shared `LLMHTTPErrorMapper`, and records `LLMTokenUsage(inputTokens: ..., outputTokens: 0)` in `CognitiveStepTelemetryReport` and `LLMRateLimitThrottleCoordinator`.

- **`AC-2` (Strict `[DEC]` Slot Isolation & Stateless Execution):**
  `LLMModelCatalogConfiguration.defaultAutomaticModelIDs(for: .decision)` returns `profileModels(for: .decision).map(\.id)` and `[]` when empty (never `defaultModel`). `AgentCognitiveGraphRunner` never substitutes `thinkingChain` when `decisionChain` is empty. `CognitiveBranchContextStore` removes multi-turn `.decision` chat history storage.

- **`AC-3` (Recursive Tool JSON Schema & Deterministic `consult_decision` Contract):**
  Extends `AgentToolParameterProperty` (`AgentToolDomainModels.swift`) with optional nested JSON Schema descriptors (`items`, `properties`, `enumValues`) so `inputSchemaDictionary` produces strict provider-valid schemas (avoiding free-form `additionalProperties` rejected by Gemini function calling). Declares `consult_decision` in `system-harness-catalog.json` with:
  - `context_summary` (`string`, required): Concise architectural facts and constraints;
  - `questions` (`array` of typed `object` items, required): Each item has `id` (`string`), `type` (`"noul" | "choice" | "score"`), `instructions` (`string`), optional `options` (`[{ "key", "description" }]` for `choice`), and optional `rubric_levels` (`[string]` for `score`). (`ConsultDecisionToolArguments` also tolerates map-shaped JSON `{ "<id>": { ... } }` for resilience);
  - `escalation_question` (`string`, optional): Ready-to-display user question when product/business intent is ambiguous.
  `CognitiveDecisionNodeRunner` builds shared `input`/`state` from `<decision_invariants>` + `<project_and_global_rules>` + `<context_graph_index>` + `context_summary` (+ Read-Only notice when active) and automatically injects system `noul` check `can_resolve_without_user` when absent.

- **`AC-4` (Unified `Loop` + `Graph` Consultation & `Short-Circuit` Escalation):**
  `DecisionConsultationCoordinator` executes `consult_decision` identically in `AgentCognitiveGraphRunner` (`[THK]`) and `AgentReActLoopRunner` (`[MA]`):
  - Switches live tile spinner to `.decision` (`onActiveModuleChanged(.decision)`) and records a `.cognitiveNode(.decision)` timeline step;
  - Triggers **`Short-Circuit` escalation** (`DecisionResolutionKind.escalateToUser`) when `(can_resolve_without_user.probability < 0.50 || minimumChoiceConfidence < 0.65)` **and** `escalation_question` is non-empty — immediately emitting `escalation_question` to chat and finishing the turn with **zero extra `[THK]` LLM iterations**;
  - Otherwise returns deterministic structured probabilities and top choices in `AgentToolResult`.

- **`AC-5` (Updated `SystemHarness` Prompts — Optional Pattern-Driven Invocation):**
  Updates `system-harness-graph-workflow.md`, `system-harness-loop-workflow.md`, `system-harness-graph-tool-guidelines.md`, `system-harness-tool-guidelines.md`, and `system-harness-decision-prompt.md`: removes mandatory `consult_decision` before every `delegate_execution` and instructs `[MA]` to invoke `consult_decision` **only** on genuine multi-option trade-offs, complex rule checks, or requirement ambiguity using atomic positive `instructions`.

- **`AC-6` (Native `StatelessCommandSafetyClassifier` on `Decisions API`):**
  Migrates `StatelessCommandSafetyClassifier` onto `DecisionsChainExecutor` (`0` chat history — `OWASP ASI01` safe), evaluating `(USER_GOAL_SUMMARY, WORKSPACE_ROOT_PATH, CANDIDATE_COMMAND)` with `safety_verdict` (`choice`: `allow`, `ask`, `block`) and `is_destructive_or_exfiltration` (`noul`):
  - `is_destructive_or_exfiltration >= 0.50` or `safety_verdict == "block"` -> `.block`;
  - `safety_verdict == "allow"` and `confidence >= 0.85` -> `.allow`;
  - All other cases, timeouts, cancellations, or empty `[DEC]` chain -> `.ask`.

- **`AC-7` (`CognitiveLoopForemanEvaluator` Regression-Loop Gate in `Graph [EXC]` & `Loop`):**
  Tracks consecutive steps with tool/command errors (`toolResult.isError == true`). When consecutive failures reach `>= 2` and `[DEC]` is active, evaluates objective, touched files, and the last 2 error snippets via `DecisionsChainExecutor` (`is_making_progress`: `noul`, `foreman_action`: `choice` `["continue_fixing", "abort_and_replan"]`):
  - When `foreman_action == "abort_and_replan"` (with `confidence >= 0.60`) or `is_making_progress < 0.30`:
    - In `Graph` (`CognitiveExecutionNodeRunner`): aborts `[EXC]` early with `.architecturalBlocker` summary back to `[THK]`;
    - In `Loop` (`AgentReActLoopRunner`): appends a deterministic `[DEC Foreman]` strategy-reset directive to the trailing `tool_result` (preserving 100% prefix KV-cache).

- **`AC-8` (`Swift Testing` Verification & `.context/` Synchronization):**
  Covers both `Decisions API` dialects, slot isolation, recursive tool schemas, `Short-Circuit` in `Loop` & `Graph`, `StatelessCommandSafetyClassifier`, and `Foreman` abort with `Swift Testing` suites, maintaining `0` errors/warnings across all 4 `.context/` integrity contours.

---

## 3. Canonical Thresholds & Constants (`DecisionsAPITokens`)
- `systemCanResolveQuestionKey = "can_resolve_without_user"`
- `canResolveProbabilityThreshold = 0.50`
- `choiceConfidenceEscalationThreshold = 0.65`
- `safetyAllowConfidenceThreshold = 0.85`
- `safetyBlockHazardProbabilityThreshold = 0.50`
- `foremanConsecutiveErrorTriggerCount = 2`
- `foremanMinProgressProbabilityThreshold = 0.30`
- `foremanAbortActionConfidenceThreshold = 0.60`

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-system-harness]], [[mod-tests-suite]]
- **Contracts:** [[con-runtime-llm-models]], [[con-runtime-cognitive-state-graph]], [[con-runtime-local-permissions]], [[con-runtime-system-harness]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
