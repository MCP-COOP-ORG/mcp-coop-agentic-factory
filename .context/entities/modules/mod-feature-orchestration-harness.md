---
id: "mod:feature-orchestration.harness"
entityType: "Module"
title: "FeatureOrchestration — Harness"
summary: "5-ribbon Harness Control Deck configuring per-agent Rules, Skills, Hooks, MCP servers, session presets, and department-grouped role blueprints."
layer: "Features"
status: "active"
updated_at: "2026-12-09"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["harness-control-deck", "mcp-connectors", "role-defaults"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessAgentsRibbonView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessAndMCPWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessEntitiesRibbonSectionView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessEntityTileAndPopoverView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessMCPRibbonView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessMCPServerPopoverView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[con-harness-control-deck]]"
---
# FeatureOrchestration — Harness

`@MainActor` 5-ribbon agent configuration deck (`Harness Control Deck`) exposing per-agent `Rules`, `Skills`, `Hooks`, `MCP Servers`, session preset selection, and department-grouped role blueprints.

## 1. Architectural Role
- Renders 5 fixed-height horizontal `DSTileDeck` ribbons without vertical scroll (`Agents` `L`/`M`, `Rules`/`Skills`/`Hooks` `S`, and `MCP Servers` `L` with header-popover add action and automatic MCP sync on session/tab load).
- Displays the `Session Preset` selector row (`rootRoleSlug`, `maxDelegationDepth`) and all 15 ghost role blueprints grouped by `AgentDepartmentKind` in `HarnessAgentsRibbonView`.

## 2. Hard Invariants & Boundaries
- Zero direct `Engine*` or `PlatformServices` imports; routes per-agent toggles, Role Defaults, session preset selection, MCP Health/OAuth, and file opening through `OrchestrationStore` and `ModalRouter`.

## 3. State & Data Rules
- Owns only ephemeral hover/popover/drop-target `@State`; persistent per-agent bindings, Role Defaults, `sessionPreset`, and `roleBlueprintsByDepartment` live in `OrchestrationStore+Harness`.
