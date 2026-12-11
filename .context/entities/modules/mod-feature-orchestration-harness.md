---
id: "mod:feature-orchestration.harness"
entityType: "Module"
title: "FeatureOrchestration — Harness"
summary: "Harness Control Deck configuring per-agent Rules, Skills, Hooks, MCP servers, and Learned Guardrails review queue with clean agent tiles."
layer: "Features"
status: "active"
updated_at: "2026-12-11"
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
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessLearnedGuardrailsSectionView.swift"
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

`@MainActor` 5-ribbon agent configuration deck (`Harness Control Deck`) exposing per-agent `Rules`, `Skills`, `Hooks`, and `MCP Servers` with clean agent tiles.

## 1. Architectural Role
- Renders 5 fixed-height horizontal `DSTileDeck` ribbons without vertical scroll (`Agents` `L`/`M`, `Rules`/`Skills`/`Hooks` `S`, and `MCP Servers` `L` with header-popover add action and automatic MCP sync on session/tab load).
- Renders clean active agent tiles in `HarnessAgentsRibbonView` and the `HarnessLearnedGuardrailsSectionView` approval queue (auto-hydrating on session change, default-on `Auto-inject` toggle, Approve/Dismiss pending project lessons, Dismiss/Delete active guardrails, and Restore/Delete dismissed entries).

## 2. Hard Invariants & Boundaries
- Zero direct `Engine*` or `PlatformServices` imports; routes per-agent toggles, Role Defaults, MCP Health/OAuth, and file opening through `OrchestrationStore` and `ModalRouter`.

## 3. State & Data Rules
- Owns only ephemeral hover/popover/drop-target `@State`; persistent per-agent bindings and Role Defaults live in `OrchestrationStore+Harness`.
