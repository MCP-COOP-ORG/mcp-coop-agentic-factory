---
id: "mod:feature-orchestration"
entityType: "Module"
title: "Feature Orchestration"
summary: "Autonomous orchestration deck routing Pipeline Mission Control, Context Graph Mission Map, harness/MCP status, and session token telemetry."
layer: "Features"
status: "active"
updated_at: "2026-11-21"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["orchestration-deck", "context-mission-map", "telemetry-ui"]
source_files: []
test_files: []
relations:
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration-context]]"
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration-harness]]"
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration-pipeline]]"
  - type: "CONTAINS"
    target: "[[mod-feature-orchestration-telemetry]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
  - type: "USES"
    target: "[[con-system-harness-and-subagent-squad]]"
  - type: "USES"
    target: "[[con-pipeline-mission-control]]"
  - type: "USES"
    target: "[[con-context-graph-mission-map]]"
  - type: "USES"
    target: "[[con-telemetry-observatory]]"
  - type: "USES"
    target: "[[con-harness-control-deck]]"
---
# Feature Orchestration

Autonomous `@MainActor` orchestration deck presenting the 3-tier Pipeline Mission Control console, `.context/` `v3.0` spanning-tree inspection, harness/MCP connectors, and session token telemetry.

## 1. Architectural Role
- Renders the fixed 3-tier `PipelineStageWidget` (`PipelineMainOrchestratorCardView`, scrollable 4-column `PipelineSubagentsGridView` with `Pin`/`Drag & Drop` and `PipelineSubagentInspectorPopoverView`, and `PipelineCognitiveModelsRowView`) over a transparent backdrop for `.pipeline`.
- Renders `ContextGraphWidget` as an interactive Context Graph Mission Map with SIMD2 Barnes-Hut/Collide/Radial physics, 3 informational lenses, hover/click progressive disclosure, live `query_context` radar, and Obsidian deep links alongside harness toggles, MCP health, and token telemetry.

## 2. Hard Invariants & Boundaries
- Never imports `Engine*` or `PlatformServices`; triggers refreshes, cascade stops, and session persistence exclusively through `OrchestrationStore` action ports bound in `mod-app-composition`.
- Uses `100%` `mod-design-system` tokens, `DSActivityRing`, `AppSymbols`, and localized `AppStrings` with zero raw colors or SF Symbol literals.

## 3. State & Data Rules
- Owns only ephemeral view selection and popover state (`@State`); persistent session grid ordering, model chains, and live activity projections reside in `mod-presentation-state`.
