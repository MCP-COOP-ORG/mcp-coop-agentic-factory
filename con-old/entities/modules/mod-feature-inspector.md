---
id: "module:feature.inspector"
entityType: "Module"
title: "Inspector Column Coordinator"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-11"
superseded_by: null
tags: ["inspector-column", "tab-coordinator", "logs-changes-artifacts", "segmented-sort"]
source_files:
  - "agentic-factory/Features/Inspector/Models/InspectorTab.swift"
  - "agentic-factory/Features/Inspector/ViewModels/InspectorViewModel.swift"
  - "agentic-factory/Features/Inspector/Views/InspectorView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-logs"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-artifacts"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Inspector Column Coordinator (`module:feature.inspector`)

> Coordinates the 30%-width auxiliary Inspector column, routing top segmented tab selection across isolated `Logs`, `Changes`, and `Artifacts` feature modules.

## 1. Architectural Responsibility
- Serves as the `Features` container coordinator for the right-hand `30%` Inspector split column (minimum width `200pt`).
- Retains child feature view models (`AgentLogsViewModel`, `AgentChangesViewModel`, `AgentArtifactsViewModel`) so sort criteria and group expansion states persist across tab switches.
- Delegates all tab-specific presentation and filtering logic to `AgentLogs`, `AgentChanges`, and `AgentArtifacts` via shared `AppInspectorScaffoldPrimitives`.

## 2. Key Subsystems & Types
- **`InspectorTab`** — `CaseIterable` enumeration (`.logs`, `.changes`, `.artifacts`) conforming to `AppSegmentedTabItem` with localized titles and SF Symbols.
- **`InspectorViewModel`** — `@MainActor @Observable` coordinator holding `SegmentedTabState<InspectorTab>`, owning the lifecycle of the three child tab view models, and emitting `onTabSelected` on manual tab switches (suppressed during snapshot restoration) to trigger live workspace refreshes.
- **`InspectorView`** — Renders the top `AppSegmentedTabPicker` header bar and hosts the active tab's feature view inside a unified `AppSurfaceCardView` container.

## 3. Graph Relations
- **Implements / Exposes:** None
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-feature-agent-logs]], [[mod-feature-agent-changes]], [[mod-feature-agent-artifacts]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]
