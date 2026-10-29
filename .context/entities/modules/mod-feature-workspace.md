---
id: "module:feature.workspace"
entityType: "Module"
title: "Main Workspace Scene & Vertical Split"
layer: "Features"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-10-29"
superseded_by: null
tags: ["macos", "swift", "swiftui", "workspace", "split-view"]
source_files:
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
Provides the 70% central workspace feature (`WorkspaceView` and `WorkspaceViewModel`) and the horizontal split coordinator (`WorkspaceSplitView<AuxiliaryColumn>`) that pairs the workspace with an injected 30% (`minWidth: 200pt`) auxiliary column (`PipelineView`) and supports mirrored horizontal reversal (`isMirrored`) when the sidebar moves between leading and trailing edges. Inside `WorkspaceView`, the area below the centered project header is divided vertically into a 30% top section (`minHeight: 220pt`), a `1pt` horizontal `AppDivider`, and a 70% bottom section (`minHeight: 300pt`).

## Key Types
* [`WorkspaceViewModel`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift#L17-L76) — Manages dynamic project header (`projectTitle`), 70%/30% horizontal column widths (`columnWidths`), and 30%/70% (`min 220pt / 300pt`) vertical section heights (`sectionHeights`).
* [`WorkspaceSplitView` & `WorkspaceView`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Features/Workspace/Views/WorkspaceView.swift#L12-L125) — Renders the 70%/30% horizontal split and the internal 30%/70% vertical split separated by `AppDivider(.horizontal)`.
