---
id: "module:feature.inspector"
entityType: "Module"
title: "Main Screen Inspector Panel (Logs / Changes / Artifacts)"
layer: "Features"
status: "active"
valid_from: "2026-10-30"
updated_at: "2026-10-30"
superseded_by: null
tags: ["macos", "swift", "swiftui", "inspector", "logs", "changes", "artifacts", "workspace"]
source_files:
  - "agentic-factory/Features/Inspector/Models/InspectorTab.swift"
  - "agentic-factory/Features/Inspector/ViewModels/InspectorViewModel.swift"
  - "agentic-factory/Features/Inspector/Views/InspectorView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.Inspector` (`module:feature.inspector`)

## Responsibility
Provides the independent 30% (`minWidth: 200pt`) inspector column (`InspectorView`, `InspectorViewModel`, and `InspectorTab`) inside the main workspace scene, featuring a centered 3-tab capsule switcher (`Logs`, `Changes`, `Artifacts`) at the top and a full-height visually distinct container (`AppSurfaceCardView`) that dynamically switches child tab components (`InspectorContentView`).

## Key Types
* [`InspectorTab`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Inspector/Models/InspectorTab.swift#L12-L56) — Open-Closed tab enumeration (`.logs`, `.changes`, `.artifacts`) conforming to `AppSegmentedTabItem`.
* [`InspectorViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Inspector/ViewModels/InspectorViewModel.swift#L15-L67) — Observable ViewModel managing `Logs / Changes / Artifacts` tabs via shared `SegmentedTabState<InspectorTab>`.
* [`InspectorView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Inspector/Views/InspectorView.swift#L13-L71) — Renders the top `AppSegmentedTabPicker` and wrapped `AppSurfaceCardView` container with `InspectorContentView`.
