---
id: "mod:presentation-state"
entityType: "Module"
title: "Presentation State"
summary: "Observable main-actor stores, struct-witness *ActionPort contracts, ModalRouter FIFO escalation queue, and deterministic .previewMock seeds."
layer: "Presentation"
status: "active"
updated_at: "2026-11-25"
unit: "PresentationState"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["observable-stores", "action-ports", "modal-routing"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionLiveState.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore+InteractiveActions.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore+LiveState.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore+Queue.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore+TimelineFeatures.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/DiagnosticsStore+Browser.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/DiagnosticsStore+SecurityAudit.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/DiagnosticsStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ModalRouter.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+ContextGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+Harness.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+Pipeline.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+Ports.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+Telemetry.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PresentationErrorFormatting.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PresentationPreviewSeeds+OrchestrationAndInspector.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PresentationPreviewSeeds+Telemetry.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PresentationPreviewSeeds.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ProjectsStore+Ports.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ProjectsStore+Projections.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/ProjectsStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PromptComposerStore+Autocomplete.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/PromptComposerStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/SessionScopedStoreGuard.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/SettingsStore+ZeroTrustSandbox.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/SettingsStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/SourceControlStore+Ports.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/SourceControlStore.swift"
  - "Packages/AgenticFactoryKit/Sources/PresentationState/WorkbenchStateContainer.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/HarnessControlDeckFeaturesTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ChatAndPromptComposerStoresTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ChatConveyorQueueTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ChatTimelineFeaturesStoreTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/DiagnosticsAndWorkbenchContainerTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/DiagnosticsClearAndErrorFormatterTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/DiagnosticsStoreBrowserTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ModalAndSettingsStoresTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/MultiSessionIsolationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/OrchestrationAndSourceControlStoresTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/OrchestrationStoreContextGraphTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/OrchestrationStoreHarnessTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/OrchestrationStorePipelineTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/OrchestrationStoreTelemetryTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ProjectsStoreSearchAndArchiveTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ProjectsStoreTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/SourceControlStoreTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PresentationStateTests/ZeroTrustSandboxStoresTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-sidebar-projects-and-conversations]]"
  - type: "CONTAINS"
    target: "[[con-trailing-sidebar-diagnostics-and-changes]]"
  - type: "CONTAINS"
    target: "[[con-group-chat-timeline-and-operations]]"
  - type: "CONTAINS"
    target: "[[con-pipeline-mission-control]]"
  - type: "CONTAINS"
    target: "[[con-context-graph-mission-map]]"
  - type: "CONTAINS"
    target: "[[con-telemetry-observatory]]"
  - type: "CONTAINS"
    target: "[[con-harness-control-deck]]"
  - type: "USES"
    target: "[[con-slash-commands-and-at-mentions]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---
# Presentation State

Observable main-actor stores, struct-witness *ActionPort contracts, ModalRouter FIFO escalation queue, and deterministic .previewMock seeds.

## 1. Architectural Role
- Houses ProjectsStore, ChatSessionStore (including sticky Read-Only dismissal), PromptComposerStore (with hybrid `/` and `@` menu/submenu keyboard navigation and fuzzy ranking), OrchestrationStore, SourceControlStore, DiagnosticsStore, SettingsStore, and ModalRouter.
- Isolates high-frequency typing, caret tracking, and autocomplete navigation in PromptComposerStore away from ChatSessionStore and supplies instant .previewMock factories for hostless previews and tests.

## 2. Hard Invariants & Boundaries
- Depends solely on Domain; forbids SwiftUI, AppKit, WebKit, Engine*, or PlatformServices imports and never performs direct disk, Git, or network I/O.

## 3. State & Data Rules
- Isolates live turn execution buffers (`ChatSessionStore.liveStateBySessionID`, including per-session FIFO `queuedPrompts`, `isQueuePaused`, `thinkingActorsByCode`, and `activeUserMessageID`), composer drafts (`PromptComposerStore.draftsBySessionID`), and pipeline activity (`OrchestrationStore.liveActivityBySessionID`) per `sessionID`, projecting only the selected session to UI views.
- Enforces stale-await `activeSessionID == sessionID` guards across all async store loaders and mutators so background turns or slow reloads never overwrite another open chat; subagent responses preserve active main-agent conveyor operations.
