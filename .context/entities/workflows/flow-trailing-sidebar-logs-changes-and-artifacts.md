---
id: "flow:app.trailing-sidebar-logs-changes-and-artifacts"
entityType: "Workflow"
title: "Trailing Sidebar Activity Logs, Changes & Artifacts Workflow"
summary: "End-to-end flow for the right sidebar tabs (Logs, Changes, Artifacts): 4-level structured Activity Flow, persistent logsClearedAt, Git/APFS diff & Commit/Push, quarantine actions, and centralized error normalization."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["trailing-sidebar", "activity-logs", "changes-commit-push", "error-normalization"]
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
    target: "[[mod-design-system]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-diagnostics]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-source-control]]"
  - type: "USES"
    target: "[[con-trailing-sidebar-diagnostics-and-changes]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---

# Trailing Sidebar Activity Logs, Changes & Artifacts Workflow

End-to-end flow for the right sidebar tabs (Logs, Changes, Artifacts): 4-level structured Activity Flow, persistent logsClearedAt, Git/APFS diff & Commit/Push, quarantine actions, and centralized error normalization.

## 1. Execution Pipeline
- **Step 1 (Structured Activity Emission in `EngineRuntime`):** `AgentActivityLogger` builds typed `AgentRuntimeLogRecord` payloads (`turnID`, `category`, `diagnosticCode`, `details`, `durationMilliseconds`) across `CognitiveNodeChainExecutor`, `CommandPermissionExecutionGate`, `HookPipelineDispatcher`, `LLMModelFailoverChainRunner`, and `AgentKernel+TurnExecution`, suppressing empty built-in hooks and HTTP start/finish noise.
- **Step 2 (Event Sourcing & Live Stream Projection):** `AgentKernel` appends `.logEmitted`, `.fileChanged`, and `.artifactProduced`/`.artifactRemoved` to `events-<agentCode>.jsonl` and broadcasts via `AgentEventBus`; `RuntimeEventStreamBinder` hydrates `DiagnosticsStore` and `SourceControlStore` for the active session.
- **Step 3 (Session Hydration & Persistent Clear Watermark):** `LiveOrchestrationAndInspectorPorts` reads `manifest.logsClearedAt` off `@MainActor`, filters `SessionCatalogService.loadSessionLogRecords(clearedAfter:)`, scans quarantined artifacts, and scans Git/APFS working tree deltas plus unpushed commits; `Clear Logs` persists `manifest.logsClearedAt` without mutating `events-*.jsonl`.
- **Step 4 (Trailing Sidebar Rendering & Actions):** `DiagnosticsLogsWidget` renders localized EN/RU `DiagnosticsLogRowView` cards with Progressive Disclosure details and pasteboard copy; `SourceControlChangesWidget` renders flat `A`/`M`/`D` changes with inline `Commit`/`Push` popovers and diff modal dispatch; `DiagnosticsArtifactsWidget` renders actor/kind-filtered quarantine groups with Finder reveal and confirmed delete.
- **Step 5 (Centralized Error Normalization):** All six `PresentationState` stores format thrown port errors through `PresentationErrorFormatter` wired in `AppEnvironmentContainer` to `AppStrings.domainErrorMessage(_:manager:)`, keeping UI banners human-readable and localized.

## 2. Behavioral & Failure Guarantees
- **G1 (Strict 4-Level Signal-to-Noise Discipline):** Only `Coordinator` turn completion emits `success`; commands, non-empty external hooks, child specialist completions, and LLM 429/fallback emit `info`; HITL approvals, policy blocks, and browser takeover emit `warning`; agent/tool/LLM failures emit `error`.
- **G2 (Non-Blocking & Fail-Closed Side Effects):** All manifest writes, log/artifact scans, and Git `add/commit/push/revert` commands execute in `@concurrent` helpers with mandatory `DSDestructiveConfirmIconButton` confirmation on destructive actions.
