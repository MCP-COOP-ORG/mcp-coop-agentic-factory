---
id: "module:feature.workspace"
entityType: "Module"
title: "Main Workspace Scene & Vertical Split"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-30"
superseded_by: null
tags: ["macos", "swift", "swiftui", "workspace", "split-view", "tabs"]
source_files:
  - "agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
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

# Module: `Features.Workspace` (`module:feature.workspace`)

## Responsibility
Provides the 70% central workspace feature (`WorkspaceView`, `WorkspaceViewModel`, and `WorkspaceTopTab`) and the horizontal split coordinator (`WorkspaceSplitView<AuxiliaryColumn>`) that pairs the workspace with an injected 30% (`minWidth: 200pt`) auxiliary column (`InspectorView`) and supports mirrored horizontal reversal (`isMirrored`) when the sidebar moves between leading and trailing edges. Inside `WorkspaceView`, a unified top header bar aligns the `Workspace` title and icon on the leading edge while centering the capsule tab switcher (`Pipeline`, `Harness`, `Context`), followed by a 30% top section (`minHeight: 220pt`) rendering modular content for the selected tab (`WorkspaceTopSectionContentView`), a `1pt` horizontal `AppDivider`, and a 70% bottom section (`minHeight: 300pt`).

## Key Types
* [`WorkspaceTopTab`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Models/WorkspaceTopTab.swift#L11-L55) — Open-Closed tab enumeration (`.pipeline`, `.harness`, `.context`) conforming to `AppSegmentedTabItem`.
* [`WorkspaceViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift#L19-L109) — Manages persistent localized header (`title`), configurable top-section tabs via `SegmentedTabState<WorkspaceTopTab>`, 70%/30% horizontal column widths (`columnWidths`), and 30%/70% (`min 220pt / 300pt`) vertical section heights (`sectionHeights`).
* [`WorkspaceSplitView` & `WorkspaceView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Views/WorkspaceView.swift#L12-L178) — Renders the 70%/30% horizontal split, unified header bar (`workspaceHeaderBar`), and internal 30%/70% vertical split with `WorkspaceTopSectionContentView`.
