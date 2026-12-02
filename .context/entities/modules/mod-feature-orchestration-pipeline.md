---
id: "mod:feature-orchestration.pipeline"
entityType: "Module"
title: "FeatureOrchestration — Pipeline"
summary: "Fixed 5-ribbon Pipeline Mission Control console for [MA] Management, 3 subagent department ribbons, and Thinking/Decision/Execution cognitive model slots on DSTileDeck."
layer: "Features"
status: "active"
updated_at: "2026-11-30"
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

Fixed 5-ribbon `@MainActor` Mission Control console built on `DSTileDeck` presenting `[MA]` Management, 3 subagent department ribbons (`Research & Discovery`, `Engineering`, `QA & Audit`), and `Thinking`/`Decision`/`Execution` cognitive model slots without vertical scroll.

## 1. Architectural Role
- Displays `[MA]` (`XL` locked tile) with live activity, cascade stop action, and clickable harness tags (`Skills`, `Rules`, `Hooks`, `MCP`) opening detail popovers.
- Renders 3 subagent department ribbons (`M` tiles with session-scoped `Pin`/Rail-D&D for real subagents, locked placeholder roles, and inspector popovers) and the `Models` ribbon (`L` `.violet` locked tiles with `DSTileTitleBadge.symbolCircle` icons, full localized popover titles, session-scoped fallback ordering, and strict `Decision` isolation).

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; all mutations traverse `OrchestrationStore` action ports and `SettingsStore`.
- Enforces `100%` `DesignSystem` primitives, tokens, and EN/RU localization with zero raw colors or SF Symbol literals.

## 3. State & Data Rules
- Holds only ephemeral popover and drag-hover view state; grid order, model chains, and live execution activity live in `OrchestrationStore`.
