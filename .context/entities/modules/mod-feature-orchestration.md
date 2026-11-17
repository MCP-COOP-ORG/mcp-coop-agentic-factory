---
id: "mod:feature-orchestration"
entityType: "Module"
title: "Feature Orchestration"
summary: "Inspector orchestration deck rendering cognitive pipeline stages, Context Graph v3.0 tree, harness/MCP status, and token telemetry."
layer: "Features"
status: "active"
updated_at: "2026-11-17"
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
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Pipeline/PipelineStageWidget.swift"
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
---
# Feature Orchestration

Autonomous `@MainActor` inspector feature slice presenting cognitive pipeline stages, `.context/` `v3.0` spanning-tree inspection, harness/MCP connectors, and session token telemetry.

## 1. Architectural Role
- Renders `ContextGraphWidget` using `node.treeDepth` indentation, ontology badges (`INDEX`, `SYS`, `MOD`, `CON`, `FLOW`, `DEC`), module boundary chips, and validation status banners.
- Surfaces live harness toggles, MCP connector health, and token-cache telemetry read from `OrchestrationStore`.

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; triggers refreshes exclusively through `OrchestrationStore` action ports bound in `mod-app-composition`.
- Uses `100%` `mod-design-system` tokens, `AppSymbols`, and localized `AppStrings` with zero raw colors or SF Symbol literals.

## 3. State & Data Rules
- Owns only ephemeral view selection (`@State private var selectedNodeID`); persistent and workspace-scoped state resides in `mod-presentation-state`.
