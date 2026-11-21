---
id: "mod:feature-orchestration.pipeline"
entityType: "Module"
title: "FeatureOrchestration — Pipeline"
summary: "3-tier Pipeline Mission Control console for live [MA] status, scrollable subagent grid with Pin/Drag-and-Drop, and [THK]/[DEC]/[EXC] model slots."
layer: "Features"
status: "active"
updated_at: "2026-11-21"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["pipeline-mission-control", "subagent-grid", "cognitive-slots"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/OrchestrationDeckWidget.swift"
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

Fixed 3-tier `@MainActor` Mission Control console presenting the main `[MA]` orchestrator, scrollable subagent grid, and `[THK]`/`[DEC]`/`[EXC]` cognitive model slots.

## 1. Architectural Role
- Displays `[MA]` live activity, Loop/Graph mode switching, cascade stop controls, and interactive harness chips (`Skills`, `Rules`, `Hooks`, `MCP`).
- Renders the 4-column subagent grid with session-scoped `Pin`/`Drag & Drop`, hover `Stop`/`Sleep` actions, subagent inspector popovers, and fallback-ordered cognitive model slots with strict `[DEC]` isolation.

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; all mutations traverse `OrchestrationStore` action ports and `SettingsStore`.
- Enforces `100%` `DesignSystem` primitives, tokens, and EN/RU localization with zero raw colors or SF Symbol literals.

## 3. State & Data Rules
- Holds only ephemeral popover and drag-hover view state; grid order, model chains, and live execution activity live in `OrchestrationStore`.
