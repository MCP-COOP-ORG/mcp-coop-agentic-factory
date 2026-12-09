---
id: "flow:app.telemetry-observatory-and-quota-pipeline"
entityType: "Workflow"
title: "Telemetry Observatory Live Projection, Ephemeral Quota Streaming & Model Filter Workflow"
summary: "End-to-end flow from LLM SSE usage and HTTP rate-limit headers through JSONL telemetry storage and AgentEventBus into the 3-zone Swift Charts Telemetry Observatory."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["telemetry-observatory", "rate-limit-stream", "swift-charts", "undo-sync"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration-telemetry]]"
  - type: "USES"
    target: "[[con-telemetry-observatory]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# Telemetry Observatory Live Projection, Ephemeral Quota Streaming & Model Filter Workflow

End-to-end flow from LLM SSE token usage, tool execution metrics, and HTTP rate-limit headers through dual-write JSONL storage and ephemeral `AgentEventBus` streaming into the 3-zone `Swift Charts` Telemetry Observatory.

## 1. Execution Pipeline
- **Step 1 (Wire Extraction & Ephemeral Quota Emission in `EngineRuntime` -> `EngineSandbox`):** `URLSessionLLMStreamingClient` and `LLMHTTPErrorMapper` parse provider HTTP rate-limit headers (`x-ratelimit-*`, `anthropic-ratelimit-*`, `retry-after`) on success and `429` responses, publishing `LLMProviderRateLimitSnapshot` to `AgentEventBus.publishModelRateLimit(_:)` with zero disk writes while `AgentKernel` and `SubagentOrchestrationService` persist `AgentTelemetryStepRecord` (including `toolExecutionDurationMilliseconds`, `toolFailuresCount`, `wasFailoverAttempt`) to `JSONLTelemetryStore`.
- **Step 2 (Reactive Bridging in `AppComposition` -> `PresentationState`):** `RuntimeEventStreamBinder` consumes `AgentEventBus.subscribeModelRateLimits()` via `modelRateLimitStreamTask` (cancelled in `stop()`) into `OrchestrationStore.applyModelRateLimit(_:)`, while `LiveChatAndComposerPorts` reloads session telemetry off `@MainActor` inside `@concurrent` helpers on step completion, session switch, and `Undo` (`recordUndoRollback()`).
- **Step 3 (Deterministic Projection in `Domain`):** `OrchestrationStore.telemetryObservatory` invokes pure `nonisolated` `TelemetryObservatoryProjectionEngine.project(...)` combining `Coordinator` and child specialist turns by `turnIndex`, applying `LLMModelDescriptor.telemetryMetadata`, ordering model cards via `TelemetryModelOrderEngine` (`Pinned -> Unpinned`), and scoping bottom analytics by active `selectedTurnID` and/or `selectedModelKey`.
- **Step 4 (3-Zone Interactive Rendering in `FeatureOrchestration/Telemetry`):** `TelemetryDashboardWidget` renders the flush-left `14pt` `Swift Charts` overlapping `N+1` `RectangleMark` bars + `Summary` (per-layer cursor hover pill, click-to-filter turn selection, and contextual `.bare` reset buttons in the chart header and model ribbon), horizontal Apple Health model ring cards with Pin and Drag & Drop, compact equal-height bottom analytics cards, and the conditional `Thinking`/`Decision`/`Execution` step trace.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Fabricated Telemetry):** Unconfigured `telemetryMetadata` or legacy `JSONL` records without tool timing never synthesize guessed USD prices, guessed context limits, or false `0s`/`100%` tool metrics; UI preserves layout stability with `—` and truthful `Session Share %` outer rings.
- **G2 (Non-Blocking Main Thread & Clean Teardown):** All `JSONL` reads/truncations run inside `@concurrent` helpers (`SE-0461`), ephemeral rate-limit streams terminate cleanly on `RuntimeEventStreamBinder.stop()`, and switching sessions resets turn/model selections deterministically.
- **G3 (Synchronized `Undo` & Live Updates):** Rolling back a turn via `Undo` atomically truncates both session and global `JSONL` ledgers, increments `sessionUndoRollbacksCount`, and immediately refreshes all 3 observatory zones.
