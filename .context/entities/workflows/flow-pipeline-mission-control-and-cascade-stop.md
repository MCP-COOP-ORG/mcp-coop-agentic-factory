---
id: "flow:app.pipeline-mission-control-and-cascade-stop"
entityType: "Workflow"
title: "Pipeline Mission Control Live Activity, Grid Persistence & Cascade Stop Workflow"
summary: "End-to-end flow for the 3-tier Pipeline Mission Control console: live Coordinator/subagent/cognitive/harness telemetry streaming, session-scoped Pin/Drag-and-Drop and fallback chain persistence, and targeted vs cascading Stop/Sleep execution."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["pipeline-mission-control", "live-activity", "cascade-stop", "grid-persistence"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[con-pipeline-mission-control]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# Pipeline Mission Control Live Activity, Grid Persistence & Cascade Stop Workflow

End-to-end flow for the 3-tier Pipeline Mission Control console: live `Coordinator`/subagent/cognitive/harness telemetry streaming, session-scoped `Pin`/`Drag & Drop` and fallback chain persistence, and targeted vs cascading `Stop`/`Sleep` execution.

## 1. Execution Pipeline
- **Step 1 (Session Hydration in `AppComposition` -> `PresentationState`):** `LiveOrchestrationAndInspectorPorts` loads `SessionWorkspaceSnapshot` (`agentListSnapshot`, `moduleChainsByAgent`, `disabledHarnessIDsByAgent`) off `@MainActor` inside `@concurrent` helpers alongside `SystemHarnessProviding.declaredSquadSpecs`, hydrating `OrchestrationStore` (`subagentGridSnapshot`, `sessionOverriddenSlots`, `roleSpecsByTag`).
- **Step 2 (Live Execution Telemetry Projection):** During an active turn, `RuntimeTurnOrchestrator`, `SubagentOrchestrationService`, and `AgentEventBus` emit in-memory module transitions (`Thinking`/`Decision`/`Execution`), subagent lifecycle states, hook executions, and MCP calls; `RuntimeEventStreamBinder` and `LiveChatAndComposerPorts` project them onto `OrchestrationStore.liveActivity` without bloating persistent JSONL logs, updating `DSActivityRing` and active highlights across all 3 tiers of `PipelineStageWidget`.
- **Step 3 (Grid Pin/Drag-and-Drop & Cognitive Slot Mutations):** User `Pin` or `Drag & Drop` actions in `PipelineSubagentsGridView` compute the next `SessionTileListSnapshot` via pure `PipelineSubagentGridOrderEngine`, while slot toggles, fallback priority moves, explicit empty `[]` chains, or reset-to-global actions in `PipelineCognitiveModelsRowView` update `OrchestrationStore` and persist asynchronously to `manifest.json` via `@concurrent` `LiveOrchestrationAndInspectorPorts`.
- **Step 4 (Targeted vs Cascading Stop & Sleep):** Clicking `Stop` on a `.working` subagent cancels only that subagent task via `SubagentOrchestrationService` without aborting `Coordinator`; clicking `Sleep` resets its memory and KV branch to `.sleeping`; clicking `Coordinator`'s contextual cascade `Stop` cancels `Coordinator` and all `.working` subagents together and resets `liveActivity` to `.idle`.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Stuck Activity Indicators & Scoped Stop):** Live pipeline activity is partitioned per session (`OrchestrationStore.liveActivityBySessionID`); turn completion, error, or targeted/cascading `Stop` resets `liveActivity` and `AgentKernel` execution state strictly for that `sessionID` without interrupting concurrent chats.
- **G2 (Strict `Decision` Isolation & Honest `Models (0)`):** Automatic resolution never substitutes a generative `Default` model into `Decision`, and explicitly disabling all models in any slot stores `[]` with explicit `Loop`/`Graph` degradation hints instead of falling back silently.
- **G3 (Non-Blocking Session Persistence):** All `manifest.json` reads and writes for `Pin`/order and slot chains execute inside `@concurrent` background helpers (`SE-0461`), keeping `@MainActor` free during drag-and-drop and live streaming.
