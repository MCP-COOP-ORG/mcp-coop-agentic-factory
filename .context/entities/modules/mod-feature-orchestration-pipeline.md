---
id: "mod:feature-orchestration.pipeline"
entityType: "Module"
title: "FeatureOrchestration — Pipeline"
summary: "Pipeline Mission Control console for [MA] Management, live hired-agent hierarchy tree with #H-N badges, and Thinking/Decision/Execution cognitive slots."
layer: "Features"
status: "active"
updated_at: "2026-12-09"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["pipeline-mission-control", "subagent-grid", "cognitive-slots"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/OrchestrationDeckWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineAgentTreeNodeView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineCognitiveModelsRowView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineMainOrchestratorCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineStageWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineSubagentInspectorPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-pipeline-mission-control]]"
---
# FeatureOrchestration — Pipeline

Mission Control console built on `DesignSystem` presenting `[MA]` Management, the live `parent -> children` hired-agent tree (`PipelineAgentTreeNodeView`), and `Thinking`/`Decision`/`Execution` cognitive model slots.

## 1. Architectural Role
- Displays `[MA]` (`XL` locked tile) with live activity, cascade stop action, and clickable harness tags (`Skills`, `Rules`, `Hooks`, `MCP`) opening detail popovers.
- Renders only live hired agents of the active session via `pipelineAgentTree(handoffChips:)` with `#H-N` inbound/outbound badges, department/isolation tags, inspector popovers with `Dismiss`, and an empty squad state when no non-root agents are hired.

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; all mutations traverse `OrchestrationStore` action ports and `SettingsStore`.
- Enforces `100%` `DesignSystem` primitives, tokens, and EN/RU localization with zero static stub roles or raw symbol literals.

## 3. State & Data Rules
- Holds only ephemeral popover and drag-hover view state; hired-agent tree, model chains, and live execution activity live in `OrchestrationStore` and `ChatSessionStore`.
