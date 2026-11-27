---
id: "mod:feature-orchestration.harness"
entityType: "Module"
title: "FeatureOrchestration — Harness"
summary: "5-ribbon Harness Control Deck configuring per-agent Rules, Skills, Hooks, and MCP servers with DSCardDragPinRail, Role Defaults, and native glass passports."
layer: "Features"
status: "active"
updated_at: "2026-11-27"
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

`@MainActor` 5-ribbon agent configuration deck (`Harness Control Deck`) exposing per-agent `Rules`, `Skills`, `Hooks`, and `MCP Servers` bindings with coordinate-anchored hover tooltips and native glass `.popover` passports.

## 1. Architectural Role
- Renders 5 fixed-height horizontal `DSTileDeck` ribbons without vertical scroll (`Agents` `L`/`M`, `Rules`/`Skills`/`Hooks` `S`, and `MCP Servers` `L` with header-popover add action and automatic MCP sync on session/tab load).
- Shares `DSCardDragPinRail` (`28pt` Pin + rail-only 6-dot drag zone) and category tones (`.accent`/`.info`/`.teal`/`.warning`/`.success`, `.neutral` when toggled off) while keeping `Hooks` and `[MA]` locked in fixed order.

## 2. Hard Invariants & Boundaries
- Zero direct `Engine*` or `PlatformServices` imports; routes per-agent toggles, Role Defaults, MCP Health/OAuth, and file opening through `OrchestrationStore` and `ModalRouter`.

## 3. State & Data Rules
- Owns only ephemeral hover/popover/drop-target `@State`; persistent per-agent bindings, Role Defaults, and ribbon ordering live in `OrchestrationStore+Harness`.
