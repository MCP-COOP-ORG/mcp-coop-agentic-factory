---
id: "module:feature.detail-settings"
entityType: "Module"
title: "Detail Workspace & Settings Modal Feature Module"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swiftui", "detail", "settings", "modal"]
source_files:
  - "agentic-factory/Features/Detail/Views/DetailView.swift"
  - "agentic-factory/Features/Settings/Views/SettingsModalView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "DEPENDS_ON"
    target: "contract:localization.catalog"
  - type: "DEPENDS_ON"
    target: "contract:navigation.sidebar-command-handling"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Feature.Detail & Settings` (`module:feature.detail-settings`)

## Responsibility
Provides the primary right/left content workspace (`DetailView`) and the scalable two-column settings modal sheet (`SettingsModalView`).

## Key Types
* [`DetailView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Detail/Views/DetailView.swift#L11-L32) — Main workspace area; clicking empty background resigns active sidebar search focus (`onBackgroundTap`).
* [`SettingsModalView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Settings/Views/SettingsModalView.swift#L12-L87) — Modal sheet dynamically sized at 80% of parent window dimensions (`min 640x440`) with a 20% left navigation sidebar and 80% right content pane.
