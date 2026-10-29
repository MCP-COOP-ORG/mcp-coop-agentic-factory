---
id: "module:feature.logs"
entityType: "Module"
title: "Main Screen Logs Column"
layer: "Features"
status: "active"
valid_from: "2026-10-30"
updated_at: "2026-10-30"
superseded_by: null
tags: ["macos", "swift", "swiftui", "logs", "workspace"]
source_files:
  - "agentic-factory/Features/Logs/ViewModels/LogsViewModel.swift"
  - "agentic-factory/Features/Logs/Views/LogsView.swift"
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

# Module: `Features.Logs` (`module:feature.logs`)

## Responsibility
Provides the independent 30% (`minWidth: 200pt`) `Logs` column (`LogsView` and `LogsViewModel`) inside the main workspace scene, with a centered localized header (`Logs` / `Логи`) paired with a decorative SF Symbol (`AppSymbols.logs`) and a full-height visually distinct container (`AppSurfaceCardView`).

## Key Types
* [`LogsViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Logs/ViewModels/LogsViewModel.swift#L14-L23) — Observable ViewModel providing localized `title` (`AppStrings.logsTitle`).
* [`LogsView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Logs/Views/LogsView.swift#L13-L43) — Renders the centered column header (`AppColumnHeaderView`) and wrapped `AppSurfaceCardView` container.
