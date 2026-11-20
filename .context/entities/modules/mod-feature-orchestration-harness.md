---
id: "mod:feature-orchestration.harness"
entityType: "Module"
title: "FeatureOrchestration — Harness"
summary: "Harness and MCP connector management deck displaying workspace/global rules, skills, hooks, and live MCP server status."
layer: "Features"
status: "active"
updated_at: "2026-11-20"
unit: "FeatureOrchestration"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["harness-inspector", "mcp-connectors"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessAndMCPWidget.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
---
# FeatureOrchestration — Harness

`@MainActor` widget exposing live toggles for workspace/global harness entities and MCP server connector synchronization.

## 1. Architectural Role
- Lists discovered rules, skills, hooks, and MCP servers with scope badges, health states, and editor modal triggers.

## 2. Hard Invariants & Boundaries
- Zero direct `Engine*` or `PlatformServices` imports; routes toggle and MCP sync operations through `OrchestrationStore` and `ModalRouter`.

## 3. State & Data Rules
- Stateless over `OrchestrationStore.harnessCatalog` and `mcpSnapshotsByServerID`.
