---
id: "mod:feature-orchestration"
entityType: "Module"
title: "Feature Orchestration"
summary: "Inspector orchestration deck rendering cognitive pipeline stages, Context Graph v3.0 tree, harness/MCP status, and token telemetry."
layer: "Features"
status: "active"
updated_at: "2026-11-20"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["orchestration-deck", "context-inspector", "telemetry-ui"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Context/ContextGraphWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessAndMCPWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/OrchestrationDeckWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineCognitiveModelsRowView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineMainOrchestratorCardView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineStageWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineSubagentInspectorPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/FeaturesTests/WorkbenchAndFeatureWidgetsSmokeTests.swift"
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
  - type: "USES"
    target: "[[con-pipeline-mission-control]]"
---
# Feature Orchestration

Autonomous `@MainActor` orchestration deck presenting the 3-tier Pipeline Mission Control console, `.context/` `v3.0` spanning-tree inspection, harness/MCP connectors, and session token telemetry.

## 1. Architectural Role
- Renders the fixed 3-tier `PipelineStageWidget` (`PipelineMainOrchestratorCardView`, scrollable 4-column `PipelineSubagentsGridView` with `Pin`/`Drag & Drop` and `PipelineSubagentInspectorPopoverView`, and `PipelineCognitiveModelsRowView`) over a transparent backdrop for `.pipeline`.
- Renders `ContextGraphWidget` using `node.treeDepth` indentation, ontology badges (`INDEX`, `SYS`, `MOD`, `CON`, `FLOW`, `DEC`), module boundary chips, and validation status banners alongside live harness toggles, MCP connector health, and token-cache telemetry.

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; triggers refreshes, cascade stops, and session persistence exclusively through `OrchestrationStore` action ports bound in `mod-app-composition`.
- Uses `100%` `mod-design-system` tokens, `DSActivityRing`, `AppSymbols`, and localized `AppStrings` with zero raw colors or SF Symbol literals.

## 3. State & Data Rules
- Owns only ephemeral view selection and popover state (`@State`); persistent session grid ordering, model chains, and live activity projections reside in `mod-presentation-state`.
